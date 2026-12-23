import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';

import 'ui/widgets/dpad/dpad.dart';

import 'providers/app_provider.dart';
import 'providers/cast_provider.dart';
import 'providers/library_provider.dart';
import 'providers/plugin_provider.dart';
import 'providers/profile_provider.dart';
import 'services/lan_sync_service.dart';
import 'services/libmpv_helper.dart';
import 'services/update_service.dart';
import 'services/app_logger.dart';
import 'services/network/network_bypass_service.dart';
import 'services/local_media_service.dart';
import 'services/video_cache_service.dart';
import 'ui/screens/offline_media_screen.dart';
import 'ui/screens/player_screen.dart';
import 'ui/widgets/app_splash_screen.dart';

Future<void> _initMaterialIcons() async {
  try {
    final fontLoader = FontLoader('MaterialIcons');
    fontLoader.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await fontLoader.load();
  } catch (_) {
    try {
      final fontLoader = FontLoader('MaterialIcons');
      fontLoader.addFont(
        rootBundle.load('assets/fonts/MaterialIcons-Regular.otf'),
      );
      await fontLoader.load();
    } catch (e) {
      debugPrint('MaterialIcons font load error: $e');
    }
  }
}

void main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  LocalMediaService.instance.ensureNativeHandler();

  // Windows (and any desktop shell forwarding argv) can hand a video path
  // straight to Exalere: opening a video from a drive/USB goes directly to
  // the player with no home screen or intermediate interface.
  final String? directVideoPath = LocalMediaService.directVideoPathFromArgs(
    args,
  );

  // Ensure edge-to-edge layout so app uses full screen space behind status/nav bars
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarDividerColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );

  // Safeguard Windows libmpv critical sections against ntdll access violations
  LibMpvHelper.ensureCriticalSectionsInitialized();

  // Clean up any orphaned streaming video cache files left from previous unexpected closures
  VideoCacheService.instance.clearCache();

  // Global uncaught error handling to prevent application termination on player/decoder issues
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    debugPrint('FlutterError caught: ${details.exceptionAsString()}');
    if (details.stack != null) {
      debugPrint('FlutterError stack trace:\n${details.stack}');
    }
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('PlatformDispatcher error caught: $error');
    return true; // mark error as handled so process does not terminate
  };

  // Start capturing logs. Installed after the error handlers above so it chains
  // to them: uncaught errors both get reported as before *and* land in the
  // in-app log the user can read from Settings.
  await AppLogger.instance.initialize();
  AppLogger.instance.installDebugPrintCapture();

  // Restores any saved network-bypass state (anti-DPI proxy, DoH choice).
  await NetworkBypassService.instance.initialize();

  // Adaptive image cache budget: 35 images / 20 MB on 32-bit ARMv7 prevents LMK
  // out-of-memory crashes, while 120 images / 64 MB is used on 64-bit/desktop platforms
  final is32Bit = VideoCacheService.instance.is32BitOrLowRam;
  PaintingBinding.instance.imageCache.maximumSize = is32Bit ? 35 : 120;
  PaintingBinding.instance.imageCache.maximumSizeBytes = is32Bit
      ? (20 << 20)
      : (64 << 20);

  final appProvider = AppProvider();
  final profileProvider = ProfileProvider();
  final libraryProvider = LibraryProvider();
  final pluginProvider = PluginProvider();
  final lanSyncService = LanSyncService();

  pluginProvider.onPluginsChanged = () => appProvider.onProvidersChanged();

  profileProvider.onProfileChanged = (newProfile) async {
    await libraryProvider.onProfileSwitched(newProfile.id);
    if (lanSyncService.isEnabled) {
      await lanSyncService.broadcastBeacon();
    }
  };

  lanSyncService.onProfileDataUpdated = () {
    libraryProvider.reloadCurrentProfile();
  };

  debugPrint('MAIN: Starting parallelized local startup');
  await Future.wait([
    _initMaterialIcons().timeout(
      const Duration(seconds: 3),
      onTimeout: () => debugPrint('MAIN: _initMaterialIcons timed out'),
    ),
    UpdateService.initVersion().timeout(
      const Duration(seconds: 3),
      onTimeout: () => debugPrint('MAIN: UpdateService.initVersion timed out'),
    ),
    appProvider.init().timeout(
      const Duration(seconds: 4),
      onTimeout: () => debugPrint('MAIN: appProvider.init timed out'),
    ),
    profileProvider.init().timeout(
      const Duration(seconds: 3),
      onTimeout: () => debugPrint('MAIN: profileProvider.init timed out'),
    ),
    libraryProvider.init().timeout(
      const Duration(seconds: 3),
      onTimeout: () => debugPrint('MAIN: libraryProvider.init timed out'),
    ),
    pluginProvider.initialize().timeout(
      const Duration(seconds: 4),
      onTimeout: () => debugPrint('MAIN: pluginProvider.initialize timed out'),
    ),
  ]);
  if (appProvider.isTvMode) {
    unawaited(
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]),
    );
  }
  debugPrint('MAIN: Parallelized local startup complete, calling runApp() now');

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: appProvider),
        ChangeNotifierProvider.value(value: profileProvider),
        ChangeNotifierProvider.value(value: libraryProvider),
        ChangeNotifierProvider.value(value: pluginProvider),
        ChangeNotifierProvider.value(value: lanSyncService),
        ChangeNotifierProvider(create: (_) => CastProvider()),
      ],
      child: ExalereApp(initialLocalVideoPath: directVideoPath),
    ),
  );

  // Initialize LAN sync engine in the background without delaying first frame render
  unawaited(lanSyncService.init(isTv: appProvider.isTvMode));
}

class ExalereApp extends StatefulWidget {
  const ExalereApp({super.key, this.initialLocalVideoPath});

  final String? initialLocalVideoPath;

  @override
  State<ExalereApp> createState() => _ExalereAppState();
}

class _ExalereAppState extends State<ExalereApp> {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  StreamSubscription<String>? _openPathsSub;

  @override
  void initState() {
    super.initState();
    final service = LocalMediaService.instance..ensureNativeHandler();
    _openPathsSub = service.openPaths.listen(_openLocalVideo);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final pending = service.takePendingOpenPath();
      if (pending != null) _openLocalVideo(pending);
    });
  }

  @override
  void dispose() {
    _openPathsSub?.cancel();
    super.dispose();
  }

  void _openLocalVideo(String path) {
    LocalMediaService.instance.takePendingOpenPath();
    final navigator = _navigatorKey.currentState;
    if (navigator == null) return;
    final item = LocalVideoItem.fromFilePath(path);
    final source = item.toStreamSource(path);
    navigator.push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          mediaItem: item.toMediaItem(),
          streamSource: source,
          availableSources: [source],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();

    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Exalere',
      debugShowCheckedModeBanner: false,
      theme: app.lightThemeData,
      darkTheme: app.darkThemeData,
      themeMode: app.themeMode,
      shortcuts: <ShortcutActivator, Intent>{
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.select):
            const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.enter): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.numpadEnter):
            const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.space): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA):
            const ActivateIntent(),
      },
      home: widget.initialLocalVideoPath != null
          ? LocalVideoLauncher(path: widget.initialLocalVideoPath!)
          : const AppSplashScreen(),
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        final scaled = MediaQuery(
          data: mediaQuery.copyWith(textScaler: TextScaler.linear(app.uiScale)),
          child: child ?? const SizedBox.shrink(),
        );
        return Dpad(child: scaled);
      },
    );
  }
}
