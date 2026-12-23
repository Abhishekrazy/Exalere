// GENERATED FILE - DO NOT EDIT BY HAND.
//
// Regenerate from https://github.com/mesamirh/MovieBox-TUI:
//   dart run tool/update_moviebox_api.dart
//
// Upstream source: bef419948018800e01ae7e09452185247f31ad3e

/// Pinned MovieBox visitor API defaults extracted from
/// https://github.com/mesamirh/MovieBox-TUI
class MovieBoxUpstreamDefaults {
  MovieBoxUpstreamDefaults._();

  static const String sourceRef = 'bef419948018800e01ae7e09452185247f31ad3e';

  static const List<String> hostPool = [
    'https://api6.aoneroom.com',
    'https://api5.aoneroom.com',
    'https://api4.aoneroom.com',
    'https://api4sg.aoneroom.com',
    'https://api3.aoneroom.com',
    'https://api6sg.aoneroom.com',
    'https://api.inmoviebox.com',
  ];

  static const List<int> retryStatusCodes = [406, 407, 429, 500, 502, 503, 504];

  /// Base64 of the raw HMAC-MD5 key bytes.
  static const String secretKey = '76iRl07s0xSN9jqmEWAt79EBJZulIQIsV64FZr2O';

  static const String packageName = 'com.community.oneroom';
  static const String versionName = '4.0.01.0813.03';
  static const String spCode = '40401';

  static const List<int> versionCodes = [
    50020117,
    50020118,
    50020119,
    50020120,
    50020121,
  ];

  /// Certificate SHA-256 mixed into the dynamic `x-client-build` tag.
  static const String certSha256 =
      '03d4b741632d136bc23e2de4c6adcdb7712f1980b619c183221801730bbd0410';
  static const String buildTagSalt = 'oneroom';

  /// Referer sent with play-info DASH manifests (never with CDN files).
  static const String streamReferer = 'https://sportslive.wine';
}
