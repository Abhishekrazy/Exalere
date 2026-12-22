import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';

import '../../models/media_details.dart';
import '../../models/media_item.dart';
import '../../models/stream_source.dart';
import '../../providers/app_provider.dart';
import '../../providers/library_provider.dart';
import '../../services/embed_stream_resolver.dart';
import '../../services/external_player_service.dart';
import '../../services/libmpv_helper.dart';
import '../../services/pip_service.dart';
import '../../services/playback_fallback_policy.dart';
import '../../services/playback_profile.dart';
import '../../services/player_focus_pause_policy.dart';
import '../../services/stream_health_service.dart';
import '../../services/stream_source_classifier.dart';
import '../../services/torrent_service.dart';
import '../../services/video_cache_service.dart';
import '../../services/watch_party_service.dart';
import '../../services/web_player_policy.dart';
import '../../services/window_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/watch_party_dialog.dart';
import 'player/player_audio_mixin.dart';
import 'player/player_controls_visibility_mixin.dart';
import 'player/player_device_mixin.dart';
import 'player/player_episodes_mixin.dart';
import 'player/player_episodes_sheet.dart';
import 'player/player_error_view.dart';
import 'player/player_key_handler.dart';
import 'player/player_playback_helper.dart';
import 'player/player_server_sheet.dart';
import 'player/player_speed_dialog.dart';
import 'player/player_video_view.dart';
import 'player/web_player_screen.dart';

class PlayerScreen extends StatefulWidget {
  final MediaItem mediaItem;
  final StreamSource streamSource;
  final List<StreamSource> availableSources;
  final int? season;
  final int? episode;
  final int? startPositionSeconds;
  final MediaDetails? mediaDetails;
  final String? imdbId;

