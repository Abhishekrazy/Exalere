// Updates the pinned MovieBox API defaults from the upstream repository
// https://github.com/mesamirh/MovieBox-TUI.
//
// Usage:
//   dart run tool/update_moviebox_api.dart
//   dart run tool/update_moviebox_api.dart --check
//   dart run tool/update_moviebox_api.dart --source C:\path\to\MovieBox-TUI
//   dart run tool/update_moviebox_api.dart --ref main
//
// The generated file is `lib/services/moviebox_upstream_defaults.g.dart`.
// Runtime config sync (`MovieBoxConfigService.syncFromUpstream`) reads the same
// upstream files, so shipped apps pick up host/key changes without a rebuild.

import 'dart:io';

import 'package:exalere/services/moviebox_endpoints.dart';
import 'package:exalere/services/moviebox_upstream_parser.dart';
import 'package:http/http.dart' as http;

const String _defaultRepo = MovieBoxUpstreamParser.upstreamRepo;
const String _defaultRef = 'main';
const String _defaultOut = 'lib/services/moviebox_upstream_defaults.g.dart';

Future<void> main(List<String> args) async {
  final options = _parseArgs(args);
  final repo = options['repo'] ?? _defaultRepo;
  final ref = options['ref'] ?? _defaultRef;
  final sourceDir = options['source'];
  final check = options.containsKey('check');
  final outPath = options['out'] ?? _defaultOut;

  late String clientSource;
  late String cryptoSource;
  late String providerSource;
  var sourceLabel = ref;

  if (sourceDir != null) {
    final base = Directory(sourceDir);
    String read(String relative) => File(
      '${base.path}${Platform.pathSeparator}$relative',
    ).readAsStringSync();
    stdout.writeln('Reading upstream MovieBox sources from ${base.path}');
    clientSource = read(MovieBoxUpstreamParser.clientFile);
    cryptoSource = read(MovieBoxUpstreamParser.cryptoFile);
    providerSource = read(MovieBoxUpstreamParser.providerFile);
    sourceLabel = ref;
  } else {
    final client = http.Client();
    try {
      try {
        final results = await Future.wait([
          _fetchUpstream(client, repo, ref, MovieBoxUpstreamParser.clientFile),
          _fetchUpstream(client, repo, ref, MovieBoxUpstreamParser.cryptoFile),
          _fetchUpstream(
            client,
            repo,
            ref,
            MovieBoxUpstreamParser.providerFile,
          ),
        ]);
        clientSource = results[0].body;
        cryptoSource = results[1].body;
        providerSource = results[2].body;
        final commit = await _fetchCommit(client, repo, ref);
        if (commit != null) sourceLabel = commit;
      } catch (error) {
        stderr.writeln('MovieBox upstream network check failed: $error');
        // Distinct from exit 1 (pinned defaults/endpoints drifted): CI skips
        // the drift gate on transient GitHub/network failures.
        exit(75);
      }
    } finally {
      client.close();
    }
  }

  final hostPool = MovieBoxUpstreamParser.parseHostPool(clientSource);
  final retryStatusCodes = MovieBoxUpstreamParser.parseRetryStatusCodes(
    clientSource,
  );
  final secretKey = MovieBoxUpstreamParser.parseSecretKey(cryptoSource);
  final clientInfo = MovieBoxUpstreamParser.parseClientInfo(cryptoSource);
  final certSha256 = MovieBoxUpstreamParser.parseCertSha256(cryptoSource);
  final buildTagSalt = MovieBoxUpstreamParser.parseBuildTagSalt(cryptoSource);
  final streamReferer = MovieBoxUpstreamParser.parseStreamReferer(
    providerSource,
  );

  _require(hostPool.isNotEmpty, 'HOST_POOL was not found in client.rs');
  _require(
    retryStatusCodes.isNotEmpty,
    'RETRY_STATUS_CODES was not found in client.rs',
  );
  _require(
    secretKey != null,
    'DEFAULT_SECRET_BYTES was not found in crypto.rs',
  );
  _require(
    clientInfo['packageName'] != null,
    'package_name was not found in crypto.rs',
  );
  _require(
    clientInfo['versionName'] != null,
    'version_name was not found in crypto.rs',
  );
  _require(
    clientInfo['versionCodes'] is List &&
        (clientInfo['versionCodes'] as List).isNotEmpty,
    'version_codes was not found in crypto.rs',
  );
  _require(certSha256 != null, 'STOCK_CERT_SHA256 was not found in crypto.rs');
  _require(buildTagSalt != null, 'BUILD_TAG_SALT was not found in crypto.rs');
  _require(streamReferer != null, 'STREAM_REFERER was not found in mod.rs');

  final content = _formatDart(
    _generateDart(
      sourceLabel: sourceLabel,
      hostPool: hostPool,
      retryStatusCodes: retryStatusCodes,
      secretKey: secretKey!,
      packageName: clientInfo['packageName'] as String,
      versionName: clientInfo['versionName'] as String,
      spCode: (clientInfo['spCode'] as String?) ?? '',
      versionCodes: (clientInfo['versionCodes'] as List).cast<int>(),
      certSha256: certSha256!,
      buildTagSalt: buildTagSalt!,
      streamReferer: streamReferer!,
    ),
  );

  final outFile = File(outPath);
  final previous = outFile.existsSync() ? outFile.readAsStringSync() : null;

  if (check) {
    if (previous == content) {
      stdout.writeln('MovieBox upstream defaults are up to date.');
    } else {
      stdout.writeln(
        'MovieBox upstream defaults are stale. Run '
        '`dart run tool/update_moviebox_api.dart` to refresh $outPath.',
      );
      exitCode = 1;
    }
  } else if (previous == content) {
    stdout.writeln('No changes: $outPath already matches upstream ($ref).');
  } else {
    outFile.writeAsStringSync(content);
    stdout.writeln('Wrote $outPath from $repo@$ref.');
  }

  final endpointDrift = _reportEndpointDrift(providerSource, clientSource);
  if (check && endpointDrift) {
    stdout.writeln(
      'Endpoint drift detected: update lib/services/moviebox_endpoints.dart '
      'and the provider parsers, then rerun the updater.',
    );
    exitCode = 1;
  }

  stdout.writeln(
    'Synced values: ${hostPool.length} hosts, '
    '${(clientInfo['versionCodes'] as List).length} version codes, '
    '${retryStatusCodes.length} retry statuses, cert ${certSha256.substring(0, 12)}…, '
    'salt "$buildTagSalt", referer $streamReferer.',
  );
}

