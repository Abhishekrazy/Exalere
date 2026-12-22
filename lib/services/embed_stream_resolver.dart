import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;

import '../models/stream_source.dart';
import 'extractors/stream_extractors.dart';
import 'stream_source_classifier.dart';

/// A URL waiting to be fetched while resolving an embed/landing page.
class _PendingHop {
  const _PendingHop(this.url, this.depth, this.headers);

  final String url;
  final int depth;
  final Map<String, String> headers;
}

/// Resolves provider links that are web-player / embed pages into direct media
/// streams that the native player can open.
///
/// Many add-ons hand back an HTML page (an iframe player, a landing page with a
/// `file:` config, or a JSON endpoint that points at the real playlist) instead
/// of a playable container. The player previously rejected every such URL with
/// "web embed cannot be decoded". This resolver follows those links for a small
/// bounded number of hops, extracts direct media/HLS/DASH URLs from HTML, JSON,
/// inline scripts and common `data-*` attributes, and preserves the provider's
/// request headers (plus a page Referer) for the final media request.
class EmbedStreamResolver {
  EmbedStreamResolver({
    http.Client? client,
    this.maxHops = 5,
    this.perHopTimeout = const Duration(seconds: 8),
    this.totalBudget = const Duration(seconds: 14),
  }) : _client = client ?? http.Client();

  /// Shared instance used by the player. Tests construct their own resolver
  /// with a [MockClient] instead of touching this singleton.
  static final EmbedStreamResolver instance = EmbedStreamResolver();

  http.Client _client;

  @visibleForTesting
  set client(http.Client value) => _client = value;

  final int maxHops;
  final Duration perHopTimeout;
  final Duration totalBudget;

  static const String _defaultUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';

  /// Resolves [source] to a direct playable [StreamSource], or returns null when
  /// no playable stream could be extracted within the hop/time budget.
  Future<StreamSource?> resolve(StreamSource source) async {
    final kind = StreamSourceClassifier.kindOf(source);
    if (kind == StreamSourceKind.torrent) return null;
    if (kind == StreamSourceKind.direct) return source;

    final startUrl = source.url.trim();
    if (!isSafePublicHttpUrl(startUrl)) return null;
    if (!startUrl.startsWith('http://') && !startUrl.startsWith('https://')) {
      return null;
    }

    final watch = Stopwatch()..start();
    final visited = <String>{};
    final queue = <_PendingHop>[
      _PendingHop(startUrl, 0, _headersFor(source.headers, referer: null)),
    ];

    while (queue.isNotEmpty) {
      if (watch.elapsed >= totalBudget) break;
      final hop = queue.removeAt(0);
      if (hop.depth > maxHops) continue;
      if (!visited.add(hop.url)) continue;

      final remaining = totalBudget - watch.elapsed;
      if (remaining <= Duration.zero) break;
      final timeout = remaining < perHopTimeout ? remaining : perHopTimeout;

      try {
        final request = http.Request('GET', Uri.parse(hop.url))
          ..headers.addAll(hop.headers)
          ..followRedirects = true
          ..maxRedirects = 5;
        final streamed = await _client.send(request).timeout(timeout);
        final contentType = (streamed.headers['content-type'] ?? '')
            .toLowerCase();
        if (streamed.statusCode < 200 || streamed.statusCode >= 300) {
          await streamed.stream.listen((_) {}, onError: (_) {}).cancel();
          debugPrint(
            '[EmbedStreamResolver] HTTP ${streamed.statusCode} for ${hop.url}',
          );
          continue;
        }

        final finalUrl = hop.url;
        final looksHtml =
            contentType.contains('text/html') ||
            contentType.contains('application/xhtml');

        if (!looksHtml && _looksLikeMediaResponse(finalUrl, contentType)) {
          // Do not buffer a video body just to learn that it is a video. Cancel
          // the stream and hand the URL straight to the player.
          await streamed.stream.listen((_) {}, onError: (_) {}).cancel();
          return _resolved(
            source,
            finalUrl,
            headers: _headersFor(source.headers, referer: hop.url),
            contentType: contentType,
          );
        }

        // Keep memory bounded: player pages are small; huge binaries that are
        // not declared as video are unlikely to be scripts we can parse.
        final declaredLength = streamed.contentLength;
        if (declaredLength != null && declaredLength > 2 * 1024 * 1024) {
          await streamed.stream.listen((_) {}, onError: (_) {}).cancel();
          continue;
        }
        final response = await http.Response.fromStream(
          streamed,
        ).timeout(timeout);
        final bytes = response.bodyBytes;
        if (bytes.length > 2 * 1024 * 1024) continue;
        final body = _decodeBody(bytes);
        final trimmed = body.trimLeft();
        if (trimmed.startsWith('#EXTM3U')) {
          return _resolved(
            source,
            finalUrl,
            headers: _headersFor(source.headers, referer: hop.url),
            contentType: 'application/vnd.apple.mpegurl',
          );
        }
        if (trimmed.startsWith('<?xml') || trimmed.startsWith('<MPD')) {
          if (trimmed.contains('<MPD')) {
            return _resolved(
              source,
              finalUrl,
              headers: _headersFor(source.headers, referer: hop.url),
              contentType: 'application/dash+xml',
            );
          }
        }

        final candidates = extractCandidateUrls(body, finalUrl);
        for (final candidate in candidates) {
          if (visited.contains(candidate)) continue;
          if (!isSafePublicHttpUrl(candidate)) continue;
          final nextHeaders = _headersFor(source.headers, referer: finalUrl);
          if (StreamSourceClassifier.isDirectMediaUrl(candidate)) {
            return _resolved(
              source,
              candidate,
              headers: nextHeaders,
              contentType: _contentTypeForUrl(candidate),
            );
          }
          if (hop.depth + 1 <= maxHops) {
            queue.add(_PendingHop(candidate, hop.depth + 1, nextHeaders));
          }
        }
      } on TimeoutException {
        debugPrint('[EmbedStreamResolver] Timed out fetching ${hop.url}');
      } catch (e) {
        debugPrint('[EmbedStreamResolver] Failed fetching ${hop.url}: $e');
      }
    }
    return null;
  }

