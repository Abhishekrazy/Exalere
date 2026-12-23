import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'moviebox_upstream_defaults.g.dart';
import 'moviebox_upstream_parser.dart';

class MovieBoxConfig {
  final List<String> hostPool;
  final String secretKey;
  final String packageName;
  final String versionName;
  final String spCode;
  final List<int> versionCodes;
  final String certSha256;
  final String buildTagSalt;
  final String streamReferer;
  final List<int> retryStatusCodes;
  final int lastSyncTimestamp;
  final String lastSyncStatus;

  const MovieBoxConfig({
    required this.hostPool,
    required this.secretKey,
    required this.packageName,
    required this.versionName,
    required this.spCode,
    required this.versionCodes,
    this.certSha256 = MovieBoxUpstreamDefaults.certSha256,
    this.buildTagSalt = MovieBoxUpstreamDefaults.buildTagSalt,
    this.streamReferer = MovieBoxUpstreamDefaults.streamReferer,
    this.retryStatusCodes = MovieBoxUpstreamDefaults.retryStatusCodes,
    required this.lastSyncTimestamp,
    required this.lastSyncStatus,
  });

  Map<String, dynamic> toJson() => {
    'hostPool': hostPool,
    'secretKey': secretKey,
    'packageName': packageName,
    'versionName': versionName,
    'spCode': spCode,
    'versionCodes': versionCodes,
    'certSha256': certSha256,
    'buildTagSalt': buildTagSalt,
    'streamReferer': streamReferer,
    'retryStatusCodes': retryStatusCodes,
    'lastSyncTimestamp': lastSyncTimestamp,
    'lastSyncStatus': lastSyncStatus,
  };

  factory MovieBoxConfig.fromJson(Map<String, dynamic> json) {
    List<String> hosts =
        (json['hostPool'] as List<dynamic>?)
            ?.map((e) => e.toString().trim())
            .where((s) => s.startsWith('https://'))
            .toList() ??
        const [];
    if (hosts.isEmpty) hosts = MovieBoxConfigService.defaultHostPool;

    List<int> positiveInts(dynamic raw, List<int> fallback) {
      if (raw is! List) return fallback;
      final parsed = raw
          .map((e) => int.tryParse(e.toString()) ?? 0)
          .where((n) => n > 0)
          .toList();
      return parsed.isEmpty ? fallback : parsed;
    }

    List<int> errorStatuses(dynamic raw, List<int> fallback) {
      if (raw is! List) return fallback;
      final parsed = raw
          .map((e) => int.tryParse(e.toString()) ?? 0)
          .where((n) => n >= 400 && n <= 599)
          .toList();
      return parsed.isEmpty ? fallback : parsed;
    }

    final cert = json['certSha256']?.toString() ?? '';
    final salt = json['buildTagSalt']?.toString() ?? '';
    final referer = json['streamReferer']?.toString() ?? '';

    return MovieBoxConfig(
      hostPool: hosts,
      secretKey:
          json['secretKey']?.toString() ??
          MovieBoxConfigService.defaultSecretKey,
      packageName:
          json['packageName']?.toString() ??
          MovieBoxConfigService.defaultPackageName,
      versionName:
          json['versionName']?.toString() ??
          MovieBoxConfigService.defaultVersionName,
      spCode: json['spCode']?.toString() ?? MovieBoxConfigService.defaultSpCode,
      versionCodes: positiveInts(
        json['versionCodes'],
        MovieBoxConfigService.defaultVersionCodes,
      ),
      certSha256: RegExp(r'^[0-9a-f]{64}$').hasMatch(cert.toLowerCase())
          ? cert.toLowerCase()
          : MovieBoxUpstreamDefaults.certSha256,
      buildTagSalt: salt.isNotEmpty
          ? salt
          : MovieBoxUpstreamDefaults.buildTagSalt,
      streamReferer: referer.startsWith('https://')
          ? referer
          : MovieBoxUpstreamDefaults.streamReferer,
      retryStatusCodes: errorStatuses(
        json['retryStatusCodes'],
        MovieBoxUpstreamDefaults.retryStatusCodes,
      ),
      lastSyncTimestamp: (json['lastSyncTimestamp'] as num?)?.toInt() ?? 0,
      lastSyncStatus: json['lastSyncStatus']?.toString() ?? 'Uninitialized',
    );
  }

