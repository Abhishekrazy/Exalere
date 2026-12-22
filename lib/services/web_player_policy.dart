import '../models/stream_source.dart';
import 'embed_stream_resolver.dart';
import 'stream_source_classifier.dart';

/// Policy for deciding when a source should be handed to the embedded web
/// player, plus the script used to pause HTML media on focus loss.
class WebPlayerPolicy {
  const WebPlayerPolicy._();

  /// Only public HTTP(S) URLs may be loaded in the web view. Reuses the same
  /// SSRF guard as [EmbedStreamResolver] so a crafted provider link cannot
  /// point the embedded browser at localhost or the LAN.
  static bool canLoadUrl(String rawUrl) =>
      EmbedStreamResolver.isSafePublicHttpUrl(rawUrl);

  /// Whether [source] should open in the in-app web player when direct
  /// extraction does not produce a native-playable stream.
  static bool shouldOpenInWebPlayer(StreamSource source) {
    final kind = StreamSourceClassifier.kindOf(source);
    if (kind != StreamSourceKind.embed && kind != StreamSourceKind.link) {
      return false;
    }
    return canLoadUrl(source.url);
  }

  /// Whether the embedded web view may navigate to [url].
  ///
  /// Main-frame navigation is limited to safe public HTTP(S) pages (plus an
  /// explicit blank document). Subframes may additionally use `about`, `data`
  /// and `blob` documents, which JavaScript players commonly rely on, but
  /// `javascript:` URLs are never allowed to replace a document.
  static bool isAllowedNavigation({
    required String url,
    required bool isMainFrame,
  }) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') return canLoadUrl(url);
    if (scheme == 'javascript') return false;
    if (isMainFrame) {
      return scheme == 'about' && url.trim().toLowerCase() == 'about:blank';
    }
    return scheme == 'about' || scheme == 'data' || scheme == 'blob';
  }

  /// Whether a network request made by the web view (including subframes,
  /// scripts and XHR/fetch) is allowed to target [url].
  static bool isAllowedNetworkRequest(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return false;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'http' || scheme == 'https') return canLoadUrl(url);
    // Non-HTTP schemes are not native network requests; navigation policy
    // handles them separately.
    return scheme == 'data' || scheme == 'blob' || scheme == 'about';
  }

  /// Pauses every HTML video/audio element in this document and in
  /// same-origin child frames. Cross-origin frames are handled separately by
  /// pausing the platform web view itself.
  static const String pauseMediaScript = r'''
(function () {
  function pauseDocument(doc) {
    try {
      doc.querySelectorAll('video,audio').forEach(function (media) {
        try { media.pause(); } catch (e) {}
      });
      doc.querySelectorAll('iframe').forEach(function (frame) {
        try {
          if (frame.contentDocument) pauseDocument(frame.contentDocument);
        } catch (e) {}
      });
    } catch (e) {}
  }
  pauseDocument(document);
})();
''';
}
