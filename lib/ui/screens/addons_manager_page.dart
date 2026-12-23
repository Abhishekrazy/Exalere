import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/exalere_plugin.dart';
import '../../providers/app_provider.dart';
import '../../providers/plugin_provider.dart';
import '../../plugins/plugins.dart' show createPlugin;
import '../../services/plugin_service.dart';
import '../../services/provider_diagnostics_service.dart';
import '../theme/app_tokens.dart';
import '../widgets/app_toggle.dart';
import '../widgets/settings/plugin_icon_assets.dart';
import '../widgets/settings/plugin_row.dart';
import '../widgets/settings/provider_bulk_test_dialog.dart';
import '../widgets/settings/provider_health_label.dart';
import '../widgets/settings/provider_test_dialog.dart';
import '../widgets/tv_focusable.dart';

/// Full page for discovering, installing and managing video extensions.
///
/// Mobile and desktop open it as its own route from Settings; TV embeds the same
/// view as the next settings subpage so every device shares one implementation.
class AddonsManagerPage extends StatelessWidget {
  const AddonsManagerPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        elevation: 0,
        toolbarHeight: 52,
        title: const Text(
          'Add-ons',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
        ),
      ),
      body: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontal = constraints.maxWidth >= 700 ? 28.0 : 12.0;
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1080),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: horizontal),
                  child: AddonsManagerView(
                    horizontalPadding: 0,
                    bottomPadding: MediaQuery.paddingOf(context).bottom + 24,
                    tokensBackground: tokens.canvasBackground,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

enum _AddonTab { installed, browse, updates }

enum _AddonCategory {
  all,
  movies,
  tv,
  anime,
  torrents,
  subtitles,
  metadata,
  web,
}

/// Shared add-on management surface for touch, mouse and TV D-Pad.
class AddonsManagerView extends StatefulWidget {
  const AddonsManagerView({
    super.key,
    this.horizontalPadding = 14,
    this.bottomPadding = 64,
    this.tokensBackground,
  });

  final double horizontalPadding;
  final double bottomPadding;

  /// Background colour used by the edge fade; defaults to the scaffold theme.
  final Color? tokensBackground;

  @override
  State<AddonsManagerView> createState() => _AddonsManagerViewState();
}

class _AddonsManagerViewState extends State<AddonsManagerView> {
  final TextEditingController _searchController = TextEditingController();
  _AddonTab? _tab;
  _AddonCategory _category = _AddonCategory.all;
  String? _busyAddonId;
  bool _isRefreshingCatalog = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = Provider.of<PluginProvider?>(context, listen: false);
      if (provider != null &&
          provider.plugins.isNotEmpty &&
          !provider.isCheckingAddonUpdates) {
        unawaited(provider.checkForAddonUpdates());
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _snack(String message, {bool success = false}) {
    if (!mounted) return;
    final tokens = context.tokens;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: success ? tokens.liveColor : tokens.surfaceElevated,
        ),
      );
  }

  void _reloadHomeIfNeeded(PluginProvider provider) {
    // In production `onPluginsChanged` is wired to AppProvider, which refreshes
    // Home itself. Only fall back to a direct reload when no callback is wired
    // (for example in isolated tests).
    if (provider.onPluginsChanged != null) return;
    final app = Provider.of<AppProvider?>(context, listen: false);
    if (app != null) unawaited(app.loadHomeFeeds());
  }

  bool _matchesCategory(CommunityPluginItem? entry, String name) {
    if (_category == _AddonCategory.all) return true;
    final haystack = [
      name,
      if (entry != null) entry.name,
      if (entry != null) entry.description,
      if (entry != null) ...entry.tags,
    ].join(' ').toLowerCase();
    switch (_category) {
      case _AddonCategory.all:
        return true;
      case _AddonCategory.movies:
        return haystack.contains('movie') || haystack.contains('film');
      case _AddonCategory.tv:
        return haystack.contains('tv') ||
            haystack.contains('series') ||
            haystack.contains('show');
      case _AddonCategory.anime:
        return haystack.contains('anime') ||
            haystack.contains('kitsu') ||
            haystack.contains('manga');
      case _AddonCategory.torrents:
        return haystack.contains('torrent') ||
            haystack.contains('p2p') ||
            haystack.contains('magnet') ||
            haystack.contains('debrid');
      case _AddonCategory.subtitles:
        return haystack.contains('subtitle');
      case _AddonCategory.metadata:
        return haystack.contains('metadata') ||
            haystack.contains('catalog') ||
            haystack.contains('catalogue');
      case _AddonCategory.web:
        return haystack.contains('web player') ||
            haystack.contains('vega') ||
            haystack.contains('web');
    }
  }

  bool _matchesQuery(String query, String name, String haystack) {
    if (query.isEmpty) return true;
    return name.toLowerCase().contains(query) ||
        haystack.toLowerCase().contains(query);
  }

  CommunityPluginItem? _catalogEntryFor(
    ExalerePluginConfig plugin,
    List<CommunityPluginItem> catalog,
  ) {
    final normalized = PluginService.builtInEngineFor(plugin.baseUrl) != null
        ? plugin.baseUrl.trim()
        : PluginService.normalizeUrl(plugin.baseUrl);
    for (final item in catalog) {
      final itemUrl = PluginService.builtInEngineFor(item.manifestUrl) != null
          ? item.manifestUrl.trim()
          : PluginService.normalizeUrl(item.manifestUrl);
      if (item.id == plugin.id || itemUrl == normalized) return item;
    }
    return null;
  }

  Future<void> _installCommunityPlugin(CommunityPluginItem item) async {
    if (_busyAddonId != null) return;
    final provider = context.read<PluginProvider>();
    setState(() => _busyAddonId = item.id);
    try {
      final success = await provider.installPlugin(item.manifestUrl);
      if (!mounted) return;
      setState(() => _busyAddonId = null);
      _snack(
        success
            ? 'Installed "${item.name}"'
            : (provider.errorMessage ?? 'Failed to install ${item.name}'),
        success: success,
      );
      if (success) _reloadHomeIfNeeded(provider);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busyAddonId = null);
      _snack('Installation failed: $e', success: false);
    }
  }

  Future<void> _updateAddon(ExalerePluginConfig plugin) async {
    final provider = context.read<PluginProvider>();
    final success = await provider.updatePlugin(plugin.id);
    if (!mounted) return;
    _snack(
      success
          ? 'Updated "${plugin.name}" to v${provider.plugins.firstWhere((p) => p.id == plugin.id, orElse: () => plugin).manifest?.version ?? ''}'
          : (provider.errorMessage ?? 'Failed to update ${plugin.name}'),
      success: success,
    );
  }

  Future<void> _updateAllAddons() async {
    final provider = context.read<PluginProvider>();
    final count = await provider.updateAllPlugins();
    if (!mounted) return;
    _snack(
      count > 0
          ? 'Updated $count add-on${count == 1 ? '' : 's'}'
          : (provider.errorMessage ?? 'No add-ons were updated'),
      success: count > 0,
    );
  }

  Future<void> _checkForUpdates() async {
    final provider = context.read<PluginProvider>();
    await provider.checkForAddonUpdates();
    if (!mounted) return;
    final count = provider.addonUpdateCount;
    _snack(
      count == 0
          ? 'All add-ons are up to date'
          : '$count update${count == 1 ? '' : 's'} available',
      success: count == 0,
    );
  }

  Future<void> _refreshCatalog() async {
    if (_isRefreshingCatalog) return;
    setState(() => _isRefreshingCatalog = true);
    final provider = context.read<PluginProvider>();
    await provider.refreshCommunityCatalog();
    if (!mounted) return;
    setState(() => _isRefreshingCatalog = false);
    _snack(
      provider.errorMessage == null
          ? 'Add-on directory refreshed'
          : (provider.errorMessage ?? 'Could not refresh the directory'),
      success: provider.errorMessage == null,
    );
  }

  Future<void> _togglePlugin(ExalerePluginConfig plugin, bool value) async {
    final provider = context.read<PluginProvider>();
    await provider.togglePlugin(plugin.id, value);
    if (!mounted) return;
    _reloadHomeIfNeeded(provider);
  }

  Future<void> _setDefault(ExalerePluginConfig plugin, bool isDefault) async {
    await context.read<PluginProvider>().setDefaultProvider(
      isDefault ? null : plugin.id,
    );
  }

  Future<void> _removePlugin(ExalerePluginConfig plugin) async {
    final provider = context.read<PluginProvider>();
    final success = await _confirmRemove(plugin);
    if (!success || !mounted) return;
    await provider.uninstallPlugin(plugin.id);
    if (!mounted) return;
    _snack('Removed ${plugin.name}');
    _reloadHomeIfNeeded(provider);
  }

  Future<bool> _confirmRemove(ExalerePluginConfig plugin) async {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: tokens.surfaceElevated,
        shape: tokens.getShapeBorder(
          radius: tokens.cardRadius * 1.2,
          side: BorderSide(color: tokens.borderSubtle, width: AppStroke.border),
        ),
        title: Text(
          'Remove Add-on?',
          style: TextStyle(
            color: tokens.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
        content: Text(
          'Are you sure you want to uninstall "${plugin.name}"?',
          style: TextStyle(color: tokens.textSecondary),
        ),
        actions: [
          // The safe action is the single autofocus target on TV.
          TvFocusable(
            autofocus: true,
            shape: tokens.shapeSm,
            onTap: () => Navigator.pop(dialogCtx, false),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                'Cancel',
                style: TextStyle(color: tokens.textSecondary),
              ),
            ),
          ),
          TvFocusable(
            shape: tokens.shapeSm,
            onTap: () => Navigator.pop(dialogCtx, true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              decoration: tokens.getShapeDecoration(
                color: tokens.errorColor,
                radius: tokens.cardRadius * 0.45,
              ),
              child: Text(
                'Remove',
                style: TextStyle(
                  color: theme.colorScheme.onPrimary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _showInstallByUrlDialog() async {
    final controller = TextEditingController();
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final fieldRadius = tokens.borderRadiusSm;
    await showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        var isSubmitting = false;
        String? localError;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: tokens.surfaceElevated,
              shape: tokens.getShapeBorder(
                radius: tokens.cardRadius * 1.2,
                side: BorderSide(
                  color: tokens.borderSubtle,
                  width: AppStroke.border,
                ),
              ),
              title: Row(
                children: [
                  Icon(
                    Icons.add_circle_outline_rounded,
                    color: theme.colorScheme.primary,
                    size: 24,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Install Add-on',
                    style: TextStyle(
                      color: tokens.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Enter an Exalere add-on or Stremio manifest URL (e.g. stremio://... or https://.../manifest.json)',
                      style: TextStyle(
                        color: tokens.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: controller,
                      style: TextStyle(color: tokens.textPrimary, fontSize: 14),
                      autofocus: true,
                      enabled: !isSubmitting,
                      onSubmitted: (_) {},
                      decoration: InputDecoration(
                        hintText: 'stremio://torrentio.strem.fun/manifest.json',
                        hintStyle: TextStyle(color: tokens.textMuted),
                        filled: true,
                        fillColor: tokens.surfaceCard,
                        border: OutlineInputBorder(
                          borderRadius: fieldRadius,
                          borderSide: BorderSide(
                            color: tokens.borderSubtle,
                            width: AppStroke.border,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: fieldRadius,
                          borderSide: BorderSide(
                            color: tokens.borderSubtle,
                            width: AppStroke.border,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: fieldRadius,
                          borderSide: BorderSide(
                            color: tokens.primaryAccent,
                            width: AppStroke.border,
                          ),
                        ),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                      ),
                    ),
                    if (localError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        localError!,
                        style: TextStyle(
                          color: tokens.errorColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TvFocusable(
                  shape: tokens.shapeSm,
                  onTap: isSubmitting ? null : () => Navigator.pop(dialogCtx),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Text(
                      'Cancel',
                      style: TextStyle(color: tokens.textSecondary),
                    ),
                  ),
                ),
                TvFocusable(
                  autofocus: true,
                  shape: tokens.shapeSm,
                  onTap: isSubmitting
                      ? null
                      : () async {
                          final url = controller.text.trim();
                          if (url.isEmpty) {
                            setDialogState(
                              () => localError = 'Please enter a valid URL.',
                            );
                            return;
                          }
                          setDialogState(() {
                            isSubmitting = true;
                            localError = null;
                          });
                          final provider = Provider.of<PluginProvider?>(
                            dialogCtx,
                            listen: false,
                          );
                          final success =
                              await provider?.installPlugin(url) ?? false;
                          if (!dialogCtx.mounted) return;
                          if (success) {
                            Navigator.pop(dialogCtx);
                            if (!mounted) return;
                            _snack(
                              'Add-on installed successfully!',
                              success: true,
                            );
                            if (provider != null) _reloadHomeIfNeeded(provider);
                          } else {
                            setDialogState(() {
                              isSubmitting = false;
                              localError =
                                  provider?.errorMessage ??
                                  'Failed to connect to add-on.';
                            });
                          }
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 10,
                    ),
                    decoration: tokens.getShapeDecoration(
                      color: theme.colorScheme.primary,
                      radius: tokens.cardRadius * 0.45,
                    ),
                    child: isSubmitting
                        ? SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: theme.colorScheme.onPrimary,
                            ),
                          )
                        : Text(
                            'Install',
                            style: TextStyle(
                              color: theme.colorScheme.onPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pluginProvider = Provider.of<PluginProvider?>(context);
    final plugins = pluginProvider?.plugins ?? const <ExalerePluginConfig>[];
    final catalog =
        pluginProvider?.communityCatalog ?? const <CommunityPluginItem>[];
    final provider = pluginProvider;
    final query = _searchController.text.trim().toLowerCase();
    final hasQuery = query.isNotEmpty;
    final tab =
        _tab ?? (plugins.isNotEmpty ? _AddonTab.installed : _AddonTab.browse);

    final installedMatches = plugins
        .where((plugin) {
          final entry = _catalogEntryFor(plugin, catalog);
          if (!_matchesCategory(entry, plugin.name)) return false;
          if (hasQuery) {
            final haystack = [
              plugin.name,
              plugin.baseUrl,
              plugin.manifest?.description ?? '',
              if (entry != null) ...entry.tags,
            ].join(' ');
            return _matchesQuery(query, plugin.name, haystack);
          }
          if (tab == _AddonTab.updates) {
            return provider?.hasUpdateFor(plugin.id) ?? false;
          }
          return true;
        })
        .toList(growable: false);

    final browseMatches = catalog
        .where((item) {
          if (!_matchesCategory(item, item.name)) return false;
          final haystack = [
            item.author,
            item.description,
            ...item.tags,
          ].join(' ');
          return _matchesQuery(query, item.name, haystack);
        })
        .toList(growable: false);

    final showInstalled = hasQuery
        ? installedMatches.isNotEmpty
        : tab == _AddonTab.installed || tab == _AddonTab.updates;
    final showBrowse = hasQuery
        ? browseMatches.isNotEmpty
        : tab == _AddonTab.browse;

    final updateCount = provider?.addonUpdateCount ?? 0;
    final installedCount = plugins.length;
    final isBusy =
        _busyAddonId != null || (provider?.isUpdatingAddons ?? false);

    final slivers = <Widget>[
      SliverToBoxAdapter(
        child: _buildHeader(
          context,
          provider,
          updateCount: updateCount,
          isBusy: isBusy,
        ),
      ),
      SliverToBoxAdapter(child: _buildSearchField(context)),
      SliverToBoxAdapter(
        child: _buildChoiceRow(
          context,
          autofocusSelected: true,
          chips: [
            _chip(
              context,
              label: 'Installed ($installedCount)',
              selected: tab == _AddonTab.installed && !hasQuery,
              onTap: () => setState(() => _tab = _AddonTab.installed),
            ),
            _chip(
              context,
              label: 'Browse (${catalog.length})',
              selected: tab == _AddonTab.browse && !hasQuery,
              onTap: () => setState(() => _tab = _AddonTab.browse),
            ),
            _chip(
              context,
              label: updateCount > 0 ? 'Updates ($updateCount)' : 'Updates',
              selected: tab == _AddonTab.updates && !hasQuery,
              onTap: () => setState(() => _tab = _AddonTab.updates),
            ),
          ],
        ),
      ),
      SliverToBoxAdapter(
        child: _buildChoiceRow(
          context,
          autofocusSelected: false,
          chips: [
            for (final category in _AddonCategory.values)
              _chip(
                context,
                label: _categoryLabel(category),
                selected: _category == category,
                onTap: () => setState(() => _category = category),
              ),
          ],
        ),
      ),
      const SliverToBoxAdapter(child: SizedBox(height: 6)),
    ];

    if (provider == null) {
      slivers.add(
        SliverToBoxAdapter(
          child: _emptyState(
            context,
            icon: Icons.extension_off_rounded,
            title: 'Add-ons are unavailable',
            body: 'The add-on service could not be loaded.',
          ),
        ),
      );
    } else if (showInstalled) {
      slivers.add(
        SliverToBoxAdapter(
          child: _sectionHeader(
            context,
            title: tab == _AddonTab.updates && !hasQuery
                ? 'ADD-ON UPDATES ($updateCount)'
                : 'INSTALLED ADD-ONS ($installedCount)',
            trailing: _buildInstalledActions(
              context,
              provider,
              installedMatches,
              updateCount: updateCount,
            ),
          ),
        ),
      );
      if (installedMatches.isEmpty) {
        slivers.add(
          SliverToBoxAdapter(
            child: _emptyState(
              context,
              icon: tab == _AddonTab.updates
                  ? Icons.check_circle_outline_rounded
                  : Icons.extension_off_rounded,
              title: tab == _AddonTab.updates
                  ? 'All add-ons are up to date'
                  : (hasQuery
                        ? 'No installed add-ons match'
                        : 'No add-ons installed'),
              body: tab == _AddonTab.updates
                  ? 'Checked against the latest manifests for every installed extension.'
                  : 'Switch to Browse to install a community add-on, or add one by URL.',
            ),
          ),
        );
      } else {
        slivers.add(
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final plugin = installedMatches[index];
                final entry = _catalogEntryFor(plugin, catalog);
                return Padding(
                  padding: EdgeInsets.only(
                    bottom: index == installedMatches.length - 1 ? 0 : 10,
                  ),
                  child: _InstalledAddonCard(
                    key: ValueKey('installed_addon_${plugin.id}'),
                    plugin: plugin,
                    provider: provider,
                    health: provider.healthFor(plugin.id),
                    report: provider.reportFor(plugin.id),
                    verified: entry?.tags.contains('Verified') ?? false,
                    updateVersion: provider.latestVersionFor(plugin),
                    hasUpdate: provider.hasUpdateFor(plugin.id),
                    busy: isBusy,
                    onToggle: (value) => _togglePlugin(plugin, value),
                    onSetDefault: () => _setDefault(
                      plugin,
                      plugin.id == provider.defaultProviderId,
                    ),
                    onUpdate: () => _updateAddon(plugin),
                    onTest: () => ProviderTestDialog.show(
                      context,
                      providerId: plugin.id,
                      providerName: plugin.name,
                    ),
                    onRemove: () => _removePlugin(plugin),
                  ),
                );
              }, childCount: installedMatches.length),
            ),
          ),
        );
        slivers.add(const SliverToBoxAdapter(child: SizedBox(height: 22)));
      }
    }

    if (showBrowse) {
      slivers.add(
        SliverToBoxAdapter(
          child: _sectionHeader(
            context,
            title: 'COMMUNITY ADD-ONS (${browseMatches.length})',
            trailing: provider == null
                ? null
                : _AddonActionButton(
                    label: _isRefreshingCatalog ? 'Refreshingâ€¦' : 'Refresh',
                    icon: Icons.refresh_rounded,
                    busy: _isRefreshingCatalog,
                    onTap: _refreshCatalog,
                  ),
          ),
        ),
      );
      if (browseMatches.isEmpty) {
        slivers.add(
          SliverToBoxAdapter(
            child: _emptyState(
              context,
              icon: Icons.search_off_rounded,
              title: 'No add-ons match your filters',
              body: 'Try a different search or clear the category filter.',
            ),
          ),
        );
      } else {
        slivers.add(
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final item = browseMatches[index];
                return Padding(
                  padding: EdgeInsets.only(
                    bottom: index == browseMatches.length - 1 ? 0 : 10,
                  ),
                  child: _buildCommunityPluginRow(context, item, provider),
                );
              }, childCount: browseMatches.length),
            ),
          ),
        );
      }
    }

    if (!showInstalled && !showBrowse && hasQuery) {
      slivers.add(
        SliverToBoxAdapter(
          child: _emptyState(
            context,
            icon: Icons.search_off_rounded,
            title: 'No add-ons match "$query"',
            body: 'Try a different name, author or tag.',
          ),
        ),
      );
    }

    final background =
        widget.tokensBackground ?? Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      children: [
        CustomScrollView(
          primary: false,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            ...slivers,
            SliverToBoxAdapter(child: SizedBox(height: widget.bottomPadding)),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 28,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [background, background.withValues(alpha: 0)],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _categoryLabel(_AddonCategory category) {
    switch (category) {
      case _AddonCategory.all:
        return 'All types';
      case _AddonCategory.movies:
        return 'Movies';
      case _AddonCategory.tv:
        return 'TV';
      case _AddonCategory.anime:
        return 'Anime';
      case _AddonCategory.torrents:
        return 'Torrents';
      case _AddonCategory.subtitles:
        return 'Subtitles';
      case _AddonCategory.metadata:
        return 'Metadata';
      case _AddonCategory.web:
        return 'Web Player';
    }
  }

  Widget _buildHeader(
    BuildContext context,
    PluginProvider? provider, {
    required int updateCount,
    required bool isBusy,
  }) {
    final tokens = context.tokens;
    final checking = provider?.isCheckingAddonUpdates ?? false;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.horizontalPadding,
        8,
        widget.horizontalPadding,
        4,
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Manage video extensions',
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          _AddonActionButton(
            label: 'Add by URL',
            icon: Icons.add_rounded,
            primary: true,
            onTap: isBusy ? null : _showInstallByUrlDialog,
          ),
          _AddonActionButton(
            label: checking ? 'Checkingâ€¦' : 'Check updates',
            icon: Icons.system_update_rounded,
            busy: checking,
            onTap: isBusy || checking ? null : _checkForUpdates,
          ),
          if (updateCount > 0)
            _AddonActionButton(
              label: 'Update all ($updateCount)',
              icon: Icons.download_rounded,
              primary: true,
              busy: isBusy,
              onTap: isBusy ? null : _updateAllAddons,
            ),
        ],
      ),
    );
  }

  Widget _buildInstalledActions(
    BuildContext context,
    PluginProvider provider,
    List<ExalerePluginConfig> installedMatches, {
    required int updateCount,
  }) {
    final tokens = context.tokens;
    final isBusy = provider.isUpdatingAddons || _busyAddonId != null;
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 8,
      runSpacing: 6,
      children: [
        if (updateCount > 0)
          _AddonActionButton(
            label: 'Update all',
            icon: Icons.download_rounded,
            primary: true,
            busy: isBusy,
            onTap: isBusy ? null : _updateAllAddons,
          ),
        if (installedMatches.isNotEmpty)
          _AddonActionButton(
            label: 'Test all',
            icon: Icons.health_and_safety_outlined,
            onTap: () => ProviderBulkTestDialog.show(
              context,
              providers: bulkTestPlugins(installedMatches, createPlugin),
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: tokens.getShapeDecoration(
            color: tokens.surfaceCard,
            radius: tokens.cardRadius * 0.35,
            side: BorderSide(
              color: tokens.borderSubtle,
              width: AppStroke.border,
            ),
          ),
          child: Text(
            '${installedMatches.length} installed',
            style: TextStyle(color: tokens.textSecondary, fontSize: 11),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchField(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final fieldRadius = tokens.borderRadiusSm;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.horizontalPadding,
        4,
        widget.horizontalPadding,
        8,
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (_) => setState(() {}),
        textInputAction: TextInputAction.search,
        style: TextStyle(color: tokens.textPrimary, fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          hintText: 'Search add-ons by name, tag or author',
          hintStyle: TextStyle(color: tokens.textMuted, fontSize: 13),
          prefixIcon: Icon(
            Icons.search_rounded,
            color: tokens.textSecondary,
            size: 20,
          ),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : TvFocusable(
                  shape: tokens.shapePill,
                  onTap: () {
                    _searchController.clear();
                    setState(() {});
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Icon(
                      Icons.close_rounded,
                      color: tokens.textSecondary,
                      size: 18,
                    ),
                  ),
                ),
          filled: true,
          fillColor: tokens.surfaceCard,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 12,
          ),
          border: OutlineInputBorder(
            borderRadius: fieldRadius,
            borderSide: BorderSide(
              color: tokens.borderSubtle,
              width: AppStroke.border,
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: fieldRadius,
            borderSide: BorderSide(
              color: tokens.borderSubtle,
              width: AppStroke.border,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: fieldRadius,
            borderSide: BorderSide(
              color: theme.colorScheme.primary,
              width: AppStroke.focus,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildChoiceRow(
    BuildContext context, {
    required bool autofocusSelected,
    required List<Widget> chips,
  }) {
    return SizedBox(
      height: 46,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        cacheExtent: 350.0,
        padding: EdgeInsets.symmetric(
          horizontal: widget.horizontalPadding + 2,
          vertical: 5,
        ),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) =>
            (chips[index] as _AddonChip).withAutofocus(autofocusSelected),
      ),
    );
  }

  Widget _chip(
    BuildContext context, {
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    return _AddonChip(
      label: label,
      selected: selected,
      onTap: onTap,
      tokens: tokens,
      theme: theme,
    );
  }

  Widget _sectionHeader(
    BuildContext context, {
    required String title,
    Widget? trailing,
  }) {
    final tokens = context.tokens;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        widget.horizontalPadding,
        14,
        widget.horizontalPadding,
        10,
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Text(
            title,
            style: TextStyle(
              color: tokens.textSecondary,
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _emptyState(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String body,
  }) {
    final tokens = context.tokens;
    return Container(
      margin: EdgeInsets.symmetric(horizontal: widget.horizontalPadding),
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
      decoration: tokens.getShapeDecoration(
        color: tokens.surfaceCard.withValues(alpha: 0.5),
        radius: tokens.cardRadius,
        side: BorderSide(color: tokens.borderSubtle, width: AppStroke.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: tokens.textMuted, size: 34),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: tokens.textPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(color: tokens.textMuted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildCommunityPluginRow(
    BuildContext context,
    CommunityPluginItem item,
    PluginProvider? provider,
  ) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final isInstalled =
        provider?.isPluginInstalled(item.id, item.manifestUrl) ?? false;
    final isInstalling = _busyAddonId == item.id;
    final hasUpdate = isInstalled && (provider?.hasUpdateFor(item.id) ?? false);
    final tags = item.tags.take(3).join(' Â· ');
    final subtitle = tags.isEmpty
        ? 'by ${item.author}'
        : 'by ${item.author} Â· $tags';
    final version = item.version;

    Widget trailing;
    if (isInstalling) {
      trailing = SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: theme.colorScheme.primary,
        ),
      );
    } else if (hasUpdate) {
      trailing = _pillLabel(
        context,
        'Update',
        color: theme.colorScheme.primary,
        icon: Icons.download_rounded,
        filled: true,
      );
    } else if (isInstalled) {
      trailing = _pillLabel(
        context,
        'Installed',
        color: tokens.liveColor,
        icon: Icons.check_circle_rounded,
      );
    } else {
      trailing = _pillLabel(
        context,
        'Install',
        color: theme.colorScheme.primary,
        icon: Icons.add_rounded,
        filled: true,
      );
    }

    return PluginRow(
      name: item.name,
      iconUrl: item.icon,
      iconAsset:
          PluginIconAssets.assetFor(item.id) ??
          PluginIconAssets.assetForName(item.name),
      subtitle: subtitle,
      meta: [
        if (version != null && version.isNotEmpty)
          _pillLabel(context, 'v$version', color: tokens.textSecondary),
      ],
      trailing: trailing,
      autofocus: false,
      onTap: () {
        if (isInstalled) {
          if (hasUpdate) {
            final plugin = provider?.plugins
                .where((p) => p.id == item.id)
                .firstOrNull;
            if (plugin != null) _updateAddon(plugin);
          } else {
            _snack('${item.name} is already installed');
          }
        } else if (!isInstalling && _busyAddonId == null) {
          _installCommunityPlugin(item);
        }
      },
    );
  }

  Widget _pillLabel(
    BuildContext context,
    String label, {
    required Color color,
    IconData? icon,
    bool filled = false,
  }) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: tokens.getShapeDecoration(
        color: filled ? color : color.withValues(alpha: 0.14),
        radius: tokens.cardRadius * 0.4,
        side: BorderSide(
          color: filled ? color : color.withValues(alpha: 0.4),
          width: AppStroke.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 13,
              color: filled ? Theme.of(context).colorScheme.onPrimary : color,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              color: filled ? Theme.of(context).colorScheme.onPrimary : color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _InstalledAddonCard extends StatelessWidget {
  const _InstalledAddonCard({
    super.key,
    required this.plugin,
    required this.provider,
    required this.health,
    required this.report,
    required this.verified,
    required this.hasUpdate,
    required this.updateVersion,
    required this.busy,
    required this.onToggle,
    required this.onSetDefault,
    required this.onUpdate,
    required this.onTest,
    required this.onRemove,
  });

  final ExalerePluginConfig plugin;
  final PluginProvider provider;
  final ProviderHealth health;
  final ProviderTestReport? report;
  final bool verified;
  final bool hasUpdate;
  final String? updateVersion;
  final bool busy;
  final ValueChanged<bool> onToggle;
  final VoidCallback onSetDefault;
  final VoidCallback onUpdate;
  final VoidCallback onTest;
  final VoidCallback onRemove;

  bool get _isDefault => plugin.id == provider.defaultProviderId;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final version = plugin.manifest?.version;
    final isEnabled = plugin.isEnabled;
    final healthLabel = PluginHealth.isBadgeWorthy(health)
        ? PluginHealth.shortLabel(health, report)
        : null;
    final healthColor = health == ProviderHealth.working
        ? tokens.liveColor
        : health == ProviderHealth.failed
        ? tokens.errorColor
        : tokens.textSecondary;

    return Container(
      padding: const EdgeInsets.fromLTRB(0, 0, 0, 10),
      decoration: tokens.getShapeDecoration(
        color: tokens.surfaceCard.withValues(alpha: 0.35),
        radius: tokens.cardRadius * 0.75,
        side: BorderSide(
          color: _isDefault
              ? theme.colorScheme.primary.withValues(alpha: 0.5)
              : tokens.borderSubtle,
          width: AppStroke.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PluginRow(
            name: plugin.name,
            iconUrl: plugin.manifest?.icon,
            iconAsset: PluginIconAssets.assetFor(plugin.id),
            subtitle: plugin.baseUrl,
            dimmed: !isEnabled,
            meta: [
              if (version != null && version.isNotEmpty)
                _InlineTag(label: 'v$version', color: tokens.textSecondary),
              if (_isDefault)
                _InlineTag(
                  label: 'Default',
                  color: theme.colorScheme.primary,
                  icon: Icons.star_rounded,
                ),
            ],
            trailing: AppToggle(
              value: isEnabled,
              onChanged: busy ? null : onToggle,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (verified)
                  _InlineTag(
                    label: 'Verified',
                    color: tokens.liveColor,
                    icon: Icons.verified_rounded,
                  ),
                if (healthLabel != null)
                  _InlineTag(label: healthLabel, color: healthColor),
                if (hasUpdate)
                  _AddonActionButton(
                    label: updateVersion != null
                        ? 'Update to v$updateVersion'
                        : 'Update',
                    icon: Icons.download_rounded,
                    primary: true,
                    busy: busy,
                    onTap: busy ? null : onUpdate,
                  ),
                _AddonActionButton(
                  label: _isDefault ? 'Default' : 'Set default',
                  icon: _isDefault
                      ? Icons.star_rounded
                      : Icons.star_outline_rounded,
                  onTap: onSetDefault,
                ),
                _AddonActionButton(
                  label: 'Test',
                  icon: Icons.science_outlined,
                  onTap: onTest,
                ),
                _AddonActionButton(
                  label: 'Remove',
                  icon: Icons.delete_outline_rounded,
                  danger: true,
                  onTap: onRemove,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineTag extends StatelessWidget {
  const _InlineTag({required this.label, required this.color, this.icon});

  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: tokens.getShapeDecoration(
        color: color.withValues(alpha: 0.14),
        radius: tokens.cardRadius * 0.3,
        side: BorderSide(
          color: color.withValues(alpha: 0.4),
          width: AppStroke.border,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 10, color: color),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _AddonActionButton extends StatelessWidget {
  const _AddonActionButton({
    required this.label,
    required this.icon,
    this.onTap,
    this.primary = false,
    this.danger = false,
    this.busy = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final tokens = context.tokens;
    final theme = Theme.of(context);
    final foreground = primary
        ? theme.colorScheme.onPrimary
        : danger
        ? tokens.errorColor
        : tokens.textPrimary;
    final background = primary
        ? theme.colorScheme.primary
        : danger
        ? tokens.errorColor.withValues(alpha: 0.12)
        : tokens.surfaceElevated;
    final border = primary
        ? theme.colorScheme.primary
        : danger
        ? tokens.errorColor.withValues(alpha: 0.45)
        : tokens.borderSubtle;

    return TvFocusable(
      scaleFactor: 1.04,
      shape: tokens.shapeSm,
      onTap: busy ? null : onTap,
      child: Opacity(
        opacity: onTap == null && !busy ? 0.5 : 1,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: tokens.getShapeDecoration(
            color: background,
            radius: tokens.cardRadius * 0.45,
            side: BorderSide(color: border, width: AppStroke.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (busy)
                SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: foreground,
                  ),
                )
              else
                Icon(icon, size: 15, color: foreground),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddonChip extends StatelessWidget {
  const _AddonChip({
    required this.label,
    required this.selected,
    required this.onTap,
    required this.tokens,
    required this.theme,
    this.autofocus = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final AppDesignTokens tokens;
  final ThemeData theme;
  final bool autofocus;

  _AddonChip withAutofocus(bool enabled) => _AddonChip(
    label: label,
    selected: selected,
    onTap: onTap,
    tokens: tokens,
    theme: theme,
    autofocus: enabled && selected,
  );

  @override
  Widget build(BuildContext context) {
    return TvFocusable(
      autofocus: autofocus,
      scaleFactor: 1.04,
      shape: tokens.shapePill,
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        alignment: Alignment.center,
        decoration: tokens.getShapeDecoration(
          color: selected
              ? theme.colorScheme.primary.withValues(alpha: 0.18)
              : tokens.surfaceElevated.withValues(alpha: 0.5),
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
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