  MovieBoxConfig copyWith({
    List<String>? hostPool,
    String? secretKey,
    String? packageName,
    String? versionName,
    String? spCode,
    List<int>? versionCodes,
    String? certSha256,
    String? buildTagSalt,
    String? streamReferer,
    List<int>? retryStatusCodes,
    int? lastSyncTimestamp,
    String? lastSyncStatus,
  }) {
    return MovieBoxConfig(
      hostPool: hostPool ?? this.hostPool,
      secretKey: secretKey ?? this.secretKey,
      packageName: packageName ?? this.packageName,
      versionName: versionName ?? this.versionName,
      spCode: spCode ?? this.spCode,
      versionCodes: versionCodes ?? this.versionCodes,
      certSha256: certSha256 ?? this.certSha256,
      buildTagSalt: buildTagSalt ?? this.buildTagSalt,
      streamReferer: streamReferer ?? this.streamReferer,
      retryStatusCodes: retryStatusCodes ?? this.retryStatusCodes,
      lastSyncTimestamp: lastSyncTimestamp ?? this.lastSyncTimestamp,
      lastSyncStatus: lastSyncStatus ?? this.lastSyncStatus,
    );
  }
}

/// Service that dynamically syncs API endpoints and signing keys
/// directly from https://github.com/mesamirh/MovieBox-TUI.
class MovieBoxConfigService {
  static final MovieBoxConfigService _instance =
      MovieBoxConfigService._internal();
  factory MovieBoxConfigService() => _instance;

  static const String upstreamRepo = MovieBoxUpstreamParser.upstreamRepo;
  static const String upstreamBranch = 'main';
  static const String upstreamFallbackBranch = 'master';

  static const List<String> defaultHostPool = MovieBoxUpstreamDefaults.hostPool;
  static const String defaultSecretKey = MovieBoxUpstreamDefaults.secretKey;
  static const String defaultPackageName = MovieBoxUpstreamDefaults.packageName;
  static const String defaultVersionName = MovieBoxUpstreamDefaults.versionName;
  static const String defaultSpCode = MovieBoxUpstreamDefaults.spCode;
  static const List<int> defaultVersionCodes =
      MovieBoxUpstreamDefaults.versionCodes;
  static const String defaultCertSha256 = MovieBoxUpstreamDefaults.certSha256;
  static const String defaultBuildTagSalt =
      MovieBoxUpstreamDefaults.buildTagSalt;
  static const String defaultStreamReferer =
      MovieBoxUpstreamDefaults.streamReferer;
  static const List<int> defaultRetryStatusCodes =
      MovieBoxUpstreamDefaults.retryStatusCodes;

  static const String _prefKey = 'moviebox_upstream_config';

  final http.Client _client = http.Client();
  MovieBoxConfig _config = const MovieBoxConfig(
    hostPool: defaultHostPool,
    secretKey: defaultSecretKey,
    packageName: defaultPackageName,
    versionName: defaultVersionName,
    spCode: defaultSpCode,
    versionCodes: defaultVersionCodes,
    certSha256: defaultCertSha256,
    buildTagSalt: defaultBuildTagSalt,
    streamReferer: defaultStreamReferer,
    retryStatusCodes: defaultRetryStatusCodes,
    lastSyncTimestamp: 0,
    lastSyncStatus: 'Initialized with defaults',
  );

  bool _initialized = false;
  Completer<bool>? _syncCompleter;

  MovieBoxConfigService._internal();

  /// Test hook: replaces the network sync while keeping persistence and
  /// single-flight behavior intact.
  @visibleForTesting
  Future<bool> Function()? debugSyncOverride;

  @visibleForTesting
  void debugSetConfig(MovieBoxConfig config) {
    _config = config;
  }

