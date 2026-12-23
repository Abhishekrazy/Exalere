import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/stream_source.dart';
import 'local_media_service.dart';
import 'embed_stream_resolver.dart';
import 'stream_source_classifier.dart';
import 'web_player_policy.dart';

/// Result of pre-testing one stream/server link.
enum ServerHealth { working, webPlayer, notWorking, unknown }

class ServerProbeResult {
  const ServerProbeResult({
    required this.health,
    this.latencyMs,
    this.reason,
    this.resolvedSource,
  });

  final ServerHealth health;
  final int? latencyMs;

  /// Short, user-readable explanation for a failed or skipped probe.
  final String? reason;

  /// Direct source produced when an embed/landing link was resolved.
  final StreamSource? resolvedSource;

  bool get isWorking => health == ServerHealth.working;
  bool get isWebPlayer => health == ServerHealth.webPlayer;
  bool get isNotWorking => health == ServerHealth.notWorking;
}

class _CachedProbe {
  const _CachedProbe(this.result, this.expiresAt);

  final ServerProbeResult result;
  final DateTime expiresAt;
}

class BestServerChoice {
  const BestServerChoice({
    required this.index,
    required this.result,
    required this.hasWorking,
  });

  final int index;
  final ServerProbeResult? result;

  /// True when at least one source was confirmed working by the probe.
  final bool hasWorking;
}

/// Pre-tests stream links so the player can open a working server without the
/// user having to guess, and so the server picker can show which links work.
///
/// Direct media is checked with a tiny ranged GET (or the playlist/manifest for
/// HLS/DASH), embed/landing links are run through [EmbedStreamResolver], and
/// torrent magnets are reported as unknown because verifying peers requires
/// opening the torrent. Results are cached briefly and de-duplicated per URL.
class StreamHealthProbe {
  StreamHealthProbe({
    http.Client? client,
    this.directTimeout = const Duration(seconds: 6),
    this.embedTimeout = const Duration(seconds: 9),
    this.cacheTtl = const Duration(minutes: 3),
  }) : _client = client ?? http.Client();

  static final StreamHealthProbe instance = StreamHealthProbe();

  http.Client _client;

  @visibleForTesting
  set client(http.Client value) => _client = value;

  final Duration directTimeout;
  final Duration embedTimeout;
  final Duration cacheTtl;

  final Map<String, _CachedProbe> _cache = {};
  final Map<String, Future<ServerProbeResult>> _inFlight = {};

  static const String _defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  static String keyFor(StreamSource source) => source.url.trim();

  /// Clears cached verdicts (used by tests or a manual re-check).
  @visibleForTesting
  void clearCache() {
    _cache.clear();
    _inFlight.clear();
  }

  /// Returns a fresh cached verdict without starting a network probe.
  ServerProbeResult? cachedFor(StreamSource source) {
    final cached = _cache[keyFor(source)];
    if (cached == null || !cached.expiresAt.isAfter(DateTime.now())) {
      return null;
    }
    return cached.result;
  }

  /// Probes [source], reusing a fresh cached verdict unless [force] is true.
  Future<ServerProbeResult> probe(StreamSource source, {bool force = false}) {
    final key = keyFor(source);
    if (!force) {
      final cached = _cache[key];
      if (cached != null && cached.expiresAt.isAfter(DateTime.now())) {
        return Future.value(cached.result);
      }
    }
    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = _probeInternal(source)
        .then((result) {
          final ttl =
              result.health == ServerHealth.working ||
                  result.health == ServerHealth.webPlayer
              ? cacheTtl
              : Duration(seconds: cacheTtl.inSeconds ~/ 2);
          _cache[key] = _CachedProbe(result, DateTime.now().add(ttl));
          return result;
        })
        .whenComplete(() {
          _inFlight.remove(key);
        });
    _inFlight[key] = future;
    return future;
  }

