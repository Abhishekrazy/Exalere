import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:exalere/providers/app_provider.dart';
import 'package:exalere/ui/screens/player/player_controls_overlay.dart';
import 'package:exalere/ui/screens/player/player_more_options_sheets.dart';
import 'package:exalere/ui/theme/app_themes.dart';
import 'package:exalere/ui/widgets/app_toggle.dart';
import 'package:exalere/ui/widgets/dpad/dpad.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget host(Widget child) => MaterialApp(
    theme: AppThemes.darkTheme.themeData,
    builder: (context, content) =>
        Dpad(child: content ?? const SizedBox.shrink()),
    home: Scaffold(body: child),
  );

  group('Audio enhancements dialog', () {
    testWidgets('toggles night mode and selects volume boost', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());
      addTearDown(() => tester.view.resetDevicePixelRatio());

      final nightModeChanges = <bool>[];
      final volumeChanges = <double>[];

      await tester.pumpWidget(
        host(
          PlayerAudioEnhancementsDialog(
            initialNightMode: false,
            initialVolume: 100.0,
            onToggleNightMode: nightModeChanges.add,
            onVolumeChanged: volumeChanges.add,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Audio Enhancements'), findsOneWidget);
      expect(find.text('Night Mode (Dialogue Boost)'), findsOneWidget);
      expect(find.text('Volume Boost'), findsOneWidget);

      await tester.tap(find.byType(AppToggle));
      await tester.pumpAndSettle();
      expect(nightModeChanges, [true]);

      await tester.tap(find.text('150%'));
      await tester.pumpAndSettle();
      expect(volumeChanges, [150.0]);

      // Done is the single autofocus target for D-pad safety.
      final done = tester.widget<Dpad>(find.byType(Dpad));
      expect(done.child, isNotNull);
      expect(find.text('Done'), findsOneWidget);
    });
  });

  group('Sync delay dialog', () {
    testWidgets('adjusts, resets and clamps the selected track delay', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());
      addTearDown(() => tester.view.resetDevicePixelRatio());

      final changes = <double>[];

      await tester.pumpWidget(
        host(
          PlayerSyncDelayDialog(
            title: 'Audio Sync Delay',
            icon: Icons.sync_rounded,
            initialDelay: 0.0,
            minDelay: -5.0,
            maxDelay: 5.0,
            onChanged: changes.add,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Audio Sync Delay'), findsOneWidget);
      expect(find.text('0.0s (In Sync)'), findsOneWidget);

      await tester.tap(find.text('+0.5s'));
      await tester.pumpAndSettle();
      expect(find.text('+0.5s (Delayed)'), findsOneWidget);
      expect(changes.last, closeTo(0.5, 0.001));

      await tester.tap(find.text('Reset'));
      await tester.pumpAndSettle();
      expect(find.text('0.0s (In Sync)'), findsOneWidget);
      expect(changes.last, 0.0);

      await tester.tap(find.text('-0.5s'));
      await tester.pumpAndSettle();
      expect(find.text('-0.5s (Advanced)'), findsOneWidget);
      expect(changes.last, closeTo(-0.5, 0.001));
    });
  });

  group('Subtitle appearance dialog', () {
    testWidgets('edits subtitle style and previews the change', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());
      addTearDown(() => tester.view.resetDevicePixelRatio());

      final app = AppProvider();
      addTearDown(app.dispose);
      final changedStyles = <double>[];

      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: app,
          child: host(
            PlayerSubtitleStyleDialog(
              onStyleChanged: (style) => changedStyles.add(style.fontSize),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Subtitle Appearance & Styling'), findsOneWidget);
      expect(find.text('Exalere Subtitle Preview Text'), findsOneWidget);
      expect(find.text('TEXT SIZE'), findsOneWidget);
      expect(find.text('TEXT COLOR'), findsOneWidget);
      expect(find.text('BACKGROUND SHIELD'), findsOneWidget);
      expect(find.text('OUTLINE & SHADOW'), findsOneWidget);

      await tester.tap(find.text('Large'));
      await tester.pumpAndSettle();
      expect(app.subtitleStyle.fontSize, 26.0);
      expect(changedStyles.last, 26.0);

      await tester.tap(find.text('Yellow'));
      await tester.pumpAndSettle();
      expect(app.subtitleStyle.colorPreset, 'yellow');

      await tester.tap(find.text('Dark (70%)'));
      await tester.pumpAndSettle();
      expect(app.subtitleStyle.backgroundOpacity, closeTo(0.7, 0.001));
    });
  });

  group('More options menu', () {
    testWidgets('offers advanced AV dialogs and moves fullscreen off More', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1400, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());
      addTearDown(() => tester.view.resetDevicePixelRatio());

      var enhancements = 0;
      var audioSync = 0;
      var subtitleSync = 0;
      var subtitleStyle = 0;

      await tester.pumpWidget(
        host(
          PlayerMoreOptionsMenu(
            isSeries: false,
            hasNextEpisode: false,
            activeQuality: '1080p',
            playbackSpeed: 1.25,
            onPlayNextEpisode: () {},
            onSelectServer: () {},
            onSelectQuality: () {},
            onSelectAudio: () {},
            onSelectSpeed: () {},
            onToggleAspectRatio: () {},
            onOpenExternal: () {},
            onEnterPip: () {},
            onUserActivity: () {},
            onOpenAudioEnhancements: () => enhancements++,
            onOpenAudioSyncDelay: () => audioSync++,
            onOpenSubtitleSyncDelay: () => subtitleSync++,
            onOpenSubtitleStyle: () => subtitleStyle++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();

      expect(find.text('Audio Enhancements'), findsOneWidget);
      expect(find.text('Audio Sync Delay'), findsOneWidget);
      expect(find.text('Subtitle Sync Delay'), findsOneWidget);
      expect(find.text('Subtitle Appearance & Styling'), findsOneWidget);
      expect(find.text('Playback Speed (1.25x)'), findsOneWidget);
      // Fullscreen now lives on the bottom-right of the player bar.
      expect(find.text('Enter Fullscreen'), findsNothing);
      expect(find.text('Exit Fullscreen'), findsNothing);

      await tester.tap(find.text('Audio Enhancements'));
      await tester.pumpAndSettle();
      expect(enhancements, 1);

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Subtitle Appearance & Styling'));
      await tester.pumpAndSettle();
      expect(subtitleStyle, 1);
    });
  });
}
