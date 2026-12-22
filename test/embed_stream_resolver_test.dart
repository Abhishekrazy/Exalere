import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:exalere/models/stream_source.dart';
import 'package:exalere/services/embed_stream_resolver.dart';
import 'package:exalere/services/stream_source_classifier.dart';

void main() {
  group('StreamSourceClassifier', () {
    test('classifies direct media, embeds, torrents and generic links', () {
      expect(
        StreamSourceClassifier.kindOfUrl('https://cdn.example/movie.mp4?t=1'),
        StreamSourceKind.direct,
      );
      expect(
        StreamSourceClassifier.kindOfUrl('https://cdn.example/live.m3u8?x=1'),
        StreamSourceKind.direct,
      );
      expect(
        StreamSourceClassifier.kindOfUrl('magnet:?xt=urn:btih:abc'),
        StreamSourceKind.torrent,
      );
      expect(
        StreamSourceClassifier.kindOfUrl(
          'https://vidsrc.sh/embed/movie/tt1160419',
        ),
        StreamSourceKind.embed,
      );
      expect(
        StreamSourceClassifier.kindOfUrl(
          'https://provider.example/player?id=7',
          format: 'Web Embed',
        ),
        StreamSourceKind.embed,
      );
      expect(
        StreamSourceClassifier.kindOfUrl(
          'https://cdn.example/stream?id=7',
          format: 'HLS',
        ),
        StreamSourceKind.direct,
      );
      expect(
        StreamSourceClassifier.kindOfUrl('https://provider.example/watch?id=7'),
        StreamSourceKind.link,
      );
    });

    test('isDirectMediaUrl does not treat embed routes as media', () {
      expect(
        StreamSourceClassifier.isDirectMediaUrl('https://cdn.example/a.mp4'),
        isTrue,
      );
      expect(
        StreamSourceClassifier.isDirectMediaUrl(
          'https://vidsrc.sh/embed/movie/tt1160419',
        ),
        isFalse,
      );
      expect(
        StreamSourceClassifier.isDirectMediaUrl(
          'https://cdn.example/a.mp4?x=1',
        ),
        isTrue,
      );
    });
  });

  group('EmbedStreamResolver.extractCandidateUrls', () {
    test('extracts iframe src, data-api, script file URLs and media URLs', () {
      const html = '''
        <html><body>
        <iframe src="/player/frame?id=1" data-api="/api/source?type=movie"></iframe>
        <script>
          var cfg = {"file":"https:\\/\\/cdn.example\\/master.m3u8?token=abc\\u0026q=1"};
          var atobUrl = atob("aHR0cHM6Ly9jZG4uZXhhbXBsZS9iYWNrdXAubXA0");
        </script>
        <link rel="stylesheet" href="/assets/player.css">
        <script src="/assets/app.js"></script>
        <img src="/poster.jpg">
        </body></html>
      ''';

      final candidates = EmbedStreamResolver.extractCandidateUrls(
        html,
        'https://provider.example/embed/movie/tt1',
      );

      expect(
        candidates,
        contains('https://cdn.example/master.m3u8?token=abc&q=1'),
      );
      expect(candidates, contains('https://cdn.example/backup.mp4'));
      expect(
        candidates,
        contains('https://provider.example/player/frame?id=1'),
      );
      expect(
        candidates,
        contains('https://provider.example/api/source?type=movie'),
      );
      // Inline direct media is tried before landing pages.
      expect(
        candidates.indexOf('https://cdn.example/master.m3u8?token=abc&q=1'),
        lessThan(
          candidates.indexOf('https://provider.example/player/frame?id=1'),
        ),
      );
      // Static assets are not candidate streams.
      expect(
        candidates.where(
          (u) => u.contains('.css') || u.contains('.js') || u.contains('.jpg'),
        ),
        isEmpty,
      );
    });

    test('extracts JSON src, meta refresh and filters private hosts', () {
      const jsonBody = '{"src":"https://cdn.example/video.mp4"}';
      expect(
        EmbedStreamResolver.extractCandidateUrls(
          jsonBody,
          'https://api.example/vs_src.php',
        ),
        ['https://cdn.example/video.mp4'],
      );

      const metaHtml =
          '<meta http-equiv="refresh" content="0;url=/next/player.html">'
          '<iframe src="http://127.0.0.1/admin"></iframe>'
          '<iframe src="http://192.168.1.2/router"></iframe>';
      final candidates = EmbedStreamResolver.extractCandidateUrls(
        metaHtml,
        'https://provider.example/embed/abc',
      );
      expect(candidates, ['https://provider.example/next/player.html']);
    });

    test('validates public http urls and blocks local networks', () {
      expect(
        EmbedStreamResolver.isSafePublicHttpUrl('https://cdn.example/a.m3u8'),
        isTrue,
      );
      expect(
        EmbedStreamResolver.isSafePublicHttpUrl('http://127.0.0.1:8080/a'),
        isFalse,
      );
      expect(
        EmbedStreamResolver.isSafePublicHttpUrl('http://localhost/a'),
        isFalse,
      );
      expect(
        EmbedStreamResolver.isSafePublicHttpUrl('http://192.168.0.2/a'),
        isFalse,
      );
      expect(
        EmbedStreamResolver.isSafePublicHttpUrl('http://172.20.0.5/a'),
        isFalse,
      );
      expect(
        EmbedStreamResolver.isSafePublicHttpUrl('file:///etc/passwd'),
        isFalse,
      );
    });
  });

  group('EmbedStreamResolver.resolve', () {
    test('follows iframe and script config to a direct HLS stream', () async {
      final requested = <String>[];
      final resolver = EmbedStreamResolver(
        client: MockClient((request) async {
          requested.add(request.url.toString());
          if (request.url.path == '/embed/movie/tt1') {
            return http.Response(
              '<html><body><iframe src="/player/frame?id=1"></iframe></body></html>',
              200,
              headers: {'content-type': 'text/html; charset=utf-8'},
            );
          }
          if (request.url.path == '/player/frame') {
            expect(request.headers['User-Agent'], 'TestUA');
            expect(request.headers['Referer'], contains('/embed/movie/tt1'));
            return http.Response(
              '<html><script>var sources=[{file:"https:\\/\\/cdn.example\\/master.m3u8?token=abc"}];</script></html>',
              200,
              headers: {'content-type': 'text/html'},
            );
          }
          return http.Response('not found', 404);
        }),
      );

      const source = StreamSource(
        quality: '1080p',
        resolution: '1920x1080',
        format: 'Web Embed',
        url: 'https://provider.example/embed/movie/tt1',
        headers: {
          'User-Agent': 'TestUA',
          'Referer': 'https://provider.example/',
        },
        server: 'VidSrc (provider.example)',
        providerId: 'vidsrc',
        providerName: 'VidSrc Engine',
      );

      final resolved = await resolver.resolve(source);
      expect(resolved, isNotNull);
      expect(resolved!.url, 'https://cdn.example/master.m3u8?token=abc');
      expect(resolved.format, 'HLS');
      expect(resolved.server, source.server);
      expect(resolved.providerId, 'vidsrc');
      expect(resolved.headers['User-Agent'], 'TestUA');
      expect(
        resolved.headers['Referer'],
        'https://provider.example/player/frame?id=1',
      );
      expect(resolved.headers['Origin'], 'https://provider.example');
      expect(requested.length, 2);
    });

    test('follows a data-api JSON endpoint to a direct file', () async {
      final resolver = EmbedStreamResolver(
        client: MockClient((request) async {
          if (request.url.path == '/embed/movie/tt2') {
            return http.Response(
              '<html><iframe id="player" data-api="/vs_src.php?type=movie&id=tt2"></iframe></html>',
              200,
              headers: {'content-type': 'text/html'},
            );
          }
          if (request.url.path == '/vs_src.php') {
            expect(request.url.queryParameters['type'], 'movie');
            return http.Response(
              '{"src":"https://cdn.example/file/video.mp4?token=xyz"}',
              200,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response('not found', 404);
        }),
      );

      const source = StreamSource(
        quality: '720p',
        resolution: '1280x720',
        format: 'Web Embed',
        url: 'https://provider.example/embed/movie/tt2',
        server: 'Provider',
        providerName: 'Provider',
      );
      final resolved = await resolver.resolve(source);
      expect(resolved?.url, 'https://cdn.example/file/video.mp4?token=xyz');
      expect(resolved?.format, 'MP4');
    });

    test(
      'accepts an extension-less URL when the server returns video',
      () async {
        final resolver = EmbedStreamResolver(
          client: MockClient((request) async {
            return http.Response.bytes(
              const [0, 1, 2, 3],
              200,
              headers: {'content-type': 'video/mp4'},
            );
          }),
        );
        const source = StreamSource(
          quality: '1080p',
          resolution: '1920x1080',
          format: '',
          url: 'https://cdn.example/stream?id=9',
          server: 'CDN',
          providerName: 'CDN',
        );
        final resolved = await resolver.resolve(source);
        expect(resolved?.url, 'https://cdn.example/stream?id=9');
        expect(resolved?.format, 'MP4');
      },
    );

    test('never fetches private or non-http urls', () async {
      var calls = 0;
      final resolver = EmbedStreamResolver(
        client: MockClient((request) async {
          calls++;
          return http.Response('', 200);
        }),
      );
      for (final url in [
        'http://127.0.0.1:8080/embed/abc',
        'http://localhost/embed/abc',
        'http://192.168.1.10/player',
        'file:///tmp/video.mp4',
      ]) {
        final resolved = await resolver.resolve(
          StreamSource(
            quality: '1080p',
            resolution: '1920x1080',
            format: 'Web Embed',
            url: url,
          ),
        );
        expect(resolved, isNull, reason: '$url must be rejected');
      }
      expect(calls, 0);
    });

    test('stops after maxHops instead of chasing a redirect loop', () async {
      var calls = 0;
      final resolver = EmbedStreamResolver(
        maxHops: 2,
        client: MockClient((request) async {
          calls++;
          final hop =
              int.tryParse(request.url.queryParameters['hop'] ?? '0') ?? 0;
          return http.Response(
            '<html><iframe src="/embed?hop=${hop + 1}"></iframe></html>',
            200,
            headers: {'content-type': 'text/html'},
          );
        }),
      );
      final resolved = await resolver.resolve(
        const StreamSource(
          quality: '1080p',
          resolution: '1920x1080',
          format: 'Web Embed',
          url: 'https://provider.example/embed?hop=0',
        ),
      );
      expect(resolved, isNull);
      expect(calls, lessThanOrEqualTo(4));
      expect(
        await resolver.resolve(
          StreamSource(
            quality: '1080p',
            resolution: '1920x1080',
            format: 'Web Embed',
            url: 'https://provider.example/embed?hop=0',
          ),
        ),
        isNull,
      );
    });

    test('returns null when the page is an empty shell', () async {
      final resolver = EmbedStreamResolver(
        client: MockClient((_) async {
          return http.Response(
            '<html><body>Nothing here</body></html>',
            200,
            headers: {'content-type': 'text/html'},
          );
        }),
      );
      final resolved = await resolver.resolve(
        const StreamSource(
          quality: '1080p',
          resolution: '1920x1080',
          format: 'Web Embed',
          url: 'https://provider.example/embed/empty',
        ),
      );
      expect(resolved, isNull);
    });
  });
}
