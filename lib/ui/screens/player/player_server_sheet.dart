import 'dart:async';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';

import '../../../models/stream_source.dart';
import '../../../services/stream_health_service.dart';
import '../../../services/stream_source_classifier.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/tv/tv_popup_scope.dart';
import '../../widgets/tv_focusable.dart';
import 'playback_quality.dart';

enum PlayerServerSheetSection { all, servers, quality }

/// Centered modal popup dialog for selecting a streaming server/source.
///
/// Lists every source in one scannable place â€” no provider drill-down â€” with the
/// provider, quality, format and connection kind visible on each row. A filter
/// row narrows long lists to Direct, Web player, Torrent or Link sources.
class PlayerServerDialog extends StatefulWidget {
  final List<StreamSource> sources;
  final int currentSourceIndex;
  final ValueChanged<int> onSourceSelected;

  /// Whether the dialog should automatically pre-test every source link to show
  /// Working / Not working indicators. Tests may disable this to pin layout.
  final bool autoProbe;

  /// Optional health results already known by the caller, keyed by
  /// [StreamHealthProbe.keyFor].
  final Map<String, ServerProbeResult> initialHealth;

  const PlayerServerDialog({
    super.key,
    required this.sources,
    required this.currentSourceIndex,
    required this.onSourceSelected,
    this.autoProbe = true,
    this.initialHealth = const {},
  });

  static Future<void> show(
    BuildContext context, {
    required List<StreamSource> sources,
    required int currentSourceIndex,
    required ValueChanged<int> onSourceSelected,
    bool autoProbe = true,
  }) {
    final tokens = context.tokens;
    return showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: tokens.shadowColor.withValues(alpha: 0.7),
      builder: (ctx) => PlayerServerDialog(
        sources: sources,
        currentSourceIndex: currentSourceIndex,
        onSourceSelected: onSourceSelected,
        autoProbe: autoProbe,
      ),
    );
  }

  /// Prompts the user to pick a streaming source from [sources] prior to playback.
  /// If [sources] contains only 1 source, returns it directly without prompting.
  /// If the user dismisses the dialog without selecting, returns null.
  static Future<StreamSource?> selectSource(
    BuildContext context, {
    required List<StreamSource> sources,
    int initialIndex = 0,
  }) async {
    if (sources.isEmpty) return null;
    if (sources.length == 1) return sources.first;

    final tokens = context.tokens;
    StreamSource? selected;
    await showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: tokens.shadowColor.withValues(alpha: 0.7),
      builder: (ctx) => PlayerServerDialog(
        sources: sources,
        currentSourceIndex: initialIndex,
        onSourceSelected: (idx) {
          if (idx >= 0 && idx < sources.length) {
            selected = sources[idx];
          }
        },
      ),
    );
    return selected;
  }

  @override
  State<PlayerServerDialog> createState() => _PlayerServerDialogState();
}

class _PlayerServerDialogState extends State<PlayerServerDialog> {
  StreamSourceKind? _filter;
  bool _workingOnly = false;
  final Map<String, ServerProbeResult> _health = {};
  bool _probing = false;
  bool _probeStarted = false;
  int _probeGeneration = 0;