  StreamSource _resolved(
    StreamSource original,
    String url, {
    required Map<String, String> headers,
    String? contentType,
  }) {
    final format = formatFromUrlOrContentType(url, contentType);
    final originalKind = StreamSourceClassifier.kindOf(original);
    final serverName = original.server?.trim().isNotEmpty == true
        ? original.server!.trim()
        : original.effectiveProviderName;
    return original.copyWith(
      url: url,
      format: format,
      headers: headers,
      server: serverName,
      quality: original.quality.trim().isNotEmpty
          ? original.quality
          : (originalKind == StreamSourceKind.embed
                ? 'Auto'
                : original.quality),
    );
  }

  Map<String, String> _headersFor(
    Map<String, String> original, {
    required String? referer,
  }) {
    final headers = <String, String>{};
    original.forEach((key, value) {
      final lower = key.toLowerCase();
      // Never forward hop-by-hop / host headers from a provider.
      if (lower == 'host' ||
          lower == 'content-length' ||
          lower == 'connection' ||
          lower == 'transfer-encoding') {
        return;
      }
      headers[key] = value;
    });
    final hasUserAgent = headers.keys.any(
      (k) => k.toLowerCase() == 'user-agent',
    );
    if (!hasUserAgent) headers['User-Agent'] = _defaultUserAgent;
    final hasAccept = headers.keys.any((k) => k.toLowerCase() == 'accept');
    if (!hasAccept) {
      headers['Accept'] =
          'text/html,application/xhtml+xml,application/json;q=0.9,*/*;q=0.8';
    }
    if (referer != null && referer.isNotEmpty) {
      headers['Referer'] = referer;
      final origin = Uri.tryParse(referer)?.origin;
      if (origin != null &&
          origin.isNotEmpty &&
          !headers.keys.any((k) => k.toLowerCase() == 'origin')) {
        headers['Origin'] = origin;
      }
    }
    return headers;
  }

  static String _decodeBody(List<int> bytes) {
    try {
      return utf8.decode(bytes, allowMalformed: true);
    } catch (_) {
      return String.fromCharCodes(bytes);
    }
  }

  static bool _looksLikeMediaResponse(String url, String contentType) {
    if (contentType.startsWith('video/') ||
        contentType.startsWith('audio/') ||
        contentType.contains('mpegurl') ||
        contentType.contains('dash+xml') ||
        contentType.contains('octet-stream')) {
      return true;
    }
    return StreamSourceClassifier.isDirectMediaUrl(url);
  }

