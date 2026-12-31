import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../widgets/dpad/dpad.dart';

import '../../models/user_profile.dart';
import '../../providers/app_provider.dart';
import '../../providers/profile_provider.dart';
import '../theme/app_tokens.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_selection_dialog.dart';
import '../widgets/tv/tv_exit_dialog.dart';
import '../widgets/navigation/app_bottom_nav_bar.dart';
import '../widgets/tv_focusable.dart';
import '../widgets/update_dialog.dart';
import '../widgets/quick_switcher_overlay.dart';
import '../widgets/tv_web_remote_dialog.dart';
import 'home_screen.dart';
import 'search_screen.dart';
import 'live_tv_screen.dart';
import 'library_screen.dart';
import 'direct_stream_screen.dart';
import 'downloads_screen.dart';
import 'offline_media_screen.dart';
import 'settings_screen.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key, this.initialIndex = 0});

  /// Optional starting tab, used when returning from a directly launched
  /// offline player (5 = Offline library).
  final int initialIndex;

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  late final List<FocusNode> _sidebarFocusNodes;
  late final FocusNode _profileSidebarFocusNode;
  bool _hasPromptedUpdateThisSession = false;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex.clamp(0, 7);
    _profileSidebarFocusNode = FocusNode(debugLabel: 'TvSidebar_Profile');
    _sidebarFocusNodes = List.generate(
      8,
      (i) => FocusNode(debugLabel: 'TvSidebar_$i'),
    );
    _screens = [
      HomeScreen(onOpenProviderSetup: () => _onSelectTab(6)),
      const SearchScreen(),
      const LiveTvScreen(),
      const LibraryScreen(),
      DownloadsScreen(onExitToSidebar: () => _focusSidebarItem(4)),
      OfflineMediaScreen(onExitToSidebar: () => _focusSidebarItem(5)),
      DirectStreamScreen(onExitToSidebar: () => _focusSidebarItem(6)),
      SettingsScreen(onExitToSidebar: () => _focusSidebarItem(7)),
    ];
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

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPostLaunchUpdate();
    });
  }

  void _checkPostLaunchUpdate() {
    if (!mounted) return;
    if (WidgetsBinding.instance.runtimeType.toString().contains('Test')) return;
    final app = context.read<AppProvider>();
    app.addListener(_onAppProviderUpdate);
    _maybeShowUpdatePrompt(app);
  }

  void _onAppProviderUpdate() {
    if (!mounted) return;
    final app = context.read<AppProvider>();
    _maybeShowUpdatePrompt(app);
  }

  void _maybeShowUpdatePrompt(AppProvider app) {
    if (_hasPromptedUpdateThisSession) return;
    final update = app.availableUpdate;
    if (update != null && update.isUpdateAvailable) {
      _hasPromptedUpdateThisSession = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await UpdateDialog.show(
          context,
          updateInfo: update,
          currentVersion: app.currentVersion,
        );
      });
    }
  }

  @override
  void dispose() {
    try {
      context.read<AppProvider>().removeListener(_onAppProviderUpdate);
    } catch (_) {}
    _profileSidebarFocusNode.dispose();
    for (final node in _sidebarFocusNodes) {
      node.dispose();
    }
    super.dispose();
  }

  DateTime? _lastBackTime;

  Future<void> _handleBack() async {
    if (!mounted) return;
    final now = DateTime.now();
    if (_lastBackTime != null &&
        now.difference(_lastBackTime!).inMilliseconds < 400 &&
        !WidgetsBinding.instance.runtimeType.toString().contains('Test')) {
      return;
    }
    _lastBackTime = now;

    final app = context.read<AppProvider>();
    final isTv = app.isTvMode || MediaQuery.of(context).size.width >= 800;
    if (isTv) {
      // If currently inside an inner settings subpage or one was just popped,
      // let the settings view handle it; do not escape to sidebar.
      if (_currentIndex == _settingsTabIndex &&
          (app.isSettingsSubpageOpen || app.hadRecentSettingsSubpagePop)) {
        return;
      }

      final isSidebarFocused = _sidebarFocusNodes.any((node) => node.hasFocus);

      if (isSidebarFocused) {
        // Already on sidebar → show exit dialog
        await TvExitDialog.show(context);
        _lastBackTime = DateTime.now();
        // Restore sidebar focus after dialog closes
        if (mounted) {
          _focusSidebarItem(_currentIndex);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _focusSidebarItem(_currentIndex);
            }
          });
        }
      } else {
        // First Back press: move focus from page content to sidebar item
        _focusSidebarItem(_currentIndex);
      }
    } else {
      // Mobile / Desktop: navigate back to Home tab first, then exit
      if (_currentIndex != 0) {
        setState(() => _currentIndex = 0);
      } else {
        await TvExitDialog.show(context);
        _lastBackTime = DateTime.now();
      }
    }
  }

  void _focusSidebarItem(int index) {
    if (index >= 0 && index < _sidebarFocusNodes.length) {
      _sidebarFocusNodes[index].canRequestFocus = true;
      _sidebarFocusNodes[index].requestFocus();
      return;
    }
    for (final node in _sidebarFocusNodes) {
      if (node.canRequestFocus) {
        node.canRequestFocus = true;
        node.requestFocus();
        break;
      }
    }
  }

  void _onSelectTab(int idx) {
    if (_currentIndex != idx) {
      // Leaving Settings must collapse any open settings subpage, otherwise the
      // TV settings view resumes on a stale subpage. Keep this index in step
      // with `_screens` above.
      if (_currentIndex == _settingsTabIndex) {
        try {
          context.read<AppProvider>().setSettingsSubpageDepth(0);
        } catch (_) {}
      }
      setState(() => _currentIndex = idx);
    }
  }

  /// Single source of truth for the bottom bar, so a destination cannot end up
  /// present in one navigation surface and missing from another.
  static const List<AppNavItem> _navItems = [
    AppNavItem(
      icon: Icons.home_outlined,
      activeIcon: Icons.home_rounded,
      label: 'Home',
    ),
    AppNavItem(
      icon: Icons.search_outlined,
      activeIcon: Icons.search_rounded,
      label: 'Search',
    ),
    AppNavItem(
      icon: Icons.live_tv_outlined,
      activeIcon: Icons.live_tv_rounded,
      label: 'Live TV',
    ),
    AppNavItem(
      icon: Icons.bookmark_outline_rounded,
      activeIcon: Icons.bookmark_rounded,
      label: 'My List',
    ),
    AppNavItem(
      icon: Icons.download_outlined,
      activeIcon: Icons.download_rounded,
      label: 'Downloads',
      hidden: true,
    ),
    AppNavItem(
      icon: Icons.usb_outlined,
      activeIcon: Icons.usb_rounded,
      label: 'Offline',
    ),
    AppNavItem(
      icon: Icons.link_outlined,
      activeIcon: Icons.link_rounded,
      label: 'Streams',
    ),
    AppNavItem(
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings_rounded,
      label: 'Settings',
    ),
  ];

  /// Index of Settings in [_screens] and [_navItems].
  static const int _settingsTabIndex = 7;

  late final List<Widget> _screens;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = context.tokens;
    final isTv = context.select<AppProvider, bool>((p) => p.isTvMode);
    final isDesktop = MediaQuery.of(context).size.width >= 800 || isTv;
    // Downloads lives as a tab inside My List, so it is not a rail
    // destination. Map visible rail slots back to screen indices.
    final visibleTabIndices = [
      for (var i = 0; i < _navItems.length; i++)
        if (!_navItems[i].hidden) i,
    ];

    final Widget content;
    if (isDesktop) {
      content = Scaffold(
        extendBodyBehindAppBar: true,
        body: Row(
          children: [
            // TV Mode: D-Pad Focusable TV Sidebar | Desktop/Landscape: Scrollable Navigation Rail
            if (isTv)
              SafeArea(
                top: false,
                bottom: false,
                left: true,
                right: false,
                child: _buildTvSidebar(context, theme),
              )
            else
              Container(
                color: theme.colorScheme.surface,
                child: SafeArea(
                  top: true,
                  bottom: true,
                  left: true,
                  right: false,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: IntrinsicHeight(
                            child: NavigationRail(
                              groupAlignment: 0.0,
                              selectedIndex:
                                  visibleTabIndices.contains(_currentIndex)
                                  ? visibleTabIndices.indexOf(_currentIndex)
                                  : 0,
                              onDestinationSelected: (railIndex) =>
                                  _onSelectTab(visibleTabIndices[railIndex]),
                              backgroundColor: Colors.transparent,
                              selectedIconTheme: IconThemeData(
                                color: theme.colorScheme.primary,
                                size: 24,
                              ),
                              unselectedIconTheme: IconThemeData(
                                color: tokens.textSecondary,
                                size: 22,
                              ),
                              selectedLabelTextStyle: TextStyle(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                              unselectedLabelTextStyle: TextStyle(
                                color: tokens.textSecondary,
                                fontSize: 12,
                              ),
                              labelType: NavigationRailLabelType.all,
                              useIndicator: true,
                              indicatorColor: theme.colorScheme.primary
                                  .withValues(alpha: 0.15),
                              leading: Padding(
                                padding: const EdgeInsets.only(
                                  bottom: 8,
                                  top: 4,
                                ),
                                child: Builder(
                                  builder: (context) {
                                    final profile =
                                        Provider.of<ProfileProvider?>(
                                          context,
                                        )?.activeProfile ??
                                        UserProfile.createDefault();
                                    final profileColor =
                                        AppAccentPalette.colorAt(
                                          profile.avatarColorIndex,
                                          Theme.of(context).brightness,
                                        );

                                    return GestureDetector(
                                      onTap: () =>
                                          ProfileSelectionDialog.show(context),
                                      child: Tooltip(
                                        message: 'Profile: ${profile.name}',
                                        child: Container(
                                          width: 38,
                                          height: 38,
                                          padding: const EdgeInsets.all(2),
                                          decoration: tokens.getShapeDecoration(
                                            color: profileColor.withValues(
                                              alpha: 0.2,
                                            ),
                                            radius: 999.0,
                                            side: BorderSide(
                                              color: profileColor,
                                              width: AppStroke.border,
                                            ),
                                          ),
                                          child: ProfileAvatar(
                                            avatarId: profile.avatarIcon,
                                            size: 34,
                                            fallbackColor: profileColor,
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              destinations: const [
                                NavigationRailDestination(
                                  icon: Icon(Icons.home_outlined),
                                  selectedIcon: Icon(Icons.home_rounded),
                                  label: Text('Home'),
                                ),
                                NavigationRailDestination(
                                  icon: Icon(Icons.search_outlined),
                                  selectedIcon: Icon(Icons.search_rounded),
                                  label: Text('Search'),
                                ),
                                NavigationRailDestination(
                                  icon: Icon(Icons.live_tv_outlined),
                                  selectedIcon: Icon(Icons.live_tv_rounded),
                                  label: Text('Live TV'),
                                ),
                                NavigationRailDestination(
                                  icon: Icon(Icons.video_library_outlined),
                                  selectedIcon: Icon(
                                    Icons.video_library_rounded,
                                  ),
                                  label: Text('My List'),
                                ),
                                NavigationRailDestination(
                                  icon: Icon(Icons.usb_outlined),
                                  selectedIcon: Icon(Icons.usb_rounded),
                                  label: Text('Offline'),
                                ),
                                NavigationRailDestination(
                                  icon: Icon(Icons.link_outlined),
                                  selectedIcon: Icon(Icons.link_rounded),
                                  label: Text('Streams'),
                                ),
                                NavigationRailDestination(
                                  icon: Icon(Icons.settings_outlined),
                                  selectedIcon: Icon(Icons.settings_rounded),
                                  label: Text('Settings'),
                                ),
                              ],
                              trailing: Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 16),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        TvFocusable(
                                          scaleFactor: 1.1,
                                          shape: tokens.shapeSm,
                                          onTap: () =>
                                              QuickSwitcherOverlay.show(
                                                context,
                                              ),
                                          child: Tooltip(
                                            message:
                                                'Quick Switcher (Multitasker)',
                                            child: Container(
                                              padding: const EdgeInsets.all(8),
                                              decoration: BoxDecoration(
                                                color: tokens.surfaceElevated,
                                                borderRadius:
                                                    tokens.borderRadiusSm,
                                                border: Border.all(
                                                  color: tokens.borderSubtle,
                                                ),
                                              ),
                                              child: Icon(
                                                Icons.bolt_rounded,
                                                color:
                                                    theme.colorScheme.primary,
                                                size: 20,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        TvFocusable(
                                          scaleFactor: 1.1,
                                          shape: tokens.shapeSm,
                                          onTap: () =>
                                              TvWebRemoteDialog.show(context),
                                          child: Tooltip(
                                            message: 'Web Companion Remote',
                                            child: Container(
                                              padding: const EdgeInsets.all(8),
                                              decoration: BoxDecoration(
                                                color: tokens.surfaceElevated,
                                                borderRadius:
                                                    tokens.borderRadiusSm,
                                                border: Border.all(
                                                  color: tokens.borderSubtle,
                                                ),
                                              ),
                                              child: Icon(
                                                Icons.phonelink_ring_rounded,
                                                color:
                                                    theme.colorScheme.primary,
                                                size: 20,
                                              ),
                                            ),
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
                    },
                  ),
                ),
              ),
            VerticalDivider(thickness: 1, width: 1, color: tokens.borderSubtle),
            Expanded(
              child: ClipRect(
                child: SafeArea(
                  top: !isTv,
                  bottom: false,
                  left: false,
                  right: true,
                  child: MediaQuery.removeViewInsets(
                    context: context,
                    removeBottom: true,
                    child: MediaQuery.removePadding(
                      context: context,
                      removeTop: true,
                      removeBottom: true,
                      removeLeft: true,
                      removeRight: true,
                      child: _screens[_currentIndex],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      content = Scaffold(
        extendBody: true,
        body: _screens[_currentIndex],
        bottomNavigationBar: AppBottomNavBar(
          items: _navItems,
          currentIndex: _currentIndex,
          onSelected: _onSelectTab,
        ),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onKeyEvent: (node, event) {
          final isBackKey =
              event.logicalKey == LogicalKeyboardKey.escape ||
              event.logicalKey == LogicalKeyboardKey.goBack ||
              event.logicalKey.keyId == 0x00200000004;

          if (isBackKey) {
            final app = context.read<AppProvider>();
            if (_currentIndex == _settingsTabIndex &&
                (app.isSettingsSubpageOpen ||
                    app.hadRecentSettingsSubpagePop)) {
              return KeyEventResult.ignored;
            }
            if (Platform.isAndroid &&
                !WidgetsBinding.instance.runtimeType.toString().contains(
                  'Test',
                ) &&
                (event.logicalKey == LogicalKeyboardKey.goBack ||
                    event.logicalKey.keyId == 0x00200000004)) {
              // On Android runtime, allow OS navigation / PopScope to trigger _handleBack()
              // so that an opened dialog is not immediately dismissed by the trailing didPopRoute.
              return KeyEventResult.ignored;
            }
            if (event is KeyUpEvent) {
              _handleBack();
            }
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: content,
      ),
    );
  }

  Widget _buildTvSidebar(BuildContext context, ThemeData theme) {
    final tokens = context.tokens;
    final navItems = [
      // (active icon, inactive icon, label, screen index)
      // Downloads is intentionally absent: it lives inside My List now, but the
      // screen stays in [_screens] so the other indices keep pointing at the
      // right pages.
      (Icons.home_rounded, Icons.home_outlined, 'Home', 0),
      (Icons.search_rounded, Icons.search_outlined, 'Search', 1),
      (Icons.live_tv_rounded, Icons.live_tv_outlined, 'Live TV', 2),
      (Icons.video_library_rounded, Icons.video_library_outlined, 'My List', 3),
      (Icons.usb_rounded, Icons.usb_outlined, 'Offline', 5),
      (Icons.link_rounded, Icons.link_outlined, 'Stream', 6),
      (Icons.settings_rounded, Icons.settings_outlined, 'Settings', 7),
    ];

    return Container(
      width: 72,
      color: theme.colorScheme.surface,
      child: Center(
        child: DpadRegion(
          memoryKey: 'tv_sidebar',
          enter: DpadEnterBehavior.restore,
          verticalEdge: DpadEdgeBehavior.stop,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Builder(
                  builder: (context) {
                    final profile =
                        Provider.of<ProfileProvider?>(context)?.activeProfile ??
                        UserProfile.createDefault();

                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      child: TvFocusable(
                        focusNode: _profileSidebarFocusNode,
                        scaleFactor: 1.1,
                        shape: tokens.shapeSm,
                        borderRadius: tokens.borderRadiusSm,
                        onTap: () => ProfileSelectionDialog.show(context),
                        child: Container(
                          width: 58,
                          height: 50,
                          alignment: Alignment.center,
                          decoration: tokens.getShapeDecoration(
                            // Neutral: the profile shortcut is a destination,
                            // not an active tab, so it carries neither the
                            // accent fill of a selected tab nor a tinted icon.
                            color: tokens.surfaceCard.withValues(alpha: 0.55),
                            radius: tokens.borderRadiusSm.topLeft.x,
                            side: BorderSide(
                              color: tokens.borderSubtle,
                              width: AppStroke.border,
                            ),
                            shadows: const [],
                          ),
                          child: Center(
                            // Icon only: the full name and the avatar picker
                            // live in the profile dialog this opens.
                            child: ProfileAvatar(
                              avatarId: profile.avatarIcon,
                              size: 46,
                              fallbackColor: tokens.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 6),
                for (int idx = 0; idx < navItems.length; idx++) ...[
                  if (idx > 0) const SizedBox(height: 6),
                  Builder(
                    builder: (context) {
                      final item = navItems[idx];
                      final screenIndex = item.$4;
                      final isSelected = _currentIndex == screenIndex;
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        child: TvFocusable(
                          focusNode: _sidebarFocusNodes[screenIndex],
                          scaleFactor: 1.08,
                          shape: tokens.shapeSm,
                          borderRadius: tokens.borderRadiusSm,
                          onTap: () => _onSelectTab(screenIndex),
                          child: Container(
                            width: 58,
                            height: 52,
                            alignment: Alignment.center,
                            decoration: tokens.getShapeDecoration(
                              color: isSelected
                                  ? theme.colorScheme.primary.withValues(
                                      alpha: 0.22,
                                    )
                                  : tokens.canvasBackground.withValues(
                                      alpha: 0.0,
                                    ),
                              radius: tokens.borderRadiusSm.topLeft.x,
                              side: isSelected
                                  ? BorderSide(
                                      color: theme.colorScheme.primary
                                          .withValues(alpha: 0.45),
                                      width: AppStroke.border,
                                    )
                                  : BorderSide.none,
                              shadows: const [],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Icon(
                                  isSelected ? item.$1 : item.$2,
                                  color: isSelected
                                      ? tokens.textPrimary
                                      : tokens.textSecondary,
                                  size: 21,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  item.$3,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: isSelected
                                        ? tokens.textPrimary
                                        : tokens.textSecondary,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    fontSize: 10,
                                    height: 1.0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
