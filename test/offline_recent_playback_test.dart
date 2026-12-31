import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:exalere/models/media_item.dart';
import 'package:exalere/models/stream_source.dart';
import 'package:exalere/providers/library_provider.dart';
import 'package:exalere/services/local_media_service.dart';
import 'package:exalere/services/offline_recent_playback.dart';
import 'package:exalere/services/storage_service.dart';
import 'package:exalere/ui/screens/offline_media_screen.dart';
import 'package:exalere/ui/theme/app_themes.dart';

const _localMedia = MediaItem(
  id: 'local_1234',
  title: 'USB Holiday Clip',
  mediaType: MediaType.movie,
  genre: 'USB / Offline',
  providerId: 'local',
);

const _localSource = StreamSource(
  quality: 'Offline',
  resolution: 'Local',
  format: 'MP4',
  url: 'C:\\Users\\demo\\Videos\\holiday.mp4',
  server: 'USB drive',
  providerId: 'local',
  providerName: 'Offline Player',
  resourceId: 'C:\\Users\\demo\\Videos\\holiday.mp4',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('OfflineRecentPlayback', () {
    test('rebuilds a resumable local item from watch history', () {
      final history = WatchHistoryItem(
        item: _localMedia,
        positionSeconds: 120,
        totalSeconds: 600,
        lastWatchedTimestamp: 1700000000000,
        lastProviderId: 'local',
        lastQuality: 'Offline',
        lastServer: 'Offline Player',
        lastStreamUrl: _localSource.url,
        lastStreamData: _localSource.toJson(),
      );

      final recents = OfflineRecentPlayback.fromHistory([history]);

      expect(recents, hasLength(1));
      final recent = recents.single;
      expect(recent.item.title, 'USB Holiday Clip');
      expect(recent.item.removable, isTrue);
      expect(recent.source.isOfflineMedia, isTrue);
      expect(recent.source.url, _localSource.url);
      expect(recent.source.resourceId, _localSource.resourceId);
      expect(recent.resumeSeconds, 120);
      expect(recent.progress, closeTo(0.2, 0.001));
      expect(recent.statusLabel, 'Resume at 02:00 · 20% watched');
      expect(recent.lastWatchedTimestamp, 1700000000000);
    });

    test('excludes streaming history, handles watched items and dedupes', () {
      final streaming = WatchHistoryItem(
        item: const MediaItem(
          id: 'tt123',
          title: 'Streaming Movie',
          mediaType: MediaType.movie,
        ),
        positionSeconds: 60,
        totalSeconds: 7200,
        lastWatchedTimestamp: 3,
        lastProviderId: 'server1',
        lastStreamData: const StreamSource(
          quality: '1080p',
          resolution: '1920x1080',
          format: 'HLS',
          url: 'https://example.com/master.m3u8',
          providerId: 'server1',
        ).toJson(),
      );
      final finished = WatchHistoryItem(
        item: _localMedia,
        positionSeconds: 590,
        totalSeconds: 600,
        lastWatchedTimestamp: 2,
        lastProviderId: 'local',
        lastStreamData: _localSource.toJson(),
      );
      final duplicate = WatchHistoryItem(
        item: _localMedia,
        positionSeconds: 300,
        totalSeconds: 600,
        lastWatchedTimestamp: 1,
        lastProviderId: 'local',
        lastStreamData: _localSource.toJson(),
      );

      final recents = OfflineRecentPlayback.fromHistory([
        streaming,
        finished,
        duplicate,
      ]);

      expect(recents, hasLength(1));
      expect(recents.single.isFinished, isTrue);
      expect(recents.single.resumeSeconds, 0);
      expect(recents.single.statusLabel, 'Watched · play again');
      expect(OfflineRecentPlayback.formatTime(3723), '1:02:03');
    });

    test('skips local history that has no playable URL', () {
      final missingUrl = WatchHistoryItem(
        item: _localMedia,
        positionSeconds: 10,
        totalSeconds: 0,
        lastWatchedTimestamp: 1,
        lastProviderId: 'local',
      );
      expect(OfflineRecentPlayback.fromHistory([missingUrl]), isEmpty);
    });
  });

  testWidgets('Offline tab shows Recently played with progress and resume', (
    tester,
  ) async {
    const channel = MethodChannel('com.exalere/local_media');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async => <dynamic>[]);
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    final previousScan = LocalMediaService.instance.debugScanItems;
    LocalMediaService.instance.debugScanItems = const [];
    addTearDown(() {
      LocalMediaService.instance.debugScanItems = previousScan;
    });

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());

    final library = LibraryProvider();
    addTearDown(library.dispose);
    await library.init();
    await library.recordProgress(
      item: _localMedia,
      positionSeconds: 120,
      totalSeconds: 600,
      streamSource: _localSource,
    );

    await tester.pumpWidget(
      ChangeNotifierProvider<LibraryProvider>.value(
        value: library,
        child: MaterialApp(
          theme: AppThemes.darkTheme.themeData,
          home: const OfflineMediaScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('Recently played'), findsOneWidget);
    expect(find.text('Pick up where you left off'), findsOneWidget);
    expect(find.text('USB Holiday Clip'), findsOneWidget);
    expect(find.textContaining('Resume at 02:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