  static String _contentTypeForUrl(String url) {
    final lower = url.toLowerCase();
    if (lower.contains('.m3u8')) return 'application/vnd.apple.mpegurl';
    if (lower.contains('.mpd')) return 'application/dash+xml';
    if (lower.contains('.mp4') || lower.contains('.m4v')) return 'video/mp4';
    if (lower.contains('.mkv')) return 'video/x-matroska';
    if (lower.contains('.webm')) return 'video/webm';
    return 'video/mp4';
  }

  /// Best format label for a resolved [url] and optional [contentType].
  static String formatFromUrlOrContentType(String url, String? contentType) {
    final lowerUrl = url.toLowerCase();
    final lowerType = (contentType ?? '').toLowerCase();
    if (lowerUrl.contains('.m3u8') ||
        lowerUrl.contains('/hls/') ||
        lowerType.contains('mpegurl')) {
      return 'HLS';
    }
    if (lowerUrl.contains('.mpd') || lowerType.contains('dash+xml')) {
      return 'DASH';
    }
    if (lowerUrl.contains('.webm') || lowerType.contains('webm')) {
      return 'WEBM';
    }
    if (lowerUrl.contains('.mkv') || lowerType.contains('matroska')) {
      return 'MKV';
    }
    if (lowerUrl.contains('.mp4') ||
        lowerUrl.contains('.m4v') ||
        lowerType.contains('mp4')) {
      return 'MP4';
    }
    return 'MP4';
  }

