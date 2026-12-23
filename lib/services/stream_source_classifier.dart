import '../models/stream_source.dart';

/// How a stream source has to be opened.
enum StreamSourceKind {
  /// A file/manifest libmpv can open directly (MP4, HLS, DASH, MKV…).
  direct,

  /// A BitTorrent magnet handled by the in-app torrent engine.
  torrent,

  /// A web player / embed page that has to be resolved before playback.
  embed,

  /// An HTTP link with no recognisable media format. The player probes and
  /// resolves it before giving up, because many CDNs serve streams from
  /// extension-less endpoints.
  link,
}

/// Pure URL/format classification shared by the player, server picker and
/// embed resolver.
class StreamSourceClassifier {
  const StreamSourceClassifier._();

  static final RegExp _mediaExtension = RegExp(
    r'\.(?:m3u8|mpd|mp4|mkv|webm|mov|m4v|avi|ts|flv)(?:$|[?#&])',
    caseSensitive: false,
  );

  static bool isMagnet(String rawUrl) =>
      rawUrl.trim().toLowerCase().startsWith('magnet:');

  /// Whether [rawUrl] is a local file or an HTTP(S) URL that clearly names a
  /// media container/manifest.
  static bool isDirectMediaUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return false;
    final lower = trimmed.toLowerCase();

    if (lower.startsWith('file:') ||
        lower.startsWith('content://') ||
        trimmed.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:[/\\]').hasMatch(trimmed)) {
      return true;
    }
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      return false;
    }
    if (lower.startsWith('magnet:')) return false;

    if (_mediaExtension.hasMatch(lower)) {
      // A web player route may end in .mp4 but still be an HTML embed; known
      // embed hosts/paths always win.
      return !isEmbedPageUrl(trimmed);
    }
    return false;
  }

  /// Known web-player / embed routes that must never be sent to libmpv as-is.
  static bool isEmbedPageUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return false;
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    final path = uri.path.toLowerCase();
    if (path.contains('/embed/') || path.contains('/embed.')) return true;
    if (host.contains('vidsrc') ||
        host == 'youtube.com' ||
        host == 'youtu.be' ||
        host.contains('9anime') ||
        host.contains('megaplay') ||
        host.contains('zypter')) {
      return true;
    }
    if (host.contains('hubcloud') || host.contains('hubdrive')) return true;
    if (path.endsWith('/e/') || path.contains('/player/')) {
      // Player routes are web documents even when the host is not on the list.
      return !_mediaExtension.hasMatch(path);
    }
    return false;
  }

  static StreamSourceKind kindOf(StreamSource source) =>
      kindOfUrl(source.url, format: source.format);

  static StreamSourceKind kindOfUrl(String rawUrl, {String? format}) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return StreamSourceKind.link;
    final lowerUrl = trimmed.toLowerCase();
    final lowerFormat = (format ?? '').trim().toLowerCase();

    if (isMagnet(trimmed) ||
        lowerFormat.contains('torrent') ||
        lowerFormat.contains('magnet')) {
      return StreamSourceKind.torrent;
    }
    if (lowerFormat.contains('embed') ||
        lowerFormat.contains('web player') ||
        lowerFormat.contains('webview') ||
        isEmbedPageUrl(trimmed)) {
      return StreamSourceKind.embed;
    }
    if (isDirectMediaUrl(trimmed)) {
      return StreamSourceKind.direct;
    }
    if (lowerUrl.startsWith('http://') || lowerUrl.startsWith('https://')) {
      // Extension-less CDN endpoints rely on the provider's format label.
      if (lowerFormat == 'hls' ||
          lowerFormat == 'm3u8' ||
          lowerFormat == 'dash' ||
          lowerFormat == 'mp4' ||
          lowerFormat == 'mkv' ||
          lowerFormat == 'webm' ||
          lowerFormat == 'mov') {
        return StreamSourceKind.direct;
      }
      return StreamSourceKind.link;
    }
    return StreamSourceKind.link;
  }

  static String label(StreamSourceKind kind) {
    switch (kind) {
      case StreamSourceKind.direct:
        return 'Direct';
      case StreamSourceKind.torrent:
        return 'Torrent';
      case StreamSourceKind.embed:
        return 'Web player';
      case StreamSourceKind.link:
        return 'Link';
    }
  }
}
