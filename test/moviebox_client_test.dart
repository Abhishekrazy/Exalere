import 'dart:convert';

import 'package:exalere/services/moviebox_client.dart';
import 'package:exalere/services/moviebox_config_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _sessionKey = 'moviebox_session';
const _loginPath = '/wefeed-mobile-bff/user-api/visitor-login';

int _nowSeconds() => DateTime.now().millisecondsSinceEpoch ~/ 1000;

Future<void> _seedSession(String token, {int? expiresAt}) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(
    _sessionKey,
    jsonEncode({
      'token': token,
      'userId': 'u1',
      'expiresAt': expiresAt ?? (_nowSeconds() + 3600),
      'createdAt': _nowSeconds(),
    }),
  );
}

String _jwt(Map<String, dynamic> payload) {
  final encoded = base64Url
      .encode(utf8.encode(jsonEncode(payload)))
      .replaceAll('=', '');
  return 'eyJhbGciOiJIUzI1NiJ9.$encoded.signature';
}

http.Response _ok() => http.Response(
  jsonEncode({
    'data': {'ok': true},
  }),
  200,
);

String? _authOf(http.Request request) =>
    request.headers['Authorization'] ?? request.headers['authorization'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    MovieBoxConfigService().debugReset();
  });

  tearDown(() {
    MovieBoxConfigService().debugReset();
  });

  group('MovieBoxClient transport', () {
    test('rotates host on redirect instead of following it', () async {
      await _seedSession('token-1');
      final seenHosts = <String>[];
      var buildHeadersSeen = 0;
      final mock = MockClient((request) async {
        seenHosts.add(request.url.origin);
        expect(request.followRedirects, isFalse);
        expect(request.headers['x-client-build'], isNotEmpty);
        final info = jsonDecode(request.headers['x-client-info']!) as Map;
        expect(info['X-Client-Build'], request.headers['x-client-build']);
        buildHeadersSeen++;
        if (seenHosts.length == 1) {
          return http.Response(
            '',
            302,
            headers: {'location': 'https://elsewhere.example/'},
          );
        }
        return _ok();
      });

      final client = MovieBoxClient.forTesting(httpClient: mock);
      expect(await client.get('/probe'), {'ok': true});
      expect(seenHosts, [
        MovieBoxClient.defaultHostPool[0],
        MovieBoxClient.defaultHostPool[1],
      ]);
      expect(buildHeadersSeen, 2);
    });

    for (final status in [406, 407, 429, 500, 502, 503, 504]) {
      test('rotates host and retries on HTTP $status', () async {
        await _seedSession('token-1');
        final seenHosts = <String>[];
        final mock = MockClient((request) async {
          seenHosts.add(request.url.origin);
          if (seenHosts.length == 1) {
            return http.Response('retryable', status);
          }
          return _ok();
        });

        final client = MovieBoxClient.forTesting(httpClient: mock);
        expect(await client.get('/probe'), {'ok': true});
        expect(seenHosts, [
          MovieBoxClient.defaultHostPool[0],
          MovieBoxClient.defaultHostPool[1],
        ]);
      });
    }
  });

  group('MovieBoxClient session recovery', () {
    for (final status in [401, 403]) {
      test('refreshes session and retries once after HTTP $status', () async {
        await _seedSession('old-token');
        final authTokens = <String?>[];
        var loginCalls = 0;
        var probeCalls = 0;
        final mock = MockClient((request) async {
          if (request.url.path == _loginPath) {
            loginCalls++;
            return http.Response(
              jsonEncode({
                'data': {'token': 'fresh-token', 'uid': 'u2'},
              }),
              200,
            );
          }
          probeCalls++;
          authTokens.add(_authOf(request));
          if (probeCalls == 1) {
            return http.Response('unauthorized', status);
          }
          return _ok();
        });

        final client = MovieBoxClient.forTesting(httpClient: mock);
        expect(await client.get('/probe'), {'ok': true});
        expect(loginCalls, 1);
        expect(probeCalls, 2);
        expect(authTokens, ['Bearer old-token', 'Bearer fresh-token']);

        final persisted = (await SharedPreferences.getInstance()).getString(
          _sessionKey,
        );
        expect(persisted, contains('fresh-token'));
      });
    }

    test('does not loop when the refreshed token is rejected again', () async {
      await _seedSession('old-token');
      var loginCalls = 0;
      var probeCalls = 0;
      final mock = MockClient((request) async {
        if (request.url.path == _loginPath) {
          loginCalls++;
          return http.Response(
            jsonEncode({
              'data': {'token': 'fresh-token', 'uid': 'u2'},
            }),
            200,
          );
        }
        probeCalls++;
        return http.Response('unauthorized', 401);
      });

      final client = MovieBoxClient.forTesting(httpClient: mock);
      await expectLater(client.get('/probe'), throwsA(isA<Exception>()));
      expect(loginCalls, 1);
      expect(probeCalls, 2);
    });

    test('persists a newer x-user session token', () async {
      await _seedSession('old-token', expiresAt: _nowSeconds() + 3600);
      final newToken = _jwt({'userId': 'u2', 'exp': _nowSeconds() + 7200});
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'data': {'ok': true},
          }),
          200,
          headers: {
            'x-user': jsonEncode({'token': newToken}),
          },
        );
      });

      final client = MovieBoxClient.forTesting(httpClient: mock);
      expect(await client.get('/probe'), {'ok': true});
      final raw = (await SharedPreferences.getInstance()).getString(
        _sessionKey,
      );
      expect(raw, contains(newToken));
    });

    test('ignores an x-user token with an earlier expiry', () async {
      final currentExpiry = _nowSeconds() + 7200;
      await _seedSession('current-token', expiresAt: currentExpiry);
      final olderToken = _jwt({'userId': 'u2', 'exp': _nowSeconds() + 3600});
      final mock = MockClient((request) async {
        return http.Response(
          jsonEncode({
            'data': {'ok': true},
          }),
          200,
          headers: {
            'x-user': jsonEncode({'token': olderToken}),
          },
        );
      });

      final client = MovieBoxClient.forTesting(httpClient: mock);
      expect(await client.get('/probe'), {'ok': true});
      final raw = (await SharedPreferences.getInstance()).getString(
        _sessionKey,
      );
      expect(raw, contains('current-token'));
      expect(raw, isNot(contains(olderToken)));
    });
  });

  group('MovieBoxClient auto-heal', () {
    test('syncs once and retries after all hosts are exhausted', () async {
      await _seedSession('old-token');
      var syncCalls = 0;
      MovieBoxConfigService().debugSyncOverride = () async {
        syncCalls++;
        return true;
      };
      final hostCount = MovieBoxClient.defaultHostPool.length;
      var probeCalls = 0;
      var loginCalls = 0;
      final mock = MockClient((request) async {
        if (request.url.path == _loginPath) {
          loginCalls++;
          return http.Response(
            jsonEncode({
              'data': {'token': 'fresh-token', 'uid': 'u2'},
            }),
            200,
          );
        }
        probeCalls++;
        if (probeCalls <= hostCount) {
          return http.Response('unavailable', 503);
        }
        return _ok();
      });

      final client = MovieBoxClient.forTesting(httpClient: mock);
      expect(await client.get('/probe'), {'ok': true});
      expect(syncCalls, 1);
      expect(loginCalls, 1);
      expect(probeCalls, hostCount + 1);
    });

    test('retries only once when auto-heal does not fix the hosts', () async {
      await _seedSession('old-token');
      var syncCalls = 0;
      MovieBoxConfigService().debugSyncOverride = () async {
        syncCalls++;
        return true;
      };
      final hostCount = MovieBoxClient.defaultHostPool.length;
      var probeCalls = 0;
      final mock = MockClient((request) async {
        if (request.url.path == _loginPath) {
          return http.Response(
            jsonEncode({
              'data': {'token': 'fresh-token', 'uid': 'u2'},
            }),
            200,
          );
        }
        probeCalls++;
        return http.Response('unavailable', 503);
      });

      final client = MovieBoxClient.forTesting(httpClient: mock);
      await expectLater(client.get('/probe'), throwsA(isA<Exception>()));
      expect(syncCalls, 1);
      expect(probeCalls, hostCount * 2);
    });

    test('does not retry hosts when the sync itself fails', () async {
      await _seedSession('old-token');
      var syncCalls = 0;
      MovieBoxConfigService().debugSyncOverride = () async {
        syncCalls++;
        return false;
      };
      final hostCount = MovieBoxClient.defaultHostPool.length;
      var probeCalls = 0;
      final mock = MockClient((request) async {
        probeCalls++;
        return http.Response('unavailable', 503);
      });

      final client = MovieBoxClient.forTesting(httpClient: mock);
      await expectLater(client.get('/probe'), throwsA(isA<Exception>()));
      expect(syncCalls, 1);
      expect(probeCalls, hostCount);
    });
  });
}
