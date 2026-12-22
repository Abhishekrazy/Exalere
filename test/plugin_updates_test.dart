import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:exalere/models/exalere_plugin.dart';
import 'package:exalere/providers/plugin_provider.dart';
import 'package:exalere/services/plugin_service.dart';
import 'package:exalere/services/provider_registry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ProviderRegistry().clearAll();
  });

  tearDown(() {
    ProviderRegistry().clearAll();
  });

  group('add-on version comparison', () {
    test('compares dotted versions numerically', () {
      expect(PluginService.compareVersions('1.0.10', '1.0.2'), greaterThan(0));
      expect(PluginService.compareVersions('1.0.2', '1.0.10'), lessThan(0));
      expect(PluginService.compareVersions('v2.0.2', '2.0.2'), 0);
      expect(PluginService.compareVersions('2.0', '2.0.0'), 0);
      expect(
        PluginService.compareVersions('2.1.0-beta.1', '2.0.9'),
        greaterThan(0),
      );
    });

    test('empty or missing installed version counts as older', () {
      expect(PluginService.isNewerVersion('1.0.0', '0.9.9'), isTrue);
      expect(PluginService.isNewerVersion('1.0.0', '1.0.0'), isFalse);
      expect(PluginService.isNewerVersion('1.0.0', null), isTrue);
      expect(PluginService.isNewerVersion('', '1.0.0'), isFalse);
    });

    test('community item JSON round-trips version', () {
      const item = CommunityPluginItem(
        id: 'test.addon',
        name: 'Test Add-on',
        description: 'desc',
        manifestUrl: 'https://example.com/manifest.json',
        version: '1.2.3',
      );
      final decoded = CommunityPluginItem.fromJson(item.toJson());
      expect(decoded.version, '1.2.3');
    });
  });

  group('built-in manifest hydration', () {
    test('upgraded install picks up the current built-in manifest', () async {
      const id = 'zeefliz';
      final stale = ExalerePluginConfig(
        id: id,
        name: 'Old name',
        baseUrl: '$id://engine',
        addedAt: DateTime(2025),
        manifest: const ExalerePluginManifest(
          id: id,
          name: 'Old name',
          version: '1.0.0',
        ),
      );
      SharedPreferences.setMockInitialValues(<String, Object>{
        'exalere_installed_plugins_v1': json.encode([stale.toJson()]),
        'exalere_plugins_seeded_v1': true,
      });

      final configs = await PluginService().loadInstalledPlugins();
      final hydrated = configs.firstWhere((c) => c.id == id);
      expect(hydrated.manifest?.version, PluginService.builtInEngineVersion);
      expect(
        hydrated.manifest?.version,
        isNot(equals(stale.manifest?.version)),
      );
      expect(
        hydrated.manifest?.toJson(),
        PluginService.builtInEngineManifests[id]!.toJson(),
      );

      // Persisted too, so the next cold start does not repeat the migration.
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('exalere_installed_plugins_v1')!;
      final stored = (json.decode(raw) as List).first as Map<String, dynamic>;
      expect(stored['manifest']['version'], PluginService.builtInEngineVersion);
    });
  });

  group('remote add-on updates', () {
    late String version;
    late bool failManifest;
    late http.Client client;

    setUp(() {
      version = '1.0.0';
      failManifest = false;
      client = MockClient((request) async {
        if (request.url.path.endsWith('/manifest.json')) {
          if (failManifest) return http.Response('down', 503);
          return http.Response(
            json.encode({
              'id': 'org.example.update',
              'name': 'Update Test',
              'version': version,
              'description': 'Test add-on',
              'resources': ['stream'],
              'types': ['movie', 'series'],
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });
      PluginService().client = client;
    });

    test('updatePlugin replaces manifest and keeps enabled state', () async {
      final service = PluginService();
      final installed = await service.installPlugin(
        'https://updates.example/manifest.json',
      );
      expect(installed.manifest?.version, '1.0.0');

      version = '1.2.0';
      final updated = await service.updatePlugin(installed.id);
      expect(updated?.manifest?.version, '1.2.0');
      expect(updated?.isEnabled, isTrue);
      expect(ProviderRegistry().getProvider(installed.id), isNotNull);

      // Disabled add-ons update their manifest without being registered.
      await service.togglePlugin(installed.id, false);
      version = '1.3.0';
      final updatedDisabled = await service.updatePlugin(installed.id);
      expect(updatedDisabled?.manifest?.version, '1.3.0');
      expect(updatedDisabled?.isEnabled, isFalse);
      expect(ProviderRegistry().getProvider(installed.id), isNull);
    });

    test(
      'checkForAddonUpdates discovers updates and updates them all',
      () async {
        final service = PluginService();
        final provider = PluginProvider(service: service);
        await provider.initialize();
        await provider.installPlugin('https://updates.example/manifest.json');
        expect(provider.hasUpdateFor('org.example.update'), isFalse);

        version = '2.0.0';
        await provider.checkForAddonUpdates();
        expect(provider.hasUpdateFor('org.example.update'), isTrue);
        expect(provider.addonUpdateCount, 1);
        expect(
          provider.latestVersionFor(
            provider.plugins.firstWhere((p) => p.id == 'org.example.update'),
          ),
          '2.0.0',
        );

        final updatedCount = await provider.updateAllPlugins();
        expect(updatedCount, 1);
        expect(
          provider.plugins
              .firstWhere((p) => p.id == 'org.example.update')
              .manifest
              ?.version,
          '2.0.0',
        );
        expect(provider.hasUpdateFor('org.example.update'), isFalse);
        expect(provider.addonUpdateCount, 0);
      },
    );

    test('a failing manifest fetch does not mark an update', () async {
      final service = PluginService();
      final provider = PluginProvider(service: service);
      await provider.initialize();
      await provider.installPlugin('https://updates.example/manifest.json');

      failManifest = true;
      await provider.checkForAddonUpdates();
      expect(provider.hasUpdateFor('org.example.update'), isFalse);
      expect(provider.isCheckingAddonUpdates, isFalse);
    });
  });
}
