import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:exalere/models/exalere_plugin.dart';
import 'package:exalere/plugins/plugins.dart';
import 'package:exalere/services/local_media_service.dart';
import 'package:exalere/services/plugin_service.dart';
import 'package:exalere/services/scrapers/vega_site_config.dart';
import 'package:exalere/services/scrapers/vega_web_plugin.dart';
import 'package:exalere/services/scrapers/vega_web_providers.g.dart';
import 'package:exalere/services/stream_source_classifier.dart';
import 'package:exalere/services/web_player_policy.dart';
import 'package:exalere/ui/screens/offline_media_screen.dart';
import 'package:exalere/ui/theme/app_themes.dart';

void main() {
  group('Vega web provider catalog', () {
    const nativeUpstreamToAppId = {
      'vega': 'vegamovies',
      'autoEmbed': 'autoembed',
      'drive': 'moviesdrive',
      'multi': 'multimovies',
      '4khdhub': 'fourkhdhub',
      'mod': 'moviesmod',
      'uhd': 'uhdmovies',
      'movieBox': 'moviebox',
      'gokuHD': 'gokuhd',
      'movies4u': 'movies4u',
      'zeefliz': 'zeefliz',
      'hdhub4u': 'hdhub4u',
      'luxMovies': 'rogmovies',
      'kissKh': 'kisskh',
      'kickAssAnime': 'kickassanime',
      'uniquestream': 'animestream',
      'torrentio': 'torrentio',
      'anikoto': 'anikoto',
      'animesalt': 'animesalt',
      'animeworld': 'animeworld',
      'castle': 'castle',
      'internetArchive': 'internetarchive',
      'extraflix': 'extraflix',
      'animesub': 'animesub',
    };

    test('all 68 Vega triage providers are covered and in both catalogs', () {
      final triage =
          jsonDecode(File('docs/vega-triage.json').readAsStringSync())
              as List<dynamic>;
      final upstreamIds = {
        for (final row in triage) (row as Map)['id'].toString(),
      };
      expect(upstreamIds, hasLength(68));

      final webByUpstream = {
        for (final provider in VegaWebProviderData.all)
          provider.upstreamValue: provider.id,
      };
      expect(
        nativeUpstreamToAppId.keys.toSet().intersection(
          webByUpstream.keys.toSet(),
        ),
        isEmpty,
      );
      final appIds = {...nativeUpstreamToAppId.values, ...webByUpstream.values};
      expect(appIds, hasLength(68));
      expect(
        upstreamIds.difference({
          ...nativeUpstreamToAppId.keys,
          ...webByUpstream.keys,
        }),
        isEmpty,
      );

      for (final path in ['docs/plugins.json', 'community_addons.json']) {
        final catalog = jsonDecode(File(path).readAsStringSync()) as List;
        final catalogIds = {
          for (final entry in catalog) (entry as Map)['id'].toString(),
        };
        expect(
          appIds.difference(catalogIds),
          isEmpty,
          reason: '$path is missing Vega providers',
        );
      }
    });

    test('all web ids are unique and do not collide with native sites', () {
      final ids = VegaWebProviderData.all.map((p) => p.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      expect(ids, isNotEmpty);
      for (final id in VegaSiteConfig.ids) {
        expect(ids, isNot(contains(id)));
      }
      expect(ids, contains('movieboxweb'));
      expect(ids, contains('topmovies'));
    });

    test('createPlugin builds a web player plugin for fallback ids', () {
      for (final data in VegaWebProviderData.all.take(5)) {
        final plugin = createPlugin(
          ExalerePluginConfig(
            id: data.id,
            name: data.displayName,
            baseUrl: '${data.id}://engine',
            addedAt: DateTime(2026),
          ),
        );
        expect(plugin, isA<VegaWebPlugin>());
        expect(plugin.id, data.id);
        expect(plugin.supportsStreams, isTrue);
        expect(plugin.supportsSearch, isFalse);
      }
    });

    test('store catalog lists every web fallback with its engine scheme', () {
      final catalog = PluginService().getCommunityCatalog();
      final byId = {for (final item in catalog) item.id: item};
      for (final data in VegaWebProviderData.all) {
        final item = byId[data.id];
        expect(item, isNotNull, reason: '${data.id} missing from store');
        expect(item!.manifestUrl, '${data.id}://engine');
        expect(item.tags, contains('Web Player'));
        expect(PluginService.builtInEngineFor(item.manifestUrl)?.id, data.id);
      }
    });

    test('web plugin emits an embedded Web Player stream', () async {
      final data = VegaWebProviderData.byId('topmovies')!;
      final plugin = VegaWebPlugin(data);
      final items = await plugin.getCatalogFeed();
      expect(items, hasLength(1));
      final streams = await plugin.getStreams(subjectId: items.first.id);
      expect(streams, hasLength(1));
      final source = streams.first;
      expect(source.format, 'Web Player');
      expect(source.quality, 'Web Player');
      expect(source.url, contains(Uri.parse(data.siteUrl).host));
      expect(WebPlayerPolicy.shouldOpenInWebPlayer(source), isTrue);
      expect(plugin.getDetails('anything'), completion(isNull));
    });

    test(
      'home item opens provider site; unknown site yields no stream',
      () async {
        final withSite = VegaWebPlugin(VegaWebProviderData.byId('topmovies')!);
        final home = await withSite.getCatalogFeed();
        expect(home, hasLength(1));
        final siteStreams = await withSite.getStreams(subjectId: home.first.id);
        expect(siteStreams.first.url, startsWith('https://'));
        expect(
          siteStreams.first.url,
          VegaWebProviderData.byId('topmovies')!.siteUrl,
        );

        final unknown = VegaWebPlugin(
          const VegaWebProviderData(
            id: 'testunknown',
            upstreamValue: 'testunknown',
            displayName: 'TestUnknown',
            version: '1.0',
            iconUrl: '',
            siteUrl: '',
            kind: 'unknown',
            reason: '',
            description: 'test',
            tags: ['Web Player'],
          ),
        );
        final items = await unknown.getCatalogFeed();
        final streams = await unknown.getStreams(subjectId: items.first.id);
        expect(streams, isEmpty);
      },
    );

    test('every web provider has a canonical https site URL', () {
      for (final data in VegaWebProviderData.all) {
        expect(data.siteUrl, startsWith('https://'), reason: data.id);
      }
    });
  });

  group('Local media model', () {
    test('parses native map and formats metadata', () {
      final item = LocalVideoItem.fromMap({
        'uri': 'content://media/external/video/media/7',
        'title': 'My_Movie.Name',
        'sizeBytes': 2 * 1024 * 1024 * 1024,
        'durationMs': 3723000,
        'removable': true,
        'folder': 'USB',
        'modifiedMs': 1700000000000,
        'width': 1920,
        'height': 1080,
      });
      expect(item.title, 'My_Movie.Name');
      expect(item.removable, isTrue);
      expect(item.formattedDuration, '1:02:03');
      expect(item.formattedSize, '2.00 GB');
      expect(item.width, 1920);
      final media = item.toMediaItem();
      expect(media.genre, 'USB / Offline');
      expect(media.providerId, 'local');
    });

    test('local stream is classified as direct playback', () {
      final item = LocalVideoItem.fromFilePath(
        r'C:\Users\test\Videos\holiday.mkv',
      );
      expect(item.title, 'holiday');
      expect(item.extensionLabel, 'MKV');
      final source = item.toStreamSource(r'C:\Users\test\Videos\holiday.mkv');
      expect(source.quality, 'Offline');
      expect(source.format, 'MKV');
      expect(StreamSourceClassifier.kindOf(source), StreamSourceKind.direct);
      final contentSource = item.toStreamSource(
        'content://media/external/video/media/7',
      );
      expect(
        StreamSourceClassifier.kindOf(contentSource),
        StreamSourceKind.direct,
      );
    });

    test('file title strips extension and normalizes separators', () {
      final item = LocalVideoItem.fromMap({
        'uri': '/storage/emulated/0/Movies/My_Cool.Movie.mp4',
        'path': '/storage/emulated/0/Movies/My_Cool.Movie.mp4',
      });
      expect(item.title, 'My Cool Movie');
      expect(item.formattedSize, '');
      expect(item.formattedDuration, '');
    });

    test('real temp file is measured by fromFilePath', () {
      final dir = Directory.systemTemp.createTempSync('exalere_local_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/clip.mp4')..writeAsBytesSync([1, 2, 3]);
      final item = LocalVideoItem.fromFilePath(file.path);
      expect(item.sizeBytes, 3);
      expect(item.title, 'clip');
    });

    test(
      'canOpenLocalUri checks local files and rejects missing paths',
      () async {
        final dir = Directory.systemTemp.createTempSync('exalere_probe_');
        addTearDown(() => dir.deleteSync(recursive: true));
        final file = File('${dir.path}/clip.mp4')..writeAsBytesSync([1]);
        expect(
          await LocalMediaService.instance.canOpenLocalUri(file.path),
          isTrue,
        );
        expect(
          await LocalMediaService.instance.canOpenLocalUri(
            '${dir.path}/missing.mp4',
          ),
          isFalse,
        );
      },
    );

    test('Windows command-line video argument is detected for direct play', () {
      final dir = Directory.systemTemp.createTempSync('exalere_direct_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final video = File('${dir.path}/movie.mp4')..writeAsBytesSync([0]);
      final ignored = File('${dir.path}/notes.txt')..writeAsBytesSync([0]);
      expect(
        LocalMediaService.directVideoPathFromArgs([
          '--flag',
          ignored.path,
          '"${video.path}"',
        ], windows: true),
        video.absolute.path,
      );
      expect(
        LocalMediaService.directVideoPathFromArgs([video.path], windows: false),
        isNull,
      );
      expect(
        LocalMediaService.directVideoPathFromArgs([
          '${dir.path}/missing.mp4',
        ], windows: true),
        isNull,
      );
    });
  });

  group('OfflineMediaScreen', () {
    testWidgets('lists local videos with a dedicated section header', (
      tester,
    ) async {
      const channel = MethodChannel('com.exalere/local_media');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => <dynamic>[]);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final previous = LocalMediaService.instance.debugScanItems;
      LocalMediaService.instance.debugScanItems = [
        const LocalVideoItem(
          uri: '/storage/emulated/0/Movies/Short_Clip.mp4',
          path: '/storage/emulated/0/Movies/Short_Clip.mp4',
          title: 'Short Clip',
          sizeBytes: 1048576,
          durationMs: 61000,
        ),
      ];
      addTearDown(() {
        LocalMediaService.instance.debugScanItems = previous;
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.darkTheme.themeData,
          home: const OfflineMediaScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Offline Player'), findsOneWidget);
      expect(find.text('Open videos'), findsOneWidget);
      expect(find.text('Short Clip'), findsOneWidget);
      expect(find.textContaining('1:01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows empty state when no videos exist', (tester) async {
      const channel = MethodChannel('com.exalere/local_media');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async => <dynamic>[]);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null),
      );
      final previous = LocalMediaService.instance.debugScanItems;
      LocalMediaService.instance.debugScanItems = const [];
      addTearDown(() {
        LocalMediaService.instance.debugScanItems = previous;
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: AppThemes.darkTheme.themeData,
          home: const OfflineMediaScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('No local videos found'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'partial media access shows a limited banner and full-access action',
      (tester) async {
        const channel = MethodChannel('com.exalere/local_media');
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async => <dynamic>[]);
        addTearDown(
          () => TestDefaultBinaryMessengerBinding
              .instance
              .defaultBinaryMessenger
              .setMockMethodCallHandler(channel, null),
        );
        final previous = LocalMediaService.instance.debugScanItems;
        final previousAccess = LocalMediaService.instance.debugAccessState;
        LocalMediaService.instance.debugScanItems = const [
          LocalVideoItem(
            uri: 'content://media/external/video/media/9',
            path: 'content://media/external/video/media/9',
            title: 'Selected Clip',
          ),
        ];
        LocalMediaService.instance.debugAccessState =
            LocalVideoAccessState.partial;
        addTearDown(() {
          LocalMediaService.instance.debugScanItems = previous;
          LocalMediaService.instance.debugAccessState = previousAccess;
        });

        await tester.pumpWidget(
          MaterialApp(
            theme: AppThemes.darkTheme.themeData,
            home: const OfflineMediaScreen(),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.textContaining('Limited access:'), findsOneWidget);
        expect(find.text('Allow all videos'), findsOneWidget);
        await tester.tap(find.text('Allow all videos'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Allow all videos'), findsNothing);
        expect(find.text('All videos access granted'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'native openLocalVideo call reaches the Dart open path stream',
      (tester) async {
        const channel = MethodChannel('com.exalere/local_media');
        final service = LocalMediaService.instance;
        service.ensureNativeHandler();
        final received = <String>[];
        final subscription = service.openPaths.listen(received.add);
        addTearDown(subscription.cancel);

        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              channel.name,
              const StandardMethodCodec().encodeMethodCall(
                const MethodCall('openLocalVideo', '/tmp/movie.mp4'),
              ),
              (_) {},
            );
        await tester.pump();
        expect(received, ['/tmp/movie.mp4']);
        expect(service.takePendingOpenPath(), '/tmp/movie.mp4');
      },
    );
  });
}