Map<String, String> _parseArgs(List<String> args) {
  final options = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (!arg.startsWith('--')) continue;
    final key = arg.substring(2);
    if (key == 'check' || key == 'help' || key == 'h') {
      options[key] = 'true';
      continue;
    }
    if (i + 1 >= args.length) {
      stderr.writeln('Missing value for --$key');
      exit(64);
    }
    options[key] = args[++i];
  }
  if (options.containsKey('help') || options.containsKey('h')) {
    stdout.writeln('''
Usage: dart run tool/update_moviebox_api.dart [options]

Options:
  --check            Exit 1 if the generated defaults differ from upstream.
  --source <dir>     Read files from a local MovieBox-TUI checkout.
  --ref <git-ref>    Upstream ref to fetch (default: main).
  --repo <owner/name> Upstream repository (default: $_defaultRepo).
  --out <file>       Output file (default: $_defaultOut).
''');
    exit(0);
  }
  return options;
}

Future<http.Response> _fetchUpstream(
  http.Client client,
  String repo,
  String ref,
  String path,
) async {
  final url = 'https://raw.githubusercontent.com/$repo/$ref/$path';
  final response = await client
      .get(Uri.parse(url), headers: {'User-Agent': 'Exalere-MovieBox-Updater'})
      .timeout(const Duration(seconds: 20));
  if (response.statusCode != 200 || response.body.trim().isEmpty) {
    throw StateError('Failed to fetch $url (HTTP ${response.statusCode})');
  }
  return response;
}

Future<String?> _fetchCommit(
  http.Client client,
  String repo,
  String ref,
) async {
  try {
    final response = await client
        .get(
          Uri.parse('https://api.github.com/repos/$repo/commits/$ref'),
          headers: {
            'Accept': 'application/vnd.github.sha',
            'User-Agent': 'Exalere-MovieBox-Updater',
          },
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode == 200) {
      final sha = response.body.trim();
      if (RegExp(r'^[0-9a-f]{40}$').hasMatch(sha)) return sha;
    }
  } catch (_) {}
  return null;
}

void _require(bool condition, String message) {
  if (!condition) {
    stderr.writeln('MovieBox upstream parse failed: $message');
    exit(2);
  }
}

String _dartString(String value) {
  final escaped = value
      .replaceAll('\\', '\\\\')
      .replaceAll("'", "\\'")
      .replaceAll(r'$', r'\$');
  return "'$escaped'";
}