  /// Whether [raw] is an HTTP(S) URL pointing at a public host.
  ///
  /// Following links from third-party player pages must not let a crafted page
  /// make the app probe localhost or private-network services.
  static bool isSafePublicHttpUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return false;
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    if (host.isEmpty) return false;
    if (host == 'localhost' ||
        host.endsWith('.localhost') ||
        host.endsWith('.local') ||
        host == '0.0.0.0' ||
        host == '::1' ||
        host == '[::1]') {
      return false;
    }
    if (host.startsWith('127.') ||
        host.startsWith('10.') ||
        host.startsWith('192.168.') ||
        host.startsWith('169.254.')) {
      return false;
    }
    if (host.contains(':') &&
        (host.startsWith('fc') ||
            host.startsWith('fd') ||
            host.startsWith('fe80:'))) {
      return false;
    }
    final private172 = RegExp(r'^172\.(\d+)\.').firstMatch(host);
    if (private172 != null) {
      final second = int.tryParse(private172.group(1)!);
      if (second != null && second >= 16 && second <= 31) return false;
    }
    return true;
  }

  /// Extracts candidate URLs (direct media first, then player/API pages) from
  /// an HTML or JSON page body. Pure and synchronous so it is directly testable.
  static List<String> extractCandidateUrls(String body, String pageUrl) {
    if (body.trim().isEmpty) return const [];
    final out = <String>[];
    final seen = <String>{};

    void add(String? raw) {
      if (raw == null) return;
      var value = raw.trim();
      if (value.isEmpty) return;
      value = value
          .replaceAll(r'\/', '/')
          .replaceAll(r'\u0026', '&')
          .replaceAll(r'\u002F', '/')
          .replaceAll(r'\u002f', '/');
      // Unescape the HTML entities most common inside inline script strings.
      value = value
          .replaceAll('&amp;', '&')
          .replaceAll('&#38;', '&')
          .replaceAll('&#x26;', '&')
          .replaceAll('&quot;', '"')
          .replaceAll('&#39;', "'")
          .replaceAll('&lt;', '<')
          .replaceAll('&gt;', '>');
      if (value.length < 2) return;
      final lower = value.toLowerCase();
      if (lower.startsWith('javascript:') ||
          lower.startsWith('data:') ||
          lower.startsWith('blob:') ||
          lower.startsWith('about:') ||
          lower.startsWith('mailto:') ||
          lower.startsWith('tel:')) {
        return;
      }
      if (value.startsWith('//')) value = 'https:$value';
      Uri? resolved;
      try {
        final uri = Uri.parse(value);
        if (!uri.hasScheme &&
            !value.startsWith('/') &&
            !value.startsWith('./') &&
            !value.startsWith('../')) {
          // Bare relative path like `player.html` resolves against page dir.
          resolved = Uri.parse(pageUrl).resolveUri(uri);
        } else {
          resolved = uri.hasScheme ? uri : Uri.parse(pageUrl).resolveUri(uri);
        }
      } catch (_) {
        return;
      }
      if (resolved.scheme != 'http' && resolved.scheme != 'https') return;
      final url = resolved.toString();
      final path = resolved.path.toLowerCase();
      if (RegExp(
        r'\.(?:css|js|mjs|png|jpe?g|gif|svg|webp|ico|woff2?|ttf|eot|map)(?:$|\?)',
      ).hasMatch('$path${resolved.hasQuery ? '?${resolved.query}' : ''}')) {
        return;
      }
      if (url == pageUrl) return;
      if (!isSafePublicHttpUrl(url)) return;
      if (seen.add(url)) out.add(url);
    }

    final normalized = body
        .replaceAll(r'\/', '/')
        .replaceAll(r'\u0026', '&')
        .replaceAll(r'\u002F', '/')
        .replaceAll(r'\u002f', '/');

    // 1. Direct media URLs anywhere in the page or its inline scripts.
    for (final url in StreamExtractors.findMediaUrls(normalized)) {
      add(url);
      if (out.length >= 12) break;
    }

    // 2. HTML player attributes and meta refresh.
    try {
      final document = html_parser.parse(normalized);
      for (final element in document.querySelectorAll(
        'iframe, frame, video, source, embed, object',
      )) {
        add(element.attributes['src']);
        add(element.attributes['data-src']);
        add(element.attributes['data-url']);
        add(element.attributes['data-file']);
        add(element.attributes['data']);
      }
      for (final meta in document.querySelectorAll('meta')) {
        if ((meta.attributes['http-equiv'] ?? '').toLowerCase() != 'refresh') {
          continue;
        }
        final content = meta.attributes['content'] ?? '';
        final match = RegExp(
          r'url\s*=\s*([^;]+)',
          caseSensitive: false,
        ).firstMatch(content);
        add(match?.group(1)?.replaceAll(RegExp(r'''^["']|["']$'''), ''));
      }
    } catch (_) {
      // Malformed HTML: regex fallbacks below still apply.
    }

    // 3. data-* endpoints used by embed players (including VidSrc's data-api).
    final attrPattern = RegExp(
      r'''data-(?:api|src|url|file|video|stream|player)\s*=\s*["']([^"']+)["']''',
      caseSensitive: false,
    );
    for (final match in attrPattern.allMatches(normalized)) {
      add(match.group(1));
      if (out.length >= 20) break;
    }

    // 4. url-like keys in inline JSON / JS config objects.
    final keyPattern = RegExp(
      r'''(?:file|src|url|stream|stream_url|streamUrl|playUrl|play_url|hls|hlsUrl|hls_url|m3u8|videoUrl|video_url|source|sourceUrl|link|embedUrl|playerUrl|fileUrl|file_url)["']?\s*[:=]\s*["']([^"']+)["']''',
      caseSensitive: false,
    );
    for (final match in keyPattern.allMatches(normalized)) {
      add(match.group(1));
      if (out.length >= 28) break;
    }

    // 5. JS location redirects.
    final locationPattern = RegExp(
      r'''(?:location(?:\.href)?|location\.replace|location\.assign)\s*(?:=|\()\s*["']([^"']+)["']''',
      caseSensitive: false,
    );
    for (final match in locationPattern.allMatches(normalized)) {
      add(match.group(1));
      if (out.length >= 32) break;
    }

    // 6. Base64-wrapped URLs inside atob() calls.
    final base64Pattern = RegExp(
      r'''atob\(\s*["']([A-Za-z0-9+/=]+)["']\s*\)''',
    );
    for (final match in base64Pattern.allMatches(normalized)) {
      final decoded = decodeBase64Url(match.group(1)!);
      if (decoded != null) add(decoded);
      if (out.length >= 36) break;
    }

    return out;
  }

  /// Decodes a base64 string that represents a URL, or returns null.
  static String? decodeBase64Url(String value) {
    try {
      var padded = value.trim();
      while (padded.length % 4 != 0) {
        padded += '=';
      }
      final decoded = utf8.decode(base64.decode(padded));
      final lower = decoded.trim().toLowerCase();
      if (lower.startsWith('http://') ||
          lower.startsWith('https://') ||
          lower.startsWith('//')) {
        return decoded.trim();
      }
    } catch (_) {}
    return null;
  }
}