  @visibleForTesting
  void debugReset() {
    debugSyncOverride = null;
    _initialized = false;
    _config = const MovieBoxConfig(
      hostPool: defaultHostPool,
      secretKey: defaultSecretKey,
      packageName: defaultPackageName,
      versionName: defaultVersionName,
      spCode: defaultSpCode,
      versionCodes: defaultVersionCodes,
      certSha256: defaultCertSha256,
      buildTagSalt: defaultBuildTagSalt,
      streamReferer: defaultStreamReferer,
      retryStatusCodes: defaultRetryStatusCodes,
      lastSyncTimestamp: 0,
      lastSyncStatus: 'Initialized with defaults',
    );
  }

  MovieBoxConfig get config => _config;
  List<String> get hostPool => _config.hostPool;
  String get secretKey => _config.secretKey;
  String get packageName => _config.packageName;
  String get versionName => _config.versionName;
  String get spCode => _config.spCode;
  List<int> get versionCodes => _config.versionCodes;
  String get certSha256 => _config.certSha256;
  String get buildTagSalt => _config.buildTagSalt;
  String get streamReferer => _config.streamReferer;
  List<int> get retryStatusCodes => _config.retryStatusCodes;
  int get lastSyncTimestamp => _config.lastSyncTimestamp;
  String get lastSyncStatus => _config.lastSyncStatus;

