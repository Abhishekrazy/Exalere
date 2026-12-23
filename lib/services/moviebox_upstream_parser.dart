import 'dart:convert';

/// Extracts the MovieBox API identity (host rotation, request signing material
/// and Android client identity) from upstream MovieBox-TUI Rust sources.
///
/// Kept dependency-free so both the runtime config sync and
/// `tool/update_moviebox_api.dart` can share the exact same parsing rules.
class MovieBoxUpstreamParser {
  MovieBoxUpstreamParser._();

  static const String upstreamRepo = 'mesamirh/MovieBox-TUI';

  /// Files that define the API contract consumed by Exalere.
  static const String clientFile = 'src/providers/moviebox/client.rs';
  static const String cryptoFile = 'src/providers/moviebox/crypto.rs';
  static const String providerFile = 'src/providers/moviebox/mod.rs';

  /// Parses `const HOST_POOL: &[&str] = &[ "https://...", ... ];`.
  static List<String> parseHostPool(String source) {
    final match = RegExp(
      r'const\s+HOST_POOL\s*:\s*&\[&str\]\s*=\s*&\[([\s\S]*?)\];',
    ).firstMatch(source);
    if (match == null) return const [];

    final hosts = <String>[];
    for (final url in RegExp(r'"([^"]+)"').allMatches(match.group(1)!)) {
      final value = url.group(1)!.trim();
      if (value.startsWith('https://') && !hosts.contains(value)) {
        hosts.add(value);
      }
    }
    return hosts;
  }

  /// Parses `const RETRY_STATUS_CODES: &[u16] = &[406, 407, ...];`.
  static List<int> parseRetryStatusCodes(String source) {
    final match = RegExp(
      r'const\s+RETRY_STATUS_CODES\s*:\s*&\[u16\]\s*=\s*&\[([\s\S]*?)\];',
    ).firstMatch(source);
    if (match == null) return const [];
    return _positiveInts(
      match.group(1)!,
    ).where((code) => code >= 400 && code <= 599).toList();
  }

  /// Parses the HMAC key from either the current `DEFAULT_SECRET_BYTES: &[u8]`
  /// byte string or the legacy `SECRET_KEY_DEFAULT: &str` base64 literal.
  ///
  /// Returns base64 of the raw key bytes (the representation stored in
  /// SharedPreferences and decoded by [MovieBoxCrypto]).
  static String? parseSecretKey(String source) {
    final legacy = RegExp(
      r'const\s+SECRET_KEY_DEFAULT\s*:\s*&str\s*=\s*"([^"]+)";',
    ).firstMatch(source);
    if (legacy != null) {
      final secret = legacy.group(1)!.trim();
      if (secret.length >= 16) {
        try {
          if (base64Decode(base64.normalize(secret)).length >= 16) {
            return secret;
          }
        } catch (_) {}
      }
    }

    final bytesMatch = RegExp(
      r'const\s+DEFAULT_SECRET_BYTES\s*:\s*&\[u8\]\s*=\s*b"([^"]+)";',
    ).firstMatch(source);
    if (bytesMatch == null) return null;

    final raw = bytesMatch.group(1)!;
    final bytes = <int>[];
    for (var i = 0; i < raw.length; i++) {
      if (raw[i] == '\\' && i + 3 < raw.length && raw[i + 1] == 'x') {
        final value = int.tryParse(raw.substring(i + 2, i + 4), radix: 16);
        if (value != null) {
          bytes.add(value);
          i += 3;
          continue;
        }
      }
      if (raw[i] == '\\' && i + 1 < raw.length) {
        final escaped = raw[i + 1];
        bytes.add(switch (escaped) {
          'n' => 0x0A,
          'r' => 0x0D,
          't' => 0x09,
          '0' => 0x00,
          _ => escaped.codeUnitAt(0),
        });
        i++;
        continue;
      }
      bytes.add(raw.codeUnitAt(i));
    }
    if (bytes.length < 16) return null;
    return base64Encode(bytes);
  }

  /// Parses the client identity embedded in `generate_client_info_and_ua` and
  /// its local `version_codes` array.
  static Map<String, dynamic> parseClientInfo(String source) {
    final result = <String, dynamic>{};

    final packageMatch = RegExp(
      r'"package_name"\s*:\s*"([^"]+)"',
    ).firstMatch(source);
    if (packageMatch != null) {
      result['packageName'] = packageMatch.group(1);
    }

    final versionMatch = RegExp(
      r'"version_name"\s*:\s*"([^"]+)"',
    ).firstMatch(source);
    if (versionMatch != null) {
      result['versionName'] = versionMatch.group(1);
    }

    final spMatch = RegExp(r'"sp_code"\s*:\s*"([^"]+)"').firstMatch(source);
    if (spMatch != null) result['spCode'] = spMatch.group(1);

    final codesMatch = RegExp(
      r'version_codes\s*=\s*\[([\s\S]*?)\];',
    ).firstMatch(source);
    if (codesMatch != null) {
      final codes = _positiveInts(codesMatch.group(1)!).toList();
      if (codes.isNotEmpty) result['versionCodes'] = codes;
    }

    return result;
  }

  /// Parses the certificate fingerprint used by the `x-client-build` tag.
  static String? parseCertSha256(String source) {
    return RegExp(
      r'const\s+STOCK_CERT_SHA256\s*:\s*&str\s*=\s*"([0-9a-fA-F]{64})"',
    ).firstMatch(source)?.group(1)?.toLowerCase();
  }

  /// Parses the salt mixed into the `x-client-build` tag.
  static String? parseBuildTagSalt(String source) {
    return RegExp(
      r'const\s+BUILD_TAG_SALT\s*:\s*&str\s*=\s*"([^"]+)"',
    ).firstMatch(source)?.group(1);
  }

  /// Parses the stream CDN referer from `pub const STREAM_REFERER`.
  static String? parseStreamReferer(String source) {
    return RegExp(
      r'pub\s+const\s+STREAM_REFERER\s*:\s*&str\s*=\s*"([^"]+)"',
    ).firstMatch(source)?.group(1);
  }

  /// Lists every `/wefeed-mobile-bff/...` endpoint template found in upstream
  /// source. Used by the updater CLI to report endpoint drift.
  static List<String> parseEndpointPaths(String source) {
    final paths = <String>{};
    for (final match in RegExp(
      r'["`](/wefeed-mobile-bff/[^"`\s?]+)',
    ).allMatches(source)) {
      paths.add(match.group(1)!);
    }
    return paths.toList()..sort();
  }

  static Iterable<int> _positiveInts(String input) sync* {
    for (final match in RegExp(r'\b\d+\b').allMatches(input)) {
      final value = int.tryParse(match.group(0)!);
      if (value != null && value > 0) yield value;
    }
  }
}
