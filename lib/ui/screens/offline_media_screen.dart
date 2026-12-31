import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/library_provider.dart';
import '../../services/local_media_service.dart';
import '../../services/offline_recent_playback.dart';
import '../theme/app_tokens.dart';
import '../widgets/tv_focusable.dart';
import 'player_screen.dart';

/// Offline / USB media library. Lists videos from device storage and removable
/// drives, lets the user pick individual files, and starts playback straight
/// in [PlayerScreen].
class OfflineMediaScreen extends StatefulWidget {
  const OfflineMediaScreen({super.key, this.onExitToSidebar});

  final VoidCallback? onExitToSidebar;

  @override
  State<OfflineMediaScreen> createState() => _OfflineMediaScreenState();
}

class _OfflineMediaScreenState extends State<OfflineMediaScreen>
    with WidgetsBindingObserver {
  final FocusNode _openFilesFocus = FocusNode(
    debugLabel: 'OfflineMedia_OpenFiles',
  );
  final FocusNode _refreshFocus = FocusNode(debugLabel: 'OfflineMedia_Refresh');
  final FocusNode _allowAllFocus = FocusNode(
    debugLabel: 'OfflineMedia_AllowAll',
  );

  final List<LocalVideoItem> _items = [];
  final Set<String> _seenUris = {};
  List<LocalStorageRoot> _roots = const [];
  bool _loading = true;
  bool _hasPermissionError = false;
  bool _partialAccess = false;
  bool _requestingFullAccess = false;
  bool _opening = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_openFilesFocus.canRequestFocus) _openFilesFocus.requestFocus();
    });
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _openFilesFocus.dispose();
    _refreshFocus.dispose();
    _allowAllFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      unawaited(_load(silent: true));
    }
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loading = true;
        _hasPermissionError = false;
      });
    }
    final service = LocalMediaService.instance;
    final roots = await service.listStorageRoots();
    final accessState = await service.localVideoAccessState();
    List<LocalVideoItem> scanned = const [];
    try {
      scanned = await service.scanVideos();
    } catch (e) {
      debugPrint('[OfflineMediaScreen] scan error: $e');
      _hasPermissionError = true;
    }
    if (service.lastPermissionDenied) _hasPermissionError = true;
    if (!mounted) return;
    setState(() {
      _roots = roots;
      _partialAccess = accessState == LocalVideoAccessState.partial;
      _items
        ..clear()
        ..addAll(scanned.where((item) => _seenUris.add(item.uri)));
      _loading = false;
    });
  }

  Future<void> _requestFullAccess() async {
    if (_requestingFullAccess) return;
    setState(() => _requestingFullAccess = true);
    try {
      final fresh = await LocalMediaService.instance.requestFullVideoAccess();
      final state = await LocalMediaService.instance.localVideoAccessState();
      if (!mounted) return;
      setState(() {
        _items.insertAll(0, fresh.where((item) => _seenUris.add(item.uri)));
        _partialAccess = state == LocalVideoAccessState.partial;
        _statusMessage = state == LocalVideoAccessState.full
            ? 'All videos access granted'
            : 'Limited access is still active; use Open videos for other files';
      });
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Could not request full access: $e');
      }
    } finally {
      if (mounted) setState(() => _requestingFullAccess = false);
    }
  }

  Future<void> _pickFiles() async {
    final service = LocalMediaService.instance;
    final picked = await service.pickVideos();
    if (!mounted || picked.isEmpty) return;
    final fresh = picked.where((item) => _seenUris.add(item.uri)).toList();
    setState(() {
      _items.insertAll(0, fresh);
      _statusMessage = fresh.isEmpty
          ? 'Those videos are already in the list'
          : 'Opened ${fresh.length} video file${fresh.length == 1 ? '' : 's'}';
    });
    if (fresh.isNotEmpty) {
      await _play(fresh.first);
    }
  }

  Future<void> _play(LocalVideoItem item) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final playablePath = await LocalMediaService.instance.preparePlayablePath(
        item,
      );
      if (!mounted) return;
      final mediaItem = item.toMediaItem();
      final source = item.toStreamSource(playablePath);
      debugPrint('[OfflineMediaScreen] playing ${source.format} ${item.title}');
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PlayerScreen(
            mediaItem: mediaItem,
            streamSource: source,
            availableSources: [source],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Could not open video: $e');
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _playRecent(OfflineRecentPlayback recent) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final playablePath = await LocalMediaService.instance.preparePlayablePath(
        recent.item,
      );
      if (!mounted) return;
      final source = recent.source.copyWith(url: playablePath);
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => PlayerScreen(
            mediaItem: recent.item.toMediaItem(),
            streamSource: source,
            availableSources: [source],
            startPositionSeconds: recent.resumeSeconds > 0
                ? recent.resumeSeconds
                : null,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Could not open video: $e');
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final isTv = MediaQuery.of(context).size.width >= 800;
    final library = context.watch<LibraryProvider?>();
    final recents = OfflineRecentPlayback.fromHistory(
      library?.history ?? const [],
      limit: isTv ? 4 : 3,
    );
    final padding = EdgeInsets.symmetric(
      horizontal: isTv ? 32 : 18,
      vertical: isTv ? 24 : 16,
    );
    return Scaffold(
      backgroundColor: tokens.canvasBackground,
      body: SafeArea(
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  padding.left,
                  padding.top,
                  padding.right,
                  12,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.usb_rounded,
                          color: tokens.primaryAccent,
                          size: isTv ? 30 : 24,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Offline Player',
                            style: TextStyle(
                              fontSize: isTv ? 26 : 20,
                              fontWeight: FontWeight.w800,
                              color: tokens.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Play videos from this device, SD card or USB drive',
                      style: TextStyle(
                        fontSize: isTv ? 14 : 12,
                        color: tokens.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        TvFocusable(
                          focusNode: _openFilesFocus,
                          autofocus: true,
                          shape: tokens.shapeSm,
                          onTap: _opening ? null : _pickFiles,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: tokens.getShapeDecoration(
                              color: tokens.primaryAccent.withValues(
                                alpha: 0.18,
                              ),
                              radius: tokens.borderRadiusSm.topLeft.x,
                              side: BorderSide(
                                color: tokens.primaryAccent,
                                width: AppStroke.border,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.folder_open_rounded,
                                  size: 18,
                                  color: tokens.textPrimary,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Open videos',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        TvFocusable(
                          focusNode: _refreshFocus,
                          shape: tokens.shapeSm,
                          onTap: _loading ? null : () => _load(),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: tokens.getShapeDecoration(
                              color: tokens.surfaceCard,
                              radius: tokens.borderRadiusSm.topLeft.x,
                              side: BorderSide(
                                color: tokens.borderSubtle,
                                width: AppStroke.border,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.refresh_rounded,
                                  size: 18,
                                  color: tokens.textSecondary,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Refresh',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: tokens.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_roots.any((root) => root.removable))
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Text(
                              'Removable: ${_roots.where((r) => r.removable && r.ready).map((r) => r.label).join(', ')}',
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.textSecondary,
                              ),
                            ),
                          ),
                        if (_statusMessage != null)
                          Text(
                            _statusMessage!,
                            style: TextStyle(
                              fontSize: 12,
                              color: tokens.secondaryAccent,
                            ),
                          ),
                      ],
                    ),
                    if (_partialAccess) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: tokens.getShapeDecoration(
                          color: tokens.surfaceElevated,
                          radius: tokens.borderRadiusSm.topLeft.x,
                          side: BorderSide(
                            color: tokens.secondaryAccent,
                            width: AppStroke.border,
                          ),
                        ),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 18,
                              color: tokens.secondaryAccent,
                            ),
                            Text(
                              'Limited access: only the videos you selected are shown. Use Open videos for other files.',
                              style: TextStyle(
                                fontSize: 12,
                                color: tokens.textPrimary,
                              ),
                            ),
                            TvFocusable(
                              focusNode: _allowAllFocus,
                              shape: tokens.shapeSm,
                              onTap: _requestingFullAccess
                                  ? null
                                  : _requestFullAccess,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: tokens.getShapeDecoration(
                                  color: tokens.primaryAccent.withValues(
                                    alpha: 0.18,
                                  ),
                                  radius: tokens.borderRadiusSm.topLeft.x,
                                  side: BorderSide(
                                    color: tokens.primaryAccent,
                                    width: AppStroke.border,
                                  ),
                                ),
                                child: Text(
                                  'Allow all videos',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (recents.isNotEmpty)
                _buildRecentSection(context, recents, padding, isTv),
              Expanded(
                child: _loading
                    ? Center(
                        child: CircularProgressIndicator(
                          color: tokens.primaryAccent,
                        ),
                      )
                    : _items.isEmpty
                    ? _buildEmpty(context, isTv)
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final columns = width >= 1300
                              ? 4
                              : width >= 900
                              ? 3
                              : width >= 560
                              ? 2
                              : 1;
                          return GridView.builder(
                            padding: EdgeInsets.fromLTRB(
                              padding.left,
                              4,
                              padding.right,
                              96,
                            ),
                            gridDelegate:
                                SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: columns,
                                  mainAxisSpacing: 12,
                                  crossAxisSpacing: 12,
                                  childAspectRatio: isTv ? 2.0 : 2.3,
                                ),
                            itemCount: _items.length,
                            itemBuilder: (context, index) {
                              final item = _items[index];
                              return _OfflineVideoCard(
                                item: item,
                                onTap: _opening ? null : () => _play(item),
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRecentSection(
    BuildContext context,
    List<OfflineRecentPlayback> recents,
    EdgeInsets padding,
    bool isTv,
  ) {
    final tokens = context.tokens;
    final screenWidth = MediaQuery.of(context).size.width;
    final availableWidth = (screenWidth - padding.horizontal).clamp(
      1.0,
      double.infinity,
    );
    final columns = availableWidth >= 1050
        ? 4
        : availableWidth >= 760
        ? 3
        : availableWidth >= 520
        ? 2
        : 1;
    final cardWidth = (availableWidth - (columns - 1) * 10) / columns;

    return Padding(
      padding: EdgeInsets.fromLTRB(padding.left, 0, padding.right, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.history_rounded,
                size: 18,
                color: tokens.secondaryAccent,
              ),
              const SizedBox(width: 8),
              Text(
                'Recently played',
                style: TextStyle(
                  fontSize: isTv ? 16 : 14,
                  fontWeight: FontWeight.w800,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Pick up where you left off',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: isTv ? 12 : 11,
                    color: tokens.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final recent in recents)
                SizedBox(
                  width: cardWidth,
                  height: 92,
                  child: _RecentOfflineCard(
                    recent: recent,
                    onTap: _opening ? null : () => _playRecent(recent),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmpty(BuildContext context, bool isTv) {
    final tokens = context.tokens;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.video_library_outlined,
              size: isTv ? 64 : 48,
              color: tokens.textMuted,
            ),
            const SizedBox(height: 14),
            Text(
              _hasPermissionError
                  ? 'Allow storage access to see local videos'
                  : 'No local videos found',
              style: TextStyle(
                fontSize: isTv ? 18 : 16,
                fontWeight: FontWeight.w700,
                color: tokens.textPrimary,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Tap Open videos to choose files, or connect a USB drive and refresh.',
              style: TextStyle(fontSize: 13, color: tokens.textSecondary),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentOfflineCard extends StatelessWidget {
  final OfflineRecentPlayback recent;
  final VoidCallback? onTap;

  const _RecentOfflineCard({required this.recent, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final progress = recent.progress;
    return TvFocusable(
      shape: tokens.shapeSm,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: tokens.getShapeDecoration(
          color: tokens.surfaceCard,
          radius: tokens.borderRadiusSm.topLeft.x,
          side: BorderSide(color: tokens.borderSubtle, width: AppStroke.border),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  recent.item.removable
                      ? Icons.usb_rounded
                      : Icons.history_rounded,
                  size: 18,
                  color: tokens.primaryAccent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    recent.item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.play_arrow_rounded,
                  size: 18,
                  color: tokens.primaryAccent,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              recent.statusLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: tokens.textSecondary),
            ),
            const SizedBox(height: 8),
            LayoutBuilder(
              builder: (context, constraints) {
                return Stack(
                  children: [
                    Container(
                      height: 3,
                      width: constraints.maxWidth,
                      decoration: tokens.getShapeDecoration(
                        color: tokens.borderSubtle.withValues(alpha: 0.45),
                        radius: tokens.borderRadiusXs.topLeft.x,
                      ),
                    ),
                    Container(
                      height: 3,
                      width: constraints.maxWidth * progress.clamp(0.0, 1.0),
                      decoration: tokens.getShapeDecoration(
                        color: tokens.primaryAccent,
                        radius: tokens.borderRadiusXs.topLeft.x,
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _OfflineVideoCard extends StatelessWidget {
  const _OfflineVideoCard({required this.item, required this.onTap});

  final LocalVideoItem item;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final meta = [
      item.formattedDuration,
      item.formattedSize,
      item.extensionLabel,
    ].where((part) => part.isNotEmpty).join(' • ');
    return TvFocusable(
      shape: tokens.shapeSm,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: tokens.getShapeDecoration(
          color: tokens.surfaceCard,
          radius: tokens.borderRadiusSm.topLeft.x,
          side: BorderSide(color: tokens.borderSubtle, width: AppStroke.border),
        ),
        child: Row(
          children: [
            Container(
              width: 58,
              height: 58,
              alignment: Alignment.center,
              decoration: tokens.getShapeDecoration(
                color: tokens.primaryAccent.withValues(alpha: 0.16),
                radius: tokens.borderRadiusSm.topLeft.x,
                side: BorderSide(
                  color: tokens.primaryAccent.withValues(alpha: 0.45),
                  width: AppStroke.border,
                ),
              ),
              child: Icon(
                item.removable
                    ? Icons.usb_rounded
                    : Icons.play_circle_outline_rounded,
                color: tokens.primaryAccent,
                size: 28,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: tokens.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    meta.isEmpty ? item.folder : meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: tokens.textSecondary),
                  ),
                  if (item.removable)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'USB / removable drive',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: tokens.secondaryAccent,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Icon(
              Icons.play_arrow_rounded,
              color: tokens.primaryAccent,
              size: 26,
            ),
          ],
        ),
      ),
    );
  }
}
