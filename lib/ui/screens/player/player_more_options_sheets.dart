import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../models/subtitle_style_preferences.dart';
import '../../../providers/app_provider.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/app_button.dart';
import '../../widgets/app_toggle.dart';
import '../../widgets/tv/tv_popup_scope.dart';
import '../../widgets/tv_focusable.dart';

/// Shared dialog shell for the advanced player options that live under More.
///
/// Exactly one focusable (Done) autofocuses so D-pad users can always dismiss
/// the dialog safely; the controls above are reached with Up.
class _PlayerOptionDialogShell extends StatelessWidget {
  const _PlayerOptionDialogShell({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return TvPopupScope(
      child: Dialog(
        backgroundColor: tokens.surfaceElevated,
        shape: tokens.getShapeBorder(
          radius: tokens.cardRadius + 8,
          side: BorderSide(color: tokens.borderSubtle, width: AppStroke.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: tokens.primaryAccent, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: tokens.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Flexible(child: SingleChildScrollView(child: child)),
                const SizedBox(height: 14),
                Align(
                  alignment: Alignment.centerRight,
                  child: AppButton.primary(
                    label: 'Done',
                    icon: const Icon(Icons.check_rounded),
                    size: AppButtonSize.sm,
                    autofocus: true,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OptionChip extends StatelessWidget {
  const _OptionChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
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
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
        decoration: tokens.getShapeDecoration(
          color: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.2)
              : tokens.surfaceCard,
          radius: tokens.cardRadius * 0.8,
          side: BorderSide(
            color: selected ? theme.colorScheme.primary : tokens.borderSubtle,
            width: selected ? AppStroke.focus : AppStroke.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? theme.colorScheme.primary : tokens.textPrimary,
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _OptionSectionLabel extends StatelessWidget {
  const _OptionSectionLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        color: context.tokens.textMuted,
        fontSize: 10.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.7,
      ),
    );
  }
}

/// Audio enhancements previously tucked into the Audio & Subtitles sheet.
class PlayerAudioEnhancementsDialog extends StatefulWidget {
  const PlayerAudioEnhancementsDialog({
    super.key,
    required this.initialNightMode,
    required this.initialVolume,
    required this.onToggleNightMode,
    required this.onVolumeChanged,
  });

  final bool initialNightMode;
  final double initialVolume;
  final ValueChanged<bool> onToggleNightMode;
  final ValueChanged<double> onVolumeChanged;

  static Future<void> show(
    BuildContext context, {
    required bool initialNightMode,
    required double initialVolume,
    required ValueChanged<bool> onToggleNightMode,
    required ValueChanged<double> onVolumeChanged,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => PlayerAudioEnhancementsDialog(
        initialNightMode: initialNightMode,
        initialVolume: initialVolume,
        onToggleNightMode: onToggleNightMode,
        onVolumeChanged: onVolumeChanged,
      ),
    );
  }

  @override
  State<PlayerAudioEnhancementsDialog> createState() =>
      _PlayerAudioEnhancementsDialogState();
}

class _PlayerAudioEnhancementsDialogState
    extends State<PlayerAudioEnhancementsDialog> {
  late bool _nightMode;
  late double _volume;

  @override
  void initState() {
    super.initState();
    _nightMode = widget.initialNightMode;
    _volume = widget.initialVolume;
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return _PlayerOptionDialogShell(
      title: 'Audio Enhancements',
      icon: Icons.graphic_eq_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.record_voice_over_rounded,
                color: tokens.textSecondary,
                size: 19,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Night Mode (Dialogue Boost)',
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Compresses loud effects and clarifies speech',
                      style: TextStyle(color: tokens.textMuted, fontSize: 11),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              AppToggle(
                value: _nightMode,
                onChanged: (value) {
                  setState(() => _nightMode = value);
                  widget.onToggleNightMode(value);
                },
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Icon(
                Icons.volume_up_rounded,
                color: tokens.primaryAccent,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Volume Boost',
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                '${_volume.toInt()}%',
                style: TextStyle(
                  color: theme.colorScheme.primary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [100.0, 125.0, 150.0, 200.0].map((volume) {
              final selected = (_volume - volume).abs() < 1.0;
              return _OptionChip(
                label: '${volume.toInt()}%',
                selected: selected,
                onTap: () {
                  setState(() => _volume = volume);
                  widget.onVolumeChanged(volume);
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          Text(
            'Changes apply instantly during playback.',
            style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

/// Audio or subtitle timing offset, previously under each column of the
/// Audio & Subtitles sheet.
class PlayerSyncDelayDialog extends StatefulWidget {
  const PlayerSyncDelayDialog({
    super.key,
    required this.title,
    required this.icon,
    required this.initialDelay,
    required this.minDelay,
    required this.maxDelay,
    required this.onChanged,
  });

  final String title;
  final IconData icon;
  final double initialDelay;
  final double minDelay;
  final double maxDelay;
  final ValueChanged<double> onChanged;

  static Future<void> show(
    BuildContext context, {
    required String title,
    required IconData icon,
    required double initialDelay,
    required double minDelay,
    required double maxDelay,
    required ValueChanged<double> onChanged,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => PlayerSyncDelayDialog(
        title: title,
        icon: icon,
        initialDelay: initialDelay,
        minDelay: minDelay,
        maxDelay: maxDelay,
        onChanged: onChanged,
      ),
    );
  }

  @override
  State<PlayerSyncDelayDialog> createState() => _PlayerSyncDelayDialogState();
}

class _PlayerSyncDelayDialogState extends State<PlayerSyncDelayDialog> {
  late double _delay;

  @override
  void initState() {
    super.initState();
    _delay = widget.initialDelay;
  }

  void _setDelay(double next) {
    final clamped = double.parse(
      next.clamp(widget.minDelay, widget.maxDelay).toStringAsFixed(2),
    );
    if (clamped == _delay) return;
    setState(() => _delay = clamped);
    widget.onChanged(clamped);
  }

  String get _statusText {
    if (_delay.abs() < 0.005) return '0.0s (In Sync)';
    if (_delay > 0) return '+${_delay.toStringAsFixed(1)}s (Delayed)';
    return '${_delay.toStringAsFixed(1)}s (Advanced)';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return _PlayerOptionDialogShell(
      title: widget.title,
      icon: widget.icon,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: tokens.getShapeDecoration(
              color: tokens.surfaceCard,
              radius: tokens.cardRadius,
              side: BorderSide(
                color: tokens.borderSubtle,
                width: AppStroke.border,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.timer_outlined,
                  color: tokens.textSecondary,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Sync timing offset',
                    style: TextStyle(
                      color: tokens.textSecondary,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  _statusText,
                  style: TextStyle(
                    color: _delay.abs() < 0.005
                        ? tokens.textMuted
                        : theme.colorScheme.primary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _OptionChip(
                label: '-0.5s',
                selected: false,
                onTap: () => _setDelay(_delay - 0.5),
              ),
              _OptionChip(
                label: '-0.1s',
                selected: false,
                onTap: () => _setDelay(_delay - 0.1),
              ),
              _OptionChip(
                label: 'Reset',
                selected: false,
                onTap: () => _setDelay(0.0),
              ),
              _OptionChip(
                label: '+0.1s',
                selected: false,
                onTap: () => _setDelay(_delay + 0.1),
              ),
              _OptionChip(
                label: '+0.5s',
                selected: false,
                onTap: () => _setDelay(_delay + 0.5),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Positive values delay this track; negative values advance it. '
            'Changes apply instantly.',
            style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

/// Subtitle appearance controls moved out of the Audio & Subtitles sheet.
class PlayerSubtitleStyleDialog extends StatelessWidget {
  const PlayerSubtitleStyleDialog({super.key, this.onStyleChanged});

  final ValueChanged<SubtitleStylePreferences>? onStyleChanged;

  static Future<void> show(
    BuildContext context, {
    ValueChanged<SubtitleStylePreferences>? onStyleChanged,
  }) {
    return showDialog<void>(
      context: context,
      builder: (_) => PlayerSubtitleStyleDialog(onStyleChanged: onStyleChanged),
    );
  }

  @override
  Widget build(BuildContext context) {
    final appProv = context.watch<AppProvider>();
    final style = appProv.subtitleStyle;
    final tokens = context.tokens;

    void update(SubtitleStylePreferences next) {
      unawaited(appProv.setSubtitleStyle(next));
      onStyleChanged?.call(next);
    }

    return _PlayerOptionDialogShell(
      title: 'Subtitle Appearance & Styling',
      icon: Icons.palette_rounded,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
            decoration: tokens.getShapeDecoration(
              color: tokens.canvasBackground.withValues(alpha: 0.85),
              radius: tokens.cardRadius,
              side: BorderSide(
                color: tokens.borderSubtle.withValues(alpha: 0.5),
                width: AppStroke.border,
              ),
            ),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: tokens.getShapeDecoration(
                  color: style.resolveBackgroundColor(),
                  radius: tokens.cardRadius * 0.4,
                ),
                child: Text(
                  'Exalere Subtitle Preview Text',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize:
                        (style.fontSize * (appProv.isTvMode ? 1.05 : 0.85))
                            .clamp(13.0, 32.0),
                    color: style.resolveTextColor(context),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
                    shadows: style.resolveShadows(tokens.shadowColor),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          const _OptionSectionLabel('TEXT SIZE'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _OptionChip(
                label: 'Small',
                selected: style.fontSize <= 18.5,
                onTap: () => update(style.copyWith(fontSize: 18.0)),
              ),
              _OptionChip(
                label: 'Medium',
                selected: style.fontSize > 18.5 && style.fontSize <= 23.0,
                onTap: () => update(style.copyWith(fontSize: 22.0)),
              ),
              _OptionChip(
                label: 'Large',
                selected: style.fontSize > 23.0 && style.fontSize <= 27.5,
                onTap: () => update(style.copyWith(fontSize: 26.0)),
              ),
              _OptionChip(
                label: 'Extra Large',
                selected: style.fontSize > 27.5,
                onTap: () => update(style.copyWith(fontSize: 30.0)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _OptionSectionLabel('TEXT COLOR'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _OptionChip(
                label: 'White',
                selected: style.colorPreset.toLowerCase() == 'white',
                onTap: () => update(style.copyWith(colorPreset: 'white')),
              ),
              _OptionChip(
                label: 'Yellow',
                selected: style.colorPreset.toLowerCase() == 'yellow',
                onTap: () => update(style.copyWith(colorPreset: 'yellow')),
              ),
              _OptionChip(
                label: 'Cyan',
                selected: style.colorPreset.toLowerCase() == 'cyan',
                onTap: () => update(style.copyWith(colorPreset: 'cyan')),
              ),
              _OptionChip(
                label: 'Green',
                selected: style.colorPreset.toLowerCase() == 'green',
                onTap: () => update(style.copyWith(colorPreset: 'green')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _OptionSectionLabel('BACKGROUND SHIELD'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _OptionChip(
                label: 'None',
                selected: style.backgroundOpacity <= 0.05,
                onTap: () => update(style.copyWith(backgroundOpacity: 0.0)),
              ),
              _OptionChip(
                label: 'Subtle (35%)',
                selected:
                    style.backgroundOpacity > 0.05 &&
                    style.backgroundOpacity <= 0.5,
                onTap: () => update(style.copyWith(backgroundOpacity: 0.35)),
              ),
              _OptionChip(
                label: 'Dark (70%)',
                selected: style.backgroundOpacity > 0.5,
                onTap: () => update(style.copyWith(backgroundOpacity: 0.70)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _OptionSectionLabel('OUTLINE & SHADOW'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _OptionChip(
                label: 'None',
                selected: style.shadowStrength.toLowerCase() == 'none',
                onTap: () => update(style.copyWith(shadowStrength: 'none')),
              ),
              _OptionChip(
                label: 'Subtle',
                selected: style.shadowStrength.toLowerCase() == 'subtle',
                onTap: () => update(style.copyWith(shadowStrength: 'subtle')),
              ),
              _OptionChip(
                label: 'Strong',
                selected: style.shadowStrength.toLowerCase() == 'strong',
                onTap: () => update(style.copyWith(shadowStrength: 'strong')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Changes save automatically and apply to the active player.',
            style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}
