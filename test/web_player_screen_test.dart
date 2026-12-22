import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:exalere/models/stream_source.dart';
import 'package:exalere/ui/screens/player/web_player_screen.dart';
import 'package:exalere/ui/theme/app_themes.dart';
import 'package:exalere/ui/widgets/dpad/dpad.dart';

StreamSource _source(String url) => StreamSource(
  quality: 'Auto',
  resolution: '',
  format: 'Web Embed',
  url: url,
  server: 'VidSrc (vidsrc2.ru)',
  providerId: 'test',
  providerName: 'Test Provider',
);

Widget _host(Widget child) => MaterialApp(
  theme: AppThemes.darkTheme.themeData,
  builder: (context, content) =>
      Dpad(child: content ?? const SizedBox.shrink()),
  home: child,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('valid web player source renders chrome around the WebView', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());

    await tester.pumpWidget(
      _host(
        WebPlayerScreen(
          mediaTitle: 'Demo Movie',
          subtitle: 'S01 E02 · VidSrc (vidsrc2.ru) · Web Player',
          source: _source('https://vidsrc2.ru/embed/movie/tt1234567'),
          webViewBuilder: (_) =>
              const SizedBox.expand(key: Key('fake-webview')),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('fake-webview')), findsOneWidget);
    expect(find.text('Demo Movie'), findsOneWidget);
    expect(find.textContaining('vidsrc2.ru'), findsOneWidget);
    expect(find.text('WEB PLAYER'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsOneWidget);
    expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    expect(find.byIcon(Icons.open_in_browser_rounded), findsOneWidget);
    expect(find.text('Web Player Unavailable'), findsNothing);

    // Reloading without a controller must not throw or remove the WebView.
    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pump();
    expect(find.byKey(const Key('fake-webview')), findsOneWidget);
  });

  testWidgets('unsafe or private web player URL shows an inline error', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());

    var webViewBuilt = false;
    await tester.pumpWidget(
      _host(
        WebPlayerScreen(
          mediaTitle: 'Demo Movie',
          subtitle: 'Local · Web Player',
          source: _source('http://127.0.0.1:8080/embed/movie/1'),
          webViewBuilder: (_) {
            webViewBuilt = true;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(webViewBuilt, isFalse);
    expect(find.text('Web Player Unavailable'), findsOneWidget);
    expect(find.textContaining('not a public web address'), findsOneWidget);
    expect(find.text('Go Back'), findsOneWidget);
    // Retrying or handing a private address to a browser is not offered.
    expect(find.text('Retry'), findsNothing);
    expect(find.text('Open in Web Browser'), findsNothing);
  });

  testWidgets('shows retry and browser fallbacks when the page times out', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());
    addTearDown(() => tester.view.resetDevicePixelRatio());

    await tester.pumpWidget(
      _host(
        WebPlayerScreen(
          mediaTitle: 'Demo Movie',
          subtitle: 'VidSrc (vidsrc2.ru) · Web Player',
          source: _source('https://vidsrc2.ru/embed/movie/tt1234567'),
          webViewBuilder: (_) =>
              const SizedBox.expand(key: Key('fake-webview')),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Web Player Unavailable'), findsNothing);

    // The 20 second load timeout turns a silent/blank page into an actionable
    // error instead of leaving a spinner forever.
    await tester.pump(const Duration(seconds: 21));
    expect(find.text('Web Player Unavailable'), findsOneWidget);
    expect(find.textContaining('taking too long'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Open in Web Browser'), findsOneWidget);
    expect(find.text('Go Back'), findsOneWidget);
  });
}
