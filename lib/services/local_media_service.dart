import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/media_item.dart';
import '../models/stream_source.dart';

/// A video file discovered on the device or a removable drive.
class LocalVideoItem {
  final String uri;
  final String title;
  final String path;
  final int sizeBytes;
  final int durationMs;
  final int? width;
  final int? height;
  final String folder;
  final bool removable;
  final String? mimeType;
  final int modifiedMs;

  const LocalVideoItem({
    required this.uri,
    required this.title,
    required this.path,
    this.sizeBytes = 0,
    this.durationMs = 0,
    this.width,
    this.height,
    this.folder = '',
    this.removable = false,
    this.mimeType,
    this.modifiedMs = 0,
  });

  factory LocalVideoItem.fromMap(Map<dynamic, dynamic> map) {
    final uri = (map['uri'] ?? map['path'] ?? '').toString();
    final path = (map['path'] ?? map['uri'] ?? '').toString();
    final rawTitle = (map['title'] ?? map['name'] ?? '').toString();
    return LocalVideoItem(
      uri: uri,
      title: rawTitle.isNotEmpty ? rawTitle : _fileTitle(path),
      path: path,
      sizeBytes: _asInt(map['sizeBytes'] ?? map['size']),
      durationMs: _asInt(map['durationMs'] ?? map['duration']),
      width: _asNullableInt(map['width']),
      height: _asNullableInt(map['height']),
      folder: (map['folder'] ?? '').toString(),
      removable: map['removable'] == true || map['removable'] == 1,
      mimeType: map['mimeType']?.toString(),
      modifiedMs: _asInt(map['modifiedMs'] ?? map['modified']),
    );
  }

  factory LocalVideoItem.fromFilePath(String path) {
    var size = 0;
    var modified = 0;
    try {
      final stat = File(path).statSync();
      size = stat.size;
      modified = stat.modified.millisecondsSinceEpoch;
    } catch (_) {}
    return LocalVideoItem(
      uri: path,
      path: path,
      title: _fileTitle(path),
      sizeBytes: size,
      modifiedMs: modified,
    );
  }

  static int _asInt(dynamic value) => _asNullableInt(value) ?? 0;

  static int? _asNullableInt(dynamic value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static String _fileTitle(String rawPath) {
    var name = rawPath;
    final queryIndex = name.indexOf('?');
    if (queryIndex >= 0) name = name.substring(0, queryIndex);
    final slash = name.lastIndexOf(RegExp(r'[/\\]'));
    if (slash >= 0) name = name.substring(slash + 1);
    try {
      if (rawPath.startsWith('content://')) name = Uri.decodeComponent(name);
    } catch (_) {}
    final dot = name.lastIndexOf('.');
    if (dot > 0) name = name.substring(0, dot);
    return name.replaceAll(RegExp(r'[._]+'), ' ').trim().isEmpty
        ? 'Local video'
        : name.replaceAll(RegExp(r'[._]+'), ' ').trim();
  }

  String get formattedDuration {
    if (durationMs <= 0) return '';
    final totalSeconds = durationMs ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  String get formattedSize {
    if (sizeBytes <= 0) return '';
    const gb = 1024 * 1024 * 1024;
    const mb = 1024 * 1024;
    if (sizeBytes >= gb) return '${(sizeBytes / gb).toStringAsFixed(2)} GB';
    return '${(sizeBytes / mb).toStringAsFixed(1)} MB';
  }

  String get extensionLabel {
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) return 'VIDEO';
    final ext = path.substring(dot + 1);
    if (ext.length > 5) return 'VIDEO';
    return ext.toUpperCase();
  }

  MediaItem toMediaItem() {
    final fileName = title;
    return MediaItem(
      id: 'local_${uri.hashCode.abs()}',
      title: fileName,
      mediaType: MediaType.movie,
      year: modifiedMs > 0
          ? DateTime.fromMillisecondsSinceEpoch(modifiedMs).year.toString()
          : null,
      genre: removable ? 'USB / Offline' : 'Offline',
      providerId: 'local',
    );
  }

  StreamSource toStreamSource(String playablePath) {
    final lower = playablePath.toLowerCase();
    final format = lower.endsWith('.mkv')
        ? 'MKV'
        : (lower.endsWith('.webm')
              ? 'WEBM'
              : (lower.endsWith('.avi') ? 'AVI' : 'MP4'));
    return StreamSource(
      quality: 'Offline',
      resolution: 'Local',
      format: format,
      url: playablePath,
      server: removable ? 'USB drive' : 'Device storage',
      providerId: 'local',
      providerName: 'Offline Player',
      resourceId: uri,
    );
  }
}

class LocalStorageRoot {
  final String path;
  final String label;
  final bool removable;
  final bool ready;

  const LocalStorageRoot({
    required this.path,
    required this.label,
    required this.removable,
    required this.ready,
  });

