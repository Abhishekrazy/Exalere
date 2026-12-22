import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:exalere/services/player_focus_pause_policy.dart';
import 'package:exalere/services/window_service.dart';

void main() {
  group('PlayerFocusPausePolicy', () {
    test('treats inactive, hidden, paused and detached as focus lost', () {
      expect(
        PlayerFocusPausePolicy.isFocusLost(AppLifecycleState.inactive),
        isTrue,
      );
      expect(
        PlayerFocusPausePolicy.isFocusLost(AppLifecycleState.hidden),
        isTrue,
      );
      expect(
        PlayerFocusPausePolicy.isFocusLost(AppLifecycleState.paused),
        isTrue,
      );
      expect(
        PlayerFocusPausePolicy.isFocusLost(AppLifecycleState.detached),
        isTrue,
      );
      expect(
        PlayerFocusPausePolicy.isFocusLost(AppLifecycleState.resumed),
        isFalse,
      );
    });

    test('pauses by default on focus loss', () {
      expect(
        PlayerFocusPausePolicy.shouldPause(
          backgroundPlayback: false,
          inPip: false,
        ),
        isTrue,
      );
    });

    test('respects explicit background playback', () {
      expect(
        PlayerFocusPausePolicy.shouldPause(
          backgroundPlayback: true,
          inPip: false,
        ),
        isFalse,
      );
    });

    test('does not pause video that is visible in PiP', () {
      expect(
        PlayerFocusPausePolicy.shouldPause(
          backgroundPlayback: false,
          inPip: true,
        ),
        isFalse,
      );
      expect(
        PlayerFocusPausePolicy.shouldPause(
          backgroundPlayback: true,
          inPip: true,
        ),
        isFalse,
      );
    });
  });

  test('WindowService focus lookup is safe to query', () {
    expect(WindowService().isWindowFocused, isA<bool>());
  });
}
