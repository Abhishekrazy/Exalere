import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:exalere/models/media_item.dart';
import 'package:exalere/models/stream_source.dart';
import 'package:exalere/providers/app_provider.dart';
import 'package:exalere/providers/cast_provider.dart';
import 'package:exalere/ui/screens/player/player_controls_overlay.dart';
import 'package:exalere/ui/theme/app_themes.dart';
import 'package:exalere/ui/widgets/dpad/dpad.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  const offlineSource = StreamSource(
    quality: 'Offline',
    resolution: '',
    format: 'MP4',
    url: '/storage/emulated/0/Movies/example.mp4',
    providerId: 'local',
    providerName: 'Offline Player',
    server: 'Device storage',
  );
  const streamingSource = StreamSource(
    quality: '1080p',
    resolution: '1920x1080',
    format: 'HLS',
    url: 'https://example.com/master.m3u8',
    providerId: 'server1',
    providerName: 'Server 1',
    server: 'Server 1',
  );

  Widget host(Widget child, {bool withProviders = false}) {
    final app = MaterialApp(
      theme: AppThemes.darkTheme.themeData,
      builder: (context, content) =>
          Dpad(child: content ?? const SizedBox.shrink()),
      home: Scaffold(body: child),
    );
    if (!withProviders) return app;
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppProvider()),
        ChangeNotifierProvider(create: (_) => CastProvider()),
      ],
      child: app,
    );
  }

  test('StreamSource identifies offline/local media sources', () {
    expect(offlineSource.isOfflineMedia, isTrue);
    expect(streamingSource.isOfflineMedia, isFalse);
    const inferredOffline = StreamSource(
      quality: 'Offline',
      resolution: '',
      format: 'MKV',
      url: '/video.mkv',
      providerName: 'Offline Player',
    );
    expect(inferredOffline.isOfflineMedia, isTrue);
  });

  group('Offline player chrome', () {
    testWidgets(
      'bottom bar shows skip controls around play for offline video',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());
        addTearDown(() => tester.view.resetDevicePixelRatio());

        final player = _MockPlayer();
        final seeks = <int>[];
        await tester.pumpWidget(
          host(
            PlayerBottomControls(
              player: player,
              isControlsLocked: false,
              videoFit: BoxFit.contain,
              onToggleAspectRatio: () {},
              onEnterPip: () {},
              onCancelHideTimer: () {},
              onStartHideTimer: () {},
              onInteractingWithUi: (_) {},
              formatDuration: (d) => '$d',
              isOffline: true,
              onQuickSeek: seeks.add,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.replay_10_rounded), findsOneWidget);
        expect(find.byIcon(Icons.forward_30_rounded), findsOneWidget);
        expect(find.byIcon(Icons.pause_rounded), findsOneWidget);

        await tester.tap(find.byIcon(Icons.replay_10_rounded));
        await tester.pump();
        expect(seeks, [-10]);

        await tester.tap(find.byIcon(Icons.forward_30_rounded));
        await tester.pump();
        expect(seeks, [-10, 30]);
      },
    );

    testWidgets('streaming bottom bar keeps its existing compact layout', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());
      addTearDown(() => tester.view.resetDevicePixelRatio());

      await tester.pumpWidget(
        host(
          PlayerBottomControls(
            player: _MockPlayer(),
            isControlsLocked: false,
            videoFit: BoxFit.contain,
            onToggleAspectRatio: () {},
            onEnterPip: () {},
            onCancelHideTimer: () {},
            onStartHideTimer: () {},
            onInteractingWithUi: (_) {},
            formatDuration: (d) => '$d',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.replay_10_rounded), findsNothing);
      expect(find.byIcon(Icons.forward_30_rounded), findsNothing);
    });

    testWidgets('top bar hides the source/quality pill for offline playback', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());
      addTearDown(() => tester.view.resetDevicePixelRatio());

      PlayerTopBar barFor(StreamSource source) => PlayerTopBar(
        mediaItem: const MediaItem(
          id: 'local_video',
          title: 'Udta Teer 2026 1080p',
          mediaType: MediaType.movie,
        ),
        activeSource: source,
        sourcesCount: 1,
        currentSourceIndex: 0,
        serversCount: 1,
        currentServerIndex: 1,
        currentServerName: source.providerName,
        player: _MockPlayer(),
        externalSubtitles: const [],
        onBack: () {},
        onSelectServer: () {},
        onSelectQuality: () {},
        onOpenAudioAndSubtitles: () {},
        moreOptionsMenu: const SizedBox.shrink(),
        onUserActivity: () {},
      );

      await tester.pumpWidget(host(barFor(offlineSource), withProviders: true));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.dns_rounded), findsNothing);
      expect(find.textContaining('Offline Player'), findsNothing);

      await tester.pumpWidget(
        host(barFor(streamingSource), withProviders: true),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.dns_rounded), findsOneWidget);
      expect(find.text('Server 1 · 1080p'), findsOneWidget);
    });
  });

  group('More menu declutter', () {
    testWidgets(
      'Windows offline More keeps advanced actions and moves rotate/lock into it',
      (tester) async {
        tester.view.physicalSize = const Size(1400, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());
        addTearDown(() => tester.view.resetDevicePixelRatio());

        var rotate = 0;
        var lock = 0;
        await tester.pumpWidget(
          host(
            PlayerMoreOptionsMenu(
              isSeries: false,
              hasNextEpisode: false,
              activeQuality: 'Offline',
              playbackSpeed: 1.0,
              isPortrait: false,
              isOffline: true,
              onPlayNextEpisode: () {},
              onSelectServer: () {},
              onSelectQuality: () {},
              onSelectAudio: () {},
              onSelectSpeed: () {},
              onToggleAspectRatio: () {},
              onOpenExternal: () {},
              onEnterPip: () {},
              onUserActivity: () {},
              onOpenSleepTimer: () {},
              onOpenAudioEnhancements: () {},
              onOpenAudioSyncDelay: () {},
              onOpenSubtitleSyncDelay: () {},
              onOpenSubtitleStyle: () {},
              onToggleStatsOverlay: () {},
              onCast: () {},
              onRotateScreen: () => rotate++,
              onLockControls: () => lock++,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();

        // Duplicated top/bottom bar controls are no longer repeated in More.
        expect(find.text('Video Quality (Offline)'), findsNothing);
        expect(find.text('Streaming Servers'), findsNothing);
        expect(find.text('Audio & Subtitles'), findsNothing);
        expect(find.text('Sleep Timer'), findsNothing);
        expect(find.text('Fit Screen / Aspect Ratio'), findsNothing);
        expect(find.text('Cast to TV / Device'), findsNothing);
        expect(find.text('Picture-in-Picture (PiP)'), findsNothing);

        // Advanced actions stay available, and desktop-only actions moved here.
        expect(find.text('Audio Enhancements'), findsOneWidget);
        expect(find.text('Playback Speed (1.0x)'), findsOneWidget);
        expect(find.text('Rotate Screen'), findsOneWidget);
        expect(find.text('Lock Player Controls'), findsOneWidget);
        expect(
          find.text('Open in External Player (VLC / MPV)'),
          findsOneWidget,
        );
        expect(find.text('Stats for Nerds'), findsOneWidget);

        await tester.tap(find.text('Lock Player Controls'));
        await tester.pumpAndSettle();
        expect(lock, 1);

        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rotate Screen'));
        await tester.pumpAndSettle();
        expect(rotate, 1);
      },
    );

    testWidgets(
      'portrait streaming More still exposes controls hidden by the compact header',
      (tester) async {
        tester.view.physicalSize = const Size(600, 1400);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());
        addTearDown(() => tester.view.resetDevicePixelRatio());

        await tester.pumpWidget(
          host(
            PlayerMoreOptionsMenu(
              isSeries: false,
              hasNextEpisode: false,
              activeQuality: '1080p',
              playbackSpeed: 1.0,
              isPortrait: true,
              isOffline: false,
              onPlayNextEpisode: () {},
              onSelectServer: () {},
              onSelectQuality: () {},
              onSelectAudio: () {},
              onSelectSpeed: () {},
              onToggleAspectRatio: () {},
              onOpenExternal: () {},
              onEnterPip: () {},
              onUserActivity: () {},
              onCast: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('More'));
        await tester.pumpAndSettle();

        expect(find.text('Video Quality (1080p)'), findsOneWidget);
        expect(find.text('Streaming Servers'), findsOneWidget);
        expect(find.text('Audio & Subtitles'), findsOneWidget);
        expect(find.text('Fit Screen / Aspect Ratio'), findsOneWidget);
        expect(find.text('Cast to TV / Device'), findsOneWidget);
        expect(find.text('Playback Speed (1.0x)'), findsOneWidget);
      },
    );
  });
}

class _MockPlayerStream extends Fake implements PlayerStream {
  @override
  Stream<Duration> get position => Stream.value(Duration.zero);
  @override
  Stream<Duration> get buffer => Stream.value(Duration.zero);
  @override
  Stream<bool> get playing => Stream.value(true);
}

class _MockPlayerState extends Fake implements PlayerState {
  @override
  bool get playing => true;
  @override
  Duration get position => Duration.zero;
  @override
  Duration get duration => const Duration(minutes: 10);
  @override
  Duration get buffer => Duration.zero;
  @override
  int get width => 1920;
  @override
  int get height => 1080;
}

class _MockPlayer extends Fake implements Player {
  @override
  PlayerState get state => _MockPlayerState();
  @override
  PlayerStream get stream => _MockPlayerStream();
  @override
  Future<void> playOrPause() async {}
}
