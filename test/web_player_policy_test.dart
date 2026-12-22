import 'package:flutter_test/flutter_test.dart';

import 'package:exalere/models/stream_source.dart';
import 'package:exalere/services/web_player_policy.dart';

StreamSource _source(
  String url, {
  String format = 'Web Embed',
  String server = 'VidSrc',
}) => StreamSource(
  quality: 'Auto',
  resolution: '',
  format: format,
  url: url,
  server: server,
  providerId: 'test',
  providerName: 'Test Provider',
);

void main() {
  group('WebPlayerPolicy URL safety', () {
    test('accepts public HTTP(S) web player pages', () {
      expect(
        WebPlayerPolicy.canLoadUrl('https://vidsrc2.ru/embed/tv/12345/1/2'),
        isTrue,
      );
      expect(
        WebPlayerPolicy.canLoadUrl('http://vidsrc.example/embed/1'),
        isTrue,
      );
    });

    test('rejects private, local and non-web URLs', () {
      expect(
        WebPlayerPolicy.canLoadUrl('http://127.0.0.1:8080/embed'),
        isFalse,
      );
      expect(WebPlayerPolicy.canLoadUrl('http://localhost/embed'), isFalse);
      expect(WebPlayerPolicy.canLoadUrl('http://192.168.1.10/player'), isFalse);
      expect(WebPlayerPolicy.canLoadUrl('javascript:alert(1)'), isFalse);
      expect(WebPlayerPolicy.canLoadUrl('file:///tmp/player.html'), isFalse);
      expect(WebPlayerPolicy.canLoadUrl('magnet:?xt=urn:btih:abc'), isFalse);
      expect(WebPlayerPolicy.canLoadUrl('not a url'), isFalse);
    });
  });

  group('WebPlayerPolicy routing', () {
    test('routes web embeds and extension-less landing links to WebView', () {
      expect(
        WebPlayerPolicy.shouldOpenInWebPlayer(
          _source('https://vidsrc2.ru/embed/movie/tt1234567'),
        ),
        isTrue,
      );
      expect(
        WebPlayerPolicy.shouldOpenInWebPlayer(
          _source(
            'https://provider.example/landing/movie/tt1234567',
            format: 'Link',
            server: 'Landing',
          ),
        ),
        isTrue,
      );
    });

    test('keeps direct media, torrents and unsafe embeds out of WebView', () {
      expect(
        WebPlayerPolicy.shouldOpenInWebPlayer(
          _source(
            'https://cdn.example/movie.mp4',
            format: 'MP4',
            server: 'CDN',
          ),
        ),
        isFalse,
      );
      expect(
        WebPlayerPolicy.shouldOpenInWebPlayer(
          _source('magnet:?xt=urn:btih:abc', format: 'Torrent', server: 'P2P'),
        ),
        isFalse,
      );
      expect(
        WebPlayerPolicy.shouldOpenInWebPlayer(
          _source('http://127.0.0.1:8080/embed/movie/1'),
        ),
        isFalse,
      );
    });

    test('pause script targets video/audio elements and pauses them', () {
      expect(WebPlayerPolicy.pauseMediaScript, contains('video,audio'));
      expect(WebPlayerPolicy.pauseMediaScript, contains('media.pause()'));
    });
  });

  group('WebPlayerPolicy navigation', () {
    test('allows only safe public HTTP(S) main-frame pages', () {
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'https://vidsrc2.ru/embed/movie/tt1234567',
          isMainFrame: true,
        ),
        isTrue,
      );
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'about:blank',
          isMainFrame: true,
        ),
        isTrue,
      );
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'javascript:alert(document.cookie)',
          isMainFrame: true,
        ),
        isFalse,
      );
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'data:text/html,<script>alert(1)</script>',
          isMainFrame: true,
        ),
        isFalse,
      );
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'blob:https://vidsrc2.ru/1234',
          isMainFrame: true,
        ),
        isFalse,
      );
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'http://127.0.0.1:8080/admin',
          isMainFrame: true,
        ),
        isFalse,
      );
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'intent://scan/#Intent;scheme=zxing;end',
          isMainFrame: true,
        ),
        isFalse,
      );
    });

    test('allows media subframes but never javascript or private URLs', () {
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'about:srcdoc',
          isMainFrame: false,
        ),
        isTrue,
      );
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'blob:https://vidsrc2.ru/1234',
          isMainFrame: false,
        ),
        isTrue,
      );
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'javascript:void(0)',
          isMainFrame: false,
        ),
        isFalse,
      );
      expect(
        WebPlayerPolicy.isAllowedNavigation(
          url: 'http://192.168.1.10/player',
          isMainFrame: false,
        ),
        isFalse,
      );
    });

    test('network requests cannot target private or loopback addresses', () {
      expect(
        WebPlayerPolicy.isAllowedNetworkRequest(
          'https://cdn.example/video.m3u8',
        ),
        isTrue,
      );
      expect(
        WebPlayerPolicy.isAllowedNetworkRequest('http://127.0.0.1:8080/xhr'),
        isFalse,
      );
      expect(
        WebPlayerPolicy.isAllowedNetworkRequest('http://localhost:3000/'),
        isFalse,
      );
      expect(
        WebPlayerPolicy.isAllowedNetworkRequest('data:image/png;base64,AAAA'),
        isTrue,
      );
      expect(
        WebPlayerPolicy.isAllowedNetworkRequest('blob:https://vidsrc2.ru/id'),
        isTrue,
      );
      expect(
        WebPlayerPolicy.isAllowedNetworkRequest('javascript:alert(1)'),
        isFalse,
      );
    });
  });
}
