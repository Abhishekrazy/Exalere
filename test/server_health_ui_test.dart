import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:exalere/models/stream_source.dart';
import 'package:exalere/services/stream_health_service.dart';
import 'package:exalere/ui/screens/player/player_server_sheet.dart';
import 'package:exalere/ui/theme/app_themes.dart';

StreamSource _server(String name, String url, {String format = 'MP4'}) =>
    StreamSource(
      quality: '1080p',
      resolution: '1920x1080',
      format: format,
      url: url,
      server: name,
      providerId: name.toLowerCase().replaceAll(' ', '_'),
      providerName: 'Provider $name',
    );

Widget _wrap(Widget child) => MaterialApp(
  theme: AppThemes.darkTheme.themeData,
  home: Scaffold(body: child),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    StreamHealthProbe.instance.clearCache();
  });

  testWidgets(
    'shows Working / Not working / Not tested and sorts working first',
    (tester) async {
      final sources = [
        _server('Dead Server', 'https://a.example/dead.mp4'),
        _server('Good Server', 'https://b.example/good.mp4'),
        _server('Unknown Server', 'https://c.example/unknown.mp4'),
      ];
      final initialHealth = {
        StreamHealthProbe.keyFor(sources[0]): const ServerProbeResult(
          health: ServerHealth.notWorking,
          reason: 'HTTP 403',
        ),
        StreamHealthProbe.keyFor(sources[1]): const ServerProbeResult(
          health: ServerHealth.working,
          latencyMs: 240,
        ),
      };
      int? selected;

      await tester.pumpWidget(
        _wrap(
          PlayerServerDialog(
            sources: sources,
            currentSourceIndex: 0,
            onSourceSelected: (idx) => selected = idx,
            autoProbe: false,
            initialHealth: initialHealth,
          ),
        ),
      );
      await tester.pump();

      // Header summary and per-row badges.
      expect(find.textContaining('1 working'), findsWidgets);
      expect(find.textContaining('1 not working'), findsWidgets);
      expect(find.text('Working'), findsOneWidget);
      // One badge on the dead row + one on the Now playing banner (current is dead).
      expect(find.text('Not working'), findsNWidgets(2));
      expect(find.text('Not tested'), findsOneWidget);
      expect(find.textContaining('HTTP 403'), findsOneWidget);

      // Working row is sorted above unknown and dead rows.
      final goodY = tester.getTopLeft(find.text('Good Server')).dy;
      final unknownY = tester.getTopLeft(find.text('Unknown Server')).dy;
      final deadY = tester.getTopLeft(find.text('Dead Server')).dy;
      expect(goodY, lessThan(unknownY));
      expect(unknownY, lessThan(deadY));

      // "Working only" filter narrows long lists to confirmed working links.
      await tester.tap(find.text('Working (1)'));
      await tester.pump();
      expect(find.text('Good Server'), findsOneWidget);
      expect(find.text('Unknown Server'), findsNothing);
      expect(find.text('Dead Server'), findsNothing);
      await tester.tap(find.text('Working (1)'));
      await tester.pump();
      expect(find.text('Dead Server'), findsOneWidget);

      // Select the known-working server directly.
      await tester.tap(find.text('Good Server'));
      await tester.pump();
      expect(selected, 1);
    },
  );

  testWidgets('automatically probes links and updates rows as results arrive', (
    tester,
  ) async {
    StreamHealthProbe.instance
      ..client = MockClient((request) async {
        if (request.url.path == '/good.mp4') {
          return http.Response.bytes(
            const [0, 1, 2],
            206,
            headers: {'content-type': 'video/mp4'},
          );
        }
        return http.Response('missing', 404);
      })
      ..clearCache();

    final sources = [
      _server('Dead Server', 'https://a.example/dead.mp4'),
      _server('Good Server', 'https://b.example/good.mp4'),
    ];
    int? selected;

    await tester.pumpWidget(
      _wrap(
        PlayerServerDialog(
          sources: sources,
          currentSourceIndex: 0,
          onSourceSelected: (idx) => selected = idx,
        ),
      ),
    );
    await tester.pump();
    // Probes are running: indicators start as Checking.
    expect(find.text('Checking'), findsWidgets);

    // Let the mock HTTP futures settle without waiting on the spinner animation.
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(find.text('Working'), findsWidgets);
    expect(find.text('Not working'), findsWidgets);
    expect(find.text('Checking'), findsNothing);
    expect(
      tester.getTopLeft(find.text('Good Server')).dy,
      lessThan(tester.getTopLeft(find.text('Dead Server')).dy),
    );

    await tester.tap(find.text('Good Server'));
    await tester.pump();
    expect(selected, 1);
  });

  testWidgets('shows Web Player as playable and sorts it above unknown/dead', (
    tester,
  ) async {
    final sources = [
      _server('Dead Server', 'https://a.example/dead.mp4'),
      _server(
        'VidSrc (vidsrc2.ru)',
        'https://vidsrc2.ru/embed/movie/tt1',
        format: 'Web Embed',
      ),
      _server('Unknown Server', 'https://c.example/unknown.mp4'),
    ];
    final initialHealth = {
      StreamHealthProbe.keyFor(sources[0]): const ServerProbeResult(
        health: ServerHealth.notWorking,
      ),
      StreamHealthProbe.keyFor(sources[1]): const ServerProbeResult(
        health: ServerHealth.webPlayer,
        reason: 'Plays in Web Player',
      ),
    };

    await tester.pumpWidget(
      _wrap(
        PlayerServerDialog(
          sources: sources,
          currentSourceIndex: 0,
          onSourceSelected: (_) {},
          autoProbe: false,
          initialHealth: initialHealth,
        ),
      ),
    );
    await tester.pump();

    expect(find.textContaining('1 web player'), findsWidgets);
    expect(find.text('Web Player'), findsOneWidget);
    final webY = tester.getTopLeft(find.text('VidSrc (vidsrc2.ru)')).dy;
    final unknownY = tester.getTopLeft(find.text('Unknown Server')).dy;
    final deadY = tester.getTopLeft(find.text('Dead Server')).dy;
    expect(webY, lessThan(unknownY));
    expect(unknownY, lessThan(deadY));
  });

  testWidgets('recheck button forces a fresh probe', (tester) async {
    var calls = 0;
    StreamHealthProbe.instance
      ..client = MockClient((request) async {
        calls++;
        return http.Response.bytes(
          const [1, 2, 3],
          206,
          headers: {'content-type': 'video/mp4'},
        );
      })
      ..clearCache();

    await tester.pumpWidget(
      _wrap(
        PlayerServerDialog(
          sources: [_server('Good Server', 'https://a.example/good.mp4')],
          currentSourceIndex: 0,
          onSourceSelected: (_) {},
        ),
      ),
    );
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(calls, 1);
    expect(find.text('Working'), findsWidgets);

    await tester.tap(find.byIcon(Icons.refresh_rounded));
    await tester.pump();
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));
    expect(calls, 2);
  });
}
