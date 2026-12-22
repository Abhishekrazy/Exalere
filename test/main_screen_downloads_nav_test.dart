import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:exalere/providers/app_provider.dart';
import 'package:exalere/providers/library_provider.dart';
import 'package:exalere/ui/screens/main_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('desktop rail hides Downloads; it stays a My List tab', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final app = AppProvider();
    addTearDown(app.dispose);
    final library = LibraryProvider();
    await library.init();

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppProvider>.value(value: app),
          ChangeNotifierProvider<LibraryProvider>.value(value: library),
        ],
        child: const MaterialApp(home: MainScreen()),
      ),
    );
    await tester.pumpAndSettle();

    final rail = find.byType(NavigationRail);
    expect(rail, findsOneWidget);
    expect(
      find.descendant(of: rail, matching: find.text('Downloads')),
      findsNothing,
    );
    expect(
      find.descendant(of: rail, matching: find.text('My List')),
      findsOneWidget,
    );

    await tester.tap(find.descendant(of: rail, matching: find.text('My List')));
    await tester.pumpAndSettle();

    // Downloads is now reachable as a tab inside My List.
    expect(find.text('Downloads'), findsOneWidget);
  });
}