  /// Probes every source with bounded concurrency.
  ///
  /// Cached verdicts and late answers are delivered through [onResult].
  /// When [budget] is given the call returns the results known by then;
  /// outstanding probes keep running in the background and report via
  /// [onResult], so a slow server never blocks the UI indefinitely.
  Future<Map<String, ServerProbeResult>> probeAll(
    List<StreamSource> sources, {
    bool force = false,
    int concurrency = 6,
    Duration? budget,
    void Function(int index, ServerProbeResult result)? onResult,
  }) async {
    if (sources.isEmpty) return <String, ServerProbeResult>{};

    final results = <String, ServerProbeResult>{};
    final pending = <int>[];
    for (var i = 0; i < sources.length; i++) {
      final cached = force ? null : _cache[keyFor(sources[i])];
      if (cached != null && cached.expiresAt.isAfter(DateTime.now())) {
        results[keyFor(sources[i])] = cached.result;
        onResult?.call(i, cached.result);
      } else {
        pending.add(i);
      }
    }
    if (pending.isEmpty) return results;

    final deadline = budget == null ? null : DateTime.now().add(budget);
    bool expired() => deadline != null && !DateTime.now().isBefore(deadline);
    final workerCount = concurrency < pending.length
        ? concurrency
        : pending.length;
    var cursor = 0;

    final workers = List<Future<void>>.generate(workerCount, (_) async {
      while (true) {
        if (expired()) return;
        final position = cursor < pending.length ? cursor++ : -1;
        if (position < 0) return;
        final index = pending[position];
        final source = sources[index];
        ServerProbeResult result;
        try {
          result = await probe(source, force: force);
        } catch (e) {
          result = ServerProbeResult(
            health: ServerHealth.notWorking,
            reason: _shortError(e),
          );
        }
        results[keyFor(source)] = result;
        onResult?.call(index, result);
      }
    });

    final allWorkers = Future.wait(workers);
    if (deadline == null) {
      await allWorkers;
    } else {
      final remaining = deadline.difference(DateTime.now());
      if (remaining > Duration.zero) {
        await allWorkers.timeout(remaining, onTimeout: () => const <void>[]);
      }
    }
    return Map<String, ServerProbeResult>.of(results);
  }

  /// Picks the best source to play, preferring a confirmed-working link.
  static int pickBestIndex(
    List<StreamSource> sources,
    Map<String, ServerProbeResult> results, {
    int preferredIndex = 0,
  }) {
    if (sources.isEmpty) return 0;
    final safePreferred = preferredIndex >= 0 && preferredIndex < sources.length
        ? preferredIndex
        : 0;

    final preferredHealth = results[keyFor(sources[safePreferred])]?.health;
    if (preferredHealth == ServerHealth.working ||
        preferredHealth == ServerHealth.webPlayer) {
      return safePreferred;
    }

    final working = <int>[];
    for (var i = 0; i < sources.length; i++) {
      if (results[keyFor(sources[i])]?.health == ServerHealth.working) {
        working.add(i);
      }
    }
    if (working.isNotEmpty) {
      return working.first;
    }

    // Web-player pages can still play in the embedded browser even though
    // static extraction found no direct media URL.
    final webPlayable = <int>[];
    for (var i = 0; i < sources.length; i++) {
      if (results[keyFor(sources[i])]?.health == ServerHealth.webPlayer) {
        webPlayable.add(i);
      }
    }
    if (webPlayable.isNotEmpty) {
      return webPlayable.first;
    }

    // Nothing was confirmed working. Avoid a server known to be dead if an
    // untested/unknown one remains, otherwise fall back to the preferred one
    // (the player still shows the real error and lets the user switch).
    if (preferredHealth != ServerHealth.notWorking) return safePreferred;
    for (var i = 0; i < sources.length; i++) {
      final health = results[keyFor(sources[i])]?.health;
      if (health == null || health == ServerHealth.unknown) return i;
    }
    return safePreferred;
  }

  /// Probes all [sources] (up to [budget]) and chooses a working one.
  Future<BestServerChoice> findBest(
    List<StreamSource> sources, {
    int preferredIndex = 0,
    Duration budget = const Duration(seconds: 6),
    void Function(int completed, int total)? onProgress,
  }) async {
    if (sources.isEmpty) {
      return const BestServerChoice(index: 0, result: null, hasWorking: false);
    }
    var completed = 0;
    final results = await probeAll(
      sources,
      budget: budget,
      onResult: (_, _) {
        completed++;
        onProgress?.call(completed, sources.length);
      },
    );
    final index = pickBestIndex(
      sources,
      results,
      preferredIndex: preferredIndex,
    );
    final best = results[keyFor(sources[index])];
    return BestServerChoice(
      index: index,
      result: best,
      hasWorking: best?.health == ServerHealth.working,
    );
  }