  const PlayerScreen({
    super.key,
    required this.mediaItem,
    required this.streamSource,
    this.availableSources = const [],
    this.season,
    this.episode,
    this.startPositionSeconds,
    this.mediaDetails,
    this.imdbId,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with
        PlayerAudioMixin,
        PlayerEpisodesMixin,
        PlayerDeviceMixin,
        PlayerControlsVisibilityMixin,
        WidgetsBindingObserver {
  late final Player _player;
  late final VideoController _controller;
  final WindowService _windowService = WindowService();

  late LibraryProvider _libraryProvider;

  /// Info hash of the torrent backing the current playback, when the source was
  /// a magnet. Released when the player closes so scratch data does not linger.
  String? _activeTorrentHash;

  /// True while the torrent engine is fetching metadata and the first pieces.
  bool _isPreparingTorrent = false;

  /// True while a web-player / landing-page link is being resolved to a direct
  /// stream. The startup watchdog pauses during this work.
  bool _isResolvingEmbed = false;

  /// Guards against opening more than one embedded web-player route when the
  /// startup watchdog and load path race.
  bool _isOpeningWebPlayer = false;

  /// Whether the app/window currently has focus. Playback is paused while this
  /// is false unless background playback or PiP explicitly allows it.
  bool _appFocused = true;
  bool _lastDesktopWindowFocused = true;
  Timer? _focusPauseTimer;
  Timer? _windowFocusTimer;

  String? get _resolvedImdbId {
    if (widget.imdbId != null && widget.imdbId!.startsWith('tt')) {
      return widget.imdbId;
    }
    if (widget.mediaItem.id.startsWith('tt')) {
      return widget.mediaItem.id;
    }
    return null;
  }

  late bool _isTvMode;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _libraryProvider = context.read<LibraryProvider>();
    _isTvMode = context.read<AppProvider>().isTvMode;
  }

  final FocusNode _focusNode = FocusNode(debugLabel: 'PlayerRootFocus');
  final FocusNode _playPauseTvFocusNode = FocusNode(
    debugLabel: 'TvPlayPauseBtn',
  );
  final FocusNode _seekbarTvFocusNode = FocusNode(debugLabel: 'TvSeekbar');
  final FocusNode _tvBackBtnFocusNode = FocusNode(debugLabel: 'TvBackBtn');
  final FocusNode _errorRetryFocusNode = FocusNode(
    debugLabel: 'TvErrorRetryBtn',
  );

  // Multi-source state & watchdog
  late List<StreamSource> _sources;
  int _currentSourceIndex = 0;
  late StreamSource _activeSource;
  Timer? _sourceWatchdogTimer;
  bool _isSwitchingServer = false;

  /// Device-tuned mpv options and the single allowed software-decode retry.
  late PlaybackProfile _playbackProfile;
  late PlaybackFallbackPolicy _fallbackPolicy;
  bool _isRetryingWithSoftware = false;

  /// True once playback was moved to CPU decoding after a hardware failure.
  bool _softwareDecodeActive = false;

  // Playback state
  bool _isPlayerReady = false;
  bool _isLoadingVideo = true;
  bool _isBuffering = false;
  Duration _lastPosition = Duration.zero;
  DateTime _lastPositionChangeTime = DateTime.now();
  Timer? _bufferingDebounceTimer;
  String? _errorMessage;
  Timer? _progressTimer;
  VideoTrack? _selectedVideoTrack;

  double _playbackSpeed = 1.0;
  BoxFit _videoFit = BoxFit.contain;
  bool _isFullscreen = false;

  StreamSubscription? _errorSub;
  StreamSubscription? _tracksSub;
  StreamSubscription? _bufferingSub;
  StreamSubscription? _playingSub;
  StreamSubscription? _positionSub;
  StreamSubscription? _completedSub;
  StreamSubscription<WatchPartyState>? _partySyncSub;

  // Mixin interface overrides
  @override
  Player get player => _player;

  @override
  FocusNode get focusNode => _focusNode;

  @override
  FocusNode get playPauseTvFocusNode => _playPauseTvFocusNode;

  @override
  FocusNode get seekbarTvFocusNode => _seekbarTvFocusNode;

  @override
  MediaItem get mediaItem => widget.mediaItem;

  @override
  MediaDetails? get mediaDetails => details;

  @override
  bool get isPlayerReady => _isPlayerReady;

  @override
  String? get errorMessage => _errorMessage;

  @override
  void onDubStreamsLoaded(List<StreamSource> newSources, StreamSource active) {
    _sourceWatchdogTimer?.cancel();
    setState(() {
      // Preserve existing server sources so the user can freely switch between all servers
      final merged = List<StreamSource>.from(_sources);
      for (final s in newSources) {
        if (!merged.any((existing) => existing.url == s.url)) {
          merged.add(s);
        }
      }
      _sources = merged;
      final activeIdx = _sources.indexWhere((s) => s.url == active.url);
      _currentSourceIndex = activeIdx >= 0 ? activeIdx : 0;
      _activeSource = active;
      _isPlayerReady = false;
      _errorMessage = null;
    });
    _startSourceWatchdog();
  }

  @override
  void onDubPlaybackReady() {
    if (mounted) {
      setState(() {
        _isPlayerReady = true;
        _isLoadingVideo = false;
        _isBuffering = false;
      });
    }
    _startProgressTimer();
  }

  @override
  void onNextEpisodeStarted(
    List<StreamSource> streams,
    int season,
    int episode, {
    StreamSource? selectedSource,
  }) {
    _sourceWatchdogTimer?.cancel();
    _progressTimer?.cancel();
    final newMediaKey = '${widget.mediaItem.id}_s${season}_e$episode';
    VideoCacheService.instance.setActiveMediaKey(newMediaKey);
    VideoCacheService.instance.clearCache();

    final chosen =
        selectedSource ??
        _libraryProvider.pickBestMatchingStream(
          streams,
          preferredStream: _activeSource,
        );
    final targetIndex = streams.indexOf(chosen);

    setState(() {
      _sources = streams;
      _currentSourceIndex = targetIndex >= 0 ? targetIndex : 0;
      _activeSource = chosen;
      _isPlayerReady = false;
      hasAutoSelectedAudio = false;
      _errorMessage = null;
    });
    _libraryProvider.saveLastUsedStream(widget.mediaItem.id, chosen);
    _startSourceWatchdog();
  }

  @override
  void onAfterEpisodeChanged() {
    loadSubtitlesAndDubs(
      mediaId: widget.mediaItem.id,
      resourceId: _activeSource.resourceId,
      season: currentSeason,
      episode: currentEpisode,
      imdbId: _resolvedImdbId,
      initialSubtitles: _activeSource.subtitles,
    );
    if (mounted) {
      setState(() => _isPlayerReady = true);
    }
    _startProgressTimer();
  }

  @override
  void recordEpisodeProgress(
    int posSec,
    int durSec,
    int? season,
    int? episode,
  ) {
    if (!mounted) return;
    context.read<LibraryProvider>().recordProgress(
      item: widget.mediaItem,
      positionSeconds: posSec,
      totalSeconds: durSec,
      season: season,
      episode: episode,
      streamSource: _activeSource,
    );
  }

  @override
  void initState() {
    super.initState();
    LibMpvHelper.ensureCriticalSectionsInitialized();

    _sources = widget.availableSources.isNotEmpty
        ? widget.availableSources
        : [widget.streamSource];
    _currentSourceIndex = _sources.indexWhere(
      (s) => s.url == widget.streamSource.url,
    );
    if (_currentSourceIndex < 0) _currentSourceIndex = 0;
    _activeSource = _sources[_currentSourceIndex];

    _player = Player(
      configuration: PlayerConfiguration(
        title: 'Exalere',
        bufferSize: widget.mediaItem.isLiveTv
            ? VideoCacheService.kMaxLiveCacheSizeBytes
            : VideoCacheService.instance.maxCacheSizeBytes,
      ),
    );
    // Decoder selection is user-configurable because some Android TV boxes and
    // older phones render green or stutter on hardware decoding, and only a
    // software fallback fixes it.
    final appProvider = context.read<AppProvider>();
    final decoderMode = appProvider.videoDecoderMode;
    _playbackProfile = PlaybackProfile.resolve(
      decoderMode: decoderMode,
      isTvMode: appProvider.isTvMode,
      is32BitOrLowRam: VideoCacheService.instance.is32BitOrLowRam,
    );
    _fallbackPolicy = PlaybackFallbackPolicy(
      decoderMode: decoderMode,
      isLive: widget.mediaItem.isLiveTv,
    );
    _controller = VideoController(
      _player,
      configuration: VideoControllerConfiguration(
        hwdec: decoderMode.mpvHwdec,
        enableHardwareAcceleration: decoderMode.usesHardwareAcceleration,
      ),
    );

    _isFullscreen = _windowService.isFullscreen;
    _windowService.fullscreenNotifier.addListener(_onFullscreenChanged);

    initDeviceState();
    initEpisodesState(
      initialDetails: widget.mediaDetails,
      initialSeason: widget.season,
      initialEpisode: widget.episode,
    );

    _tracksSub = _player.stream.tracks.listen((t) {
      if (mounted) {
        setState(() => tracks = t);
        checkAndApplyDefaultAudioLanguage();
        checkAndApplyDefaultSubtitle();
      }
    });

    _errorSub = _player.stream.error.listen((err) {
      debugPrint('MediaKit player error: $err');
      if (isSwitchingAudio) return;

      // A hardware decoder that cannot handle this stream is normally
      // recoverable: the same file plays on the CPU. One reopen on software
      // decoding is the difference between "this TV hangs on 4K" and a working
      // episode, so it is tried before the message is treated as fatal.
      if (_fallbackPolicy.shouldRetryWithSoftware(err)) {
        _fallbackPolicy.recordSoftwareRetry();
        unawaited(_retryWithSoftwareDecoding('decoder error: $err'));
        return;
      }

      final msg = err.toString().toLowerCase();
      if (msg.contains('cache') ||
          msg.contains('buffering') ||
          msg.contains('audio-pts') ||
          msg.contains('could not open codec') ||
          msg.contains('failed to open codec') ||
          msg.contains('error decoding audio') ||
          msg.contains('error decoding video') ||
          msg.contains('codec') ||
          msg.contains('libavcodec') ||
          msg.contains('no suitable decoder')) {
        return;
      }
      if (_isPlayerReady &&
          (!_player.state.playing || _player.state.position == Duration.zero)) {
        String userFriendlyError = 'Playback issue encountered: $err';
        if (msg.contains('demux') ||
            msg.contains('format') ||
            msg.contains('recognize')) {
          userFriendlyError =
              'Stream format could not be decoded. Please switch to another server or try an external player.';
        }
        handlePlaybackFailure(userFriendlyError);
      }
    });

    _bufferingSub = _player.stream.buffering.listen((buffering) {
      if (!mounted) return;
      if (!buffering) {
        _bufferingDebounceTimer?.cancel();
        if (_isBuffering) {
          setState(() => _isBuffering = false);
        }
      } else {
        // If the video is actively playing and position is ticking, ignore demuxer cache noise
        final timeSincePosChange = DateTime.now().difference(
          _lastPositionChangeTime,
        );
        if (_player.state.playing &&
            timeSincePosChange < const Duration(milliseconds: 500)) {
          return;
        }
        // Debounce buffering indicator so transient caching doesn't flash the spinner
        _bufferingDebounceTimer?.cancel();
        _bufferingDebounceTimer = Timer(const Duration(milliseconds: 400), () {
          if (mounted &&
              DateTime.now().difference(_lastPositionChangeTime) >=
                  const Duration(milliseconds: 400)) {
            setState(() => _isBuffering = true);
          }
        });
      }
    });

    _playingSub = _player.stream.playing.listen((playing) {
      if (playing && mounted) {
        if (!_appFocused &&
            PlayerFocusPausePolicy.shouldPause(
              backgroundPlayback: _backgroundPlaybackEnabled(),
              inPip: _inPipNow(),
            )) {
          _player.pause();
        }
        _sourceWatchdogTimer?.cancel();
        _bufferingDebounceTimer?.cancel();
        if (_isLoadingVideo || _isBuffering || !_isPlayerReady) {
          setState(() {
            _isLoadingVideo = false;
            _isBuffering = false;
            _isPlayerReady = true;
          });
        }
        checkAndApplyDefaultAudioLanguage();
        syncPipAutoEnter(isPlaying: true);
      } else if (!playing && mounted) {
        syncPipAutoEnter(isPlaying: false);
      }
    });

    _positionSub = _player.stream.position.listen(_onPositionChanged);
    _partySyncSub = WatchPartyService().onSyncReceived.listen((state) {
      if (!mounted) return;
      if (WatchPartyService().isConnected && !WatchPartyService().isHosting) {
        final currentPosMs = _player.state.position.inMilliseconds;
        final delta = (state.positionMs - currentPosMs).abs();
        if (delta > 1500) {
          _player.seek(Duration(milliseconds: state.positionMs));
        }
        if (state.isPlaying != _player.state.playing) {
          state.isPlaying ? _player.play() : _player.pause();
        }
      }
    });
    _completedSub = _player.stream.completed.listen((completed) {
      if (completed) {
        VideoCacheService.instance.clearCache();
      }
      if (completed && mounted && widget.mediaItem.isSeries) {
        playNextEpisode(auto: true);
      }
    });

    _initPlayer();
    loadSubtitlesAndDubs(
      mediaId: widget.mediaItem.id,
      resourceId: _activeSource.resourceId,
      season: widget.season,
      episode: widget.episode,
      imdbId: _resolvedImdbId,
      initialSubtitles: _activeSource.subtitles,
    );
    loadSeriesSkipMarkers();

    WidgetsBinding.instance.addObserver(this);
    if (Platform.isWindows &&
        !WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      _lastDesktopWindowFocused = _windowService.isWindowFocused;
      _appFocused = _lastDesktopWindowFocused;
      _windowFocusTimer = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => _pollDesktopWindowFocus(),
      );
    }
    startHideTimer();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<LibraryProvider>().saveLastUsedStream(
        widget.mediaItem.id,
        _activeSource,
      );
      if (context.read<AppProvider>().isTvMode) {
        if (_seekbarTvFocusNode.canRequestFocus) {
          _seekbarTvFocusNode.requestFocus();
        }
      } else {
        _focusNode.requestFocus();
      }
    });
  }

  void _onFullscreenChanged() {
    if (mounted) {
      setState(() => _isFullscreen = _windowService.isFullscreen);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      _focusPauseTimer?.cancel();
      _focusPauseTimer = null;
      _lastDesktopWindowFocused = true;
      _appFocused = true;
      if (_isLoadingVideo || !_isPlayerReady) {
        _startSourceWatchdog();
      }
      return;
    }
    if (PlayerFocusPausePolicy.isFocusLost(state)) {
      _handleFocusLost();
    }
  }

  /// Desktop fallback: Flutter lifecycle events are not emitted by every
  /// Windows setup when another window takes foreground, so poll the Win32
  /// foreground window while the player is visible.
  void _pollDesktopWindowFocus() {
    if (!mounted || !Platform.isWindows) return;
    final focused = _windowService.isWindowFocused;
    if (focused == _lastDesktopWindowFocused) return;
    _lastDesktopWindowFocused = focused;
    if (focused) {
      _focusPauseTimer?.cancel();
      _focusPauseTimer = null;
      _appFocused = true;
      if (_isLoadingVideo || !_isPlayerReady) {
        _startSourceWatchdog();
      }
    } else {
      _handleFocusLost();
    }
  }

  bool _backgroundPlaybackEnabled() {
    try {
      return context.read<AppProvider>().backgroundPlayback;
    } catch (_) {
      return false;
    }
  }

  bool _inPipNow() => isPipMode || PipService.instance.isInPipMode.value;

  bool _pipAutoEnterPossible() {
    try {
      final app = context.read<AppProvider>();
      return app.pipEnabled && _isPlayerReady && _errorMessage == null;
    } catch (_) {
      return false;
    }
  }

  void _handleFocusLost() {
    if (!mounted || !_appFocused) return;
    _appFocused = false;
    if (!PlayerFocusPausePolicy.shouldPause(
      backgroundPlayback: _backgroundPlaybackEnabled(),
      inPip: _inPipNow(),
    )) {
      return;
    }
    // On Android, PiP auto-enter can start just after the lifecycle becomes
    // inactive. Give that transition a moment so PiP playback is not paused.
    if (Platform.isAndroid && _pipAutoEnterPossible()) {
      _focusPauseTimer?.cancel();
      _focusPauseTimer = Timer(const Duration(milliseconds: 350), () {
        _focusPauseTimer = null;
        if (!mounted || _appFocused) return;
        _pauseForFocusLossNow();
      });
      return;
    }
    _pauseForFocusLossNow();
  }

  void _pauseForFocusLossNow() {
    if (!mounted || _appFocused) return;
    if (!PlayerFocusPausePolicy.shouldPause(
      backgroundPlayback: _backgroundPlaybackEnabled(),
      inPip: _inPipNow(),
    )) {
      return;
    }
    if (_player.state.playing) {
      _player.pause();
    }
    // Keep controls visible so returning to the app shows the paused state.
    if (!showControls && mounted) {
      setState(() => showControls = true);
    }
  }

  Future<void> _toggleFullscreen() async {
    await _windowService.toggleFullscreen();
    if (mounted) {
      setState(() => _isFullscreen = _windowService.isFullscreen);
    }
  }

  /// Replaces a magnet source with a loopback URL served by the torrent engine.
  ///
  /// Returns true when [_activeSource] now points at a playable local URL. Any
  /// failure returns false, leaving the caller's existing external-player
  /// fallback intact.
  Future<bool> _resolveTorrentSource(int resumeSec) async {
    if (!TorrentService.isMagnetUrl(_activeSource.url)) return false;
    if (!await TorrentService.instance.isAvailable()) return false;
    if (!mounted) return false;

    setState(() => _isPreparingTorrent = true);
    try {
      final target = await TorrentService.instance.openMagnet(
        _activeSource.url,
        name: widget.mediaItem.cleanTitle,
        resuming: resumeSec > 0,
      );
      if (target == null) return false;

      _activeTorrentHash = target.infoHash;
      _activeSource = _activeSource.copyWith(
        url: target.url,
        // The engine serves the container as-is, so mark it as a progressive
        // stream and keep the original quality/server labels for the UI.
        format: 'MP4',
        server: '${_activeSource.server ?? 'P2P'} · ${target.formattedSize}',
      );
      return true;
    } catch (e) {
      debugPrint('PlayerScreen: torrent resolution failed: $e');
      return false;
    } finally {
      if (mounted) setState(() => _isPreparingTorrent = false);
    }
  }

  bool _isDirectSource(StreamSource source) =>
      StreamSourceClassifier.kindOf(source) == StreamSourceKind.direct;

  /// The pre-play probe already confirmed this page has no static direct
  /// stream and should be played in the embedded web player.
  bool _isKnownWebPlayer(StreamSource source) =>
      StreamHealthProbe.instance.cachedFor(source)?.health ==
      ServerHealth.webPlayer;

  /// Resolves the current non-direct source (web player / landing link) and
  /// replaces it in place so retries and the server list use the final URL.
  Future<bool> _resolveEmbedSourceIfNeeded() async {
    if (_isDirectSource(_activeSource)) return true;
    if (TorrentService.isMagnetUrl(_activeSource.url)) return false;
    if (_isResolvingEmbed) return false;

    if (mounted) {
      setState(() {
        _isResolvingEmbed = true;
        _isLoadingVideo = true;
        _isBuffering = false;
        _errorMessage = null;
      });
    }
    try {
      // A short direct-extraction attempt: simple embeds resolve within a
      // second or two, while JavaScript-heavy pages (VidSrc) are better handed
      // straight to the embedded web player instead of waiting out the full
      // resolver budget.
      final resolved = await EmbedStreamResolver.instance
          .resolve(_activeSource)
          .timeout(const Duration(seconds: 4));
      if (resolved == null || !_isDirectSource(resolved)) return false;
      _activeSource = resolved;
      if (_currentSourceIndex >= 0 && _currentSourceIndex < _sources.length) {
        _sources[_currentSourceIndex] = resolved;
      }
      debugPrint(
        'PlayerScreen: resolved ${_activeSource.effectiveProviderName} to '
        '${_activeSource.format} ${_activeSource.url}',
      );
      return true;
    } catch (e) {
      debugPrint('PlayerScreen: embed resolution failed: $e');
      return false;
    } finally {
      if (mounted) {
        setState(() => _isResolvingEmbed = false);
      }
    }
  }

  String _webPlayerSubtitle() {
    final parts = <String>[];
    if (currentSeason != null && currentEpisode != null) {
      parts.add('S$currentSeason E$currentEpisode');
    }
    final server = _activeSource.server?.trim();
    if (server != null && server.isNotEmpty) {
      parts.add(server);
    }
    final provider = _activeSource.effectiveProviderName.trim();
    if (provider.isNotEmpty && provider != server) {
      parts.add(provider);
    }
    parts.add('Web Player');
    return parts.join(' · ');
  }

  /// Opens a provider web-player page in the embedded WebView. Used when a
  /// source is an HTML embed that static extraction could not turn into a
  /// native-playable URL (for example VidSrc).
  Future<void> _openWebPlayer() async {
    if (_isOpeningWebPlayer) return;
    final source = _activeSource;
    if (!WebPlayerPolicy.shouldOpenInWebPlayer(source)) return;
    _isOpeningWebPlayer = true;
    _sourceWatchdogTimer?.cancel();
    if (!mounted) return;
    // Initial loading reaches here from initState; let the first player frame
    // finish before replacing the route with the embedded web player.
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final navigator = Navigator.of(context);
    try {
      await navigator.pushReplacement<void, void>(
        MaterialPageRoute(
          builder: (_) => WebPlayerScreen(
            mediaTitle: widget.mediaItem.cleanTitle,
            subtitle: _webPlayerSubtitle(),
            source: source,
          ),
        ),
      );
    } catch (e) {
      debugPrint('PlayerScreen: failed to open web player: $e');
      _isOpeningWebPlayer = false;
      if (!mounted) return;
      handlePlaybackFailure(
        'This source is a web player page and the embedded player could not '
        'be opened. Try opening it in your web browser or choose another '
        'server.',
      );
    }
  }

  Future<void> _initPlayer() async {
    try {
      final library = context.read<LibraryProvider>();
      final resumeSec =
          widget.startPositionSeconds ??
          library.getResumePosition(
            widget.mediaItem.id,
            season: widget.season,
            episode: widget.episode,
          );

      if (Platform.isAndroid || Platform.isIOS) {
        await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
        await SystemChrome.setPreferredOrientations([
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      }

      _startSourceWatchdog();

      if (Platform.isWindows) {
        LibMpvHelper.ensureCriticalSectionsInitialized();
      }

      // A magnet link is not directly decodable, but the in-app torrent engine
      // can turn it into a loopback HTTP URL that is. Resolve it before the
      // "not a playable media URL" check so P2P sources play like any other.
      final resolvedTorrent = await _resolveTorrentSource(resumeSec);
      if (resolvedTorrent) {
        debugPrint('PlayerScreen: magnet resolved to ${_activeSource.url}');
      }

      // Providers sometimes hand back an embed page or landing link instead of
      // a playable container. Resolve those bounded hops before deciding the
      // source cannot be played.
      if (!_isDirectSource(_activeSource) &&
          !TorrentService.isMagnetUrl(_activeSource.url) &&
          !_isKnownWebPlayer(_activeSource)) {
        await _resolveEmbedSourceIfNeeded();
        if (!mounted) return;
      }

      // Validate that active stream is a direct playable media stream
      if (!_isDirectSource(_activeSource)) {
        final isMagnet = _activeSource.url.toLowerCase().startsWith('magnet:');
        // A chosen web-player server plays in the embedded browser. Do this
        // before falling back to any other direct server so selecting a
        // VidSrc-style server actually opens that server.
        if (!isMagnet && WebPlayerPolicy.shouldOpenInWebPlayer(_activeSource)) {
          await _openWebPlayer();
          return;
        }
        final playableIdx = _sources.indexWhere(_isDirectSource);
        if (playableIdx >= 0) {
          _currentSourceIndex = playableIdx;
          _activeSource = _sources[playableIdx];
        } else {
          handlePlaybackFailure(
            isMagnet
                ? 'Torrent stream detected. The internal player cannot decode torrent peer-to-peer protocols directly. Please open with an external player (e.g. VLC / Just Player) or choose another server.'
                : 'This source is a web player or landing page that did not expose a playable stream. Try another server, or open it in your web browser.',
          );
          return;
        }
      }

      // Resolution can take a few seconds; restart the start watchdog so its
      // deadline covers opening the resolved stream rather than the extractor.
      _startSourceWatchdog();

      final mediaKey = _currentMediaKey;
      if (VideoCacheService.instance.shouldClearForNewVideo(mediaKey)) {
        await VideoCacheService.instance.clearCache();
      }
      await VideoCacheService.instance.ensureCacheDirectory();

      final media = Media(
        _activeSource.url,
        httpHeaders: _activeSource.headers,
        start: resumeSec > 0 ? Duration(seconds: resumeSec) : null,
      );

      if (_player.platform is NativePlayer) {
        try {
          final native = _player.platform as NativePlayer;
          await PlayerPlatformHelper.configureNativePlayer(
            native,
            source: _activeSource,
            isLive: widget.mediaItem.isLiveTv,
            profile: _playbackProfile,
          );
          if (_activeSource.isDash) {
            if (_activeSource.quality.contains('720')) {
              await native.setProperty('vid', '2');
              _selectedVideoTrack = const VideoTrack(
                '2',
                '720p',
                null,
                w: 1280,
                h: 720,
              );
            } else if (_activeSource.quality.contains('480')) {
              await native.setProperty('vid', '3');
              _selectedVideoTrack = const VideoTrack(
                '3',
                '480p',
                null,
                w: 854,
                h: 480,
              );
            } else if (_activeSource.quality.contains('1080')) {
              await native.setProperty('vid', '1');
              _selectedVideoTrack = const VideoTrack(
                '1',
                '1080p',
                null,
                w: 1920,
                h: 1080,
              );
            } else {
              await native.setProperty('vid', 'auto');
              _selectedVideoTrack = VideoTrack.auto();
            }
          }
        } catch (e) {
          debugPrint('Error configuring player cache properties: $e');
        }
      }

      await _player.open(media);

      if (mounted) {
        setState(() {
          _isPlayerReady = true;
          _errorMessage = null;
        });
      }

      if (resumeSec > 0) {
        Future.delayed(const Duration(milliseconds: 350), () {
          if (mounted && _player.state.position.inSeconds < resumeSec - 2) {
            _player.seek(Duration(seconds: resumeSec));
          }
        });

        if (mounted) {
          showResumeBannerFor(resumeSec);
        }
      }

      _startProgressTimer();
    } catch (e) {
      debugPrint('Player initialization error: $e');
      handlePlaybackFailure('Failed to open stream: $e');
    }
  }

  bool get _isTrailer =>
      widget.streamSource.quality == 'Trailer' ||
      widget.mediaItem.id.startsWith('trailer_') ||
      widget.mediaItem.title.toLowerCase().contains('trailer') ||
      widget.mediaItem.title.toLowerCase().contains('teaser');

  void _startProgressTimer() {
    _progressTimer?.cancel();

    // Do not record watch progress or history for Live TV streams
    if (widget.mediaItem.isLiveTv) return;

    if (mounted && !_isTrailer) {
      context.read<LibraryProvider>().recordPlaybackStart(
        widget.mediaItem,
        season: widget.season,
        episode: widget.episode,
      );
    }

    _progressTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (!mounted) return;
      final pos = _player.state.position.inSeconds;
      final dur = _player.state.duration.inSeconds;
      if (!_isTrailer && pos > 0 && dur > 0) {
        context.read<LibraryProvider>().recordProgress(
          item: widget.mediaItem,
          positionSeconds: pos,
          totalSeconds: dur,
          season: currentSeason ?? widget.season,
          episode: currentEpisode ?? widget.episode,
          streamSource: _activeSource,
        );
      }
    });
  }

  /// Watches the start of playback, not the whole session.
  ///
  /// A hardware decoder that cannot decode a stream often reports nothing at
  /// all, so there is no error to react to and the TV would sit on a spinner
  /// forever. This is the safety net: if no frame has been produced by the
  /// deadline, retry once on the CPU, then report an honest failure.
  void _startSourceWatchdog() {
    _sourceWatchdogTimer?.cancel();
    _sourceWatchdogTimer = Timer(
      const Duration(seconds: 22),
      _onStartupWatchdog,
    );
  }

  Future<void> _onStartupWatchdog() async {
    if (!mounted) return;
    if (!_appFocused) {
      // Never report a playback failure while the app is in the background;
      // the watchdog resumes when focus returns.
      _startSourceWatchdog();
      return;
    }

    // Already playing: the watchdog's job is done. A live stream may report a
    // zero position, so a playing, non-buffering player also counts as started.
    if (_player.state.position > Duration.zero) return;
    if (_player.state.playing && !_isBuffering) return;

    // A torrent still has to find peers, and an in-flight retry needs its own
    // window; neither is a hang.
    if (_isPreparingTorrent || _isRetryingWithSoftware) {
      _startSourceWatchdog();
      return;
    }
    if (_isResolvingEmbed) {
      _startSourceWatchdog();
      return;
    }

    // Decide from evidence rather than optimism: if mpv already reports CPU
    // decoding, a software retry could not change anything, so the stall is the
    // stream's problem and the user should hear about it.
    final hardwareInPlay = await _isHardwareDecodingActive();
    if (hardwareInPlay && _fallbackPolicy.shouldRetryStalledPlayback()) {
      _fallbackPolicy.recordSoftwareRetry();
      unawaited(_retryWithSoftwareDecoding('playback stalled with no frames'));
      return;
    }

    handlePlaybackFailure(
      'The stream did not start. It may be offline, blocked, or in a format '
      'this device cannot decode — try another server.',
    );
  }

  /// Whether the player is currently decoding on a hardware path.
  ///
  /// An empty or unavailable `hwdec-current` counts as "still possible": the
  /// property only fills in once decoding starts, which is exactly the state a
  /// stalled start is in.
  Future<bool> _isHardwareDecodingActive() async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return false;
    try {
      final current = await platform.getProperty('hwdec-current');
      if (current.isEmpty) return true;
      return current.toLowerCase() != 'no';
    } catch (_) {
      return true;
    }
  }

  /// Reopens the current stream with CPU decoding, at the last position.
  ///
  /// `hwdec` only takes effect on the next file load, so the property is set and
  /// then the same URL is opened again. No seek is performed while live: the
  /// live edge is the only correct position there.
  Future<void> _retryWithSoftwareDecoding(String reason) async {
    if (_isRetryingWithSoftware || _softwareDecodeActive || !mounted) return;

    _isRetryingWithSoftware = true;
    _sourceWatchdogTimer?.cancel();
    debugPrint('PlayerScreen: retrying on software decoding ($reason)');

    final resumeAt = _player.state.position;
    setState(() {
      _errorMessage = null;
      _isPlayerReady = false;
      _isLoadingVideo = true;
      _isBuffering = false;
    });

    try {
      final platform = _player.platform;
      if (platform is NativePlayer) {
        for (final entry in _playbackProfile.softwareDecodeProperties.entries) {
          await platform.setProperty(entry.key, entry.value);
        }
      }

      final media = Media(
        _activeSource.url,
        httpHeaders: _activeSource.headers,
        start:
            !widget.mediaItem.isLiveTv && resumeAt > const Duration(seconds: 1)
            ? resumeAt
            : null,
      );
      await _player.open(media);

      if (!mounted) return;
      setState(() {
        _softwareDecodeActive = true;
        _isLoadingVideo = false;
      });
      _startSourceWatchdog();
      _startProgressTimer();

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Hardware decoding failed — continuing with software decoding.',
          ),
          duration: Duration(seconds: 5),
        ),
      );
    } catch (e) {
      debugPrint('PlayerScreen: software decode retry failed: $e');
      handlePlaybackFailure(
        'Playback failed on both hardware and software decoding. '
        'Try another server or an external player.',
      );
    } finally {
      _isRetryingWithSoftware = false;
    }
  }

  @override
  void handlePlaybackFailure(String reason) {
    if (!mounted) return;
    _sourceWatchdogTimer?.cancel();
    setState(() {
      _errorMessage = reason;
      _isPlayerReady = false;
      _isLoadingVideo = false;
      _isBuffering = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _errorRetryFocusNode.canRequestFocus) {
        _errorRetryFocusNode.requestFocus();
      }
    });
  }

  void _retryPlayback() {
    setState(() {
      _errorMessage = null;
      _isPlayerReady = false;
      _isLoadingVideo = true;
      _isBuffering = false;
    });
    _initPlayer();
  }

  Future<void> _selectSource(int idx, {String? customMessage}) async {
    if (idx < 0 || idx >= _sources.length) return;
    if (_isSwitchingServer) return;
    _isSwitchingServer = true;

    _sourceWatchdogTimer?.cancel();
    final currentPos = _player.state.position.inSeconds;
    final resumeAt = currentPos > 0 ? currentPos : resumedFromSeconds;

    setState(() {
      _currentSourceIndex = idx;
      _activeSource = _sources[idx];
      _isPlayerReady = false;
      _isLoadingVideo = true;
      _errorMessage = null;
      hasAutoSelectedAudio = false;
    });
    context.read<LibraryProvider>().saveLastUsedStream(
      widget.mediaItem.id,
      _activeSource,
    );

    // Leaving a torrent for a direct stream stops seeding and frees its scratch
    // data. Switching between two magnets keeps both handles, so switching back
    // does not re-download from zero.
    final previousTorrent = _activeTorrentHash;
    if (previousTorrent != null &&
        !TorrentService.isMagnetUrl(_sources[idx].url)) {
      _activeTorrentHash = null;
      unawaited(TorrentService.instance.release(previousTorrent));
    }

    showToast(
      customMessage ??
          'Switched to Server ${idx + 1} (${_activeSource.quality})',
    );

    try {
      if (Platform.isWindows) {
        LibMpvHelper.ensureCriticalSectionsInitialized();
      }

      try {
        await _player.stop();
      } catch (_) {}

      await Future.delayed(const Duration(milliseconds: 120));

      if (Platform.isWindows) {
        LibMpvHelper.ensureCriticalSectionsInitialized();
      }

      if (!mounted) return;

      // A magnet chosen from the server list needs the same treatment as the
      // opening source, so switching to a torrent server works too.
      await _resolveTorrentSource(resumeAt);

      if (!mounted) return;

      if (!_isDirectSource(_activeSource) &&
          !TorrentService.isMagnetUrl(_activeSource.url) &&
          !_isKnownWebPlayer(_activeSource)) {
        await _resolveEmbedSourceIfNeeded();
        if (!mounted) return;
      }

      if (!_isDirectSource(_activeSource)) {
        final isMagnet = TorrentService.isMagnetUrl(_activeSource.url);
        if (!isMagnet && WebPlayerPolicy.shouldOpenInWebPlayer(_activeSource)) {
          await _openWebPlayer();
          return;
        }
        final reason = isMagnet
            ? 'Server ${idx + 1} (${_activeSource.server ?? "Torrent"}) is a torrent magnet link and cannot be decoded directly by the internal player. Try opening in an external player or select another server.'
            : 'Server ${idx + 1} (${_activeSource.server ?? "Web player"}) is a web player or landing page that did not expose a playable stream. Try another server, or open it in your web browser.';
        handlePlaybackFailure(reason);
        return;
      }

      final media = Media(
        _activeSource.url,
        httpHeaders: _activeSource.headers,
        start: resumeAt > 0 ? Duration(seconds: resumeAt) : null,
      );

      if (_player.platform is NativePlayer) {
        try {
          final native = _player.platform as NativePlayer;
          await PlayerPlatformHelper.configureNativePlayer(
            native,
            source: _activeSource,
            isLive: widget.mediaItem.isLiveTv,
            profile: _playbackProfile,
          );
          if (_activeSource.isDash) {
            if (_activeSource.quality.contains('720')) {
              await native.setProperty('vid', '2');
              _selectedVideoTrack = const VideoTrack(
                '2',
                '720p',
                null,
                w: 1280,
                h: 720,
              );
            } else if (_activeSource.quality.contains('480')) {
              await native.setProperty('vid', '3');
              _selectedVideoTrack = const VideoTrack(
                '3',
                '480p',
                null,
                w: 854,
                h: 480,
              );
            } else if (_activeSource.quality.contains('1080')) {
              await native.setProperty('vid', '1');
              _selectedVideoTrack = const VideoTrack(
                '1',
                '1080p',
                null,
                w: 1920,
                h: 1080,
              );
            } else {
              await native.setProperty('vid', 'auto');
              _selectedVideoTrack = VideoTrack.auto();
            }
          }
        } catch (_) {}
      }

      _startSourceWatchdog();
      await _player.open(media);

      if (mounted) {
        setState(() => _isPlayerReady = true);
      }
    } catch (e) {
      debugPrint('Error switching server: $e');
      if (mounted) {
        handlePlaybackFailure('Failed to open Server ${idx + 1}: $e');
      }
    } finally {
      if (mounted) {
        _isSwitchingServer = false;
      }
    }
  }

  Future<void> _switchToNextSource(String message) async {
    if (_currentSourceIndex + 1 >= _sources.length) return;
    await _selectSource(_currentSourceIndex + 1, customMessage: message);
  }

  void _onPositionChanged(Duration pos) {
    if (!mounted) return;
    if (pos != _lastPosition) {
      _lastPosition = pos;
      _lastPositionChangeTime = DateTime.now();
      _bufferingDebounceTimer?.cancel();
      if (_isBuffering) {
        setState(() => _isBuffering = false);
      }
    }
    final posSec = pos.inSeconds;

    if (posSec > 0 && (_isLoadingVideo || !_isPlayerReady || _isBuffering)) {
      setState(() {
        _isLoadingVideo = false;
        _isPlayerReady = true;
        _isBuffering = false;
      });
    }
    if (posSec > 1 && _sourceWatchdogTimer?.isActive == true) {
      _sourceWatchdogTimer?.cancel();
    }
    if (WatchPartyService().isHosting && posSec % 2 == 0) {
      WatchPartyService().broadcastState(
        hostName: 'Host Device',
        mediaId: widget.mediaItem.id,
        mediaTitle: widget.mediaItem.title,
        positionMs: pos.inMilliseconds,
        isPlaying: _player.state.playing,
        speed: _playbackSpeed,
      );
    }
    checkSkipIntervals(pos);
  }

  void _openWatchParty() {
    onUserActivity();
    cancelHideTimer();
    WatchPartyDialog.show(
      context,
      mediaTitle: widget.mediaItem.title,
      mediaId: widget.mediaItem.id,
      currentPositionMs: _player.state.position.inMilliseconds,
      isPlaying: _player.state.playing,
    );
  }

  void _saveProgressNow({bool notify = false}) {
    // Never persist resume state for live television streams
    if (widget.mediaItem.isLiveTv) return;

    final pos = _player.state.position.inSeconds;
    final dur = _player.state.duration.inSeconds;
    if (!_isTrailer && pos > 0 && dur > 0) {
      _libraryProvider.recordProgress(
        item: widget.mediaItem,
        positionSeconds: pos,
        totalSeconds: dur,
        season: currentSeason ?? widget.season,
        episode: currentEpisode ?? widget.episode,
        notify: notify,
        streamSource: _activeSource,
      );
    }
  }

  DateTime? _lastBackTime;

  @override
  void hideTvControls() {
    _lastBackTime = DateTime.now();
    super.hideTvControls();
  }

  @override
  void onPopInvoked() {
    final now = DateTime.now();
    if (_lastBackTime != null &&
        now.difference(_lastBackTime!).inMilliseconds < 400 &&
        !WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      return;
    }
    _lastBackTime = now;

    if (isControlsLocked) {
      showUnlockButtonTemporarily();
      return;
    }
    if (showControls) {
      hideTvControls();
    } else {
      _saveProgressNow();
      Navigator.of(context).pop();
    }
  }

  KeyEventResult _handleKeyEvent(KeyEvent event) {
    final isTv = context.read<AppProvider>().isTvMode;
    return PlayerKeyHandler.handleKeyEvent(
      event: event,
      isTv: isTv,
      isControlsLocked: isControlsLocked,
      showControls: showControls,
      isFullscreen: _isFullscreen,
      isLiveTv: widget.mediaItem.isLiveTv,
      player: _player,
      onShowUnlockButton: showUnlockButtonTemporarily,
      onHideTvControls: hideTvControls,
      onRevealTvControls: revealTvControls,
      onToggleFullscreen: _toggleFullscreen,
      onPop: onPopInvoked,
      showToast: showToast,
      onPlayPauseTriggered: triggerPlayPauseIndicator,
      onDoubleTapSeek: triggerDoubleTapSeek,
      onUserActivity: onUserActivity,
      onStartHideTimer: startHideTimer,
      onToggleSubtitle: toggleSubtitleOnOff,
      onTriggerSkip: triggerSkip,
      hasActiveSkip: activeSkip != null,
    );
  }

  void _setSpeed(double speed) {
    setState(() => _playbackSpeed = speed);
    _player.setRate(speed);
    showToast('Playback speed: ${speed}x');
  }

  Future<void> _openInExternalPlayer() async {
    final currentPos = _player.state.position.inSeconds;
    final startSec = currentPos > 0 ? currentPos : resumedFromSeconds;
    final launched = await ExternalPlayerService().launch(
      url: _activeSource.url,
      title: widget.mediaItem.title,
      headers: _activeSource.headers,
      startSeconds: startSec > 0 ? startSec : null,
    );
    if (!launched && mounted) {
      final lowerUrl = _activeSource.url.toLowerCase();
      final isMagnet = lowerUrl.startsWith('magnet:');
      final isWebEmbed =
          lowerUrl.contains('/embed/') ||
          lowerUrl.contains('vidsrc') ||
          lowerUrl.contains('youtube.com') ||
          lowerUrl.contains('youtu.be');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isMagnet
                ? 'Could not launch external app for magnet link. Make sure a torrent client or player (e.g. VLC / Just Player) is installed.'
                : isWebEmbed
                ? 'Could not launch web browser. Please make sure a web browser is installed.'
                : 'Could not launch external player. Make sure MPV or VLC is installed.',
          ),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  void _toggleAspectRatio() {
    setState(() {
      if (_videoFit == BoxFit.contain) {
        _videoFit = BoxFit.cover;
      } else if (_videoFit == BoxFit.cover) {
        _videoFit = BoxFit.fill;
      } else if (_videoFit == BoxFit.fill) {
        _videoFit = BoxFit.fitWidth;
      } else {
        _videoFit = BoxFit.contain;
      }
    });
    final String modeLabel;
    switch (_videoFit) {
      case BoxFit.contain:
        modeLabel = 'Aspect: Original (Fit)';
        break;
      case BoxFit.cover:
        modeLabel = 'Aspect: Zoom & Crop (No Letterbox)';
        break;
      case BoxFit.fill:
        modeLabel = 'Aspect: Stretch (16:9 Full)';
        break;
      case BoxFit.fitWidth:
        modeLabel = 'Aspect: Fit Width';
        break;
      default:
        modeLabel = 'Aspect: Default';
    }
    showToast(modeLabel);
  }

  @override
  void dispose() {
    _saveProgressNow();
    WidgetsBinding.instance.removeObserver(this);
    _focusPauseTimer?.cancel();
    _windowFocusTimer?.cancel();
    // Stop seeding and drop the torrent's scratch data once playback ends.
    final torrentHash = _activeTorrentHash;
    if (torrentHash != null) {
      _activeTorrentHash = null;
      unawaited(TorrentService.instance.release(torrentHash));
    }
    _progressTimer?.cancel();
    _sourceWatchdogTimer?.cancel();
    _bufferingDebounceTimer?.cancel();
    _errorSub?.cancel();
    _tracksSub?.cancel();
    _positionSub?.cancel();
    _completedSub?.cancel();
    _bufferingSub?.cancel();
    _playingSub?.cancel();
    _partySyncSub?.cancel();
    _windowService.fullscreenNotifier.removeListener(_onFullscreenChanged);
    _focusNode.dispose();
    _playPauseTvFocusNode.dispose();
    _seekbarTvFocusNode.dispose();
    _tvBackBtnFocusNode.dispose();
    _errorRetryFocusNode.dispose();
    _player.dispose();
    VideoCacheService.instance.clearCache();

    disposeDeviceState();
    disposeControlsVisibility();
    disposeEpisodesState();

    if (Platform.isAndroid || Platform.isIOS) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      // Fixed landscape devices like Android TV should never have portrait orientations forced
      if (!_isTvMode) {
        SystemChrome.setPreferredOrientations([
          DeviceOrientation.portraitUp,
          DeviceOrientation.portraitDown,
          DeviceOrientation.landscapeLeft,
          DeviceOrientation.landscapeRight,
        ]);
      }
    }

    super.dispose();
  }

  String get _currentMediaKey =>
      '${widget.mediaItem.id}_s${currentSeason ?? widget.season ?? 0}_e${currentEpisode ?? widget.episode ?? 0}';

  bool get _isLiveStream =>
      widget.mediaItem.provider == ProviderType.liveTv ||
      _player.state.duration == Duration.zero;

  @override
  bool pauseForModal() {
    if (_isLiveStream) return false;
    final wasPlaying = _player.state.playing;
    if (wasPlaying) {
      _player.pause();
    }
    return wasPlaying;
  }

  @override
  void resumeAfterModal(bool wasPlaying) {
    if (wasPlaying && mounted) {
      _player.play();
    }
  }

  Future<void> _showSpeedDialog(ThemeData theme) async {
    final wasPlaying = pauseForModal();
    await PlayerSpeedSheet.show(
      context,
      currentSpeed: _playbackSpeed,
      onSpeedSelected: _setSpeed,
    );
    resumeAfterModal(wasPlaying);
  }

  Future<void> _handleVideoTrackSelected(VideoTrack track) async {
    _selectedVideoTrack = track;
    try {
      await _player.setVideoTrack(track);
    } catch (_) {}
    if (_player.platform is NativePlayer) {
      try {
        final native = _player.platform as NativePlayer;
        await native.setProperty('vid', track.id);
      } catch (_) {}
    }

    final String qualityLabel;
    if (track.id == 'auto') {
      qualityLabel = 'Auto';
    } else if (track.h != null && track.h! > 0) {
      qualityLabel = '${track.h}p';
    } else if (track.title != null && track.title!.isNotEmpty) {
      qualityLabel = track.title!;
    } else {
      final idNum = int.tryParse(track.id);
      if (idNum != null &&
          idNum > 0 &&
          idNum <= _activeSource.availableQualities.length) {
        qualityLabel = _activeSource.availableQualities[idNum - 1];
      } else {
        qualityLabel = track.id;
      }
    }

    if (mounted) {
      setState(() {
        _activeSource = _activeSource.copyWith(quality: qualityLabel);
      });
      showToast('Video Quality: $qualityLabel');
    }
  }

  Future<void> _showServerSelectionModal(ThemeData theme) async {
    final wasPlaying = pauseForModal();

    await PlayerServerDialog.show(
      context,
      sources: _sources,
      currentSourceIndex: _currentSourceIndex,
      onSourceSelected: (idx) {
        if (idx != _currentSourceIndex || _errorMessage != null) {
          _selectSource(idx);
        }
      },
    );
    resumeAfterModal(wasPlaying);
  }

  Future<void> _showQualitySelectionModal(ThemeData theme) async {
    final wasPlaying = pauseForModal();
    final validVideoTracks = tracks.video.where((t) {
      final l = (t.title ?? t.id).toLowerCase();
      return !l.contains('(no)') && l != 'no';
    }).toList();

    await PlayerQualityDialog.show(
      context,
      videoTracks: validVideoTracks,
      activeVideoTrack: _selectedVideoTrack ?? _player.state.track.video,
      fallbackQualities: _activeSource.availableQualities,
      currentQuality: _activeSource.quality,
      onVideoTrackSelected: _handleVideoTrackSelected,
    );
    resumeAfterModal(wasPlaying);
  }

  Future<void> _showEpisodesModal() async {
    if (details == null && widget.mediaItem.isSeries) {
      await fetchDetailsForNextEpisode();
    }
    if (!mounted) return;
    final d = details ?? widget.mediaDetails;
    if (d == null || d.seasons.isEmpty) {
      showToast('No episode data available');
      return;
    }
    final wasPlaying = pauseForModal();
    await PlayerEpisodesSheet.show(
      context,
      details: d,
      currentSeason: currentSeason ?? 1,
      currentEpisode: currentEpisode ?? 1,
      onEpisodeSelected: (season, episode) {
        playSpecificEpisode(season, episode);
      },
    );
    resumeAfterModal(wasPlaying);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    // Picture-in-Picture Mode
    if (isPipMode) {
      return Scaffold(
        backgroundColor: context.tokens.canvasBackground,
        body: Center(
          child: Video(
            controller: _controller,
            controls: NoVideoControls,
            fit: _videoFit,
            pauseUponEnteringBackgroundMode: false,
            resumeUponEnteringForegroundMode: false,
          ),
        ),
      );
    }

    // Playback Error Screen
    if (_errorMessage != null) {
      return PlayerErrorView(
        errorMessage: _errorMessage!,
        hasAnotherSource: _currentSourceIndex + 1 < _sources.length,
        nextSourceLabel: _currentSourceIndex + 1 < _sources.length
            ? 'Try Source ${_currentSourceIndex + 2} (${_sources[_currentSourceIndex + 1].quality})'
            : null,
        onNextSource: () => _switchToNextSource('Switching to next source...'),
        onSelectServer: (_sources.length > 1 || tracks.video.length > 1)
            ? () => _showServerSelectionModal(theme)
            : null,
        onOpenExternal: _openInExternalPlayer,
        onRetry: _retryPlayback,
        onBack: () => Navigator.of(context).pop(),
      );
    }

    final uniqueServers = <String>[];
    for (final s in _sources) {
      final name = s.effectiveProviderName;
      if (!uniqueServers.contains(name)) {
        uniqueServers.add(name);
      }
    }
    final serversCount = uniqueServers.length;
    final currentServerName = _activeSource.effectiveProviderName.isNotEmpty
        ? _activeSource.effectiveProviderName
        : (uniqueServers.isNotEmpty ? uniqueServers.first : 'Server');
    final rawIndex = uniqueServers.indexOf(currentServerName);
    final currentServerIndex = rawIndex >= 0 ? rawIndex + 1 : 1;

    // Active Player View with Gestures and Controls Overlay
    return PlayerVideoView(
      player: _player,
      controller: _controller,
      videoFit: _videoFit,
      focusNode: _focusNode,
      mediaItem: widget.mediaItem,
      activeSource: _activeSource,
      sourcesCount: _sources.length,
      currentSourceIndex: _currentSourceIndex,
      serversCount: serversCount,
      currentServerIndex: currentServerIndex,
      currentServerName: currentServerName,

      currentSeason: currentSeason,
      currentEpisode: currentEpisode,
      currentEpisodeData: currentEpisodeData,
      externalSubtitles: externalSubtitles,
      showControls: showControls,
      isControlsLocked: isControlsLocked,
      showUnlockButton: showUnlockButton,
      // Torrent preparation happens before the player exists, so surface it
      // through the same loading state the player already renders.
      isLoadingVideo: _isLoadingVideo || _isPreparingTorrent,
      isBuffering: _isBuffering,
      isPlayerReady: _isPlayerReady,
      errorMessage: _errorMessage,
      toastMessage: toastMessage,
      isOrientationLocked: isOrientationLocked,
      brightness: brightness,
      showBrightnessIndicator: showBrightnessIndicator,
      volume: volume,
      showVolumeIndicator: showVolumeIndicator,
      doubleTapSeekDirection: doubleTapSeekDirection,
      activeSkip: activeSkip,
      showResumeBanner: showResumeBanner,
      resumedFromSeconds: resumedFromSeconds,
      playbackSpeed: _playbackSpeed,
      isFullscreen: _isFullscreen,
      hasNextEpisode: findNextEpisode() != null,
      tvBackBtnFocusNode: _tvBackBtnFocusNode,
      seekbarTvFocusNode: _seekbarTvFocusNode,
      playPauseTvFocusNode: _playPauseTvFocusNode,
      playPauseIndicatorIsPlaying: playPauseIndicatorIsPlaying,
      onPlayPauseTriggered: triggerPlayPauseIndicator,
      onKeyEvent: _handleKeyEvent,
      onPop: onPopInvoked,
      onToggleControls: toggleControls,
      onDoubleTapSeek: triggerDoubleTapSeek,
      onBrightnessDragUpdate: onBrightnessDragUpdate,
      onVolumeDragUpdate: onVolumeDragUpdate,
      onUserActivity: onUserActivity,
      onStartHideTimer: startHideTimer,
      onCancelHideTimer: cancelHideTimer,
      onInteractingWithUi: (val) => isInteractingWithUi = val,
      onBack: () {
        _saveProgressNow();
        Navigator.of(context).pop();
      },
      onSelectServer: () => _showServerSelectionModal(theme),
      onSelectQuality: () => _showQualitySelectionModal(theme),
      onOpenAudioAndSubtitles: showAudioAndSubtitleModal,
      onOpenPictureTuner: showPictureTunerModal,
      onOpenAudioTuner: showAudioTunerModal,
      onOpenAudioEnhancements: showAudioEnhancementsModal,
      onOpenAudioSyncDelay: showAudioSyncDelayModal,
      onOpenSubtitleSyncDelay: showSubtitleSyncDelayModal,
      onOpenSubtitleStyle: showSubtitleStyleModal,
      isAudioOnly: isAudioOnly,
      onToggleAudioOnly: toggleAudioOnly,
      onOpenWatchParty: _openWatchParty,
      onSelectSpeed: () => _showSpeedDialog(theme),
      onToggleAspectRatio: _toggleAspectRatio,
      onOpenExternal: _openInExternalPlayer,
      onEnterPip: enterPipMode,
      onToggleFullscreen: _toggleFullscreen,
      onPlayNextEpisode: () => playNextEpisode(auto: false),
      onOpenEpisodes: _showEpisodesModal,
      onToggleScreenOrientation: toggleScreenOrientation,
      onToggleLockOrientation: toggleLockOrientation,
      onLockControls: lockControls,
      onUnlockControls: unlockControls,
      onShowUnlockButton: showUnlockButtonTemporarily,
      onTriggerSkip: triggerSkip,
      onRestartPlayback: restartPlayback,
      onDismissResumeBanner: dismissResumeBanner,
      isNightMode: nightModeEnabled,
      isStatsOverlayVisible: isStatsOverlayVisible,
      onToggleStatsOverlay: toggleStatsOverlay,
      nextEpisodeCountdownSeconds: nextEpisodeCountdownSeconds,
      upNextEpisode: upNextEpisode,
      onPlayNextEpisodeNow: triggerNextEpisodeCountdownPlay,
      onCancelNextEpisodeCountdown: cancelNextEpisodeCountdown,
      formatDuration: PlayerTimeHelper.formatDuration,
    );
  }
}
