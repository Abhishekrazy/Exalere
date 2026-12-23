import 'dart:convert';

import 'package:crypto/crypto.dart' as crypto;
import 'package:exalere/models/stream_source.dart';
import 'package:exalere/services/moviebox_client.dart';
import 'package:exalere/services/moviebox_config_service.dart';
import 'package:exalere/services/moviebox_crypto.dart';
import 'package:exalere/services/moviebox_endpoints.dart';
import 'package:exalere/services/moviebox_provider.dart';
import 'package:exalere/services/moviebox_upstream_defaults.g.dart';
import 'package:exalere/services/moviebox_upstream_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('MovieBoxUpstreamParser', () {
    const clientSource = r'''
const HOST_POOL: &[&str] = &[
    "https://api6.aoneroom.com",
    "https://api5.aoneroom.com",
    "https://api6.aoneroom.com",
];
const RETRY_STATUS_CODES: &[u16] = &[406, 407, 429, 500, 502, 503, 504];
''';

    const cryptoSource = r'''
const DEFAULT_SECRET_BYTES: &[u8] = b"\xef\xa8\x91\x97\x4e\xec\xd3\x14\x8d\xf6\x3a\xa6\x11\x60\x2d\xef\xd1\x01\x25\x9b\xa5\x21\x02\x2c\x57\xae\x05\x66\xbd\x8e";
const STOCK_CERT_SHA256: &str = "03d4b741632d136bc23e2de4c6adcdb7712f1980b619c183221801730bbd0410";
const BUILD_TAG_SALT: &str = "oneroom";
let version_codes = [50020117, 50020118, 50020119, 50020120, 50020121];
let client_info = r#"{{"package_name":"com.community.oneroom","version_name":"4.0.01.0813.03","sp_code":"40401","X-Play-Mode":"2"}}"#;
''';

    const providerSource = r'''
pub const STREAM_REFERER: &str = "https://sportslive.wine";
const A: &str = "/wefeed-mobile-bff/subject-api/play-info/v2?subjectId={}";
const B: &str = "/wefeed-mobile-bff/subject-api/resource/v2?subjectId={}";
const C: &str = "/wefeed-mobile-bff/subject-api/resource?subjectId={}";
const D: &str = "/wefeed-mobile-bff/subject-api/resource-position/v2?subjectId={}";
const E: &str = "/wefeed-mobile-bff/subject-api/get?subjectId={}";
const F: &str = "/wefeed-mobile-bff/subject-api/season-info?subjectId={}";
const G: &str = "/wefeed-mobile-bff/subject-api/get-ext-captions?subjectId={}";
const H: &str = "/wefeed-mobile-bff/subject-api/search/v2";
const I: &str = "/wefeed-mobile-bff/tab-operating?page={}";
const J: &str = "/wefeed-mobile-bff/user-api/visitor-login";
''';

    test('parses host pool and drops duplicates', () {
      expect(MovieBoxUpstreamParser.parseHostPool(clientSource), [
        'https://api6.aoneroom.com',
        'https://api5.aoneroom.com',
      ]);
    });

    test('parses retry status codes', () {
      expect(MovieBoxUpstreamParser.parseRetryStatusCodes(clientSource), [
        406,
        407,
        429,
        500,
        502,
        503,
        504,
      ]);
    });

    test('parses DEFAULT_SECRET_BYTES into base64 raw key bytes', () {
      final parsed = MovieBoxUpstreamParser.parseSecretKey(cryptoSource);
      expect(parsed, MovieBoxUpstreamDefaults.secretKey);
      expect(base64Decode(parsed!), hasLength(30));
    });

    test('parses legacy SECRET_KEY_DEFAULT literal', () {
      const key = 'MDEyMzQ1Njc4OWFiY2RlZg==';
      final legacy = 'const SECRET_KEY_DEFAULT: &str = "$key";';
      expect(MovieBoxUpstreamParser.parseSecretKey(legacy), key);
      expect(
        MovieBoxUpstreamParser.parseSecretKey(
          'const SECRET_KEY_DEFAULT: &str = "not-a-base64-key!!";',
        ),
        isNull,
      );
    });

    test('only accepts https hosts and valid retry statuses', () {
      expect(
        MovieBoxUpstreamParser.parseHostPool(
          'const HOST_POOL: &[&str] = &["http://insecure.example", '
          '"https://secure.example"];',
        ),
        ['https://secure.example'],
      );
      expect(
        MovieBoxUpstreamParser.parseRetryStatusCodes(
          'const RETRY_STATUS_CODES: &[u16] = &[42, 200, 301, 399, 406, 500, 599, 999];',
        ),
        [406, 500, 599],
      );
    });

    test('parses client identity and build tag constants', () {
      final info = MovieBoxUpstreamParser.parseClientInfo(cryptoSource);
      expect(info['packageName'], 'com.community.oneroom');
      expect(info['versionName'], '4.0.01.0813.03');
      expect(info['spCode'], '40401');
      expect(info['versionCodes'], [
        50020117,
        50020118,
        50020119,
        50020120,
        50020121,
      ]);
      expect(
        MovieBoxUpstreamParser.parseCertSha256(cryptoSource),
        MovieBoxUpstreamDefaults.certSha256,
      );
      expect(MovieBoxUpstreamParser.parseBuildTagSalt(cryptoSource), 'oneroom');
    });

    test('parses stream referer and endpoint inventory', () {
      expect(
        MovieBoxUpstreamParser.parseStreamReferer(providerSource),
        'https://sportslive.wine',
      );
      final endpoints = MovieBoxUpstreamParser.parseEndpointPaths(
        providerSource,
      );
      expect(endpoints.toSet(), MovieBoxEndpoints.all.toSet());
    });

    test('pinned generated defaults match parser output', () {
      final info = MovieBoxUpstreamParser.parseClientInfo(cryptoSource);
      expect(
        MovieBoxUpstreamParser.parseHostPool(clientSource),
        MovieBoxUpstreamDefaults.hostPool.take(2).toList(),
      );
      expect(
        (info['versionCodes'] as List).cast<int>(),
        MovieBoxUpstreamDefaults.versionCodes,
      );
      expect(
        MovieBoxUpstreamParser.parseCertSha256(cryptoSource),
        MovieBoxUpstreamDefaults.certSha256,
      );
      expect(
        MovieBoxUpstreamParser.parseBuildTagSalt(cryptoSource),
        MovieBoxUpstreamDefaults.buildTagSalt,
      );
      expect(
        MovieBoxUpstreamParser.parseStreamReferer(providerSource),
        MovieBoxUpstreamDefaults.streamReferer,
      );
    });
  });

  group('MovieBoxConfig', () {
    test('round-trips upstream signing fields through JSON', () {
      const config = MovieBoxConfig(
        hostPool: ['https://a.example', 'https://b.example'],
        secretKey: 'aaaaaaaaaaaaaaaaaaaa',
        packageName: 'pkg',
        versionName: '1.0',
        spCode: '123',
        versionCodes: [1, 2],
        certSha256:
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
        buildTagSalt: 'salt',
        streamReferer: 'https://ref.example',
        retryStatusCodes: [406, 500],
        lastSyncTimestamp: 42,
        lastSyncStatus: 'Synced',
      );
      final decoded = MovieBoxConfig.fromJson(
        jsonDecode(jsonEncode(config.toJson())) as Map<String, dynamic>,
      );
      expect(decoded.hostPool, config.hostPool);
      expect(decoded.secretKey, config.secretKey);
      expect(decoded.certSha256, config.certSha256);
      expect(decoded.buildTagSalt, config.buildTagSalt);
      expect(decoded.streamReferer, config.streamReferer);
      expect(decoded.retryStatusCodes, config.retryStatusCodes);
    });

    test('old cached JSON without build fields falls back to defaults', () {
      final decoded = MovieBoxConfig.fromJson({
        'hostPool': ['https://legacy.example'],
        'secretKey': '76iRl07s0xSN9jqmEWAt79EBJZulIQIsV64FZr2O',
        'packageName': 'old.pkg',
        'versionName': '0.1',
        'spCode': '1',
        'versionCodes': [12345678],
        'retryStatusCodes': [200, 301, 406, 999],
        'lastSyncTimestamp': 7,
        'lastSyncStatus': 'old',
      });
      expect(decoded.certSha256, MovieBoxUpstreamDefaults.certSha256);
      expect(decoded.buildTagSalt, MovieBoxUpstreamDefaults.buildTagSalt);
      expect(decoded.streamReferer, MovieBoxUpstreamDefaults.streamReferer);
      expect(decoded.retryStatusCodes, [406]);
    });
  });

  group('MovieBoxCrypto build tag', () {
    final testCert = crypto.sha256
        .convert(utf8.encode('stock-certificate'))
        .toString();

    test('matches upstream published build-tag vectors', () {
      expect(
        MovieBoxCrypto.buildTagForCert(
          1700000000123,
          45,
          testCert,
          salt: 'oneroom',
        ),
        '170000000012300045.1a8f8b991f95799fba169a8a7f889ebc',
      );
      expect(
        MovieBoxCrypto.buildTagForCert(
          1700000000007,
          7,
          testCert,
          salt: 'oneroom',
        ),
        '17000000000070007.d1c4e3525f7a8bf894ffdb6fcda377b2',
      );
    });

    test('generateXClientBuild has stamp.hash shape', () {
      final tag = MovieBoxCrypto.generateXClientBuild(1700000000123);
      final parts = tag.split('.');
      expect(parts, hasLength(2));
      expect(parts[0].length, inInclusiveRange(17, 19));
      expect(RegExp(r'^\d+$').hasMatch(parts[0]), isTrue);
      expect(parts[0].startsWith('1700000000123'), isTrue);
      expect(parts[1].length, 32);
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(parts[1]), isTrue);
    });

    test('clientInfoWithBuildTag inserts, replaces, and tolerates junk', () {
      final tagged = MovieBoxCrypto.clientInfoWithBuildTag(
        '{"device_id":"d1"}',
        'stamp.hash',
      );
      final parsed = jsonDecode(tagged) as Map<String, dynamic>;
      expect(parsed['device_id'], 'd1');
      expect(parsed['X-Client-Build'], 'stamp.hash');

      final replaced = MovieBoxCrypto.clientInfoWithBuildTag(tagged, 'new.tag');
      expect((jsonDecode(replaced) as Map)['X-Client-Build'], 'new.tag');
      expect(
        MovieBoxCrypto.clientInfoWithBuildTag('not json', 'stamp.hash'),
        'not json',
      );
    });

    test('buildSignedHeaders sends x-client-build and mirrors it', () {
      final headers = MovieBoxCrypto.buildSignedHeaders(
        method: 'GET',
        url: 'https://api.example.com/path?b=2&a=1',
        body: null,
        authToken: 'token123',
        userAgent: 'TestAgent',
        clientInfo: '{"device_id":"d1"}',
        spoofedIp: '1.2.3.4',
      );
      final buildTag = headers['x-client-build'];
      expect(buildTag, isNotNull);
      expect(RegExp(r'^\d{17,19}\.[0-9a-f]{32}$').hasMatch(buildTag!), true);
      final info = jsonDecode(headers['x-client-info']!) as Map;
      expect(info['X-Client-Build'], buildTag);
      expect(info['device_id'], 'd1');
      expect(headers['Authorization'], 'Bearer token123');
      expect(headers['x-client-token']!.split(','), hasLength(2));
      expect(headers['x-tr-signature']!.split('|'), hasLength(3));
      expect(headers['x-tr-signature']!.split('|')[1], '2');
    });
  });

  group('MovieBoxSession JWT claims', () {
    test('reads userId and exp from JWT payload', () {
      final payload = base64Url
          .encode(utf8.encode('{"userId":"123456789","exp":1893456000}'))
          .replaceAll('=', '');
      final token = 'eyJhbGciOiJIUzI1NiJ9.$payload.signature';
      final session = MovieBoxSession.fromToken(token);
      expect(session.userId, '123456789');
      expect(session.expiresAt, 1893456000);
      expect(session.isValid, isTrue);
    });

    test('uses explicit userId and createdAt fallback for opaque tokens', () {
      final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final session = MovieBoxSession.fromToken(
        'opaque-token',
        userId: '42',
        createdAt: now,
      );
      expect(session.userId, '42');
      expect(session.expiresAt, isNull);
      expect(session.isValid, isTrue);
    });

    test('expired or empty sessions are invalid', () {
      expect(
        MovieBoxSession(token: 'expired', expiresAt: 100, createdAt: 0).isValid,
        isFalse,
      );
      expect(MovieBoxSession(token: '   ', createdAt: 0).isValid, isFalse);
    });
  });

  group('MovieBoxProvider placeholder + sign-cookie parsing', () {
    test('detects macdn upgrade clips and notice URLs', () {
      expect(
        MovieBoxProvider.isDeprecationNoticeUrl(
          'https://macdn.aoneroom.com/other/2026/10/10/clip.mp4',
        ),
        isTrue,
      );
      expect(
        MovieBoxProvider.isDeprecationNoticeUrl(
          'https://macdn.aoneroom.com/real/movie.mp4',
        ),
        isFalse,
      );
      expect(
        MovieBoxProvider.isDeprecationNoticeUrl(
          'https://cdn.example.com/1c7de0bd3393702d9191801f15f88f8d.mp4',
        ),
        isTrue,
      );
    });

    test('resolves urlprefix to a hosted DASH manifest', () {
      final encoded = base64Url
          .encode(utf8.encode('https://cdn.example.com/video/1080p/'))
          .replaceAll('=', '');
      final cookie =
          'Edge-Cache-Cookie=urlprefix=$encoded:sign=abc:t=1999999999';
      expect(
        MovieBoxProvider.resolveDashManifestFromPolicy(cookie),
        'https://cdn.example.com/video/1080p/index.mpd',
      );
    });

    test('rejects hls and non-hosted policies', () {
      final hls = base64Url
          .encode(utf8.encode('https://cdn.example.com/hls/1080p'))
          .replaceAll('=', '');
      expect(
        MovieBoxProvider.resolveDashManifestFromPolicy(
          'Edge-Cache-Cookie=urlprefix=$hls:sign=abc',
        ),
        isNull,
      );
      final relative = base64Url
          .encode(utf8.encode('/video/1080p/'))
          .replaceAll('=', '');
      expect(
        MovieBoxProvider.resolveDashManifestFromPolicy(
          'Edge-Cache-Cookie=urlprefix=$relative:sign=abc',
        ),
        isNull,
      );
    });

    test('picks the highest rendition from CloudFront-Policy', () {
      const policy =
          '{"Statement":[{"Resource":"https://cdn.example.com/480p/*"},'
          '{"Resource":"https://cdn.example.com/1080p/*"}]}';
      final encoded = base64
          .encode(utf8.encode(policy))
          .replaceAll('+', '-')
          .replaceAll('/', '~')
          .replaceAll('=', '_');
      expect(
        MovieBoxProvider.resolveDashManifestFromPolicy(
          'CloudFront-Policy=$encoded',
        ),
        'https://cdn.example.com/1080p/index.mpd',
      );
    });

    test('sanitizes cookie attributes out of request cookie header', () {
      const raw =
          'CloudFront-Policy=abc; Path=/; Domain=.example.com; Secure; HttpOnly; SameSite=None';
      expect(
        MovieBoxProvider.sanitizeCookieString(raw),
        'CloudFront-Policy=abc',
      );
    });
  });

  group('MovieBoxProvider detector parsing', () {
    test('uses resolutionList and single downloadUrl files', () {
      const notice =
          'https://macdn.aoneroom.com/other/2026/10/10/80da52722ee7de7a4303290af6783424.mp4';
      final details = <String, dynamic>{
        'title': 'Dune',
        'resourceDetectors': [
          {
            'downloadUrl': 'https://cdn.example.com/a.mp4?sign=x',
            'resolutionList': [
              {
                'resourceId': 'r480',
                'se': 0,
                'ep': 0,
                'resolution': 480,
                'size': '537628837',
                'uploadBy': 'up',
                'resourceLink': 'https://cdn.example.com/a.mp4?sign=x',
              },
              {
                'resourceId': 'r1080',
                'se': 0,
                'ep': 0,
                'resolution': 1080,
                'resourceLink': notice,
              },
              {
                'resourceId': 'rbad',
                'se': 0,
                'ep': 0,
                'resourceLink': 'ftp://cdn/x.mp4',
              },
            ],
          },
          {
            'downloadUrl': 'https://cdn.example.com/b.mp4?sign=y',
            'firstSize': '675055348',
            'resourceId': 'single',
            'codecName': 'hevc',
            'resourceLink': 'https://source.example/Inception-480P-h265',
          },
          {'type': 1, 'downloadUrl': '', 'resolutionList': []},
        ],
      };

      final sources = MovieBoxProvider.parseDetectorSources(
        details,
        userAgent: 'TestAgent',
      );
      expect(sources, hasLength(2));
      expect(sources[0].resourceId, 'r480');
      expect(sources[0].sizeBytes, 537628837);
      expect(sources[0].quality, '480p Direct');
      expect(sources[1].resourceId, 'single');
      expect(sources[1].quality, '480p Direct');
      expect(sources[1].sizeBytes, 675055348);
      expect(sources[1].codec, 'hevc');
      for (final source in sources) {
        expect(source.format, 'MP4');
        expect(source.headers, {'User-Agent': 'TestAgent'});
      }

      // Single-file detectors follow the requested episode; resolutionList
      // entries for season 0/episode 0 are filtered out for an episode request.
      final seriesSources = MovieBoxProvider.parseDetectorSources(
        details,
        userAgent: 'TestAgent',
        season: 1,
        episode: 1,
      );
      expect(seriesSources, hasLength(1));
      expect(seriesSources[0].resourceId, 'single');
      expect(
        MovieBoxProvider.parseDetectorSources({}, userAgent: 'TestAgent'),
        isEmpty,
      );
    });

    test('reads detectors nested under data', () {
      final details = <String, dynamic>{
        'data': {
          'title': 'Movie',
          'resourceDetectors': [
            {
              'downloadUrl': 'https://cdn.example.com/movie.mp4',
              'resourceId': '1',
              'resourceLink': 'https://source.example/Movie-720P-x265',
            },
          ],
        },
      };
      final sources = MovieBoxProvider.parseDetectorSources(
        details,
        userAgent: 'UA',
      );
      expect(sources, hasLength(1));
      expect(sources.first.quality, '720p Direct');
    });
  });

  group('MovieBoxProvider play-info parsing', () {
    test('parses direct + DASH streams and skips placeholder durations', () {
      final dashEncoded = base64Url
          .encode(utf8.encode('https://cdn.example.com/1080p/video/'))
          .replaceAll('=', '');
      final payload = <String, dynamic>{
        'displayResolutions': '1080,720,480',
        'streams': [
          {
            'id': 'ad',
            'format': 'MP4',
            'duration': '23',
            'url': 'https://cdn.example.com/ad.mp4',
            'resolutions': '1080',
          },
          {
            'id': 'real',
            'format': 'MP4',
            'duration': '7200',
            'url': 'https://cdn.example.com/1080p/video.mp4',
            'signCookie':
                'Edge-Cache-Cookie=urlprefix=$dashEncoded:sign=abc:t=1; Path=/',
            'resolutions': '1080,720,480',
            'size': '123456789',
            'codecName': 'hevc',
          },
          {
            'id': 'notice',
            'format': 'MP4',
            'url':
                'https://macdn.aoneroom.com/other/2026/10/10/placeholder.mp4',
            'resolutions': '1080',
          },
        ],
      };

      final sources = MovieBoxProvider.parsePlayInfoSources(
        payload,
        userAgent: 'TestAgent',
        referer: 'https://sportslive.wine',
      );
      expect(sources, hasLength(2));
      final direct = sources.firstWhere((s) => s.format == 'MP4');
      expect(direct.url, 'https://cdn.example.com/1080p/video.mp4');
      expect(direct.quality, '1080p Direct');
      expect(direct.headers['User-Agent'], 'TestAgent');
      expect(direct.headers['Referer'], 'https://sportslive.wine');
      expect(
        direct.headers['Cookie'],
        startsWith('Edge-Cache-Cookie=urlprefix='),
      );
      expect(direct.headers['Cookie'], isNot(contains('Path=')));

      final dash = sources.firstWhere((s) => s.format == 'DASH');
      expect(dash.url, 'https://cdn.example.com/1080p/video/index.mpd');
      expect(dash.quality, 'Auto (Up to 1080p)');
      expect(dash.availableQualities, ['1080p', '720p', '480p']);
    });
  });

  group('MovieBoxProvider resource recovery', () {
    final payload = {
      'data': {
        'list': [
          {
            'resourceId': 'episode1',
            'se': 1,
            'ep': 2,
            'resourceLink': 'https://cdn.example.com/another.mp4',
          },
          {
            'resourceId': 'episode2',
            'se': 1,
            'ep': 1,
            'resourceLink': 'https://cdn.example.com/wrong-episode.mp4',
          },
          {
            'resourceId': 'episode2',
            'se': 2,
            'ep': 2,
            'resourceLink': 'https://cdn.example.com/wrong-season.mp4',
          },
          {
            'resourceId': 'episode2',
            'se': 1,
            'ep': 2,
            'resourceLink':
                'https://macdn.aoneroom.com/other/2026/10/10/upgrade.mp4',
          },
          {
            'resourceId': 'episode2',
            'se': 1,
            'ep': 2,
            'resourceLink': 'file:///tmp/movie.mp4',
          },
          {'resourceId': 'episode2', 'se': 1, 'ep': 2, 'resourceLink': ''},
          {
            'resourceId': 'episode2',
            'se': 1,
            'ep': 2,
            'resourceLink': 'https://cdn.example.com/real.mp4?sign=abc',
            'size': '900000000',
          },
        ],
      },
    };

    test('recovers only the matching real resource', () {
      final candidate = MovieBoxProvider.findResourceRecoveryCandidate(
        payload,
        resourceId: 'episode2',
        season: 1,
        episode: 2,
      );
      expect(candidate, isNotNull);
      expect(
        candidate!['resourceLink'],
        'https://cdn.example.com/real.mp4?sign=abc',
      );
      expect(candidate['size'], '900000000');
    });

    test('rejects wrong resource id or missing episode context', () {
      expect(
        MovieBoxProvider.findResourceRecoveryCandidate(
          payload,
          resourceId: 'episode1',
          season: 1,
          episode: 2,
        ),
        isNotNull,
      );
      expect(
        MovieBoxProvider.findResourceRecoveryCandidate(
          payload,
          resourceId: 'unknown',
          season: 1,
          episode: 2,
        ),
        isNull,
      );
    });
  });

  group('MovieBoxProvider dedupe + sort', () {
    test('dedupes by URL base, prefers cookie variant, sorts by res/size', () {
      final sources = MovieBoxProvider.dedupeAndSortSources([
        const StreamSource(
          quality: '720p Direct',
          resolution: '720p',
          format: 'MP4',
          url: 'https://cdn.example.com/a.mp4?sign=old',
          headers: {'User-Agent': 'UA'},
        ),
        const StreamSource(
          quality: '720p Direct',
          resolution: '720p',
          format: 'MP4',
          url: 'https://cdn.example.com/a.mp4?sign=new',
          headers: {'User-Agent': 'UA', 'Cookie': 'c=1'},
        ),
        const StreamSource(
          quality: '1080p Direct',
          resolution: '1080p',
          format: 'MP4',
          url: 'https://cdn.example.com/b.mp4',
          sizeBytes: 100,
        ),
        const StreamSource(
          quality: '1080p Direct',
          resolution: '1080p',
          format: 'MP4',
          url: 'https://cdn.example.com/c.mp4',
          sizeBytes: 200,
        ),
        const StreamSource(
          quality: '1080p Direct',
          resolution: '1080p',
          format: 'MP4',
          url: 'https://macdn.aoneroom.com/other/x.mp4',
        ),
      ]);
      expect(sources, hasLength(3));
      expect(sources[0].url, 'https://cdn.example.com/c.mp4');
      expect(sources[1].url, 'https://cdn.example.com/b.mp4');
      expect(sources[2].url, 'https://cdn.example.com/a.mp4?sign=new');
      expect(sources[2].headers['Cookie'], 'c=1');
    });
  });
}