  Future<ServerProbeResult> _probeInternal(StreamSource source) async {
    final kind = StreamSourceClassifier.kindOf(source);
    if (kind == StreamSourceKind.torrent) {
      return const ServerProbeResult(
        health: ServerHealth.unknown,
        reason: 'Torrent links are not pre-tested',
      );
    }
    if (kind == StreamSourceKind.embed || kind == StreamSourceKind.link) {
      return _probeEmbedOrLink(source);
    }
    return _probeDirect(source);
  }

  Future<ServerProbeResult> _probeEmbedOrLink(StreamSource source) async {
    final watch = Stopwatch()..start();
    final canUseWebPlayer = WebPlayerPolicy.canLoadUrl(source.url);
    ServerProbeResult webPlayerResult() => ServerProbeResult(
      health: ServerHealth.webPlayer,
      latencyMs: watch.elapsedMilliseconds,
      reason: 'May play in Web Player',
    );
    try {
      final resolved = await EmbedStreamResolver.instance
          .resolve(source)
          .timeout(embedTimeout);
      if (resolved == null) {
        if (canUseWebPlayer) return webPlayerResult();
        return ServerProbeResult(
          health: ServerHealth.notWorking,
          latencyMs: watch.elapsedMilliseconds,
          reason: 'No playable stream found',
        );
      }
      final direct = await _probeDirect(resolved);
      watch.stop();
      if (direct.isWorking) {
        return ServerProbeResult(
          health: ServerHealth.working,
          latencyMs: watch.elapsedMilliseconds,
          resolvedSource: resolved,
        );
      }
      if (canUseWebPlayer) return webPlayerResult();
      return ServerProbeResult(
        health: ServerHealth.notWorking,
        latencyMs: watch.elapsedMilliseconds,
        reason: direct.reason ?? 'Resolved link did not respond',
      );
    } on TimeoutException {
      return ServerProbeResult(
        health: ServerHealth.notWorking,
        latencyMs: watch.elapsedMilliseconds,
        reason: 'Timed out',
      );
    } catch (e) {
      return ServerProbeResult(
        health: ServerHealth.notWorking,
        latencyMs: watch.elapsedMilliseconds,
        reason: _shortError(e),
      );
    }
  }

  Future<ServerProbeResult> _probeDirect(StreamSource source) async {
    final rawUrl = source.url.trim();
    final lowerUrl = rawUrl.toLowerCase();
    final format = source.format.trim().toUpperCase();

    // Local files: only existence can be checked cheaply.
    if (!lowerUrl.startsWith('http://') && !lowerUrl.startsWith('https://')) {
      if (lowerUrl.startsWith('content://')) {
        final accessible = await LocalMediaService.instance.canOpenLocalUri(
          rawUrl,
        );
        return ServerProbeResult(
          health: accessible ? ServerHealth.working : ServerHealth.notWorking,
          reason: accessible ? null : 'File not accessible',
        );
      }
      try {
        final path = lowerUrl.startsWith('file:')
            ? Uri.parse(rawUrl).toFilePath()
            : rawUrl;
        final exists = File(path).existsSync();
        return ServerProbeResult(
          health: exists ? ServerHealth.working : ServerHealth.notWorking,
          reason: exists ? null : 'File not found',
        );
      } catch (_) {
        return const ServerProbeResult(
          health: ServerHealth.unknown,
          reason: 'Not pre-tested',
        );
      }
    }

    final watch = Stopwatch()..start();
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) {
      return const ServerProbeResult(
        health: ServerHealth.notWorking,
        reason: 'Invalid URL',
      );
    }

    final isHls =
        format == 'HLS' || format == 'M3U8' || lowerUrl.contains('.m3u8');
    final isDash =
        format == 'DASH' || format == 'MPD' || lowerUrl.contains('.mpd');

