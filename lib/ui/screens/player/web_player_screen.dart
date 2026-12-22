import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_all/webview_all.dart';

import '../../../models/stream_source.dart';
import '../../../providers/app_provider.dart';
import '../../../services/player_focus_pause_policy.dart';
import '../../../services/web_player_policy.dart';
import '../../../services/window_service.dart';
import '../../theme/app_tokens.dart';
import '../../widgets/tv_focusable.dart';

/// In-app player for sources that are web-player pages rather than direct media.
///
/// VidSrc-style providers serve an HTML page whose JavaScript player cannot be
/// reduced to a single media URL by static extraction. This screen loads that
/// page in an embedded WebView so it can still be played inside Exalere.
class WebPlayerScreen extends StatefulWidget {
  const WebPlayerScreen({
    super.key,
    required this.mediaTitle,
    this.subtitle,
    required this.source,
    this.webViewBuilder,
  });

  final String mediaTitle;
  final String? subtitle;
  final StreamSource source;

  /// Test hook to replace the platform WebView in widget tests.
  @visibleForTesting
  final Widget Function(BuildContext context)? webViewBuilder;

  @override
  State<WebPlayerScreen> createState() => _WebPlayerScreenState();
}

class _WebPlayerScreenState extends State<WebPlayerScreen>
    with WidgetsBindingObserver {
  final FocusNode _backFocusNode = FocusNode(debugLabel: 'WebPlayerBack');
  final FocusNode _retryFocusNode = FocusNode(debugLabel: 'WebPlayerRetry');
  final WindowService _windowService = WindowService();

  WebViewController? _controller;
  WebViewFullscreenRequest? _fullscreenRequest;
  Widget? _fullscreenContent;
  Timer? _windowFocusTimer;
  Timer? _loadTimeoutTimer;
  bool _isLoading = true;
  double _progress = 0.0;
  String? _errorMessage;
  String? _lastMainUrl;
  bool _webFullscreen = false;
  bool _appFocused = true;
  bool _lastDesktopWindowFocused = true;

  bool get _isValidUrl => WebPlayerPolicy.canLoadUrl(widget.source.url);
  bool get _canRetry =>
      _isValidUrl && (_controller != null || widget.webViewBuilder != null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (!_isValidUrl) {
      _isLoading = false;
      _errorMessage =
          'This server link is not a public web address, so it cannot be '
          'opened in the web player.';
    } else {
      _startLoadTimeout();
      // Tests inject a deterministic stand-in and must not construct a
      // platform WebViewController.
      if (widget.webViewBuilder == null) {
        try {
          final controller = WebViewController(
            mediaPlaybackPolicy:
                WebViewMediaPlaybackPolicy.allowWithoutUserGesture,
          );
          _controller = controller;
          unawaited(_configureWebView(controller));
        } catch (e) {
          debugPrint('[WebPlayerScreen] controller unavailable: $e');
          _isLoading = false;
          _errorMessage =
              'The embedded web player is not available on this device. '
              'Open it in your browser or choose another server.';
        }
      }
    }
    if (Platform.isWindows &&
        !WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      _lastDesktopWindowFocused = _windowService.isWindowFocused;
      _appFocused = _lastDesktopWindowFocused;
      _windowFocusTimer = Timer.periodic(
        const Duration(milliseconds: 500),
        (_) => _pollDesktopWindowFocus(),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_errorMessage != null) {
        if (_canRetry && _retryFocusNode.canRequestFocus) {
          _retryFocusNode.requestFocus();
        }
        return;
      }
      if (_backFocusNode.canRequestFocus) {
        _backFocusNode.requestFocus();
      }
    });
  }

  Future<void> _configureWebView(WebViewController controller) async {
    try {
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      try {
        await controller.setMediaPlaybackRequiresUserGesture(false);
      } catch (_) {}
      await controller.setNavigationDelegate(_buildNavigationDelegate());
      try {
        // Defense in depth: the navigation delegate checks top-level URLs, but
        // iframes, scripts and XHR/fetch can also target the network. Block
        // private/loopback/metadata requests at the request layer as well.
        await controller.setRequestDelegate(
          WebViewRequestDelegate(
            urlPatterns: const ['*'],
            onRequest: (request) {
              return WebPlayerPolicy.isAllowedNetworkRequest(
                    request.uri.toString(),
                  )
                  ? const WebViewRequestDecision.allow()
                  : const WebViewRequestDecision.block();
            },
          ),
        );
      } catch (e) {
        debugPrint('[WebPlayerScreen] request filtering unavailable: $e');
      }
      try {
        await controller.setFullscreenDelegate(
          WebViewFullscreenDelegate(
            onEnter: _onEnterFullscreen,
            onExit: _onExitFullscreen,
          ),
        );
      } catch (e) {
        debugPrint('[WebPlayerScreen] fullscreen delegate unavailable: $e');
      }
      await controller.loadRequest(
        Uri.parse(widget.source.url),
        headers: widget.source.headers,
      );
    } catch (e) {
      debugPrint('[WebPlayerScreen] configuration failed: $e');
      if (mounted) {
        _showLoadError(
          'The embedded web player could not be started. Retry, or open it '
          'in your browser.',
        );
      }
    }
  }

  NavigationDelegate _buildNavigationDelegate() {
    return NavigationDelegate(
      onNavigationRequest: (request) {
        return WebPlayerPolicy.isAllowedNavigation(
              url: request.url,
              isMainFrame: request.isMainFrame,
            )
            ? NavigationDecision.navigate
            : NavigationDecision.prevent;
      },
      onPageStarted: (url) {
        _lastMainUrl = url;
        if (!mounted) return;
        setState(() {
          _isLoading = true;
          _progress = 0.0;
        });
        _startLoadTimeout();
      },
      onProgress: (progress) {
        if (!mounted) return;
        setState(() {
          _progress = (progress / 100.0).clamp(0.0, 1.0);
        });
      },
      onPageFinished: (url) async {
        if (!mounted) return;
        _loadTimeoutTimer?.cancel();
        setState(() {
          _isLoading = false;
          _progress = 1.0;
        });
        if (!_appFocused && _shouldPauseOnFocusLoss) {
          await _pauseWebView();
        }
      },
      onWebResourceError: (error) {
        if (error.isForMainFrame != true) return;
        _showLoadError(
          'The web player could not be loaded (${error.description}). '
          'Check your connection, retry, or open it in your browser.',
        );
      },
      onHttpError: (error) {
        final status = error.response?.statusCode ?? 0;
        final uri = error.request?.uri;
        if (status < 400 || uri == null) return;
        // Only the main document error should replace the player; ad/image
        // subresources routinely return 4xx and must be ignored.
        final current = _lastMainUrl;
        final isMainDocument =
            uri.toString() == widget.source.url ||
            (current != null && uri.toString() == current);
        if (!isMainDocument) return;
        _showLoadError(
          'The web player page returned HTTP $status. Retry, or open it in '
          'your browser if the site blocks embedded browsers.',
        );
      },
    );
  }

  void _onEnterFullscreen(WebViewFullscreenRequest request) {
    _fullscreenRequest = request;
    if (mounted) {
      setState(() {
        _webFullscreen = true;
        _fullscreenContent = request.content;
      });
    }
  }

  void _onExitFullscreen() {
    _fullscreenRequest = null;
    if (mounted) {
      setState(() {
        _webFullscreen = false;
        _fullscreenContent = null;
      });
    }
  }

  Future<void> _exitFullscreen() async {
    final request = _fullscreenRequest;
    _fullscreenRequest = null;
    try {
      await request?.exit();
    } catch (_) {}
    try {
      await _controller?.exitFullscreen();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _webFullscreen = false;
        _fullscreenContent = null;
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _windowFocusTimer?.cancel();
    _loadTimeoutTimer?.cancel();
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      unawaited(_releaseWebView(controller));
    }
    _backFocusNode.dispose();
    _retryFocusNode.dispose();
    super.dispose();
  }

  Future<void> _releaseWebView(WebViewController controller) async {
    try {
      await controller.runJavaScript(WebPlayerPolicy.pauseMediaScript);
    } catch (_) {}
    try {
      await controller.pauseMedia();
    } catch (_) {}
    try {
      await controller.setMediaPlaybackSuspended(true);
    } catch (_) {}
    try {
      await controller.stopLoading();
    } catch (_) {}
  }

  void _startLoadTimeout() {
    _loadTimeoutTimer?.cancel();
    if (!_isValidUrl) return;
    _loadTimeoutTimer = Timer(const Duration(seconds: 20), () {
      if (!mounted || !_isLoading || _errorMessage != null) return;
      _showLoadError(
        'The web player is taking too long to load. Check your connection, '
        'retry, or open it in your browser.',
      );
    });
  }

  bool _backgroundPlaybackEnabled() {
    try {
      return context.read<AppProvider>().backgroundPlayback;
    } catch (_) {
      return false;
    }
  }

  bool get _shouldPauseOnFocusLoss => PlayerFocusPausePolicy.shouldPause(
    backgroundPlayback: _backgroundPlaybackEnabled(),
    inPip: false,
  );

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (!mounted) return;
    if (state == AppLifecycleState.resumed) {
      _lastDesktopWindowFocused = true;
      _appFocused = true;
      unawaited(_resumeWebView());
      return;
    }
    if (PlayerFocusPausePolicy.isFocusLost(state)) {
      _appFocused = false;
      if (_shouldPauseOnFocusLoss) unawaited(_pauseWebView());
    }
  }

  void _pollDesktopWindowFocus() {
    if (!mounted || !Platform.isWindows) return;
    final focused = _windowService.isWindowFocused;
    if (focused == _lastDesktopWindowFocused) return;
    _lastDesktopWindowFocused = focused;
    if (focused) {
      _appFocused = true;
      unawaited(_resumeWebView());
    } else {
      _appFocused = false;
      if (_shouldPauseOnFocusLoss) unawaited(_pauseWebView());
    }
  }

  Future<void> _pauseWebView() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.runJavaScript(WebPlayerPolicy.pauseMediaScript);
    } catch (_) {}
    try {
      await controller.pauseMedia();
    } catch (_) {}
    try {
      // Suspends native media playback/timers on platforms that support it.
      await controller.setMediaPlaybackSuspended(true);
    } catch (_) {}
  }

  Future<void> _resumeWebView() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.setMediaPlaybackSuspended(false);
    } catch (_) {}
  }

  void _handleBack() {
    if (!mounted) return;
    if (_webFullscreen) {
      unawaited(_exitFullscreen());
      return;
    }
    Navigator.of(context).maybePop();
  }

  Future<void> _reload() async {
    if (!_isValidUrl) return;
    final controller = _controller;
    if (controller == null) return;
    setState(() {
      _errorMessage = null;
      _isLoading = true;
      _progress = 0.0;
      _lastMainUrl = null;
    });
    _startLoadTimeout();
    try {
      await controller.loadRequest(
        Uri.parse(widget.source.url),
        headers: widget.source.headers,
      );
    } catch (e) {
      debugPrint('[WebPlayerScreen] reload failed: $e');
      _showLoadError(
        'The web player could not be reloaded. Check your connection and try '
        'again, or open it in your browser.',
      );
    }
  }

  Future<void> _openInBrowser() async {
    if (!_isValidUrl) return;
    final uri = Uri.tryParse(widget.source.url);
    if (uri == null) return;
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        _showBrowserLaunchError();
      }
    } catch (e) {
      debugPrint('[WebPlayerScreen] browser launch failed: $e');
      if (mounted) _showBrowserLaunchError();
    }
  }

  void _showBrowserLaunchError() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Could not open the web browser.')),
    );
  }

  void _showLoadError(String message) {
    if (!mounted) return;
    _loadTimeoutTimer?.cancel();
    setState(() {
      _isLoading = false;
      _errorMessage = message;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _canRetry && _retryFocusNode.canRequestFocus) {
        _retryFocusNode.requestFocus();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final webViewOverride = _isValidUrl
        ? widget.webViewBuilder?.call(context)
        : null;
    return PopScope(
      canPop: !_webFullscreen,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _webFullscreen) {
          unawaited(_exitFullscreen());
        }
      },
      child: Scaffold(
        backgroundColor: tokens.canvasBackground,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_isValidUrl && _webFullscreen && _fullscreenContent != null)
              _fullscreenContent!,
            if (_isValidUrl &&
                (_controller != null || webViewOverride != null) &&
                (!_webFullscreen || _fullscreenContent == null))
              webViewOverride ??
                  WebViewWidget(
                    key: const ValueKey('WebPlayerWebView'),
                    controller: _controller!,
                  ),
            if (!_webFullscreen)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildTopBar(context),
                    if (_isValidUrl && _isLoading && _errorMessage == null)
                      LinearProgressIndicator(
                        value: _progress > 0.02 && _progress < 0.99
                            ? _progress
                            : null,
                        minHeight: 2,
                        color: Theme.of(context).colorScheme.primary,
                        backgroundColor: tokens.borderSubtle,
                      ),
                  ],
                ),
              ),
            if (!_webFullscreen && _errorMessage != null)
              Positioned.fill(child: _buildErrorOverlay(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final subtitle = widget.subtitle?.trim() ?? '';
    final width = MediaQuery.of(context).size.width;
    final showBadge = width >= 470;

    return Container(
      decoration: BoxDecoration(
        color: tokens.canvasBackground.withValues(alpha: 0.9),
        border: Border(
          bottom: BorderSide(
            color: tokens.borderSubtle,
            width: AppStroke.border,
          ),
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              _buildIconButton(
                context,
                tooltip: 'Back',
                icon: Icons.arrow_back_rounded,
                onTap: _handleBack,
                focusNode: _backFocusNode,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.mediaTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: tokens.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ),
              if (showBadge) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: tokens.getShapeDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.14),
                    radius: tokens.cardRadius * 0.6,
                    side: BorderSide(
                      color: theme.colorScheme.primary.withValues(alpha: 0.45),
                      width: AppStroke.border,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.language_rounded,
                        size: 13,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'WEB PLAYER',
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(width: 6),
              _buildIconButton(
                context,
                tooltip: 'Reload web player',
                icon: Icons.refresh_rounded,
                onTap: _reload,
                enabled: _isValidUrl,
              ),
              const SizedBox(width: 6),
              _buildIconButton(
                context,
                tooltip: 'Open in web browser',
                icon: Icons.open_in_browser_rounded,
                onTap: _openInBrowser,
                enabled: _isValidUrl,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconButton(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback onTap,
    FocusNode? focusNode,
    bool enabled = true,
  }) {
    final tokens = context.tokens;
    return Tooltip(
      message: tooltip,
      child: TvFocusable(
        focusNode: focusNode,
        shape: tokens.shapePill,
        onTap: enabled ? onTap : null,
        child: Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Container(
            width: 38,
            height: 38,
            decoration: tokens.getShapeDecoration(
              color: tokens.surfaceElevated.withValues(alpha: 0.82),
              radius: tokens.cardRadius * 2,
              side: BorderSide(
                color: tokens.borderSubtle,
                width: AppStroke.border,
              ),
            ),
            child: Icon(icon, color: tokens.textPrimary, size: 19),
          ),
        ),
      ),
    );
  }

  Widget _buildErrorOverlay(BuildContext context) {
    final tokens = context.tokens;
    final canLoad = _isValidUrl;
    final canRetry = _canRetry;
    return ColoredBox(
      color: tokens.canvasBackground,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 520),
            padding: const EdgeInsets.all(24),
            decoration: tokens.getShapeDecoration(
              color: tokens.surfaceElevated,
              radius: tokens.cardRadius + 6,
              side: BorderSide(
                color: tokens.borderSubtle,
                width: AppStroke.border,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.cloud_off_rounded,
                  color: tokens.errorColor,
                  size: 42,
                ),
                const SizedBox(height: 12),
                Text(
                  'Web Player Unavailable',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: tokens.textPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _errorMessage ?? '',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: tokens.textSecondary,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  alignment: WrapAlignment.center,
                  children: [
                    if (canRetry)
                      _buildOverlayButton(
                        context,
                        label: 'Retry',
                        icon: Icons.refresh_rounded,
                        focusNode: _retryFocusNode,
                        autofocus: true,
                        primary: true,
                        onTap: _reload,
                      ),
                    if (canLoad)
                      _buildOverlayButton(
                        context,
                        label: 'Open in Web Browser',
                        icon: Icons.open_in_browser_rounded,
                        onTap: _openInBrowser,
                      ),
                    _buildOverlayButton(
                      context,
                      label: 'Go Back',
                      icon: Icons.arrow_back_rounded,
                      autofocus: !canRetry,
                      onTap: _handleBack,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Tip: this plays the provider page inside Exalere. If it '
                  'does not load, open it in your browser or choose another '
                  'server.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: tokens.textMuted, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOverlayButton(
    BuildContext context, {
    required String label,
    required IconData icon,
    required VoidCallback onTap,
    FocusNode? focusNode,
    bool autofocus = false,
    bool primary = false,
  }) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final foreground = primary
        ? theme.colorScheme.onPrimary
        : tokens.textPrimary;
    return TvFocusable(
      focusNode: focusNode,
      autofocus: autofocus,
      shape: tokens.shapeSm,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: tokens.getShapeDecoration(
          color: primary ? theme.colorScheme.primary : tokens.surfaceCard,
          radius: tokens.cardRadius * 0.7,
          side: primary
              ? null
              : BorderSide(color: tokens.borderSubtle, width: AppStroke.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: foreground),
            const SizedBox(width: 7),
            Text(
              label,
              style: TextStyle(
                color: foreground,
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
