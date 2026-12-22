import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:exalere/models/stream_source.dart';
import 'package:exalere/services/embed_stream_resolver.dart';
import 'package:exalere/services/stream_health_service.dart';
import 'package:exalere/services/stream_source_classifier.dart';

StreamSource _source(
  String url, {
  String format = 'MP4',
  String server = 'Server',
  Map<String, String> headers = const {},
}) => StreamSource(
  quality: '1080p',
  resolution: '1920x1080',
  format: format,
  url: url,
  headers: headers,
  server: server,
  providerId: 'test',
  providerName: 'Test Provider',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<http.BaseRequest> requests;
  late http.Client client;

  setUp(() {
    requests = [];
    client = MockClient((request) async {
      requests.add(request);
      final path = request.url.path;
      if (path == '/good.mp4' || path == '/no-range.mp4') {
        if (path == '/no-range.mp4' && request.headers.containsKey('Range')) {
          return http.Response('range unsupported', 416);
        }
        return http.Response.bytes(
          const [0, 0, 0, 24],
          206,
          headers: {
            'content-type': 'video/mp4',
            'content-range': 'bytes 0-3/100',
          },
        );
      }
      if (path == '/good.m3u8') {
        return http.Response(
          '#EXTM3U\n#EXT-X-VERSION:3\n#EXTINF:4,\nseg.ts',
          200,
          headers: {'content-type': 'application/vnd.apple.mpegurl'},
        );
      }
      if (path == '/good.mpd') {
        return http.Response(
          '<?xml version="1.0"?><MPD xmlns="urn:mpeg:dash:schema:mpd:2011"></MPD>',
          200,
          headers: {'content-type': 'application/dash+xml'},
        );
      }
      if (path == '/html.mp4') {
        return http.Response(
          '<html>login required</html>',
          200,
          headers: {'content-type': 'text/html'},
        );
      }
      if (path == '/bad.m3u8') {
        return http.Response(
          '<html>blocked</html>',
          200,
          headers: {'content-type': 'text/html'},
        );
      }
      if (path == '/forbidden.mp4') {
        return http.Response('forbidden', 403);
      }
      if (path == '/slow.mp4') {
        await Future<void>.delayed(const Duration(milliseconds: 250));
        return http.Response.bytes(
          const [1, 2, 3],
          206,
          headers: {'content-type': 'video/mp4'},
        );
      }
      if (path == '/embed/movie/tt1') {
        return http.Response(
          '<html><iframe src="/player.html"></iframe></html>',
          200,
          headers: {'content-type': 'text/html'},
        );
      }
      if (path == '/player.html') {
        return http.Response(
          '<html><script>var cfg={"file":"https://cdn.example/good.m3u8"};</script></html>',
          200,
          headers: {'content-type': 'text/html'},
        );
      }
      if (path == '/embed/empty') {
        return http.Response(
          '<html><body>Nothing here</body></html>',
          200,
          headers: {'content-type': 'text/html'},
        );
      }
      if (path == '/direct-video') {
        return http.Response.bytes(
          const [5, 6, 7],
          200,
          headers: {'content-type': 'video/mp4'},
        );
      }
      return http.Response('not found', 404);
    });
    StreamHealthProbe.instance
      ..client = client
      ..clearCache();
    EmbedStreamResolver.instance.client = client;
  });

  group('StreamHealthProbe direct media', () {
    test('a reachable MP4 is Working and sends a small Range probe', () async {
      final probe = StreamHealthProbe(client: client);
      final result = await probe.probe(
        _source(
          'https://cdn.example/good.mp4',
          headers: {'Referer': 'https://site.example/'},
        ),
      );
      expect(result.health, ServerHealth.working);
      expect(result.latencyMs, isNotNull);
      expect(requests.single.headers['Range'], 'bytes=0-2047');
      expect(requests.single.headers['Referer'], 'https://site.example/');
    });

    test('falls back to a plain GET when Range is rejected', () async {
      final probe = StreamHealthProbe(client: client);
      final result = await probe.probe(
        _source('https://cdn.example/no-range.mp4'),
      );
      expect(result.health, ServerHealth.working);
      expect(requests.length, 2);
      expect(requests.first.headers.containsKey('Range'), isTrue);
      expect(requests.last.headers.containsKey('Range'), isFalse);
    });

    test('HTML and error responses are Not working with a reason', () async {
      final probe = StreamHealthProbe(client: client);
      final html = await probe.probe(_source('https://cdn.example/html.mp4'));
      expect(html.health, ServerHealth.notWorking);
      expect(html.reason, contains('not a media stream'));

      final forbidden = await probe.probe(
        _source('https://cdn.example/forbidden.mp4'),
      );
      expect(forbidden.health, ServerHealth.notWorking);
      expect(forbidden.reason, 'HTTP 403');
    });

    test('validates HLS playlists and DASH manifests', () async {
      final probe = StreamHealthProbe(client: client);
      final hls = await probe.probe(
        _source('https://cdn.example/good.m3u8', format: 'HLS'),
      );
      expect(hls.health, ServerHealth.working);

      final dash = await probe.probe(
        _source('https://cdn.example/good.mpd', format: 'DASH'),
      );
      expect(dash.health, ServerHealth.working);

      final bad = await probe.probe(
        _source('https://cdn.example/bad.m3u8', format: 'HLS'),
      );
      expect(bad.health, ServerHealth.notWorking);
      expect(bad.reason, contains('Not a valid HLS playlist'));
    });
  });

  group('StreamHealthProbe embeds and links', () {
    test('resolves an embed page and confirms the resolved stream', () async {
      final probe = StreamHealthProbe(client: client);
      final result = await probe.probe(
        _source(
          'https://provider.example/embed/movie/tt1',
          format: 'Web Embed',
        ),
      );
      expect(result.health, ServerHealth.working);
      expect(result.resolvedSource?.url, 'https://cdn.example/good.m3u8');
      expect(result.resolvedSource?.format, 'HLS');
    });

    test(
      'extension-less CDN link returning video content is Working',
      () async {
        final probe = StreamHealthProbe(client: client);
        // The resolver URL must be public; cdn.example returns video/mp4 for it
        // via the direct-video path only in this branch.
        final result = await probe.probe(
          _source('https://cdn.example/direct-video', format: 'Link'),
        );
        expect(result.health, ServerHealth.working);
        expect(result.resolvedSource?.url, 'https://cdn.example/direct-video');
      },
    );

    test('an embed page with no media is playable as a Web Player', () async {
      final probe = StreamHealthProbe(client: client);
      final result = await probe.probe(
        _source('https://provider.example/embed/empty', format: 'Web Embed'),
      );
      expect(result.health, ServerHealth.webPlayer);
      expect(result.isWebPlayer, isTrue);
      expect(result.reason, contains('Web Player'));
    });

    test(
      'cachedFor exposes a fresh verdict without another HTTP request',
      () async {
        final probe = StreamHealthProbe(client: client);
        final source = _source('https://cdn.example/good.mp4');
        expect(probe.cachedFor(source), isNull);
        await probe.probe(source);
        final before = requests.length;
        final cached = probe.cachedFor(source);
        expect(cached?.health, ServerHealth.working);
        expect(requests.length, before);
      },
    );

    test('torrent magnets are reported as Not tested (unknown)', () async {
      final probe = StreamHealthProbe(client: client);
      final result = await probe.probe(
        _source('magnet:?xt=urn:btih:abc', format: 'Torrent'),
      );
      expect(result.health, ServerHealth.unknown);
      expect(requests, isEmpty);
    });
  });

  group('StreamHealthProbe cache, batch and ranking', () {
    test('caches verdicts until forced or cleared', () async {
      final probe = StreamHealthProbe(client: client);
      final source = _source('https://cdn.example/good.mp4');
      expect((await probe.probe(source)).isWorking, isTrue);
      expect(requests.length, 1);

      expect((await probe.probe(source)).isWorking, isTrue);
      expect(requests.length, 1, reason: 'second probe must use cache');

      expect((await probe.probe(source, force: true)).isWorking, isTrue);
      expect(requests.length, 2, reason: 'force bypasses cache');

      probe.clearCache();
      await probe.probe(source);
      expect(requests.length, 3);
    });

    test('probeAll reports each result and respects budget', () async {
      final probe = StreamHealthProbe(client: client);
      final sources = [
        _source('https://cdn.example/good.mp4', server: 'Good'),
        _source('https://cdn.example/slow.mp4', server: 'Slow'),
      ];
      final reported = <String, ServerHealth>{};
      final watch = Stopwatch()..start();
      final results = await probe.probeAll(
        sources,
        budget: const Duration(milliseconds: 80),
        onResult: (index, result) {
          reported[sources[index].server!] = result.health;
        },
      );
      watch.stop();
      expect(watch.elapsed, lessThan(const Duration(milliseconds: 200)));
      expect(
        results[StreamHealthProbe.keyFor(sources[0])]?.health,
        ServerHealth.working,
      );
      expect(reported['Good'], ServerHealth.working);
      // The slow probe keeps running in the background and reports later.
      await Future<void>.delayed(const Duration(milliseconds: 320));
      expect(reported['Slow'], ServerHealth.working);
    });

    test(
      'pickBestIndex prefers a working link over the preferred dead one',
      () {
        final sources = [
          _source('https://a.example/dead.mp4', server: 'Dead'),
          _source('https://b.example/good.mp4', server: 'Good'),
          _source('https://c.example/unknown.mp4', server: 'Unknown'),
        ];
        final results = {
          StreamHealthProbe.keyFor(sources[0]): const ServerProbeResult(
            health: ServerHealth.notWorking,
          ),
          StreamHealthProbe.keyFor(sources[1]): const ServerProbeResult(
            health: ServerHealth.working,
          ),
        };
        expect(
          StreamHealthProbe.pickBestIndex(sources, results, preferredIndex: 0),
          1,
        );
        expect(
          StreamHealthProbe.pickBestIndex(sources, results, preferredIndex: 1),
          1,
        );
      },
    );

    test(
      'pickBestIndex falls back safely when nothing is confirmed working',
      () {
        final sources = [
          _source('https://a.example/dead.mp4'),
          _source('https://b.example/unknown.mp4'),
        ];
        final results = {
          StreamHealthProbe.keyFor(sources[0]): const ServerProbeResult(
            health: ServerHealth.notWorking,
          ),
        };
        expect(
          StreamHealthProbe.pickBestIndex(sources, results, preferredIndex: 0),
          1,
          reason: 'unknown is preferable to a confirmed dead link',
        );
        final allDead = {
          StreamHealthProbe.keyFor(sources[0]): const ServerProbeResult(
            health: ServerHealth.notWorking,
          ),
          StreamHealthProbe.keyFor(sources[1]): const ServerProbeResult(
            health: ServerHealth.notWorking,
          ),
        };
        expect(
          StreamHealthProbe.pickBestIndex(sources, allDead, preferredIndex: 0),
          0,
        );
      },
    );

    test('pickBestIndex prefers a Web Player page over unknown and dead', () {
      final sources = [
        _source('https://a.example/dead.mp4', server: 'Dead'),
        _source('https://b.example/unknown.mp4', server: 'Unknown'),
        _source(
          'https://vidsrc2.ru/embed/movie/tt1',
          format: 'Web Embed',
          server: 'VidSrc',
        ),
      ];
      final results = {
        StreamHealthProbe.keyFor(sources[0]): const ServerProbeResult(
          health: ServerHealth.notWorking,
        ),
        StreamHealthProbe.keyFor(sources[2]): const ServerProbeResult(
          health: ServerHealth.webPlayer,
          reason: 'Plays in Web Player',
        ),
      };
      expect(
        StreamHealthProbe.pickBestIndex(sources, results, preferredIndex: 0),
        2,
      );
      // A preferred web player is kept.
      expect(
        StreamHealthProbe.pickBestIndex(sources, results, preferredIndex: 2),
        2,
      );
      // An explicitly preferred Web Player is kept even if another source
      // also probes as directly playable.
      final withWorking = {
        ...results,
        StreamHealthProbe.keyFor(sources[1]): const ServerProbeResult(
          health: ServerHealth.working,
        ),
      };
      expect(
        StreamHealthProbe.pickBestIndex(
          sources,
          withWorking,
          preferredIndex: 2,
        ),
        2,
      );
      // Without preferring it, a direct confirmed-working source outranks it.
      expect(
        StreamHealthProbe.pickBestIndex(
          sources,
          withWorking,
          preferredIndex: 0,
        ),
        1,
      );
    });

    test('findBest returns the working choice and resolved source', () async {
      final probe = StreamHealthProbe(client: client);
      final sources = [
        _source('https://cdn.example/forbidden.mp4', server: 'Dead'),
        _source(
          'https://provider.example/embed/movie/tt1',
          format: 'Web Embed',
          server: 'Embed',
        ),
      ];
      final choice = await probe.findBest(
        sources,
        preferredIndex: 0,
        budget: const Duration(seconds: 1),
      );
      expect(choice.index, 1);
      expect(choice.hasWorking, isTrue);
      expect(
        choice.result?.resolvedSource?.url,
        'https://cdn.example/good.m3u8',
      );
    });

    test('classifier still labels link/embed kinds used by the probe', () {
      expect(
        StreamSourceClassifier.kindOfUrl(
          'https://cdn.example/direct-video',
          format: 'Link',
        ),
        StreamSourceKind.link,
      );
      expect(
        StreamSourceClassifier.kindOfUrl(
          'https://provider.example/embed/movie/tt1',
          format: 'Web Embed',
        ),
        StreamSourceKind.embed,
      );
    });
  });
}