    if (isHls) {
      return _probeManifest(source, uri, watch, dash: false);
    }
    if (isDash) {
      return _probeManifest(source, uri, watch, dash: true);
    }
    return _probeMediaRange(source, uri, watch);
  }

  Future<ServerProbeResult> _probeManifest(
    StreamSource source,
    Uri uri,
    Stopwatch watch, {
    required bool dash,
  }) async {
    final headers = _probeHeaders(source.headers);
    try {
      final response = await _client
          .get(uri, headers: headers)
          .timeout(directTimeout);
      watch.stop();
      final status = response.statusCode;
      if (status < 200 || status >= 300) {
        return ServerProbeResult(
          health: ServerHealth.notWorking,
          latencyMs: watch.elapsedMilliseconds,
          reason: 'HTTP $status',
        );
      }
      final contentType = (response.headers['content-type'] ?? '')
          .toLowerCase();
      final body = response.body;
      final valid = dash
          ? (contentType.contains('dash+xml') || body.contains('<MPD'))
          : (contentType.contains('mpegurl') || body.contains('#EXTM3U'));
      if (!valid) {
        return ServerProbeResult(
          health: ServerHealth.notWorking,
          latencyMs: watch.elapsedMilliseconds,
          reason: dash
              ? 'Not a valid DASH manifest'
              : 'Not a valid HLS playlist',
        );
      }
      return ServerProbeResult(
        health: ServerHealth.working,
        latencyMs: watch.elapsedMilliseconds,
      );
    } on TimeoutException {
      return ServerProbeResult(
        health: ServerHealth.notWorking,
        latencyMs: watch.elapsedMilliseconds,
        reason: 'Timed out',
      );
    } catch (e) {
      return ServerProbeResult(
        health: ServerHealth.notWorking,
        latencyMs: watch.elapsedMilliseconds,
        reason: _shortError(e),
      );
    }
  }

  Future<ServerProbeResult> _probeMediaRange(
    StreamSource source,
    Uri uri,
    Stopwatch watch,
  ) async {
    final baseHeaders = _probeHeaders(source.headers);
    var ranged = true;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final headers = Map<String, String>.of(baseHeaders);
        if (ranged) headers['Range'] = 'bytes=0-2047';
        final request = http.Request('GET', uri)
          ..headers.addAll(headers)
          ..followRedirects = true
          ..maxRedirects = 5;
        final streamed = await _client.send(request).timeout(directTimeout);
        final status = streamed.statusCode;
        final contentType = (streamed.headers['content-type'] ?? '')
            .toLowerCase();
        // Always cancel/ignore the body: a range request proves the server is
        // serving bytes; downloading the whole file during a probe is wasteful.
        await streamed.stream.listen((_) {}, onError: (_) {}).cancel();

        if (ranged &&
            (status == 400 ||
                status == 405 ||
                status == 416 ||
                status == 501)) {
          ranged = false;
          continue;
        }
        watch.stop();
        if (status < 200 || status >= 300) {
          return ServerProbeResult(
            health: ServerHealth.notWorking,
            latencyMs: watch.elapsedMilliseconds,
            reason: 'HTTP $status',
          );
        }
        final rejected =
            contentType.contains('text/html') ||
            contentType.contains('text/plain') ||
            contentType.contains('application/json') ||
            contentType.contains('text/xml') ||
            contentType.contains('application/xml');
        if (rejected) {
          return ServerProbeResult(
            health: ServerHealth.notWorking,
            latencyMs: watch.elapsedMilliseconds,
            reason: 'Web page, not a media stream',
          );
        }
        return ServerProbeResult(
          health: ServerHealth.working,
          latencyMs: watch.elapsedMilliseconds,
        );
      } on TimeoutException {
        return ServerProbeResult(
          health: ServerHealth.notWorking,
          latencyMs: watch.elapsedMilliseconds,
          reason: 'Timed out',
        );
      } catch (e) {
        watch.stop();
        return ServerProbeResult(
          health: ServerHealth.notWorking,
          latencyMs: watch.elapsedMilliseconds,
          reason: _shortError(e),
        );
      }
    }
    return ServerProbeResult(
      health: ServerHealth.notWorking,
      latencyMs: watch.elapsedMilliseconds,
      reason: 'Server rejected the probe',
    );
  }

  Map<String, String> _probeHeaders(Map<String, String> original) {
    final headers = <String, String>{};
    original.forEach((key, value) {
      final lower = key.toLowerCase();
      if (lower == 'host' ||
          lower == 'content-length' ||
          lower == 'connection' ||
          lower == 'transfer-encoding' ||
          lower == 'range') {
        return;
      }
      headers[key] = value;
    });
    if (!headers.keys.any((k) => k.toLowerCase() == 'user-agent')) {
      headers['User-Agent'] = _defaultUserAgent;
    }
    if (!headers.keys.any((k) => k.toLowerCase() == 'accept')) {
      headers['Accept'] = '*/*';
    }
    return headers;
  }

  static String _shortError(Object error) {
    var message = error.toString().replaceFirst('Exception: ', '');
    if (message.length > 60) message = '${message.substring(0, 60)}…';
    return message;
  }
}
