import 'package:flutter/widgets.dart';

/// Pure policy deciding when playback should pause because the app lost focus.
///
/// Kept separate from [PlayerScreen] so the decision is unit-testable without
/// initialising the native media player.
class PlayerFocusPausePolicy {
  const PlayerFocusPausePolicy._();

  /// Lifecycle states that mean the app is no longer the focused foreground app.
  static bool isFocusLost(AppLifecycleState state) =>
      state == AppLifecycleState.inactive ||
      state == AppLifecycleState.hidden ||
      state == AppLifecycleState.paused ||
      state == AppLifecycleState.detached;

  /// Whether a runtime focus loss should pause playback.
  ///
  /// Explicit background playback and Android Picture-in-Picture are the two
  /// cases where video is intentionally allowed to keep running.
  static bool shouldPause({
    required bool backgroundPlayback,
    required bool inPip,
  }) => !backgroundPlayback && !inPip;
}
