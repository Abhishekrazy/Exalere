import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'moviebox_config_service.dart';
import 'moviebox_crypto.dart';
import 'moviebox_endpoints.dart';
import 'moviebox_upstream_defaults.g.dart';

class MovieBoxSession {
  final String token;
  final String? userId;
  final int? expiresAt;
  final int createdAt;

  MovieBoxSession({
    required this.token,
    this.userId,
    this.expiresAt,
    required this.createdAt,
  });

  /// Builds a session from a token, reading `uid`/`exp` from a JWT payload
  /// when present (mirrors upstream MovieBox-TUI `session.rs`).
  factory MovieBoxSession.fromToken(
    String token, {
    String? userId,
    int? createdAt,
  }) {
    final claims = parseJwtClaims(token);
    return MovieBoxSession(
      token: token,
      userId: userId ?? claims.userId,
      expiresAt: claims.expiresAt,
      createdAt: createdAt ?? DateTime.now().millisecondsSinceEpoch ~/ 1000,
    );
  }

  bool get isValid {
    if (token.trim().isEmpty) return false;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (expiresAt != null) {
      return (now + 60) < expiresAt!;
    }
    return now < (createdAt + (7 * 24 * 3600));
  }

  Map<String, dynamic> toJson() => {
    'token': token,
    'userId': userId,
    'expiresAt': expiresAt,
    'createdAt': createdAt,
  };

  factory MovieBoxSession.fromJson(Map<String, dynamic> json) =>
      MovieBoxSession(
        token: json['token'] ?? '',
        userId: json['userId']?.toString(),
        expiresAt: (json['expiresAt'] as num?)?.toInt(),
        createdAt:
            (json['createdAt'] as num?)?.toInt() ??
            (DateTime.now().millisecondsSinceEpoch ~/ 1000),
      );

  /// Decodes `userId`/`uid`/`sub` and `exp` from a JWT payload.
  static ({String? userId, int? expiresAt}) parseJwtClaims(String token) {
    final parts = token.split('.');
    if (parts.length < 2) return (userId: null, expiresAt: null);
    try {
      final padded = base64Url.normalize(parts[1]);
      final decoded = utf8.decode(base64Url.decode(padded));
      final payload = jsonDecode(decoded);
      if (payload is! Map) return (userId: null, expiresAt: null);
      final rawUid = payload['userId'] ?? payload['uid'] ?? payload['sub'];
      final rawExp = payload['exp'];
      final exp = rawExp is num
          ? rawExp.toInt()
          : int.tryParse(rawExp?.toString() ?? '');
      return (userId: rawUid?.toString(), expiresAt: exp);
    } catch (_) {
      return (userId: null, expiresAt: null);
    }
  }
}

class _MovieBoxHttpException implements Exception {
  final int statusCode;
  const _MovieBoxHttpException(this.statusCode);

  @override
  String toString() => 'MovieBox HTTP status $statusCode';
}

class MovieBoxClient {
  static final MovieBoxClient _instance = MovieBoxClient._internal();
  factory MovieBoxClient() => _instance;

  static const List<String> defaultHostPool =
      MovieBoxConfigService.defaultHostPool;
  List<String> get hostPool => MovieBoxConfigService().hostPool;

  static const List<int> defaultRetryStatusCodes =
      MovieBoxUpstreamDefaults.retryStatusCodes;
  List<int> get retryStatusCodes => MovieBoxConfigService().retryStatusCodes;

  /// Per-request deadline; overridable so a test can shorten it.
  Duration requestTimeout = const Duration(seconds: 12);

  final http.Client _client;
  final Map<String, (DateTime, dynamic)> _getCache = {};
  MovieBoxSession? _session;
  int _activeHostIdx = 0;
  late String userAgent;
  late String clientInfo;
  late String spoofedIp;
  Completer<String>? _loginCompleter;

  MovieBoxClient._internal() : _client = http.Client() {
    refreshClientInfo();
  }

  /// Creates an isolated client with an injectable HTTP transport for tests.
  @visibleForTesting
  MovieBoxClient.forTesting({http.Client? httpClient})
    : _client = httpClient ?? http.Client() {
    refreshClientInfo();
  }