  factory LocalStorageRoot.fromMap(Map<dynamic, dynamic> map) =>
      LocalStorageRoot(
        path: (map['path'] ?? '').toString(),
        label: (map['label'] ?? map['path'] ?? '').toString(),
        removable: map['removable'] == true || map['removable'] == 1,
        ready: map['ready'] != false,
      );
}

enum LocalVideoAccessState { full, partial, denied, unavailable }

/// Bridge to the native local-media pickers/scanners.
class LocalMediaService {
  LocalMediaService._();
  static final LocalMediaService instance = LocalMediaService._();

  static const MethodChannel _channel = MethodChannel(
    'com.exalere/local_media',
  );

  static const Set<String> videoExtensions = {
    'mp4',
    'mkv',
    'avi',
    'mov',
    'webm',
    'm4v',
    'ts',
    'm2ts',
    'wmv',
    'flv',
    '3gp',
    'ogv',
    'mpg',
    'mpeg',
  };

  bool get isSupported => !kIsWeb && (Platform.isAndroid || Platform.isWindows);

  bool get isWindowsDesktop => !kIsWeb && Platform.isWindows;

  /// Extracts the first existing video file passed on the command line.
  static String? directVideoPathFromArgs(List<String> args, {bool? windows}) {
    if (!(windows ?? (!kIsWeb && Platform.isWindows))) return null;
    for (final arg in args) {
      final candidate = arg.trim().replaceAll('"', '');
      if (candidate.isEmpty || candidate.startsWith('-')) continue;
      final dot = candidate.lastIndexOf('.');
      if (dot < 0) continue;
      final extension = candidate.substring(dot + 1).toLowerCase();
      if (!videoExtensions.contains(extension)) continue;
      try {
        final file = File(candidate);
        if (file.existsSync()) return file.absolute.path;
      } catch (_) {}
    }
    return null;
  }

  @visibleForTesting
  List<LocalVideoItem>? debugScanItems;

  @visibleForTesting
  List<LocalVideoItem>? debugPickedItems;

  @visibleForTesting
  LocalVideoAccessState? debugAccessState;

  /// True when the last Android scan stopped at the storage permission prompt.
  bool lastPermissionDenied = false;

  final StreamController<String> _openPathsController =
      StreamController<String>.broadcast();
  String? _pendingOpenPath;
  bool _nativeHandlerAttached = false;

  /// Paths forwarded from a second Windows launch ("Open with" while Exalere is
  /// already running).
  Stream<String> get openPaths => _openPathsController.stream;

  String? takePendingOpenPath() {
    final pending = _pendingOpenPath;
    _pendingOpenPath = null;
    return pending;
  }

