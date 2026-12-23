import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:exalere/providers/app_provider.dart';
import 'package:exalere/ui/theme/app_themes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('accent palette exposes at least twelve distinct colors', () {
    expect(AppAccentPalette.count, greaterThanOrEqualTo(12));
    final dark = List.generate(
      AppAccentPalette.count,
      (i) => AppAccentPalette.colorAt(i, Brightness.dark),
    );
    final light = List.generate(
      AppAccentPalette.count,
      (i) => AppAccentPalette.colorAt(i, Brightness.light),
    );
    expect(dark.toSet(), hasLength(AppAccentPalette.count));
    expect(light.toSet(), hasLength(AppAccentPalette.count));
    expect(AppAccentPalette.nameAt(12), AppAccentPalette.nameAt(0));
  });

  testWidgets('AppProvider applies extended accent to theme tokens', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final app = AppProvider();
    addTearDown(app.dispose);

    await app.setAccentColorIndex(7);
    expect(app.accentColorIndex, 7);
    expect(
      app.currentTheme.tokens.primaryAccent,
      AppAccentPalette.colorAt(7, Brightness.dark),
    );
    expect(
      app.darkThemeData.colorScheme.primary,
      AppAccentPalette.colorAt(7, Brightness.dark),
    );

    await app.setThemeIndex(2);
    expect(
      app.currentTheme.tokens.primaryAccent,
      AppAccentPalette.colorAt(7, Brightness.light),
    );
    expect(
      app.lightThemeData.colorScheme.primary,
      AppAccentPalette.colorAt(7, Brightness.light),
    );

    await app.setAccentColorIndex(AppAccentPalette.count + 1);
    expect(app.accentColorIndex, 1);
    expect(
      app.currentTheme.tokens.primaryAccent,
      AppAccentPalette.colorAt(1, Brightness.light),
    );
  });
}