  void refreshClientInfo() {
    final (ua, info) = MovieBoxCrypto.generateClientInfoAndUa();
    userAgent = ua;
    clientInfo = info;
    spoofedIp = MovieBoxCrypto.randomSpoofedIp();
  }

  Future<void> init() async {
    await MovieBoxConfigService().init();
    refreshClientInfo();
    await ensureSession();
  }

  Future<String> ensureSession() async {
    if (_session != null && _session!.isValid) {
      return _session!.token;
    }

    // Check shared preferences cache
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString('moviebox_session');
    if (cached != null) {
      try {
        final decoded = jsonDecode(cached);
        if (decoded is Map<String, dynamic>) {
          final session = MovieBoxSession.fromJson(decoded);
          if (session.isValid) {
            _session = session;
            return session.token;
          }
        }
      } catch (_) {}
    }

    // Concurrency guard: single in-flight login
    if (_loginCompleter != null) {
      return _loginCompleter!.future;
    }

    final completer = Completer<String>();
    completer.future.ignore();
    _loginCompleter = completer;

    try {
      final freshSession = await _fetchFreshSession();
      _session = freshSession;
      await _persistSession(freshSession);
      if (!completer.isCompleted) {
        completer.complete(freshSession.token);
      }
      return freshSession.token;
    } catch (e, stack) {
      debugPrint('MovieBox login failed: $e\n$stack');
      if (!completer.isCompleted) {
        completer.completeError(e);
      }
      rethrow;
    } finally {
      _loginCompleter = null;
    }
  }