  void ensureNativeHandler() {
    if (_nativeHandlerAttached || kIsWeb) return;
    _nativeHandlerAttached = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openLocalVideo') {
        final path = (call.arguments as String?)?.trim() ?? '';
        if (path.isNotEmpty) {
          _pendingOpenPath = path;
          _openPathsController.add(path);
        }
      }
      return null;
    });
    if (Platform.isWindows) {
      unawaited(
        _channel
            .invokeMethod<bool>('readyForOpenPaths')
            .then<void>((_) {}, onError: (_) {}),
      );
    }
  }

  Future<List<LocalVideoItem>> scanVideos() async {
    if (debugScanItems != null) return debugScanItems!;
    if (!isSupported) return const [];
    if (Platform.isAndroid) {
      lastPermissionDenied = false;
      try {
        final raw = await _channel.invokeListMethod<dynamic>('scanVideos');
        return (raw ?? const [])
            .whereType<Map>()
            .map(LocalVideoItem.fromMap)
            .where((item) => item.uri.isNotEmpty)
            .toList(growable: false);
      } on PlatformException catch (e) {
        debugPrint(
          '[LocalMediaService] scanVideos error: ${e.code} ${e.message}',
        );
        lastPermissionDenied = e.code == 'PERMISSION_DENIED';
        return const [];
      }
    }

    // Windows: scan removable drives here in an isolate so the UI never stalls.
    final roots = await listStorageRoots();
    final removableRoots = roots
        .where((root) => root.removable && root.ready && root.path.isNotEmpty)
        .map((root) => root.path)
        .toList(growable: false);
    if (removableRoots.isEmpty) return const [];
    try {
      final maps = await Isolate.run(() => _scanRootsSync(removableRoots));
      return maps.map((m) => LocalVideoItem.fromMap(m)).toList(growable: false);
    } catch (e) {
      debugPrint('[LocalMediaService] Windows removable scan error: $e');
      return const [];
    }
  }

  Future<LocalVideoAccessState> localVideoAccessState() async {
    if (debugAccessState != null) return debugAccessState!;
    if (!isSupported || !Platform.isAndroid) {
      return LocalVideoAccessState.unavailable;
    }
    try {
      final raw = await _channel.invokeMethod<String>('localVideoAccessState');
      return switch (raw) {
        'full' => LocalVideoAccessState.full,
        'partial' => LocalVideoAccessState.partial,
        'denied' => LocalVideoAccessState.denied,
        _ => LocalVideoAccessState.unavailable,
      };
    } catch (_) {
      return LocalVideoAccessState.unavailable;
    }
  }

  Future<List<LocalVideoItem>> requestFullVideoAccess() async {
    if (debugAccessState != null) {
      debugAccessState = LocalVideoAccessState.full;
      return debugScanItems ?? const [];
    }
    if (!isSupported || !Platform.isAndroid) return const [];
    try {
      final raw = await _channel.invokeListMethod<dynamic>(
        'requestFullVideoAccess',
      );
      return (raw ?? const [])
          .whereType<Map>()
          .map(LocalVideoItem.fromMap)
          .where((item) => item.uri.isNotEmpty)
          .toList(growable: false);
    } catch (e) {
      debugPrint('[LocalMediaService] requestFullVideoAccess error: $e');
      return const [];
    }
  }

  Future<List<LocalStorageRoot>> listStorageRoots() async {
    if (!isSupported) return const [];
    if (!Platform.isWindows) return const [];
    try {
      final raw = await _channel.invokeListMethod<dynamic>('listStorageRoots');
      return (raw ?? const [])
          .whereType<Map>()
          .map(LocalStorageRoot.fromMap)
          .where((root) => root.path.isNotEmpty)
          .toList(growable: false);
    } catch (e) {
      debugPrint('[LocalMediaService] listStorageRoots error: $e');
      return const [];
    }
  }

  /// Opens the native video picker. Returns an empty list when cancelled.
  Future<List<LocalVideoItem>> pickVideos() async {
    if (debugPickedItems != null) return debugPickedItems!;
    if (!isSupported) return const [];
    try {
      final raw = await _channel.invokeListMethod<dynamic>('pickVideos');
      final items = <LocalVideoItem>[];
      for (final entry in raw ?? const []) {
        if (entry is Map) {
          final item = LocalVideoItem.fromMap(entry);
          if (item.uri.isNotEmpty) items.add(item);
        }
      }
      return items;
    } catch (e) {
      debugPrint('[LocalMediaService] pickVideos error: $e');
      return const [];
    }
  }

  /// Returns a URL the media layer can open directly.
  ///
  /// `media_kit` resolves Android `content://` URIs itself through its
  /// `AndroidContentUriProvider`, opening a file descriptor from the granted
  /// media/SAF permission. No temp copy and no DATA-column path is needed.
  Future<String> preparePlayablePath(LocalVideoItem item) async {
    final raw = item.uri.trim().isNotEmpty ? item.uri.trim() : item.path.trim();
    if (raw.startsWith('file://')) {
      return Uri.tryParse(raw)?.toFilePath() ?? raw;
    }
    return raw;
  }

  /// Checks that a local file or granted Android content URI can be opened.
  Future<bool> canOpenLocalUri(String rawUri) async {
    final raw = rawUri.trim();
    if (raw.isEmpty || kIsWeb) return false;
    if (raw.startsWith('file://')) {
      final path = Uri.tryParse(raw)?.toFilePath() ?? raw;
      return fileExists(path);
    }
    if (raw.startsWith('content://')) {
      if (!Platform.isAndroid) return false;
      try {
        return await _channel.invokeMethod<bool>('canOpenUri', {'uri': raw}) ??
            false;
      } catch (_) {
        return false;
      }
    }
    return fileExists(raw);
  }

  static bool fileExists(String path) {
    try {
      return File(path).existsSync();
    } catch (_) {
      return false;
    }
  }
}

/// Recursively scans removable roots for video files. Runs in an isolate.
List<Map<String, dynamic>> _scanRootsSync(List<String> roots) {
  const maxItems = 1500;
  const maxDepth = 8;
  final results = <Map<String, dynamic>>[];
  final extensions = LocalMediaService.videoExtensions;
  final ignoredDirs = {
    r'$recycle.bin',
    'system volume information',
    'windows',
    'program files',
    'program files (x86)',
    'programdata',
    'node_modules',
  };

  void walk(Directory dir, int depth, String rootLabel) {
    if (results.length >= maxItems || depth > maxDepth) return;
    List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } catch (_) {
      return;
    }
    for (final entity in entries) {
      if (results.length >= maxItems) return;
      final name = entity.path.split(RegExp(r'[/\\]')).last;
      final lowerName = name.toLowerCase();
      if (entity is Directory) {
        if (lowerName.startsWith('.') || ignoredDirs.contains(lowerName)) {
          continue;
        }
        walk(entity, depth + 1, rootLabel);
      } else if (entity is File) {
        final dot = lowerName.lastIndexOf('.');
        if (dot < 0) continue;
        final ext = lowerName.substring(dot + 1);
        if (!extensions.contains(ext)) continue;
        try {
          final stat = entity.statSync();
          if (stat.size <= 0) continue;
          results.add({
            'uri': entity.path,
            'path': entity.path,
            'title': LocalVideoItem._fileTitle(entity.path),
            'sizeBytes': stat.size,
            'modifiedMs': stat.modified.millisecondsSinceEpoch,
            'folder': rootLabel,
            'removable': true,
          });
        } catch (_) {}
      }
    }
  }

  for (final root in roots) {
    walk(Directory(root), 0, root);
  }
  results.sort(
    (a, b) => (b['modifiedMs'] as int).compareTo(a['modifiedMs'] as int),
  );
  return results;
}