String _generateDart({
  required String sourceLabel,
  required List<String> hostPool,
  required List<int> retryStatusCodes,
  required String secretKey,
  required String packageName,
  required String versionName,
  required String spCode,
  required List<int> versionCodes,
  required String certSha256,
  required String buildTagSalt,
  required String streamReferer,
}) {
  final buffer = StringBuffer()
    ..writeln('// GENERATED FILE - DO NOT EDIT BY HAND.')
    ..writeln('//')
    ..writeln(
      '// Regenerate from https://github.com/'
      '${MovieBoxUpstreamParser.upstreamRepo}:',
    )
    ..writeln('//   dart run tool/update_moviebox_api.dart')
    ..writeln('//')
    ..writeln('// Upstream source: $sourceLabel')
    ..writeln('')
    ..writeln('/// Pinned MovieBox visitor API defaults extracted from')
    ..writeln('/// https://github.com/${MovieBoxUpstreamParser.upstreamRepo}')
    ..writeln('class MovieBoxUpstreamDefaults {')
    ..writeln('  MovieBoxUpstreamDefaults._();')
    ..writeln('')
    ..writeln('  static const String sourceRef = ${_dartString(sourceLabel)};')
    ..writeln('')
    ..writeln('  static const List<String> hostPool = [');
  for (final host in hostPool) {
    buffer.writeln('    ${_dartString(host)},');
  }
  buffer
    ..writeln('  ];')
    ..writeln('')
    ..writeln('  static const List<int> retryStatusCodes = [');
  for (final code in retryStatusCodes) {
    buffer.writeln('    $code,');
  }
  buffer
    ..writeln('  ];')
    ..writeln('')
    ..writeln('  /// Base64 of the raw HMAC-MD5 key bytes.')
    ..writeln('  static const String secretKey = ${_dartString(secretKey)};')
    ..writeln('')
    ..writeln(
      '  static const String packageName = ${_dartString(packageName)};',
    )
    ..writeln(
      '  static const String versionName = ${_dartString(versionName)};',
    )
    ..writeln('  static const String spCode = ${_dartString(spCode)};')
    ..writeln('')
    ..writeln('  static const List<int> versionCodes = [');
  for (final code in versionCodes) {
    buffer.writeln('    $code,');
  }
  buffer
    ..writeln('  ];')
    ..writeln('')
    ..writeln(
      '  /// Certificate SHA-256 mixed into the dynamic `x-client-build` tag.',
    )
    ..writeln('  static const String certSha256 =')
    ..writeln('      ${_dartString(certSha256)};')
    ..writeln(
      '  static const String buildTagSalt = ${_dartString(buildTagSalt)};',
    )
    ..writeln('')
    ..writeln(
      '  /// Referer sent with play-info DASH manifests (never with CDN files).',
    )
    ..writeln(
      '  static const String streamReferer = ${_dartString(streamReferer)};',
    )
    ..writeln('}');
  return buffer.toString();
}

bool _reportEndpointDrift(String providerSource, String clientSource) {
  final upstream = <String>{
    ...MovieBoxUpstreamParser.parseEndpointPaths(providerSource),
    ...MovieBoxUpstreamParser.parseEndpointPaths(clientSource),
  };
  final known = MovieBoxEndpoints.all.toSet();
  final added = upstream.difference(known).toList()..sort();
  final removed = known.difference(upstream).toList()..sort();

  if (added.isEmpty && removed.isEmpty) {
    stdout.writeln(
      'Endpoints: ${known.length} MovieBox endpoint paths match upstream.',
    );
    return false;
  }
  stdout.writeln('Endpoint drift detected:');
  if (added.isNotEmpty) {
    stdout.writeln('  New upstream endpoints: ${added.join(', ')}');
  }
  if (removed.isNotEmpty) {
    stdout.writeln('  No longer in upstream: ${removed.join(', ')}');
  }
  stdout.writeln(
    '  Review lib/services/moviebox_provider.dart and '
    'lib/services/moviebox_endpoints.dart for changed response handling.',
  );
  return true;
}

String _formatDart(String content) {
  final tempDir = Directory.systemTemp.createTempSync('moviebox_updater_');
  try {
    final tempFile = File(
      '${tempDir.path}${Platform.pathSeparator}moviebox_upstream_defaults.g.dart',
    )..writeAsStringSync(content);
    final result = Process.runSync(Platform.resolvedExecutable, [
      'format',
      tempFile.path,
    ]);
    if (result.exitCode != 0) {
      return content;
    }
    return tempFile.readAsStringSync();
  } finally {
    tempDir.deleteSync(recursive: true);
  }
}
