import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:exalere/providers/plugin_provider.dart';
import 'package:exalere/services/plugin_service.dart';
import 'package:exalere/services/provider_registry.dart';
import 'package:exalere/ui/screens/addons_manager_page.dart';
import 'package:exalere/ui/theme/app_themes.dart';
import 'package:exalere/ui/widgets/settings/plugins_settings_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    ProviderRegistry().clearAll();
  });

  tearDown(() {
    ProviderRegistry().clearAll();
  });

  testWidgets('settings tile opens the dedicated add-ons page on mobile', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final provider = PluginProvider();
    await provider.initialize();
    await provider.installPlugin('kisskh://engine');
    await tester.pump();

    await tester.pumpWidget(
      ChangeNotifierProvider<PluginProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppThemes.darkTheme.themeData,
          home: const Scaffold(body: PluginsSettingsSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Add-ons & Extensions'), findsOneWidget);
    expect(find.textContaining('installed'), findsOneWidget);

    await tester.tap(find.text('Add-ons & Extensions'));
    await tester.pumpAndSettle();

    expect(find.byType(AddonsManagerPage), findsOneWidget);
    expect(find.textContaining('INSTALLED ADD-ONS'), findsOneWidget);
    expect(find.text('Add by URL'), findsOneWidget);
    expect(find.text('Check updates'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);

    // Browse the directory and search for a specific add-on.
    await tester.tap(find.textContaining('Browse ('));
    await tester.pumpAndSettle();
    expect(find.textContaining('COMMUNITY ADD-ONS'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'kisskh');
    await tester.pumpAndSettle();
    expect(find.textContaining('COMMUNITY ADD-ONS (1)'), findsOneWidget);
    expect(find.text('KissKh'), findsWidgets);

    // Clearing the query restores the full directory.
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller?.text,
      isEmpty,
    );
    expect(find.textContaining('COMMUNITY ADD-ONS (1)'), findsNothing);

    // Back returns to Settings.
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(AddonsManagerPage), findsNothing);
    expect(find.text('Add-ons & Extensions'), findsOneWidget);
  });

  testWidgets('add-ons page surfaces and applies available updates', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var version = '1.0.0';
    PluginService().client = MockClient((request) async {
      if (request.url.path.endsWith('/manifest.json')) {
        return http.Response(
          json.encode({
            'id': 'org.example.widget',
            'name': 'Widget Add-on',
            'version': version,
            'resources': ['stream'],
            'types': ['movie'],
          }),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final provider = PluginProvider(service: PluginService());
    await provider.initialize();
    version = '1.1.0';
    await provider.installPlugin('https://widget.example/manifest.json');
    // Make the installed copy look old while the manifest serves 1.1.0.
    final prefs = await SharedPreferences.getInstance();
    final installedRaw = prefs.getString('exalere_installed_plugins_v1')!;
    final list = (json.decode(installedRaw) as List).cast<dynamic>();
    for (final item in list) {
      if (item is Map<String, dynamic> && item['id'] == 'org.example.widget') {
        (item['manifest'] as Map<String, dynamic>)['version'] = '1.0.0';
      }
    }
    await prefs.setString('exalere_installed_plugins_v1', json.encode(list));
    await provider.reloadPlugins();
    await tester.pump();

    await tester.pumpWidget(
      ChangeNotifierProvider<PluginProvider>.value(
        value: provider,
        child: MaterialApp(
          theme: AppThemes.darkTheme.themeData,
          home: const AddonsManagerPage(),
        ),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();

    expect(find.textContaining('Updates (1)'), findsOneWidget);
    expect(find.textContaining('INSTALLED ADD-ONS'), findsOneWidget);
    expect(find.text('Widget Add-on'), findsOneWidget);

    await tester.tap(find.textContaining('Update all (').first);
    await tester.pumpAndSettle();

    final updated = provider.plugins.firstWhere(
      (p) => p.id == 'org.example.widget',
    );
    expect(updated.manifest?.version, '1.1.0');
    expect(provider.addonUpdateCount, 0);
  });
}
