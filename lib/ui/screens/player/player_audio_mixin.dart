import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import '../../../models/media_details.dart';
import '../../../models/media_item.dart';
import '../../../models/stream_source.dart';
import '../../../models/subtitle_style_preferences.dart';
import '../../../providers/app_provider.dart';
import '../../../services/libmpv_helper.dart';
import '../../../services/opensubtitles_service.dart';
import '../../../services/provider_registry.dart';
import '../../../services/video_cache_service.dart';
import 'player_audio_subtitles_sheet.dart';
import 'player_audio_tuner_sheet.dart';
import 'player_more_options_sheets.dart';
import 'player_picture_tuner_sheet.dart';
import 'player_playback_helper.dart';

/// Mixin encapsulating audio tracks, external subtitles, audio dubs, and default language auto-selection.
mixin PlayerAudioMixin<T extends StatefulWidget> on State<T> {
  MediaItem get mediaItem;
  Player get player;
  int? get currentSeason;

  int? get currentEpisode;
  MediaDetails? get mediaDetails;

  void showToast(String message);
  bool pauseForModal();
  void resumeAfterModal(bool wasPlaying);
  void onDubStreamsLoaded(List<StreamSource> newSources, StreamSource active);
  void onDubPlaybackReady();
  void handlePlaybackFailure(String reason);

  Tracks tracks = const Tracks();
  List<SubtitleOption> externalSubtitles = [];
  bool subtitlesEnabled = true;
  SubtitleTrack? activeSubtitleTrack;
  SubtitleOption? activeExternalSubtitle;
  List<AudioTrackOption> availableDubs = [];
  AudioTrack? activeAudioTrack;
  AudioTrackOption? activeDubOption;
  String? activeAudioLabel;
  bool isSwitchingAudio = false;
  bool hasAutoSelectedAudio = false;
  double subtitleDelay = 0.0;
  double audioDelay = 0.0;
  bool nightModeEnabled = false;
  AudioFilterPreset activeAudioPreset = AudioFilterPreset.flat;
  double audioVolumeBoost = 100.0;
  bool isAudioOnly = false;
  bool isStatsOverlayVisible = false;
  int pictureBrightness = 0;
  int pictureContrast = 0;
  int pictureSaturation = 0;
  int pictureGamma = 0;

  void toggleStatsOverlay() {
    isStatsOverlayVisible = !isStatsOverlayVisible;
    if (mounted) setState(() {});
  }

  void toggleAudioOnly([bool? enable]) {
    isAudioOnly = enable ?? !isAudioOnly;
    if (mounted) setState(() {});
    showToast(
      isAudioOnly ? 'Audio-Only Mode Enabled' : 'Video Display Restored',
    );
  }

  Future<void> setAudioPreset(
    AudioFilterPreset preset,
    double volumeBoost,
  ) async {
    activeAudioPreset = preset;
    audioVolumeBoost = volumeBoost;
    nightModeEnabled =
        preset == AudioFilterPreset.nightMode ||
        preset == AudioFilterPreset.lateNightWhisper;

    if (player.platform is NativePlayer) {
      try {
        final native = player.platform as NativePlayer;
        await native.setProperty('af', preset.mpvFilter);
        final baseVolume = 100.0;
        final targetVolume = (baseVolume * (volumeBoost / 100.0)).clamp(
          0.0,
          200.0,
        );
        await player.setVolume(targetVolume);
      } catch (e) {
        debugPrint('[PlayerAudioMixin] Error setting audio filter: $e');
      }
    }
    if (mounted) setState(() {});
    showToast('Applied ${preset.label}');
  }

  void showAudioTunerModal() {
    final wasPlaying = pauseForModal();
    PlayerAudioTunerSheet.show(
      context: context,
      currentPreset: activeAudioPreset,
      currentVolumeBoost: audioVolumeBoost,
      onApply: (preset, boost) {
        setAudioPreset(preset, boost);
      },
    ).whenComplete(() => resumeAfterModal(wasPlaying));
  }

  Future<void> showAudioEnhancementsModal() async {
    final wasPlaying = pauseForModal();
    await PlayerAudioEnhancementsDialog.show(
      context,
      initialNightMode: nightModeEnabled,
      initialVolume: audioVolumeBoost,
      onToggleNightMode: (enabled) => toggleNightMode(enabled),
      onVolumeChanged: (volume) => setVolumeBoost(volume),
    );
    resumeAfterModal(wasPlaying);
  }

  Future<void> showAudioSyncDelayModal() async {
    final wasPlaying = pauseForModal();
    await PlayerSyncDelayDialog.show(
      context,
      title: 'Audio Sync Delay',
      icon: Icons.sync_rounded,
      initialDelay: audioDelay,
      minDelay: -5.0,
      maxDelay: 5.0,
      onChanged: (delay) => setAudioDelay(delay),
    );
    resumeAfterModal(wasPlaying);
  }

  Future<void> showSubtitleSyncDelayModal() async {
    final wasPlaying = pauseForModal();
    await PlayerSyncDelayDialog.show(
      context,
      title: 'Subtitle Sync Delay',
      icon: Icons.subtitles_rounded,
      initialDelay: subtitleDelay,
      minDelay: -10.0,
      maxDelay: 10.0,
      onChanged: (delay) => setSubtitleDelay(delay),
    );
    resumeAfterModal(wasPlaying);
  }

  Future<void> showSubtitleStyleModal() async {
    final wasPlaying = pauseForModal();
    await PlayerSubtitleStyleDialog.show(
      context,
      onStyleChanged: (style) {
        final appProv = context.read<AppProvider>();
        unawaited(applySubtitleStyleToPlayer(style, isTv: appProv.isTvMode));
      },
    );
    resumeAfterModal(wasPlaying);
  }

  Future<void> setPictureTuning({
    int? brightness,
    int? contrast,
    int? saturation,
    int? gamma,
  }) async {
    if (brightness != null) pictureBrightness = brightness.clamp(-100, 100);
    if (contrast != null) pictureContrast = contrast.clamp(-100, 100);
    if (saturation != null) pictureSaturation = saturation.clamp(-100, 100);
    if (gamma != null) pictureGamma = gamma.clamp(-100, 100);

    if (player.platform is NativePlayer) {
      try {
        final native = player.platform as NativePlayer;
        await native.setProperty('brightness', pictureBrightness.toString());
        await native.setProperty('contrast', pictureContrast.toString());
        await native.setProperty('saturation', pictureSaturation.toString());
        await native.setProperty('gamma', pictureGamma.toString());
      } catch (e) {
        debugPrint('[PlayerAudioMixin] Error setting picture tuning: $e');
      }
    }
    if (mounted) setState(() {});
  }

  void showPictureTunerModal() {
    final wasPlaying = pauseForModal();
    PlayerPictureTunerSheet.show(
      context: context,
      initialBrightness: pictureBrightness,
      initialContrast: pictureContrast,
      initialSaturation: pictureSaturation,
      initialGamma: pictureGamma,
      onChanged: (b, c, s, g) {
        setPictureTuning(brightness: b, contrast: c, saturation: s, gamma: g);
      },
    ).whenComplete(() => resumeAfterModal(wasPlaying));
  }

  Future<void> toggleNightMode([bool? enable]) async {
    final target = enable ?? !nightModeEnabled;
    nightModeEnabled = target;
    if (player.platform is NativePlayer) {
      try {
        final native = player.platform as NativePlayer;
        if (target) {
          // Dynamic Audio Normalizer filter (compresses dynamic range & clarifies dialogue)
          await native.setProperty('af', 'lavfi=[dynaudnorm=f=150:g=15]');
        } else {
          await native.setProperty('af', '');
        }
      } catch (e) {
        debugPrint('[PlayerAudioMixin] Error setting night mode filter: $e');
      }
    }
    if (mounted) setState(() {});
    showToast(
      target
          ? 'Night Mode (Dialogue Boost) On'
          : 'Night Mode (Dialogue Boost) Off',
    );
  }

  Future<void> setVolumeBoost(double volumePercent) async {
    audioVolumeBoost = volumePercent.clamp(50.0, 200.0);
    if (player.platform is NativePlayer) {
      try {
        final native = player.platform as NativePlayer;
        await native.setProperty('volume-max', '200');
        await native.setProperty('volume', audioVolumeBoost.toString());
      } catch (e) {
        debugPrint('[PlayerAudioMixin] Error setting volume boost: $e');
      }
    }
    player.setVolume(audioVolumeBoost.clamp(0.0, 100.0));
    if (mounted) setState(() {});
    showToast('Audio volume: ${audioVolumeBoost.toInt()}%');
  }

  Future<void> setSubtitleDelay(double delay) async {
    final clamped = double.parse(delay.clamp(-10.0, 10.0).toStringAsFixed(2));
    subtitleDelay = clamped;
    if (player.platform is NativePlayer) {
      try {
        final native = player.platform as NativePlayer;
        await native.setProperty('sub-delay', clamped.toString());
      } catch (e) {
        debugPrint('[PlayerAudioMixin] Error setting sub-delay: $e');
      }
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> setAudioDelay(double delay) async {
    final clamped = double.parse(delay.clamp(-5.0, 5.0).toStringAsFixed(2));
    audioDelay = clamped;
    if (player.platform is NativePlayer) {
      try {
        final native = player.platform as NativePlayer;
        await native.setProperty('audio-delay', clamped.toString());
      } catch (e) {
        debugPrint('[PlayerAudioMixin] Error setting audio-delay: $e');
      }
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> applySubtitleStyleToPlayer(
    SubtitleStylePreferences style, {
    bool isTv = false,
  }) async {
    if (player.platform is NativePlayer) {
      try {
        final native = player.platform as NativePlayer;
        final mpvProps = style.toMpvProperties(isTv: isTv);
        for (final entry in mpvProps.entries) {
          await native.setProperty(entry.key, entry.value);
        }
      } catch (e) {
        debugPrint('[PlayerAudioMixin] Error setting mpv subtitle styles: $e');
      }
    }
  }

  Future<void> loadSubtitlesAndDubs({
    required String mediaId,
    String? resourceId,
    int? season,
    int? episode,
    String? imdbId,
    List<SubtitleOption> initialSubtitles = const [],
  }) async {
    subtitleDelay = 0.0;
    audioDelay = 0.0;
    if (mounted) {
      final appProv = context.read<AppProvider>();
      unawaited(
        applySubtitleStyleToPlayer(
          appProv.subtitleStyle,
          isTv: appProv.isTvMode,
        ),
      );
    }
    // 1. Pre-seed external subtitles if provided by stream source
    final List<SubtitleOption> collected = List.from(initialSubtitles);
    final Set<String> seenUrls = collected.map((s) => s.url).toSet();

    if (mounted && collected.isNotEmpty) {
      setState(() => externalSubtitles = List.unmodifiable(collected));
      checkAndApplyDefaultSubtitle();
    }

    // 2. Fetch external subtitles across active plugins and OpenSubtitles in parallel
    final futures = <Future<List<SubtitleOption>>>[];

    // Generic provider subtitle resolution (queries all active providers supporting subtitles)
    futures.add(
      ProviderRegistry().getSubtitles(
        subjectId: mediaId,
        resourceId: resourceId,
        season: season ?? currentSeason ?? 0,
        episode: episode ?? currentEpisode ?? 0,
        imdbId: imdbId,
      ),
    );

    // OpenSubtitles v3 (if IMDb ID available)
    if (imdbId != null && imdbId.startsWith('tt')) {
      futures.add(
        OpenSubtitlesService().getSubtitles(
          imdbId: imdbId,
          isSeries: (season ?? currentSeason ?? 0) > 0,
          season: season ?? currentSeason,
          episode: episode ?? currentEpisode,
        ),
      );
    }

    try {
      final results = await Future.wait(futures);
      for (final list in results) {
        for (final sub in list) {
          if (seenUrls.add(sub.url)) {
            collected.add(sub);
          }
        }
      }
      if (mounted) {
        setState(() => externalSubtitles = List.unmodifiable(collected));
        checkAndApplyDefaultSubtitle();
      }
    } catch (e) {
      debugPrint('[PlayerAudioMixin] Error fetching subtitles: $e');
    }

    // 3. Load available audio dubs from details
    final details =
        mediaDetails ?? await ProviderRegistry().getDetails(mediaId);

    if (mounted && details != null && details.dubs.isNotEmpty) {
      setState(() => availableDubs = details.dubs);
    }
    if (mounted) {
      checkAndApplyDefaultAudioLanguage();
    }
  }

  void checkAndApplyDefaultSubtitle() {
    if (!mounted || !subtitlesEnabled) return;
    if (activeSubtitleTrack != null || activeExternalSubtitle != null) return;

    final validTracks = tracks.subtitle.where((t) {
      final l = (t.title ?? t.language ?? t.id).toLowerCase();
      return !l.contains('(no)') && l != 'no';
    }).toList();

    // 1. Try embedded track matching English
    for (final track in validTracks) {
      if (LanguageMatcher.isLanguageMatch(
        'English',
        title: track.title,
        language: track.language,
      )) {
        player.setSubtitleTrack(track);
        if (mounted) {
          setState(() {
            activeSubtitleTrack = track;
            activeExternalSubtitle = null;
          });
        }
        return;
      }
    }

    // 2. Try external subtitle matching English
    if (externalSubtitles.isNotEmpty) {
      final engSub = externalSubtitles.firstWhere(
        (s) => LanguageMatcher.isLanguageMatch(
          'English',
          title: s.name,
          language: s.language,
        ),
        orElse: () => externalSubtitles.first,
      );
      selectExternalSubtitle(engSub, showNotification: false);
      return;
    }

    // 3. Fallback to first available embedded track
    if (validTracks.isNotEmpty) {
      final first = validTracks.first;
      player.setSubtitleTrack(first);
      if (mounted) {
        setState(() {
          activeSubtitleTrack = first;
          activeExternalSubtitle = null;
        });
      }
    }
  }

  void toggleSubtitleOnOff() {
    if (subtitlesEnabled) {
      player.setSubtitleTrack(SubtitleTrack.no());
      setState(() {
        subtitlesEnabled = false;
        activeSubtitleTrack = null;
        activeExternalSubtitle = null;
      });
      showToast('Subtitles Off');
    } else {
      setState(() => subtitlesEnabled = true);
      if (activeExternalSubtitle != null) {
        selectExternalSubtitle(activeExternalSubtitle!);
      } else if (activeSubtitleTrack != null) {
        player.setSubtitleTrack(activeSubtitleTrack!);
        showToast('Subtitles On');
      } else {
        checkAndApplyDefaultSubtitle();
        showToast('Subtitles On');
      }
    }
  }

  Future<void> selectExternalSubtitle(
    SubtitleOption sub, {
    bool showNotification = true,
  }) async {
    try {
      final track = SubtitleTrack.uri(
        sub.url,
        title: sub.name,
        language: sub.language,
      );
      await player.setSubtitleTrack(track);
      if (mounted) {
        setState(() {
          subtitlesEnabled = true;
          activeSubtitleTrack = track;
          activeExternalSubtitle = sub;
        });
        if (showNotification) {
          showToast('Subtitle: ${sub.name}');
        }
      }
    } catch (e) {
      debugPrint('Error setting subtitle: $e');
    }
  }

  Future<void> selectAudioTrack(AudioTrack track, String label) async {
    if (isSwitchingAudio) return;
    setState(() => isSwitchingAudio = true);
    try {
      await player.setAudioTrack(track);
      if (mounted) {
        setState(() {
          activeAudioTrack = track;
          activeDubOption = null;
          activeAudioLabel = label;
        });
        showToast('Audio track: $label');
      }
    } catch (e) {
      debugPrint('Error selecting audio track: $e');
      if (mounted) {
        showToast('Could not switch audio: $e');
      }
    } finally {
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) setState(() => isSwitchingAudio = false);
      });
    }
  }

  Future<void> switchDubLanguage(AudioTrackOption dub) async {
    if (isSwitchingAudio) return;
    setState(() => isSwitchingAudio = true);
    showToast('Switching to ${dub.label} audio...');

    try {
      final currentPos = player.state.position.inSeconds;
      final dubStreams = await ProviderRegistry().resolveStreams(
        subjectId: dub.subjectId,
        season: currentSeason ?? 0,
        episode: currentEpisode ?? 0,
      );

      if (dubStreams.isNotEmpty && mounted) {
        final newSource = dubStreams.first;

        if (Platform.isWindows) {
          LibMpvHelper.ensureCriticalSectionsInitialized();
        }

        try {
          await player.stop();
        } catch (_) {}

        await Future.delayed(const Duration(milliseconds: 120));

        if (Platform.isWindows) {
          LibMpvHelper.ensureCriticalSectionsInitialized();
        }

        final media = Media(
          newSource.url,
          httpHeaders: newSource.headers,
          start: currentPos > 0 ? Duration(seconds: currentPos) : null,
        );

        if (player.platform is NativePlayer) {
          try {
            final native = player.platform as NativePlayer;
            final cacheProps = VideoCacheService.instance.getMpvCacheProperties(
              isLive: mediaItem.isLiveTv,
            );
            for (final entry in cacheProps.entries) {
              await native.setProperty(entry.key, entry.value);
            }
          } catch (_) {}
        }

        await player.open(media);

        // Notify screen state AFTER player.open() so the Video widget tree
        // is fully rebuilt before setState replaces _sources. Calling this
        // before/during open() caused a Duplicate-GlobalKey error from
        // media_kit_video's internal platform-view key.
        if (mounted) {
          onDubStreamsLoaded(dubStreams, newSource);
        }

        onDubPlaybackReady();
        if (mounted) {
          setState(() {
            activeDubOption = dub;
            activeAudioTrack = null;
            activeAudioLabel = dub.label;
          });
          showToast('Audio set to: ${dub.label}');
        }
      } else {
        if (mounted) {
          showToast('No stream available for ${dub.label}');
        }
      }
    } catch (e) {
      debugPrint('Error switching dub: $e');
      if (mounted) {
        showToast('Failed to switch dub: $e');
      }
    } finally {
      Future.delayed(const Duration(milliseconds: 600), () {
        if (mounted) setState(() => isSwitchingAudio = false);
      });
    }
  }

  void checkAndApplyDefaultAudioLanguage() {
    if (hasAutoSelectedAudio) return;
    // Guard against stale context - this can be called from stream subscriptions
    // that fire after a State rebuild or dispose. Without this guard, the
    // context.read call below throws the InheritedElement assertion failure.
    if (!mounted) return;
    // Suppress re-entry while a dub switch is already in progress
    if (isSwitchingAudio) return;

    final preferred = context.read<AppProvider>().defaultAudioLanguage;
    final isExplicitOriginal =
        preferred != null && preferred.toLowerCase().contains('original');

    // If user explicitly configured 'Original Audio' in settings, do not override
    if (isExplicitOriginal) {
      hasAutoSelectedAudio = true;
      return;
    }

    // Default language hierarchy:
    // 1. User preferred language (if explicitly set and not original/default)
    // 2. Hindi
    // 3. English
    final candidates = <String>[];
    if (preferred != null && preferred.trim().isNotEmpty) {
      final p = preferred.trim();
      final pLower = p.toLowerCase();
      if (!pLower.contains('original') && pLower != 'default') {
        candidates.add(p);
      }
    }
    if (!candidates.any((c) => c.toLowerCase() == 'hindi')) {
      candidates.add('Hindi');
    }
    if (!candidates.any((c) => c.toLowerCase() == 'english')) {
      candidates.add('English');
    }

    // 1. Check embedded audio tracks
    final validAudioTracks = tracks.audio.where((t) {
      final l = (t.title ?? t.language ?? t.id).toLowerCase();
      return !l.contains('(no)') && l != 'no';
    }).toList();

    for (final candidate in candidates) {
      for (final track in validAudioTracks) {
        if (LanguageMatcher.isLanguageMatch(
          candidate,
          title: track.title,
          language: track.language,
        )) {
          hasAutoSelectedAudio = true;
          final label = PlayerAudioSubtitlesSheet.cleanTrackName(
            track.title ?? track.language,
            isAudio: true,
          );
          if (player.state.track.audio != track) {
            debugPrint('Auto-selecting audio track: $label ($candidate)');
            selectAudioTrack(track, label);
          }
          return;
        }
      }

      // Note: External provider dub options (availableDubs) represent separate video
      // streams/servers and should NEVER be auto-selected behind the user's back,
      // as doing so overwrites the user's selected server and causes unexpected server switching.
      // Dub options can be chosen explicitly by the user from the Audio & Subtitles sheet.
    }

    if (mediaDetails != null && validAudioTracks.isNotEmpty) {
      hasAutoSelectedAudio = true;
    }
  }

  Future<void> showAudioAndSubtitleModal() async {
    final wasPlaying = pauseForModal();

    final validAudioTracks = tracks.audio.where((t) {
      final l = (t.title ?? t.language ?? t.id).toLowerCase();
      return !l.contains('(no)') && l != 'no';
    }).toList();

    final validSubtitleTracks = tracks.subtitle.where((t) {
      final l = (t.title ?? t.language ?? t.id).toLowerCase();
      return !l.contains('(no)') && l != 'no';
    }).toList();

    await PlayerAudioSubtitlesSheet.show(
      context: context,
      validAudioTracks: validAudioTracks,
      availableDubs: availableDubs,
      validSubtitleTracks: validSubtitleTracks,
      externalSubtitles: externalSubtitles,
      initialAudioTrack: activeAudioTrack ?? player.state.track.audio,
      initialDubOption: activeDubOption,
      initialAudioLabel: activeAudioLabel,
      initialSubtitlesEnabled: subtitlesEnabled,
      initialSubtitleTrack: activeSubtitleTrack ?? player.state.track.subtitle,
      initialExternalSubtitle: activeExternalSubtitle,
      onSelectDubOption: (dub) => switchDubLanguage(dub),
      onSelectAudioTrack: (track, label) {
        if (track != player.state.track.audio) {
          selectAudioTrack(track, label);
        }
      },
      onDisableSubtitles: () {
        if (subtitlesEnabled) {
          player.setSubtitleTrack(SubtitleTrack.no());
          setState(() {
            subtitlesEnabled = false;
            activeSubtitleTrack = null;
            activeExternalSubtitle = null;
          });
          showToast('Subtitles Off');
        }
      },
      onSelectExternalSubtitle: (sub) => selectExternalSubtitle(sub),
      onSelectSubtitleTrack: (track, label) {
        if (!subtitlesEnabled || track != player.state.track.subtitle) {
          player.setSubtitleTrack(track);
          setState(() {
            subtitlesEnabled = true;
            activeSubtitleTrack = track;
            activeExternalSubtitle = null;
          });
          showToast('Subtitle: $label');
        }
      },
    );

    resumeAfterModal(wasPlaying);
  }
}