  Future<void> _persistSession(MovieBoxSession session) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('moviebox_session', jsonEncode(session.toJson()));
    } catch (e) {
      debugPrint('MovieBox session persist failed: $e');
    }
  }

  Future<MovieBoxSession> _fetchFreshSession() async {
    const path = MovieBoxEndpoints.visitorLogin;
    const bodyStr = '{}';
    final val = await _requestHosts(
      method: 'POST',
      pathAndQuery: path,
      body: bodyStr,
      authToken: null,
    );

    final data = val is Map && val['data'] is Map ? val['data'] : val;
    final token = data['token']?.toString();
    if (token == null || token.trim().isEmpty) {
      throw Exception('Missing visitor token');
    }

    final userId = (data['uid'] ?? data['userId'])?.toString();
    return MovieBoxSession.fromToken(token, userId: userId);
  }

  Future<void> invalidateSession() async {
    _session = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('moviebox_session');
    } catch (_) {}
  }

  Future<dynamic> get(
    String pathAndQuery, {
    bool forceRefresh = false,
    Duration ttl = const Duration(minutes: 5),
  }) async {
    if (!forceRefresh && _getCache.containsKey(pathAndQuery)) {
      final (cachedAt, data) = _getCache[pathAndQuery]!;
      if (DateTime.now().difference(cachedAt) < ttl) {
        return data;
      } else {
        _getCache.remove(pathAndQuery);
      }
    }

    final res = await _request(
      method: 'GET',
      pathAndQuery: pathAndQuery,
      body: null,
    );
    if (res != null) {
      if (_getCache.length > 50) {
        _getCache.remove(_getCache.keys.first);
      }
      _getCache[pathAndQuery] = (DateTime.now(), res);
    }
    return res;
  }

  void clearCache() {
    _getCache.clear();
  }

  Future<dynamic> post(String pathAndQuery, dynamic body) async {
    final bodyStr = body is String ? body : jsonEncode(body);
    return _request(method: 'POST', pathAndQuery: pathAndQuery, body: bodyStr);
  }

  Future<dynamic> _request({
    required String method,
    required String pathAndQuery,
    String? body,
  }) async {
    final token = await ensureSession();

    try {
      return await _requestHosts(
        method: method,
        pathAndQuery: pathAndQuery,
        body: body,
        authToken: token,
      );
    } on _MovieBoxHttpException catch (e) {
      if (e.statusCode == 401 || e.statusCode == 403) {
        await invalidateSession();
        final freshToken = await ensureSession();
        return await _requestHosts(
          method: method,
          pathAndQuery: pathAndQuery,
          body: body,
          authToken: freshToken,
        );
      }
      rethrow;
    }
  }

  Future<dynamic> _requestHosts({
    required String method,
    required String pathAndQuery,
    String? body,
    String? authToken,
    bool hasRetriedWithFreshConfig = false,
  }) async {
    final hosts = hostPool;
    final startIdx = _activeHostIdx;
    final retryCodes = retryStatusCodes;

    for (int i = 0; i < hosts.length; i++) {
      final idx = (startIdx + i) % hosts.length;
      final base = hosts[idx];
      final url = '$base$pathAndQuery';

      final headers = MovieBoxCrypto.buildSignedHeaders(
        method: method,
        url: url,
        body: body,
        authToken: authToken,
        userAgent: userAgent,
        clientInfo: clientInfo,
        spoofedIp: spoofedIp,
      );

      try {
        final uri = Uri.parse(url);
        final http.Response resp;
        final timeoutDuration = requestTimeout;

        // Match upstream: don't follow redirects blindly; rotate to the next
        // host when a mirror redirects somewhere unusable.
        final request = http.Request(method.toUpperCase(), uri)
          ..followRedirects = false
          ..headers.addAll(headers);
        if (body != null) {
          request.body = body;
        }
        resp = await _client
            .send(request)
            .then(http.Response.fromStream)
            .timeout(timeoutDuration);

        // Absorb x-user header if provided
        await _absorbXUser(resp.headers);
        final status = resp.statusCode;

        if (status >= 300 && status < 400) {
          debugPrint('MovieBox host $idx returned redirect $status');
          _activeHostIdx = (idx + 1) % hosts.length;
          continue;
        }

        if (retryCodes.contains(status)) {
          debugPrint('MovieBox host $idx returned retryable status $status');
          _activeHostIdx = (idx + 1) % hosts.length;
          continue;
        }

        _activeHostIdx = idx;

        if (status >= 200 && status < 300) {
          final json = jsonDecode(resp.body);
          if (json is Map && json.containsKey('data')) {
            return json['data'];
          }
          return json;
        }

        debugPrint('MovieBox host $idx error: $status ${resp.body}');
        throw _MovieBoxHttpException(status);
      } on _MovieBoxHttpException {
        rethrow;
      } catch (e) {
        debugPrint('MovieBox host $idx exception: $e');
        _activeHostIdx = (idx + 1) % hosts.length;
        continue;
      }
    }

    // Auto-healing fallback: if all hosts failed, sync latest API from
    // MovieBox-TUI and retry once.
    if (!hasRetriedWithFreshConfig) {
      debugPrint(
        'All hosts exhausted. Triggering automatic self-healing sync from MovieBox-TUI...',
      );
      final synced = await MovieBoxConfigService().syncFromUpstream(
        force: true,
      );
      if (synced) {
        refreshClientInfo();
        await invalidateSession();
        final freshToken = authToken != null ? await ensureSession() : null;
        return _requestHosts(
          method: method,
          pathAndQuery: pathAndQuery,
          body: body,
          authToken: freshToken,
          hasRetriedWithFreshConfig: true,
        );
      }
    }

    throw Exception('All MovieBox hosts exhausted');
  }

  Future<void> _absorbXUser(Map<String, String> headers) async {
    final xUser = headers['x-user'];
    if (xUser == null || xUser.isEmpty) return;
    try {
      final parsed = jsonDecode(xUser);
      if (parsed is! Map) return;
      final token = parsed['token']?.toString();
      if (token == null || token.isEmpty) return;
      if (_session?.token == token) return;

      final uid = (parsed['uid'] ?? parsed['userId'])?.toString();
      final session = MovieBoxSession.fromToken(token, userId: uid);
      final current = _session;
      if (current != null &&
          current.expiresAt != null &&
          session.expiresAt != null &&
          session.expiresAt! < current.expiresAt!) {
        return;
      }
      _session = session;
      await _persistSession(session);
    } catch (e) {
      debugPrint('MovieBox x-user parse error: $e');
    }
  }
}
