import '../models/stream_source.dart';
import 'local_media_service.dart';
import 'storage_service.dart';

/// A local/USB video reconstructed from the current profile's watch history.
///
/// The history stores the last stream as JSON, so a recently played offline
/// video can be offered for resume even after the app was restarted (for
/// example when it was launched directly by double-clicking a file).
class OfflineRecentPlayback {
  final LocalVideoItem item;
  final StreamSource source;
  final int positionSeconds;
  final int totalSeconds;
  final int lastWatchedTimestamp;

  const OfflineRecentPlayback({
    required this.item,
    required this.source,
    required this.positionSeconds,
    required this.totalSeconds,
    required this.lastWatchedTimestamp,
  });

  static List<OfflineRecentPlayback> fromHistory(
    List<WatchHistoryItem> history, {
    int limit = 4,
  }) {
    final seenUris = <String>{};
    final result = <OfflineRecentPlayback>[];
    for (final entry in history) {
      if (result.length >= limit) break;
      final stored = entry.lastStream;
      final isLocal =
          entry.lastProviderId == 'local' ||
          entry.item.providerId == 'local' ||
          stored?.isOfflineMedia == true ||
          stored?.providerId == 'local';
      if (!isLocal) continue;

      final url = (stored?.url.trim().isNotEmpty ?? false)
          ? stored!.url.trim()
          : (entry.lastStreamUrl ?? '').trim();
      if (url.isEmpty) continue;
      final uri = (stored?.resourceId?.trim().isNotEmpty ?? false)
          ? stored!.resourceId!.trim()
          : url;
      if (!seenUris.add(uri)) continue;

      final removable =
          stored?.server == 'USB drive' ||
          (entry.item.genre?.toLowerCase().contains('usb') ?? false);
      final extension = stored?.format.trim().isNotEmpty == true
          ? stored!.format.trim()
          : _formatFromPath(url);
      final item = LocalVideoItem(
        uri: uri,
        path: url,
        title: entry.item.title,
        durationMs: entry.totalSeconds > 0 ? entry.totalSeconds * 1000 : 0,
        folder: removable ? 'USB drive' : 'Device storage',
        removable: removable,
      );
      final source = StreamSource(
        quality: 'Offline',
        resolution: 'Local',
        format: extension,
        url: url,
        server: removable ? 'USB drive' : 'Device storage',
        providerId: 'local',
        providerName: 'Offline Player',
        resourceId: uri,
      );
      result.add(
        OfflineRecentPlayback(
          item: item,
          source: source,
          positionSeconds: entry.positionSeconds,
          totalSeconds: entry.totalSeconds,
          lastWatchedTimestamp: entry.lastWatchedTimestamp,
        ),
      );
    }
    return result;
  }

  static String _formatFromPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.mkv')) return 'MKV';
    if (lower.endsWith('.webm')) return 'WEBM';
    if (lower.endsWith('.avi')) return 'AVI';
    if (lower.endsWith('.mov')) return 'MOV';
    if (lower.endsWith('.m4v')) return 'M4V';
    return 'MP4';
  }

  bool get isFinished =>
      totalSeconds > 0 &&
      (positionSeconds >= totalSeconds * 0.95 ||
          positionSeconds >= totalSeconds - 15);

  int get resumeSeconds =>
      positionSeconds > 0 && !isFinished ? positionSeconds : 0;

  double get progress {
    if (totalSeconds <= 0 || positionSeconds <= 0) return 0;
    return (positionSeconds / totalSeconds).clamp(0.0, 1.0);
  }

  String get statusLabel {
    if (totalSeconds <= 0) return 'Played recently';
    if (isFinished) return 'Watched · play again';
    if (positionSeconds <= 0) return 'Not started';
    return 'Resume at ${formatTime(positionSeconds)} · ${(progress * 100).round()}% watched';
  }

  static String formatTime(int seconds) {
    final safe = seconds < 0 ? 0 : seconds;
    final hours = safe ~/ 3600;
    final minutes = (safe % 3600) ~/ 60;
    final secs = safe % 60;
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }
}
