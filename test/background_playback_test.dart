import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:exalere/providers/app_provider.dart';
import 'package:exalere/ui/theme/app_themes.dart';
import 'package:exalere/ui/widgets/settings/playback_settings_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Playback settings keeps PiP but no longer offers a background playback toggle',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1280, 1100);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());
      addTearDown(() => tester.view.resetDevicePixelRatio());

      final app = AppProvider();
      addTearDown(app.dispose);

      await tester.pumpWidget(
        ChangeNotifierProvider<AppProvider>.value(
          value: app,
          child: MaterialApp(
            theme: AppThemes.darkTheme.themeData,
            home: const Scaffold(
              body: SingleChildScrollView(
                child: PlaybackSettingsSection(detectedPlayers: []),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Background Playback (Audio / Video)'), findsNothing);
      expect(
        find.text(
          'Continue audio/video playback when minimizing the app or locking the screen',
        ),
        findsNothing,
      );
      expect(
        find.text('Popup Screen / Picture-in-Picture (PiP)'),
        findsOneWidget,
      );
    },
  );
}