  @override
  void initState() {
    super.initState();
    _health.addAll(widget.initialHealth);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_probeStarted) {
      _probeStarted = true;
      if (widget.autoProbe && widget.sources.isNotEmpty) {
        unawaited(_startProbing());
      }
    }
  }

  ServerProbeResult? _healthFor(StreamSource source) =>
      _health[StreamHealthProbe.keyFor(source)];

  Future<void> _startProbing({bool force = false}) async {
    final generation = ++_probeGeneration;
    if (mounted) {
      setState(() {
        _probing = true;
        if (force) _health.clear();
      });
    }
    try {
      await StreamHealthProbe.instance.probeAll(
        widget.sources,
        force: force,
        onResult: (index, result) {
          if (!mounted || generation != _probeGeneration) return;
          if (index < 0 || index >= widget.sources.length) return;
          setState(() {
            _health[StreamHealthProbe.keyFor(widget.sources[index])] = result;
          });
        },
      );
    } catch (_) {
      // A failed probe must never crash the picker; rows stay "Not tested".
    } finally {
      if (mounted && generation == _probeGeneration) {
        setState(() => _probing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final screenWidth = mediaQuery.size.width;
    final isCompact = screenHeight < 550 || screenWidth < 500;
    final dialogWidth = (screenWidth * 0.92).clamp(320.0, 560.0);
    final dialogMaxHeight = (screenHeight * 0.86).clamp(260.0, 620.0);

    final sources = widget.sources;
    final kinds = [
      for (final source in sources) StreamSourceClassifier.kindOf(source),
    ];
    final counts = <StreamSourceKind, int>{};
    for (final kind in kinds) {
      counts[kind] = (counts[kind] ?? 0) + 1;
    }
    final availableFilters = [
      for (final kind in StreamSourceKind.values)
        if ((counts[kind] ?? 0) > 0) kind,
    ];
    final activeIndexValid =
        widget.currentSourceIndex >= 0 &&
        widget.currentSourceIndex < sources.length;
    final visible =
        <({int index, StreamSourceKind kind})>[
          for (var i = 0; i < sources.length; i++)
            if ((_filter == null || kinds[i] == _filter) &&
                (!_workingOnly ||
                    _healthFor(sources[i])?.health == ServerHealth.working))
              (index: i, kind: kinds[i]),
        ]..sort((a, b) {
          int rank(int index) {
            final health = _healthFor(sources[index])?.health;
            if (health == ServerHealth.working) return 0;
            if (health == ServerHealth.webPlayer) return 1;
            if (health == ServerHealth.notWorking) return 3;
            return 2;
          }

          final byHealth = rank(a.index).compareTo(rank(b.index));
          return byHealth != 0 ? byHealth : a.index.compareTo(b.index);
        });
    final providerNames = {
      for (final source in sources) source.effectiveProviderName,
    };
    var workingCount = 0;
    var webPlayerCount = 0;
    var failedCount = 0;
    for (final source in sources) {
      final health = _healthFor(source)?.health;
      if (health == ServerHealth.working) workingCount++;
      if (health == ServerHealth.webPlayer) webPlayerCount++;
      if (health == ServerHealth.notWorking) failedCount++;
    }
    final firstWorkingVisible = visible
        .where(
          (entry) =>
              _healthFor(sources[entry.index])?.health == ServerHealth.working,
        )
        .map((entry) => entry.index)
        .firstOrNull;
    final activeIsWorking =
        activeIndexValid &&
        _healthFor(sources[widget.currentSourceIndex])?.health ==
            ServerHealth.working;
    final activeVisible =
        activeIndexValid &&
        visible.any((entry) => entry.index == widget.currentSourceIndex);
    final autofocusIndex =
        activeVisible && (activeIsWorking || firstWorkingVisible == null)
        ? widget.currentSourceIndex
        : (firstWorkingVisible ??
              (visible.isNotEmpty ? visible.first.index : null));

    final summaryParts = <String>[];
    if (workingCount > 0) summaryParts.add('$workingCount working');
    if (webPlayerCount > 0) {
      summaryParts.add(
        '$webPlayerCount web player${webPlayerCount == 1 ? '' : 's'}',
      );
    }
    if (failedCount > 0) summaryParts.add('$failedCount not working');
    if (_probing) summaryParts.add('checking…');
    final baseSubtitle = sources.isEmpty
        ? 'No servers available'
        : '${sources.length} ${sources.length == 1 ? 'source' : 'sources'} from '
              '${providerNames.length} ${providerNames.length == 1 ? 'provider' : 'providers'}';
    final subtitle = summaryParts.isEmpty
        ? baseSubtitle
        : '$baseSubtitle · ${summaryParts.join(' · ')}';

    return PopScope(
      canPop: true,
      child: Center(
        child: Material(
          color: tokens.shadowColor.withValues(alpha: 0),
          child: Container(
            width: dialogWidth,
            constraints: BoxConstraints(maxHeight: dialogMaxHeight),
            decoration: tokens.getShapeDecoration(
              color: tokens.surfaceElevated,
              radius: tokens.cardRadius + 8,
              side: BorderSide(
                color: tokens.borderSubtle,
                width: AppStroke.border,
              ),
            ),
            child: TvPopupScope(
              child: SafeArea(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: isCompact ? 14 : 18,
                    vertical: isCompact ? 12 : 16,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.dns_rounded,
                            color: theme.colorScheme.primary,
                            size: isCompact ? 18 : 22,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Select Server',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: isCompact ? 15 : 18,
                                    fontWeight: FontWeight.bold,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                                Text(
                                  subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: isCompact ? 11 : 12,
                                    color: tokens.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (widget.autoProbe && sources.isNotEmpty)
                            TvFocusable(
                              shape: tokens.shapePill,
                              onTap: _probing
                                  ? null
                                  : () => _startProbing(force: true),
                              child: Padding(
                                padding: EdgeInsets.all(isCompact ? 4 : 6),
                                child: Icon(
                                  Icons.refresh_rounded,
                                  color: _probing
                                      ? tokens.textMuted
                                      : tokens.textSecondary,
                                  size: isCompact ? 19 : 22,
                                ),
                              ),
                            ),
                          TvFocusable(
                            shape: tokens.shapePill,
                            onTap: () {
                              if (Navigator.of(context).canPop()) {
                                Navigator.of(context).pop();
                              }
                            },
                            child: Padding(
                              padding: EdgeInsets.all(isCompact ? 4 : 6),
                              child: Icon(
                                Icons.close_rounded,
                                color: tokens.textSecondary,
                                size: isCompact ? 20 : 24,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (activeIndexValid) ...[
                        SizedBox(height: isCompact ? 8 : 10),
                        _ActiveSourceBanner(
                          source: sources[widget.currentSourceIndex],
                          kind: kinds[widget.currentSourceIndex],
                          health: _healthFor(
                            sources[widget.currentSourceIndex],
                          ),
                          probing: _probing,
                          isCompact: isCompact,
                        ),
                      ],
                      if (availableFilters.length > 1 ||
                          workingCount > 0 ||
                          failedCount > 0) ...[
                        SizedBox(height: isCompact ? 8 : 10),
                        SizedBox(
                          height: 42,
                          child: SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            clipBehavior: Clip.none,
                            child: Row(
                              children: [
                                _FilterChip(
                                  label: workingCount > 0
                                      ? 'Working ($workingCount)'
                                      : 'Working',
                                  selected: _workingOnly,
                                  isCompact: isCompact,
                                  onTap: () => setState(
                                    () => _workingOnly = !_workingOnly,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _FilterChip(
                                  label: 'All (${sources.length})',
                                  selected: _filter == null,
                                  isCompact: isCompact,
                                  onTap: () => setState(() => _filter = null),
                                ),
                                for (final kind in availableFilters) ...[
                                  const SizedBox(width: 8),
                                  _FilterChip(
                                    label:
                                        '${StreamSourceClassifier.label(kind)} (${counts[kind]})',
                                    selected: _filter == kind,
                                    isCompact: isCompact,
                                    onTap: () => setState(() => _filter = kind),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                      SizedBox(height: isCompact ? 8 : 12),
                      Flexible(
                        child: sources.isEmpty || visible.isEmpty
                            ? Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 24,
                                ),
                                child: Center(
                                  child: Text(
                                    sources.isEmpty
                                        ? 'No streaming servers available'
                                        : (_workingOnly
                                              ? 'No working servers match this filter'
                                              : 'No servers match this filter'),
                                    style: TextStyle(
                                      color: tokens.textMuted,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              )
                            : ListView.builder(
                                key: const ValueKey('player_servers_flat_list'),
                                shrinkWrap: true,
                                clipBehavior: Clip.none,
                                cacheExtent: 350.0,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 4,
                                ),
                                itemCount: visible.length,
                                itemBuilder: (ctx, position) {
                                  final entry = visible[position];
                                  final index = entry.index;
                                  final source = sources[index];
                                  final kind = entry.kind;
                                  final isSelected =
                                      index == widget.currentSourceIndex;
                                  final autofocus = index == autofocusIndex;

                                  return Padding(
                                    padding: EdgeInsets.only(
                                      bottom: isCompact ? 6 : 8,
                                    ),
                                    child: _ServerSourceRow(
                                      index: index,
                                      source: source,
                                      kind: kind,
                                      health: _healthFor(source),
                                      probing: _probing,
                                      isSelected: isSelected,
                                      autofocus: autofocus,
                                      isCompact: isCompact,
                                      onTap: () {
                                        if (Navigator.of(context).canPop()) {
                                          Navigator.of(context).pop();
                                        }
                                        widget.onSourceSelected(index);
                                      },
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveSourceBanner extends StatelessWidget {
  const _ActiveSourceBanner({
    required this.source,
    required this.kind,
    required this.health,
    required this.probing,
    required this.isCompact,
  });

  final StreamSource source;
  final StreamSourceKind kind;
  final ServerProbeResult? health;
  final bool probing;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final title = (source.server?.trim().isNotEmpty ?? false)
        ? source.server!.trim()
        : source.effectiveProviderName;
    final details = [
      if (source.effectiveProviderName.isNotEmpty &&
          source.effectiveProviderName != title)
        source.effectiveProviderName,
      if (source.quality.isNotEmpty) source.quality,
      if (source.format.isNotEmpty) source.format,
    ].join(' Â· ');

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: isCompact ? 10 : 12,
        vertical: isCompact ? 8 : 10,
      ),
      decoration: tokens.getShapeDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.10),
        radius: tokens.cardRadius * 0.65,
        side: BorderSide(
          color: theme.colorScheme.primary.withValues(alpha: 0.45),
          width: AppStroke.border,
        ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.play_circle_fill_rounded,
            color: theme.colorScheme.primary,
            size: isCompact ? 18 : 20,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Now playing',
                  style: TextStyle(
                    color: theme.colorScheme.primary,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
                ),
                Text(
                  details.isEmpty ? title : '$title Â· $details',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: isCompact ? 12 : 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _HealthBadge(
                health: health,
                probing: probing,
                isCompact: isCompact,
              ),
              const SizedBox(height: 4),
              _KindBadge(kind: kind, isCompact: isCompact),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.isCompact,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isCompact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return TvFocusable(
      scaleFactor: 1.04,
      shape: tokens.shapePill,
      onTap: onTap,
      child: Container(
        height: isCompact ? 32 : 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: tokens.getShapeDecoration(
          color: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.18)
              : tokens.surfaceCard.withValues(alpha: 0.5),
          radius: tokens.cardRadius * 2,
          side: BorderSide(
            color: selected ? theme.colorScheme.primary : tokens.borderSubtle,
            width: AppStroke.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? theme.colorScheme.primary : tokens.textSecondary,
            fontSize: isCompact ? 11 : 12,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _ServerSourceRow extends StatelessWidget {
  const _ServerSourceRow({
    required this.index,
    required this.source,
    required this.kind,
    required this.health,
    required this.probing,
    required this.isSelected,
    required this.autofocus,
    required this.isCompact,
    required this.onTap,
  });

  final int index;
  final StreamSource source;
  final StreamSourceKind kind;
  final ServerProbeResult? health;
  final bool probing;
  final bool isSelected;
  final bool autofocus;
  final bool isCompact;
  final VoidCallback onTap;

  IconData get _icon {
    switch (kind) {
      case StreamSourceKind.direct:
        return Icons.play_circle_outline_rounded;
      case StreamSourceKind.embed:
        return Icons.language_rounded;
      case StreamSourceKind.torrent:
        return Icons.cloud_download_outlined;
      case StreamSourceKind.link:
        return Icons.link_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final providerName = source.effectiveProviderName;
    final rawServer = source.server?.trim() ?? '';
    final title = rawServer.isNotEmpty
        ? rawServer
        : (providerName.isNotEmpty ? providerName : 'Source ${index + 1}');
    final details = [
      if (providerName.isNotEmpty && providerName != title) providerName,
      if (source.quality.isNotEmpty) source.quality,
      if (source.format.isNotEmpty) source.format,
      if (health?.health == ServerHealth.notWorking &&
          (health?.reason?.trim().isNotEmpty ?? false))
        health!.reason!.trim(),
    ].join(' Â· ');

    return TvFocusable(
      autofocus: autofocus,
      scaleFactor: 1.03,
      shape: tokens.shapeSm,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 10 : 13,
          vertical: isCompact ? 9 : 11,
        ),
        decoration: tokens.getShapeDecoration(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.15)
              : tokens.surfaceCard.withValues(alpha: 0.5),
          radius: tokens.cardRadius * 0.7,
          side: BorderSide(
            color: isSelected ? theme.colorScheme.primary : tokens.borderSubtle,
            width: isSelected ? AppStroke.focus : AppStroke.border,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isSelected ? Icons.check_circle_rounded : _icon,
              color: isSelected
                  ? theme.colorScheme.primary
                  : tokens.textSecondary,
              size: isCompact ? 18 : 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isSelected
                                ? theme.colorScheme.primary
                                : tokens.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: isCompact ? 13 : 14,
                          ),
                        ),
                      ),
                      if (isSelected) ...[
                        const SizedBox(width: 8),
                        Text(
                          'Playing',
                          style: TextStyle(
                            color: theme.colorScheme.primary,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (details.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      details,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textMuted,
                        fontSize: isCompact ? 11 : 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _HealthBadge(
                  health: health,
                  probing: probing,
                  isCompact: isCompact,
                ),
                const SizedBox(height: 4),
                _KindBadge(kind: kind, isCompact: isCompact),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _HealthBadge extends StatelessWidget {
  const _HealthBadge({
    required this.health,
    required this.probing,
    required this.isCompact,
  });

  final ServerProbeResult? health;
  final bool probing;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final status = health?.health;
    final bool checking = status == null && probing;
    final String label;
    final Color color;
    final IconData? icon;
    if (checking) {
      label = 'Checking';
      color = tokens.textSecondary;
      icon = null;
    } else if (status == ServerHealth.working) {
      label = 'Working';
      color = tokens.liveColor;
      icon = Icons.check_circle_rounded;
    } else if (status == ServerHealth.webPlayer) {
      label = 'Web Player';
      color = tokens.primaryAccent;
      icon = Icons.language_rounded;
    } else if (status == ServerHealth.notWorking) {
      label = 'Not working';
      color = tokens.errorColor;
      icon = Icons.error_rounded;
    } else if (status == ServerHealth.unknown) {
      label = 'Not tested';
      color = tokens.textMuted;
      icon = Icons.help_outline_rounded;
    } else {
      label = 'Not tested';
      color = tokens.textMuted;
      icon = Icons.help_outline_rounded;
    }

    return Container(
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 6 : 7, vertical: 3),
      decoration: tokens.getShapeDecoration(
        color: color.withValues(alpha: 0.14),
        radius: tokens.cardRadius * 0.35,
        side: BorderSide(
          color: color.withValues(alpha: 0.4),
          width: AppStroke.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (checking)
            SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(strokeWidth: 1.5, color: color),
            )
          else
            Icon(icon, size: isCompact ? 10 : 11, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: isCompact ? 9.5 : 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _KindBadge extends StatelessWidget {
  const _KindBadge({required this.kind, required this.isCompact});

  final StreamSourceKind kind;
  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final Color color;
    switch (kind) {
      case StreamSourceKind.direct:
        color = tokens.liveColor;
      case StreamSourceKind.torrent:
        color = tokens.vipColor;
      case StreamSourceKind.embed:
      case StreamSourceKind.link:
        color = tokens.primaryAccent;
    }
    return Container(
      padding: EdgeInsets.symmetric(horizontal: isCompact ? 6 : 8, vertical: 3),
      decoration: tokens.getShapeDecoration(
        color: color.withValues(alpha: 0.14),
        radius: tokens.cardRadius * 0.35,
        side: BorderSide(
          color: color.withValues(alpha: 0.38),
          width: AppStroke.border,
        ),
      ),
      child: Text(
        StreamSourceClassifier.label(kind),
        style: TextStyle(
          color: color,
          fontSize: isCompact ? 9.5 : 10.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Centered modal popup dialog for selecting video quality tiers.
class PlayerQualityDialog extends StatelessWidget {
  final List<VideoTrack> videoTracks;
  final VideoTrack? activeVideoTrack;
  final List<String> fallbackQualities;
  final String currentQuality;
  final ValueChanged<VideoTrack> onVideoTrackSelected;

  const PlayerQualityDialog({
    super.key,
    this.videoTracks = const [],
    this.activeVideoTrack,
    this.fallbackQualities = const [],
    this.currentQuality = '',
    required this.onVideoTrackSelected,
  });

  static Future<void> show(
    BuildContext context, {
    List<VideoTrack> videoTracks = const [],
    VideoTrack? activeVideoTrack,
    List<String> fallbackQualities = const [],
    String currentQuality = '',
    required ValueChanged<VideoTrack> onVideoTrackSelected,
  }) {
    final tokens = context.tokens;
    return showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: tokens.shadowColor.withValues(alpha: 0.7),
      builder: (ctx) => PlayerQualityDialog(
        videoTracks: videoTracks,
        activeVideoTrack: activeVideoTrack,
        fallbackQualities: fallbackQualities,
        currentQuality: currentQuality,
        onVideoTrackSelected: onVideoTrackSelected,
      ),
    );
  }

  static String formatTrackLabel(
    VideoTrack track, {
    List<String> fallbackQualities = const [],
  }) {
    if (track.id == 'auto') return 'Auto (Adaptive)';
    if (track.h != null && track.h! > 0) {
      final res = '${track.h}p';
      if (track.w != null && track.w! > 0) {
        return '$res (${track.w}×${track.h})';
      }
      return res;
    }
    if (track.title != null && track.title!.isNotEmpty) {
      return track.title!;
    }
    final idNum = int.tryParse(track.id);
    if (idNum != null && idNum > 0 && idNum <= fallbackQualities.length) {
      return fallbackQualities[idNum - 1];
    }
    return 'Quality Tier ${track.id}';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final mediaQuery = MediaQuery.of(context);
    final screenHeight = mediaQuery.size.height;
    final screenWidth = mediaQuery.size.width;
    final isCompact = screenHeight < 550 || screenWidth < 500;
    final dialogWidth = (screenWidth * 0.90).clamp(320.0, 500.0);
    final dialogMaxHeight = (screenHeight * 0.85).clamp(240.0, 520.0);

    final selectableVideoTracks = PlaybackQuality.dedupeVideoTracks(
      videoTracks.where((t) {
        final l = (t.title ?? t.id).toLowerCase();
        return !l.contains('(no)') && l != 'no' && t.id != 'auto';
      }).toList(),
      active: activeVideoTrack,
    );

    final hasMultipleTracks = selectableVideoTracks.length > 1;
    final hasFallbackQualities = fallbackQualities.length > 1;

    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: dialogWidth,
          constraints: BoxConstraints(maxHeight: dialogMaxHeight),
          decoration: tokens.getShapeDecoration(
            color: tokens.surfaceElevated,
            radius: tokens.cardRadius + 8,
            side: BorderSide(
              color: tokens.borderSubtle,
              width: AppStroke.border,
            ),
          ),
          child: TvPopupScope(
            child: SafeArea(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompact ? 14 : 20,
                  vertical: isCompact ? 12 : 16,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Icon(
                                Icons.high_quality_rounded,
                                color: theme.colorScheme.primary,
                                size: isCompact ? 18 : 22,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Video Quality',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: isCompact ? 15 : 18,
                                    fontWeight: FontWeight.bold,
                                    color: tokens.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        TvFocusable(
                          shape: tokens.shapePill,
                          onTap: () {
                            if (Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            }
                          },
                          child: Padding(
                            padding: EdgeInsets.all(isCompact ? 4 : 6),
                            child: Icon(
                              Icons.close_rounded,
                              color: tokens.textSecondary,
                              size: isCompact ? 20 : 24,
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: isCompact ? 8 : 12),

                    // Quality choices list
                    Flexible(
                      child: ListView(
                        clipBehavior: Clip.none,
                        cacheExtent: 350.0,
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        children: [
                          if (hasMultipleTracks) ...[
                            () {
                              final hasSelectedTrack = selectableVideoTracks
                                  .any((t) => activeVideoTrack?.id == t.id);
                              final isAutoActive =
                                  activeVideoTrack == null ||
                                  activeVideoTrack?.id == 'auto' ||
                                  !hasSelectedTrack;

                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildQualityTile(
                                    context: context,
                                    theme: theme,
                                    tokens: tokens,
                                    isCompact: isCompact,
                                    label: 'Auto (Adaptive Bitrate)',
                                    subtitle:
                                        'Best network-responsive playback',
                                    badge: 'Recommended',
                                    isSelected: isAutoActive,
                                    autofocus: isAutoActive,
                                    onTap: () {
                                      if (Navigator.of(context).canPop()) {
                                        Navigator.of(context).pop();
                                      }
                                      onVideoTrackSelected(VideoTrack.auto());
                                    },
                                  ),
                                  SizedBox(height: isCompact ? 6 : 8),
                                  for (final track
                                      in selectableVideoTracks) ...[
                                    _buildQualityTile(
                                      context: context,
                                      theme: theme,
                                      tokens: tokens,
                                      isCompact: isCompact,
                                      label: formatTrackLabel(
                                        track,
                                        fallbackQualities: fallbackQualities,
                                      ),
                                      subtitle:
                                          track.bitrate != null &&
                                              track.bitrate! > 0
                                          ? '${(track.bitrate! / 1000000).toStringAsFixed(1)} Mbps'
                                          : (track.h != null && track.h! >= 1080
                                                ? 'Full HD (Higher bandwidth)'
                                                : (track.h != null &&
                                                          track.h! >= 720
                                                      ? 'Smooth playback (Recommended)'
                                                      : (track.h != null &&
                                                                track.h! > 0
                                                            ? 'Data saver / Lower bandwidth'
                                                            : null))),
                                      badge: track.h != null && track.h! >= 1080
                                          ? 'FHD'
                                          : (track.h != null && track.h! >= 720
                                                ? 'HD'
                                                : (track.h != null &&
                                                          track.h! > 0
                                                      ? 'SD'
                                                      : null)),
                                      isSelected:
                                          activeVideoTrack?.id == track.id,
                                      autofocus:
                                          !isAutoActive &&
                                          activeVideoTrack?.id == track.id,
                                      onTap: () {
                                        if (Navigator.of(context).canPop()) {
                                          Navigator.of(context).pop();
                                        }
                                        onVideoTrackSelected(track);
                                      },
                                    ),
                                    SizedBox(height: isCompact ? 6 : 8),
                                  ],
                                ],
                              );
                            }(),
                          ] else if (hasFallbackQualities) ...[
                            () {
                              final matchingFallbackIndex = fallbackQualities
                                  .indexWhere((q) {
                                    final h =
                                        int.tryParse(
                                          q.replaceAll(RegExp(r'[^0-9]'), ''),
                                        ) ??
                                        0;
                                    if (activeVideoTrack != null &&
                                        activeVideoTrack!.id != 'auto') {
                                      return (h > 0 &&
                                          activeVideoTrack!.h == h);
                                    }
                                    return h > 0 &&
                                        currentQuality.toLowerCase().contains(
                                          h.toString(),
                                        ) &&
                                        !currentQuality.toLowerCase().contains(
                                          'auto',
                                        );
                                  });
                              final isAutoActive =
                                  (activeVideoTrack?.id == 'auto') ||
                                  (activeVideoTrack == null &&
                                      matchingFallbackIndex == -1) ||
                                  currentQuality.toLowerCase().contains('auto');

                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildQualityTile(
                                    context: context,
                                    theme: theme,
                                    tokens: tokens,
                                    isCompact: isCompact,
                                    label: 'Auto (Adaptive Bitrate)',
                                    subtitle:
                                        'Best network-responsive playback',
                                    badge: 'Recommended',
                                    isSelected: isAutoActive,
                                    autofocus: isAutoActive,
                                    onTap: () {
                                      if (Navigator.of(context).canPop()) {
                                        Navigator.of(context).pop();
                                      }
                                      onVideoTrackSelected(VideoTrack.auto());
                                    },
                                  ),
                                  SizedBox(height: isCompact ? 6 : 8),
                                  for (
                                    int qIdx = 0;
                                    qIdx < fallbackQualities.length;
                                    qIdx++
                                  ) ...[
                                    () {
                                      final q = fallbackQualities[qIdx];
                                      final h =
                                          int.tryParse(
                                            q.replaceAll(RegExp(r'[^0-9]'), ''),
                                          ) ??
                                          0;
                                      final trackId = (qIdx + 1).toString();
                                      final matchingTrack =
                                          selectableVideoTracks
                                              .where(
                                                (t) =>
                                                    t.h == h || t.id == trackId,
                                              )
                                              .firstOrNull;
                                      final targetTrack =
                                          matchingTrack ??
                                          VideoTrack(
                                            trackId,
                                            q,
                                            null,
                                            h: h > 0 ? h : null,
                                          );
                                      final isSelected =
                                          qIdx == matchingFallbackIndex;
                                      final badge = h >= 1080
                                          ? 'FHD'
                                          : (h >= 720
                                                ? 'HD'
                                                : (h > 0 ? 'SD' : null));
                                      final subtitle = h >= 1080
                                          ? 'Full HD (Higher bandwidth)'
                                          : (h >= 720
                                                ? 'Smooth playback (Recommended)'
                                                : (h > 0
                                                      ? 'Data saver / Lower bandwidth'
                                                      : null));

                                      return Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _buildQualityTile(
                                            context: context,
                                            theme: theme,
                                            tokens: tokens,
                                            isCompact: isCompact,
                                            label: q,
                                            subtitle: subtitle,
                                            badge: badge,
                                            isSelected: isSelected,
                                            autofocus: isSelected,
                                            onTap: () {
                                              if (Navigator.of(
                                                context,
                                              ).canPop()) {
                                                Navigator.of(context).pop();
                                              }
                                              onVideoTrackSelected(targetTrack);
                                            },
                                          ),
                                          SizedBox(height: isCompact ? 6 : 8),
                                        ],
                                      );
                                    }(),
                                  ],
                                ],
                              );
                            }(),
                          ] else ...[
                            _buildQualityTile(
                              context: context,
                              theme: theme,
                              tokens: tokens,
                              isCompact: isCompact,
                              label: currentQuality.isNotEmpty
                                  ? currentQuality
                                  : 'Auto (Adaptive)',
                              subtitle: 'Hardware-accelerated optimal stream',
                              badge: 'DIRECT',
                              isSelected: true,
                              autofocus: true,
                              onTap: () {
                                if (Navigator.of(context).canPop()) {
                                  Navigator.of(context).pop();
                                }
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildQualityTile({
    required BuildContext context,
    required ThemeData theme,
    required AppDesignTokens tokens,
    required bool isCompact,
    required String label,
    String? subtitle,
    String? badge,
    required bool isSelected,
    required bool autofocus,
    required VoidCallback onTap,
  }) {
    return TvFocusable(
      autofocus: autofocus,
      scaleFactor: 1.04,
      shape: tokens.shapeSm,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 10 : 14,
          vertical: isCompact ? 8 : 12,
        ),
        decoration: tokens.getShapeDecoration(
          color: isSelected
              ? theme.colorScheme.primary.withValues(alpha: 0.15)
              : tokens.surfaceCard.withValues(alpha: 0.5),
          radius: tokens.cardRadius * 0.7,
          side: BorderSide(
            color: isSelected ? theme.colorScheme.primary : tokens.borderSubtle,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              isSelected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: isSelected ? theme.colorScheme.primary : tokens.textMuted,
              size: isCompact ? 18 : 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: isSelected
                                ? theme.colorScheme.primary
                                : tokens.textPrimary,
                            fontWeight: FontWeight.bold,
                            fontSize: isCompact ? 13 : 14,
                          ),
                        ),
                      ),
                      if (badge != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: tokens.getShapeDecoration(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.2,
                            ),
                            radius: tokens.cardRadius * 0.4,
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              color: theme.colorScheme.primary,
                              fontSize: isCompact ? 10 : 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (subtitle != null && subtitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textMuted,
                          fontSize: isCompact ? 11 : 12,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Backwards-compatible facade for modal server & quality selection.
class PlayerServerSheet extends StatelessWidget {
  final List<StreamSource> sources;
  final int currentSourceIndex;
  final ValueChanged<int>? onSourceSelected;
  final List<VideoTrack> videoTracks;
  final VideoTrack? activeVideoTrack;
  final ValueChanged<VideoTrack>? onVideoTrackSelected;
  final PlayerServerSheetSection initialSection;
  final bool autoProbe;

  const PlayerServerSheet({
    super.key,
    this.sources = const [],
    this.currentSourceIndex = 0,
    this.onSourceSelected,
    this.videoTracks = const [],
    this.activeVideoTrack,
    this.onVideoTrackSelected,
    this.initialSection = PlayerServerSheetSection.servers,
    this.autoProbe = true,
  });

  static Future<void> show(
    BuildContext context, {
    required List<StreamSource> sources,
    required int currentSourceIndex,
    required ValueChanged<int> onSourceSelected,
    List<VideoTrack> videoTracks = const [],
    VideoTrack? activeVideoTrack,
    ValueChanged<VideoTrack>? onVideoTrackSelected,
    PlayerServerSheetSection initialSection = PlayerServerSheetSection.servers,
    bool autoProbe = true,
  }) {
    if (initialSection == PlayerServerSheetSection.quality &&
        onVideoTrackSelected != null) {
      final currentSource =
          sources.isNotEmpty &&
              currentSourceIndex >= 0 &&
              currentSourceIndex < sources.length
          ? sources[currentSourceIndex]
          : null;
      return PlayerQualityDialog.show(
        context,
        videoTracks: videoTracks,
        activeVideoTrack: activeVideoTrack,
        fallbackQualities: currentSource?.availableQualities ?? const [],
        currentQuality: currentSource?.quality ?? '',
        onVideoTrackSelected: onVideoTrackSelected,
      );
    }

    return PlayerServerDialog.show(
      context,
      sources: sources,
      currentSourceIndex: currentSourceIndex,
      onSourceSelected: onSourceSelected,
      autoProbe: autoProbe,
    );
  }

  static String formatTrackLabel(
    VideoTrack track, {
    List<String> fallbackQualities = const [],
  }) {
    return PlayerQualityDialog.formatTrackLabel(
      track,
      fallbackQualities: fallbackQualities,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (initialSection == PlayerServerSheetSection.quality &&
        onVideoTrackSelected != null) {
      final currentSource =
          sources.isNotEmpty &&
              currentSourceIndex >= 0 &&
              currentSourceIndex < sources.length
          ? sources[currentSourceIndex]
          : null;
      return PlayerQualityDialog(
        videoTracks: videoTracks,
        activeVideoTrack: activeVideoTrack,
        fallbackQualities: currentSource?.availableQualities ?? const [],
        currentQuality: currentSource?.quality ?? '',
        onVideoTrackSelected: onVideoTrackSelected!,
      );
    }

    return PlayerServerDialog(
      sources: sources,
      currentSourceIndex: currentSourceIndex,
      onSourceSelected: onSourceSelected ?? (_) {},
      autoProbe: autoProbe,
    );
  }
}