  /// Load persisted configuration from SharedPreferences and trigger background refresh if stale.
  Future<void> init() async {
    if (_initialized) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _config = MovieBoxConfig.fromJson(decoded);
          debugPrint(
            'MovieBoxConfigService loaded cached config: ${_config.hostPool.length} hosts',
          );
        }
      }
    } catch (e) {
      debugPrint('MovieBoxConfigService init cache load error: $e');
    }

    _initialized = true;

    // Check if background sync is needed (e.g. older than 4 hours or never synced)
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final fourHoursMs = 4 * 60 * 60 * 1000;
    if (nowMs - _config.lastSyncTimestamp > fourHoursMs) {
      unawaited(syncFromUpstream());
    }
  }

  /// Refresh configuration if older than [maxAge].
  Future<void> refreshIfStale({
    Duration maxAge = const Duration(hours: 4),
  }) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (nowMs - _config.lastSyncTimestamp > maxAge.inMilliseconds) {
      await syncFromUpstream();
    }
  }

  /// Sync configuration from the MovieBox-TUI GitHub repository.
  ///
  /// Fetches `client.rs` (host rotation + retry codes), `crypto.rs` (signing
  /// key, build-tag certificate/salt, client identity) and `mod.rs` (stream
  /// referer), parses them with [MovieBoxUpstreamParser] and persists the
  /// result. Failures keep the last known-good configuration.
  Future<bool> syncFromUpstream({bool force = false}) async {
    final override = debugSyncOverride;
    if (override != null) {
      return override();
    }
    if (_syncCompleter != null) {
      return _syncCompleter!.future;
    }

    _syncCompleter = Completer<bool>();

    try {
      debugPrint('Syncing MovieBox API config from $upstreamRepo...');

      final fetched = await Future.wait([
        _fetchUpstreamFile(MovieBoxUpstreamParser.clientFile),
        _fetchUpstreamFile(MovieBoxUpstreamParser.cryptoFile),
        _fetchUpstreamFile(MovieBoxUpstreamParser.providerFile),
      ]);
      final clientCode = fetched[0];
      final cryptoCode = fetched[1];
      final providerCode = fetched[2];

      if (clientCode == null && cryptoCode == null && providerCode == null) {
        throw Exception(
          'Failed to download source files from upstream repository.',
        );
      }

      final parsedHosts = clientCode != null
          ? MovieBoxUpstreamParser.parseHostPool(clientCode)
          : const <String>[];
      final parsedRetryCodes = clientCode != null
          ? MovieBoxUpstreamParser.parseRetryStatusCodes(clientCode)
          : const <int>[];
      final parsedSecret = cryptoCode != null
          ? MovieBoxUpstreamParser.parseSecretKey(cryptoCode)
          : null;
      final parsedInfo = cryptoCode != null
          ? MovieBoxUpstreamParser.parseClientInfo(cryptoCode)
          : const <String, dynamic>{};
      final parsedCert = cryptoCode != null
          ? MovieBoxUpstreamParser.parseCertSha256(cryptoCode)
          : null;
      final parsedSalt = cryptoCode != null
          ? MovieBoxUpstreamParser.parseBuildTagSalt(cryptoCode)
          : null;
      final parsedReferer = providerCode != null
          ? MovieBoxUpstreamParser.parseStreamReferer(providerCode)
          : null;

      final updatedHosts = parsedHosts.isNotEmpty
          ? parsedHosts
          : _config.hostPool;
      final updatedRetryCodes = parsedRetryCodes.isNotEmpty
          ? parsedRetryCodes
          : _config.retryStatusCodes;
      final updatedSecret = (parsedSecret != null && parsedSecret.length >= 16)
          ? parsedSecret
          : _config.secretKey;
      final updatedPkg =
          parsedInfo['packageName']?.toString() ?? _config.packageName;
      final updatedVer =
          parsedInfo['versionName']?.toString() ?? _config.versionName;
      final updatedSp = parsedInfo['spCode']?.toString() ?? _config.spCode;
      final parsedCodes = parsedInfo['versionCodes'];
      final updatedCodes = parsedCodes is List && parsedCodes.isNotEmpty
          ? parsedCodes.cast<int>()
          : _config.versionCodes;
      final updatedCert = parsedCert ?? _config.certSha256;
      final updatedSalt = (parsedSalt != null && parsedSalt.isNotEmpty)
          ? parsedSalt
          : _config.buildTagSalt;
      final updatedReferer =
          (parsedReferer != null && parsedReferer.startsWith('https://'))
          ? parsedReferer
          : _config.streamReferer;

      final now = DateTime.now().millisecondsSinceEpoch;
      final statusMessage =
          'Synced ${updatedHosts.length} hosts from $upstreamRepo';

      _config = MovieBoxConfig(
        hostPool: updatedHosts,
        secretKey: updatedSecret,
        packageName: updatedPkg,
        versionName: updatedVer,
        spCode: updatedSp,
        versionCodes: updatedCodes,
        certSha256: updatedCert,
        buildTagSalt: updatedSalt,
        streamReferer: updatedReferer,
        retryStatusCodes: updatedRetryCodes,
        lastSyncTimestamp: now,
        lastSyncStatus: statusMessage,
      );

      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefKey, jsonEncode(_config.toJson()));
      } catch (e) {
        debugPrint('MovieBoxConfigService cache persist error: $e');
      }

      debugPrint('MovieBoxConfigService successfully updated: $statusMessage');
      _syncCompleter!.complete(true);
      return true;
    } catch (e) {
      debugPrint('MovieBoxConfigService sync failed: $e');
      _config = _config.copyWith(lastSyncStatus: 'Sync failed: $e');
      _syncCompleter!.complete(false);
      return false;
    } finally {
      _syncCompleter = null;
    }
  }

  Future<String?> _fetchUpstreamFile(String path) async {
    final primary = await _fetchRawFile(path, upstreamBranch);
    if (primary != null && primary.isNotEmpty) return primary;
    if (upstreamFallbackBranch == upstreamBranch) return null;
    return _fetchRawFile(path, upstreamFallbackBranch);
  }

  /// Download raw file from GitHub with timeout.
  Future<String?> _fetchRawFile(String path, String branch) async {
    final url = 'https://raw.githubusercontent.com/$upstreamRepo/$branch/$path';
    try {
      final resp = await _client
          .get(Uri.parse(url), headers: {'User-Agent': 'Exalere-Flutter/1.0'})
          .timeout(const Duration(seconds: 10));

      if (resp.statusCode == 200 && resp.body.trim().isNotEmpty) {
        return resp.body;
      }
    } catch (e) {
      debugPrint('Fetch raw file error for $url: $e');
    }
    return null;
  }

  /// Parse HOST_POOL array from Rust client.rs source.
  static List<String> parseHostPool(String source) =>
      MovieBoxUpstreamParser.parseHostPool(source);

  /// Parse SECRET_KEY_DEFAULT or DEFAULT_SECRET_BYTES from Rust crypto.rs source.
  static String? parseSecretKey(String source) =>
      MovieBoxUpstreamParser.parseSecretKey(source);

  /// Parse package_name, version_name, sp_code, version_codes from crypto.rs.
  static Map<String, dynamic> parseClientInfo(String source) =>
      MovieBoxUpstreamParser.parseClientInfo(source);
}
