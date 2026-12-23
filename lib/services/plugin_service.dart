import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/exalere_plugin.dart';
import 'verified_providers.dart';
import 'scrapers/vega_web_providers.g.dart';
import '../plugins/plugins.dart';
import 'provider_registry.dart';

/// Central service for installing, persisting, validating, and registering
/// Exalere Plugin Protocol compliant plugins in Exalere.
class PluginService {
  static final PluginService _instance = PluginService._internal();
  factory PluginService() => _instance;
  PluginService._internal();

  static const String _storageKey = 'exalere_installed_plugins_v1';
  static const String _legacyStorageKey = 'exalere_installed_addons_v1';

  /// Marks that the first-launch defaults have been installed. Persisted
  /// separately from the plugin list so removing a seeded plugin is permanent.
  static const String _seedMarkerKey = 'exalere_plugins_seeded_v1';

  /// Version of the in-app engine manifests. Bump alongside an app release so
  /// installed built-in add-ons are hydrated to the current manifest on launch.
  static const String builtInEngineVersion = '2.0.5';
  http.Client _client = http.Client();

  @visibleForTesting
  set client(http.Client customClient) => _client = customClient;

  /// Normalize a user-entered Plugin URL.
  /// Handles trailing slashes, /manifest.json suffix, and optional scheme prefixes.
  static String normalizeUrl(String input) {
    var url = input.trim();
    if (url.startsWith('exalere://')) {
      url = 'https://${url.substring('exalere://'.length)}';
    }
    if (url.startsWith('stremio://')) {
      url = 'https://${url.substring('stremio://'.length)}';
    }
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    if (url.endsWith('/manifest.json')) {
      url = url.substring(0, url.length - '/manifest.json'.length);
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  /// Compares two add-on versions numerically (`1.0.10` is newer than `1.0.2`).
  ///
  /// Manifests use simple dotted versions, sometimes with a leading `v`, a
  /// pre-release suffix or build metadata. Missing segments count as zero, and a
  /// non-numeric segment only contributes its leading digits, so a malformed
  /// remote version can never make an add-on look permanently updatable.
  static int compareVersions(String a, String b) {
    List<int> parts(String raw) {
      var value = raw.trim();
      if (value.startsWith('v') || value.startsWith('V')) {
        value = value.substring(1);
      }
      value = value.split('+').first.split('-').first;
      return value
          .split('.')
          .map((part) {
            final match = RegExp(r'^\d+').firstMatch(part.trim());
            return match == null ? 0 : int.tryParse(match.group(0)!) ?? 0;
          })
          .toList(growable: false);
    }

    final left = parts(a);
    final right = parts(b);
    final length = left.length > right.length ? left.length : right.length;
    for (var i = 0; i < length; i++) {
      final l = i < left.length ? left[i] : 0;
      final r = i < right.length ? right[i] : 0;
      if (l != r) return l.compareTo(r);
    }
    return 0;
  }

  /// Whether [candidate] is a newer version than [installed].
  static bool isNewerVersion(String candidate, String? installed) {
    if (candidate.trim().isEmpty) return false;
    if (installed == null || installed.trim().isEmpty) return true;
    return compareVersions(candidate, installed) > 0;
  }

  /// Manifests for engines that ship inside the app instead of being hosted
  /// remotely. Their catalog entries use a private scheme (e.g.
  /// `circleftp://engine`) so no network manifest fetch is possible or needed.
  static const Map<String, ExalerePluginManifest> builtInEngineManifests = {
    'moviebox': ExalerePluginManifest(
      id: 'moviebox',
      name: 'MovieBox',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/moviebox/icon.png',
      description:
          'Catalogue, search and play-info through the MovieBox visitor API. '
          'Hosts, keys and app identity sync from the upstream client this '
          'project is built on, so a rotated host does not strand the add-on.',
      resources: ['stream', 'catalog'],
      types: ['movie', 'series'],
      idPrefixes: ['moviebox'],
    ),

    // Seeded on first launch. Metadata only: it powers discovery, ratings and
    // artwork, and deliberately exposes no stream resource, so having it
    // installed never makes the app claim a title is playable.
    'tmdb': ExalerePluginManifest(
      id: 'tmdb',
      name: 'TMDB (The Movie Database)',
      version: builtInEngineVersion,
      description:
          'Metadata catalogue: trending, popular and genre discovery with '
          'ratings and artwork. Never resolves a stream.',
      resources: ['catalog'],
      types: ['movie', 'series'],
      idPrefixes: ['tt'],
    ),
    'circleftp': ExalerePluginManifest(
      id: 'circleftp',
      name: 'CircleFTP (BDIX)',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/circleftp/icon.png',
      description:
          'High-speed local streaming on the Bangladesh Internet Exchange.',
      resources: ['stream', 'meta'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'circleftp'],
    ),
    'moviesdrive': ExalerePluginManifest(
      id: 'moviesdrive',
      name: 'MoviesDrive',
      version: builtInEngineVersion,
      icon:
          'https://abhishekrazy.github.io/Exalere/plugins/moviesdrive/icon.png',
      description:
          'Native scraper for MoviesDrive. Searches its JSON index and resolves '
          'HubCloud, PixelDrain and CDN sources.',
      resources: ['stream', 'meta'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'moviesdrive'],
    ),
    'uhdmovies': ExalerePluginManifest(
      id: 'uhdmovies',
      name: 'UHDMovies',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/uhdmovies/icon.png',
      description:
          'Native scraper for UHDMovies. Resolves HubCloud, PixelDrain and CDN '
          'sources; shortlink-gated links are skipped rather than faked.',
      resources: ['stream', 'meta'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'uhdmovies'],
    ),
    'moviesmod': ExalerePluginManifest(
      id: 'moviesmod',
      name: 'MoviesMod',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/moviesmod/icon.png',
      description:
          'Native scraper for MoviesMod. Resolves HubCloud, PixelDrain and CDN '
          'sources; shortlink-gated links are skipped rather than faked.',
      resources: ['stream', 'meta'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'moviesmod'],
    ),
    'hdhub4u': ExalerePluginManifest(
      id: 'hdhub4u',
      name: 'HDHub4u',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/hdhub4u/icon.png',
      description:
          'Native scraper for HDHub4u. Resolves HubCloud, PixelDrain and CDN '
          'sources; the domain is refreshed automatically when the site moves.',
      resources: ['stream', 'meta'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'hdhub4u'],
    ),
    'movies4u': ExalerePluginManifest(
      id: 'movies4u',
      name: 'Movies4U',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/movies4u/icon.png',
      description:
          'Native scraper for Movies4U. Follows the release gateway page to its '
          'mirror list, then resolves HubCloud, FastDL and CDN sources.',
      resources: ['stream', 'meta'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'movies4u'],
    ),
    'rogmovies': ExalerePluginManifest(
      id: 'rogmovies',
      name: 'RogMovies',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/rogmovies/icon.png',
      description:
          'Native scraper for RogMovies. Reads its JSON search index, follows '
          'the Nexdrive mirror page and resolves the V-Cloud CDN source.',
      resources: ['stream', 'meta'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'rogmovies'],
    ),
    'zeefliz': ExalerePluginManifest(
      id: 'zeefliz',
      name: 'ZeeFliz',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/zeefliz/icon.png',
      description:
          'Native scraper for ZeeFliz (ported from Vega). Resolves HubCloud, FastDL and CDN sources; shortlink-gated links are skipped.',
      resources: ['stream'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'zeefliz'],
    ),
    'torrentio': ExalerePluginManifest(
      id: 'torrentio',
      name: 'Torrentio',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/torrentio/icon.png',
      description:
          'Public torrent index for movies and shows (Stremio add-on API). Returns magnet links played through the built-in torrent engine.',
      resources: ['stream'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'torrentio'],
    ),
    'kisskh': ExalerePluginManifest(
      id: 'kisskh',
      name: 'KissKh',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/kisskh/icon.png',
      description:
          'Asian dramas and movies via the KissKh public API. The player key is derived in-app (AES-128-CBC), so streams resolve without a gate.',
      resources: ['stream', 'meta'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'kisskh'],
    ),
    'kickassanime': ExalerePluginManifest(
      id: 'kickassanime',
      name: 'KickAssAnime',
      version: builtInEngineVersion,
      icon:
          'https://abhishekrazy.github.io/Exalere/plugins/kickassanime/icon.png',
      description:
          'Anime catalogue and HLS player via the open KickAssAnime API. Trending, search, episode lists and server manifests are resolved in-app.',
      resources: ['stream', 'meta'],
      types: ['series'],
      idPrefixes: ['kickassanime'],
    ),
    'animestream': ExalerePluginManifest(
      id: 'animestream',
      name: 'AnimeStream',
      version: builtInEngineVersion,
      icon:
          'https://abhishekrazy.github.io/Exalere/plugins/animestream/icon.png',
      description:
          'Anime catalogue and HLS playback from the AnimeStream public API: trending rows, search, seasons/episodes and signed playlists.',
      resources: ['stream', 'meta'],
      types: ['series'],
      idPrefixes: ['animestream'],
    ),
    'animesalt': ExalerePluginManifest(
      id: 'animesalt',
      name: 'AnimeSalt',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/animesalt/icon.png',
      description:
          'Hindi-dubbed anime from AnimeSalt. Series and episode pages are scraped, and its Zypter player resolves to a signed HLS playlist.',
      resources: ['stream', 'meta'],
      types: ['series'],
      idPrefixes: ['animesalt'],
    ),
    'animeworld': ExalerePluginManifest(
      id: 'animeworld',
      name: 'AnimeWorld',
      version: builtInEngineVersion,
      icon:
          'https://abhishekrazy.github.io/Exalere/plugins/animeworld/icon.png',
      description:
          'AnimeWorld catalogue and episodes (WordPress season AJAX) with its Zypter player resolved to a signed HLS playlist.',
      resources: ['stream', 'meta'],
      types: ['series', 'movie'],
      idPrefixes: ['animeworld'],
    ),
    'animesub': ExalerePluginManifest(
      id: 'animesub',
      name: 'AnimeSub+',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/animesub/icon.png',
      description:
          'AnimeSub+ torrent add-on. Its Stremio manifest needs configuration, so the engine posts the instance config form once (P2P + every source) and resolves IMDb ids to magnets through the returned token.',
      resources: ['stream'],
      types: ['series', 'movie'],
      idPrefixes: ['tt'],
    ),
    'castle': ExalerePluginManifest(
      id: 'castle',
      name: 'Castle TV',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/castle/icon.png',
      description:
          'Film and series catalogue from the Castle TV backend. Every response is AES-128-CBC; the engine derives the key from the API security key and resolves play URLs to HLS.',
      resources: ['stream', 'meta'],
      types: ['movie', 'series'],
      idPrefixes: ['castle'],
    ),
    'anikoto': ExalerePluginManifest(
      id: 'anikoto',
      name: 'Anikoto',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/anikoto/icon.png',
      description:
          'Anikoto anime: RC4-guarded episode lists, server hops and a MegaPlay AES-256-CBC payload that decrypts to the HLS master playlist.',
      resources: ['stream', 'meta'],
      types: ['series'],
      idPrefixes: ['anikoto'],
    ),
    'autoembed': ExalerePluginManifest(
      id: 'autoembed',
      name: 'AutoEmbed',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/autoembed/icon.png',
      description:
          'Cinemeta catalogue with Movy playback: TMDb ids resolve to HLS playlists through a seed-derived keystream, so no browser is involved.',
      resources: ['stream', 'meta'],
      types: ['movie', 'series'],
      idPrefixes: ['tt'],
    ),
    'gokuhd': ExalerePluginManifest(
      id: 'gokuhd',
      name: 'GokuHD',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/gokuhd/icon.png',
      description:
          'Hindi-dubbed movies and series from GokuHD. Listing pages are scraped and each post resolves through its nexdrive mirrors to a playable CDN file.',
      resources: ['stream'],
      types: ['movie', 'series'],
      idPrefixes: ['gokuhd'],
    ),
    'vegamovies': ExalerePluginManifest(
      id: 'vegamovies',
      name: 'VegaMovies',
      version: builtInEngineVersion,
      icon:
          'https://abhishekrazy.github.io/Exalere/plugins/vegamovies/icon.png',
      description:
          'Hindi-dubbed movies and series from VegaMovies. Catalogue and search '
          'come from its WordPress REST API, and every post resolves through '
          'nexdrive mirrors to a playable link.',
      resources: ['stream'],
      types: ['movie', 'series'],
      idPrefixes: ['vegamovies'],
    ),
    'fourkhdhub': ExalerePluginManifest(
      id: 'fourkhdhub',
      name: '4KHDHub',
      version: builtInEngineVersion,
      icon:
          'https://abhishekrazy.github.io/Exalere/plugins/fourkhdhub/icon.png',
      description:
          'Hindi-dubbed movies and series from 4KHDHub. Search finds the post, metadata comes from the page itself, and every release resolves to a direct file through the HubCloud tail.',
      resources: ['stream'],
      types: ['movie', 'series'],
      idPrefixes: ['fourkhdhub'],
    ),
    'extraflix': ExalerePluginManifest(
      id: 'extraflix',
      name: 'ExtraFlix',
      version: builtInEngineVersion,
      icon: 'https://abhishekrazy.github.io/Exalere/plugins/extraflix/icon.png',
      description:
          'Hindi-dubbed movies and series from ExtraFlix. The listing is scraped from its blog archive and every post resolves through its LinkHub mirrors to a signed CDN file.',
      resources: ['stream'],
      types: ['movie', 'series'],
      idPrefixes: ['extraflix'],
    ),
    'internetarchive': ExalerePluginManifest(
      id: 'internetarchive',
      name: 'Internet Archive',
      version: builtInEngineVersion,
      icon:
          'https://abhishekrazy.github.io/Exalere/plugins/internetarchive/icon.png',
      description:
          'Public-domain and Creative Commons movies from archive.org. Open advanced-search API, item metadata, and direct MP4 files — no gate to solve.',
      resources: ['stream'],
      types: ['movie'],
      idPrefixes: ['tt', 'internetarchive'],
    ),
    'multimovies': ExalerePluginManifest(
      id: 'multimovies',
      name: 'MultiMovies',
      version: builtInEngineVersion,
      icon:
          'https://abhishekrazy.github.io/Exalere/plugins/multimovies/icon.png',
      description:
          'Native scraper for MultiMovies (ported from Vega). Browses trending rows and resolves its Cineverse/Modiplay players to HLS playlists.',
      resources: ['stream'],
      types: ['movie', 'series'],
      idPrefixes: ['tt', 'multimovies'],
    ),
  };

  /// Returns the built-in engine manifest addressed by [inputUrl], or `null`
  /// when the URL points at a remote plugin.
  static ExalerePluginManifest? builtInEngineFor(String inputUrl) {
    final raw = inputUrl.trim().toLowerCase();
    // Match any built-in engine by its private scheme, so adding one to the map
    // above is enough to make it installable.
    for (final entry in builtInEngineManifests.entries) {
      if (raw.startsWith('${entry.key}://')) return entry.value;
    }
    for (final provider in VegaWebProviderData.all) {
      if (raw.startsWith('${provider.id}://')) {
        return ExalerePluginManifest(
          id: provider.id,
          name: provider.displayName,
          version: provider.version,
          icon: provider.iconUrl,
          description: provider.description,
          resources: const ['stream', 'catalog'],
          types: const ['movie', 'series'],
          idPrefixes: [provider.id],
        );
      }
    }
    return null;
  }

  /// Whether a remote catalog addon can list titles but never resolve a stream.
  ///
  /// Such addons are still worth installing for their catalogs, but they must
  /// never be treated as proof that a title is watchable.
  static bool isMetadataOnlyManifest(ExalerePluginManifest manifest) =>
      !manifest.supportsStreams && manifest.hasCatalogs;

  /// Fetch and validate the manifest of a Plugin from its base URL.
  Future<ExalerePluginManifest> fetchManifest(String inputUrl) async {
    final builtIn = builtInEngineFor(inputUrl);
    if (builtIn != null) return builtIn;

    final baseUrl = normalizeUrl(inputUrl);
    final manifestUri = Uri.parse('$baseUrl/manifest.json');

    debugPrint('[PluginService] Fetching manifest from: $manifestUri');
    final response = await _client
        .get(
          manifestUri,
          headers: {
            'Accept': 'application/json',
            'User-Agent': 'Exalere/1.0 (Plugin-Client)',
          },
        )
        .timeout(const Duration(seconds: 8));

    if (response.statusCode != 200) {
      throw Exception(
        'Server returned HTTP ${response.statusCode}. Please verify the Plugin URL.',
      );
    }

    final data =
        json.decode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    final manifest = ExalerePluginManifest.fromJson(data);

    if (manifest.id.isEmpty) {
      throw Exception('Invalid Plugin manifest: missing required "id" field.');
    }

    return manifest;
  }

  /// Latest manifest for an installed add-on.
  ///
  /// Built-in engines ship with the app, so their current manifest is already
  /// in memory; remote add-ons are asked for their manifest again so a newly
  /// published version can replace the cached one.
  Future<ExalerePluginManifest> fetchLatestManifestFor(
    ExalerePluginConfig config,
  ) async {
    final builtIn = builtInEngineFor(config.baseUrl);
    if (builtIn != null) return builtIn;
    return fetchManifest(config.baseUrl);
  }

  /// Load all persisted plugins from [SharedPreferences] and register enabled ones
  /// into [ProviderRegistry].
  Future<List<ExalerePluginConfig>> loadInstalledPlugins() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      var raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) {
        // Fallback to check legacy key
        raw = prefs.getString(_legacyStorageKey);
      }

      List<ExalerePluginConfig> configs = [];
      if (raw != null && raw.isNotEmpty) {
        final list = json.decode(raw) as List<dynamic>;
        configs = list
            .map(
              (item) =>
                  ExalerePluginConfig.fromJson(item as Map<String, dynamic>),
            )
            .toList();
      }
      // Seed the metadata plugin on a first launch so the app can show a
      // catalogue out of the box, then honour the user's list exactly. Seeding
      // is one-shot: an explicitly uninstalled TMDB must not come back.
      configs = await _seedDefaultPlugins(configs);

      // Built-in engines are part of this build. Hydrate their stored manifest
      // from the current build so an upgraded app uses the latest provider
      // metadata and capabilities without requiring a reinstall.
      var hydrated = false;
      configs = configs.map((config) {
        final builtIn = builtInEngineFor(config.baseUrl);
        if (builtIn == null) return config;
        final stored = config.manifest;
        final sameManifest =
            stored != null &&
            json.encode(stored.toJson()) == json.encode(builtIn.toJson());
        if (sameManifest) return config;
        hydrated = true;
        return config.copyWith(name: builtIn.name, manifest: builtIn);
      }).toList();
      if (hydrated) await _savePlugins(configs);

      // Sync ProviderRegistry to match exactly what is installed & enabled.
      // First, clear any previously registered providers so toggled/uninstalled
      // plugins don't linger across hot restarts or re-initializations.
      ProviderRegistry().clearAll();
      for (final config in configs) {
        if (config.isEnabled) {
          ProviderRegistry().registerProvider(createPlugin(config));
        }
      }

      debugPrint(
        '[PluginService] Loaded ${configs.length} installed plugin(s).',
      );
      return configs;
    } catch (e) {
      debugPrint('[PluginService] Error loading installed plugins: $e');
      return [];
    }
  }

  /// Install a new Plugin by URL.
  /// Fetches the manifest, verifies compatibility, persists to storage,
  /// and registers it into [ProviderRegistry].
  Future<ExalerePluginConfig> installPlugin(String inputUrl) async {
    final builtIn = builtInEngineFor(inputUrl);
    // Built-in engines keep their private scheme: it is a stable identifier, and
    // rewriting it into an https URL would produce an unreachable host.
    final baseUrl = builtIn != null ? inputUrl.trim() : normalizeUrl(inputUrl);
    final manifest = await fetchManifest(inputUrl);

    final config = ExalerePluginConfig(
      id: manifest.id,
      name: manifest.name,
      baseUrl: baseUrl,
      isEnabled: true,
      addedAt: DateTime.now(),
      manifest: manifest,
    );

    final existing = await loadInstalledPlugins();
    existing.removeWhere((c) => c.id == config.id);
    existing.add(config);

    await _savePlugins(existing);
    // Register unconditionally so an installed addon behaves the same after a
    // restart as it did at install time. Capability flags decide what it may
    // contribute: metadata-only addons serve catalogs, never streams.
    ProviderRegistry().registerProvider(createPlugin(config));
    debugPrint(
      '[PluginService] Successfully installed Plugin: ${config.name} (${config.id})',
    );
    return config;
  }

  /// Refresh an installed add-on's manifest, keeping its enabled/default state.
  ///
  /// Returns the updated configuration, or null when no add-on with [id] is
  /// installed. Throws when a remote manifest cannot be fetched so the caller
  /// can tell the user which add-on failed.
  Future<ExalerePluginConfig?> updatePlugin(String id) async {
    final existing = await loadInstalledPlugins();
    final index = existing.indexWhere((c) => c.id == id);
    if (index == -1) return null;

    final installed = existing[index];
    final latest = await fetchLatestManifestFor(installed);
    final updated = installed.copyWith(name: latest.name, manifest: latest);
    existing[index] = updated;
    await _savePlugins(existing);

    if (updated.isEnabled) {
      ProviderRegistry().registerProvider(createPlugin(updated));
    } else {
      ProviderRegistry().unregisterProvider(id);
    }
    debugPrint(
      '[PluginService] Updated Plugin: ${updated.name} to v${latest.version}',
    );
    return updated;
  }

  /// Uninstall a Plugin by ID.
  Future<void> uninstallPlugin(String id) async {
    final existing = await loadInstalledPlugins();
    existing.removeWhere((c) => c.id == id);
    await _savePlugins(existing);
    ProviderRegistry().unregisterProvider(id);
    // Clear default if the uninstalled plugin was the default
    if (await getDefaultProviderId() == id) {
      await setDefaultProviderId(null);
    }
    debugPrint('[PluginService] Uninstalled Plugin: $id');
  }

  static const String _defaultProviderKey = 'exalere_default_provider_id_v1';

  /// Returns the ID of the user-designated default provider, or null if none set.
  Future<String?> getDefaultProviderId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_defaultProviderKey);
  }

  /// Set or clear the default provider.
  /// Pass null to unset (fall back to all-providers mode).
  Future<void> setDefaultProviderId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null) {
      await prefs.remove(_defaultProviderKey);
      ProviderRegistry().defaultProviderId = null;
      debugPrint('[PluginService] Default provider cleared.');
    } else {
      await prefs.setString(_defaultProviderKey, id);
      ProviderRegistry().defaultProviderId = id;
      debugPrint('[PluginService] Default provider set to: $id');
    }
  }

  /// Load the persisted default provider ID into the registry.
  Future<void> loadDefaultProvider() async {
    final id = await getDefaultProviderId();
    ProviderRegistry().defaultProviderId = id;
  }

  /// Toggle a Plugin's enabled status.
  Future<void> togglePlugin(String id, bool enabled) async {
    final existing = await loadInstalledPlugins();
    final index = existing.indexWhere((c) => c.id == id);
    if (index == -1) return;

    final updated = existing[index].copyWith(isEnabled: enabled);
    existing[index] = updated;
    await _savePlugins(existing);

    if (enabled) {
      ProviderRegistry().registerProvider(createPlugin(updated));
    } else {
      ProviderRegistry().unregisterProvider(id);
    }

    debugPrint('[PluginService] Toggled Plugin $id to isEnabled: $enabled');
  }

  static const String _catalogCacheKey = 'exalere_cached_community_catalog_v1';
  static const String pagesCatalogUrl =
      'https://abhishekrazy.github.io/Exalere/plugins.json';
  static const String defaultCatalogUrl =
      'https://raw.githubusercontent.com/Abhishekrazy/Exalere/main/community_addons.json';

  List<CommunityPluginItem> _cachedCatalog = [];

  Future<void> _savePlugins(List<ExalerePluginConfig> configs) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = json.encode(configs.map((c) => c.toJson()).toList());
    await prefs.setString(_storageKey, encoded);
  }

  /// Installs the metadata plugin on a fresh install.
  ///
  /// Runs exactly once, guarded by [_seedMarkerKey]: if the user later removes
  /// TMDB it must stay removed instead of reappearing on every launch. It is
  /// also skipped when plugins already exist, so an upgrade from a build without
  /// seeding does not overwrite a real list.
  Future<List<ExalerePluginConfig>> _seedDefaultPlugins(
    List<ExalerePluginConfig> configs,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_seedMarkerKey) ?? false) return configs;
    await prefs.setBool(_seedMarkerKey, true);

    if (configs.isNotEmpty) return configs;

    final manifest = builtInEngineManifests['tmdb'];
    final seeded = <ExalerePluginConfig>[
      ExalerePluginConfig(
        id: 'tmdb',
        name: manifest?.name ?? 'TMDB (The Movie Database)',
        // A private scheme: TMDB is built in, so it has no remote manifest host.
        baseUrl: 'tmdb://metadata',
        isEnabled: true,
        addedAt: DateTime.now(),
        manifest: manifest,
      ),
    ];
    await _savePlugins(seeded);
    debugPrint('[PluginService] Seeded default plugin: TMDB (metadata only).');
    return seeded;
  }

  /// Curated directory of community-maintained plugins and Stremio addons.
  List<CommunityPluginItem> getCommunityCatalog() {
    if (_cachedCatalog.isNotEmpty) {
      return _cachedCatalog;
    }
    // The default catalogue derives badges for every entry (which instantiates
    // each engine). Cache that work instead of rebuilding it on every widget
    // read before the remote catalogue has arrived.
    _cachedCatalog = _getDefaultCommunityCatalog();
    return _cachedCatalog;
  }

  /// Load cached catalog from local storage or fallback to defaults.
  Future<List<CommunityPluginItem>> loadCachedCommunityCatalog() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_catalogCacheKey);
      if (raw != null && raw.isNotEmpty) {
        final list = json.decode(raw) as List<dynamic>;
        _cachedCatalog = _withVegaWebCatalog(
          list
              .map(
                (e) => CommunityPluginItem.fromJson(e as Map<String, dynamic>),
              )
              .where((item) => item.manifestUrl.isNotEmpty)
              .toList(),
        );
        if (_cachedCatalog.isNotEmpty) {
          return _cachedCatalog;
        }
      }
    } catch (e) {
      debugPrint('[PluginService] Error loading cached catalog: $e');
    }
    _cachedCatalog = _getDefaultCommunityCatalog();
    return _cachedCatalog;
  }

  /// Fetch remote community catalog from GitHub Pages / repo with offline caching.
  Future<List<CommunityPluginItem>> fetchRemoteCommunityCatalog([
    String? catalogUrl,
  ]) async {
    final candidateUrls = catalogUrl != null
        ? [catalogUrl]
        : [pagesCatalogUrl, defaultCatalogUrl];

    for (final url in candidateUrls) {
      try {
        debugPrint(
          '[PluginService] Fetching remote community catalog from: $url',
        );
        final response = await _client
            .get(
              Uri.parse(url),
              headers: {
                'Accept': 'application/json',
                'User-Agent': 'Exalere/1.0 (Plugin-Catalog-Client)',
              },
            )
            .timeout(const Duration(seconds: 8));

        if (response.statusCode == 200) {
          final raw = utf8.decode(response.bodyBytes);
          final list = json.decode(raw) as List<dynamic>;
          final items = list
              .map(
                (e) => CommunityPluginItem.fromJson(e as Map<String, dynamic>),
              )
              .where((item) => item.manifestUrl.isNotEmpty)
              .toList();

          if (items.isNotEmpty) {
            _cachedCatalog = items;
            final prefs = await SharedPreferences.getInstance();
            await prefs.setString(_catalogCacheKey, raw);
            debugPrint(
              '[PluginService] Updated community catalog with ${items.length} items from $url',
            );
            return items;
          }
        }
      } catch (e) {
        debugPrint(
          '[PluginService] Failed to fetch remote catalog from $url: $e',
        );
      }
    }

    if (_cachedCatalog.isEmpty) {
      await loadCachedCommunityCatalog();
    }
    return _cachedCatalog;
  }

  List<CommunityPluginItem> _getDefaultCommunityCatalog() {
    const baseItems = [
      CommunityPluginItem(
        id: 'zeefliz',
        name: 'ZeeFliz',
        description:
            'Native scraper for ZeeFliz (ported from Vega). Resolves HubCloud, FastDL and CDN sources; shortlink-gated links are skipped.',
        manifestUrl: 'zeefliz://engine',
        icon: 'https://abhishekrazy.github.io/Exalere/plugins/zeefliz/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ["Direct", "HD", "Movies", "TV"],
      ),
      CommunityPluginItem(
        id: 'multimovies',
        name: 'MultiMovies',
        description:
            'Native scraper for MultiMovies (ported from Vega). Browses trending rows and resolves its Cineverse/Modiplay players to HLS playlists.',
        manifestUrl: 'multimovies://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/multimovies/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Direct', 'HD', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'internetarchive',
        name: 'Internet Archive',
        description:
            'Public-domain and Creative Commons movies from archive.org. Open advanced-search API, item metadata, and direct MP4 files — no gate to solve.',
        manifestUrl: 'internetarchive://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/internetarchive/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Public Domain', 'Movies', 'Archive'],
      ),
      CommunityPluginItem(
        id: 'torrentio',
        name: 'Torrentio',
        description:
            'Public torrent index for movies and shows (Stremio add-on API). Returns magnet links played through the built-in torrent engine.',
        manifestUrl: 'torrentio://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/torrentio/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['P2P', 'Torrents', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'kisskh',
        name: 'KissKh',
        description:
            'Asian dramas and movies via the KissKh public API. The player key is derived in-app (AES-128-CBC), so streams resolve without a gate.',
        manifestUrl: 'kisskh://engine',
        icon: 'https://abhishekrazy.github.io/Exalere/plugins/kisskh/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Drama', 'Asian', 'HD', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'kickassanime',
        name: 'KickAssAnime',
        description:
            'Anime catalogue and HLS player via the open KickAssAnime API. Trending, search, episode lists and server manifests are resolved in-app.',
        manifestUrl: 'kickassanime://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/kickassanime/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Anime', 'HLS', 'Series'],
      ),
      CommunityPluginItem(
        id: 'animestream',
        name: 'AnimeStream',
        description:
            'Anime catalogue and HLS playback from the AnimeStream public API: trending rows, search, seasons/episodes and signed playlists.',
        manifestUrl: 'animestream://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/animestream/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Anime', 'HLS', 'Series'],
      ),
      CommunityPluginItem(
        id: 'animesalt',
        name: 'AnimeSalt',
        description:
            'Hindi-dubbed anime from AnimeSalt. Series and episode pages are scraped, and its Zypter player resolves to a signed HLS playlist.',
        manifestUrl: 'animesalt://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/animesalt/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Anime', 'Hindi Dub', 'HLS', 'Series'],
      ),
      CommunityPluginItem(
        id: 'animeworld',
        name: 'AnimeWorld',
        description:
            'AnimeWorld catalogue and episodes (WordPress season AJAX) with its Zypter player resolved to a signed HLS playlist.',
        manifestUrl: 'animeworld://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/animeworld/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Anime', 'HLS', 'Series'],
      ),
      CommunityPluginItem(
        id: 'animesub',
        name: 'AnimeSub+',
        description:
            'AnimeSub+ torrent add-on. Its Stremio manifest needs configuration, so the engine posts the instance config form once (P2P + every source) and resolves IMDb ids to magnets through the returned token.',
        manifestUrl: 'animesub://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/animesub/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Anime', 'P2P', 'Series'],
      ),
      CommunityPluginItem(
        id: 'castle',
        name: 'Castle TV',
        description:
            'Film and series catalogue from the Castle TV backend. Every response is AES-128-CBC; the engine derives the key from the API security key and resolves play URLs to HLS.',
        manifestUrl: 'castle://engine',
        icon: 'https://abhishekrazy.github.io/Exalere/plugins/castle/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Direct', 'HLS', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'anikoto',
        name: 'Anikoto',
        description:
            'Anikoto anime: RC4-guarded episode lists, server hops and a MegaPlay AES-256-CBC payload that decrypts to the HLS master playlist.',
        manifestUrl: 'anikoto://engine',
        icon: 'https://abhishekrazy.github.io/Exalere/plugins/anikoto/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Anime', 'HLS', 'Series'],
      ),
      CommunityPluginItem(
        id: 'autoembed',
        name: 'AutoEmbed',
        description:
            'Cinemeta catalogue with Movy playback: TMDb ids resolve to HLS playlists through a seed-derived keystream, so no browser is involved.',
        manifestUrl: 'autoembed://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/autoembed/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Direct', 'HD', 'HLS', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'gokuhd',
        name: 'GokuHD',
        description:
            'Hindi-dubbed movies and series from GokuHD. Listing pages are scraped and each post resolves through its nexdrive mirrors to a playable CDN file.',
        manifestUrl: 'gokuhd://engine',
        icon: 'https://abhishekrazy.github.io/Exalere/plugins/gokuhd/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Hindi Dub', 'HD', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'vegamovies',
        name: 'VegaMovies',
        description:
            'Hindi-dubbed movies and series from VegaMovies. Catalogue and search '
            'come from its WordPress REST API, and every post resolves through '
            'nexdrive mirrors to a playable link.',
        manifestUrl: 'vegamovies://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/vegamovies/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Hindi Dub', 'HD', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'fourkhdhub',
        name: '4KHDHub',
        description:
            'Hindi-dubbed movies and series from 4KHDHub. Search finds the post, metadata comes from the page itself, and every release resolves to a direct file through the HubCloud tail.',
        manifestUrl: 'fourkhdhub://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/fourkhdhub/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Hindi Dub', 'HD', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'extraflix',
        name: 'ExtraFlix',
        description:
            'Hindi-dubbed movies and series from ExtraFlix. The listing is scraped from its blog archive and every post resolves through its LinkHub mirrors to a signed CDN file.',
        manifestUrl: 'extraflix://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/extraflix/icon.png',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Hindi Dub', 'HD', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'moviebox',
        name: 'MovieBox Engine',
        description:
            'Community MovieBox engine scraper & stream resolver with dynamic endpoint sync, multi-audio tracks, and resilient failover.',
        // A built-in engine, not a remote manifest: the visitor API and its
        // endpoint sync live in this build.
        manifestUrl: 'moviebox://engine',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/moviebox/icon.png',
        author: 'Exalere Community',
        isFeatured: true,
        tags: ['Direct', 'Fast', 'Movies', 'TV', 'Multi-Audio', 'Catalog'],
      ),
      CommunityPluginItem(
        id: 'org.exalere.fourkhd',
        name: '4K HD Hub Engine',
        description:
            'Direct high-speed 4K Ultra HD HDR and 1080p stream scraper for blockbuster movies and trending TV shows.',
        manifestUrl:
            'https://abhishekrazy.github.io/Exalere/plugins/fourkhd/manifest.json',
        icon: 'https://abhishekrazy.github.io/Exalere/plugins/fourkhd/icon.png',
        author: 'Exalere Community',
        isFeatured: true,
        tags: ['4K HDR', 'UHD', 'Direct', 'Movies', 'TV'],
        version: '1.0.1',
      ),
      CommunityPluginItem(
        id: 'org.exalere.dramachi',
        name: 'Dramachi Engine',
        description:
            'Asian drama, K-Drama, C-Drama, anime, and movies streaming with fast CDN links and multi-language subtitles.',
        manifestUrl:
            'https://abhishekrazy.github.io/Exalere/plugins/dramachi/manifest.json',
        icon:
            'https://abhishekrazy.github.io/Exalere/plugins/dramachi/icon.png',
        author: 'Exalere Community',
        isFeatured: true,
        tags: ['Asian Drama', 'K-Drama', 'Anime', 'Fast CDN', 'Subtitles'],
        version: '1.0.1',
      ),
      CommunityPluginItem(
        id: 'org.exalere.vidsrc',
        name: 'VidSrc Engine',
        description:
            'Free multi-mirror streaming & discovery engine for movies and TV shows powered by VidSrc (vidsrc.sh).',
        manifestUrl:
            'https://abhishekrazy.github.io/Exalere/plugins/vidsrc/manifest.json',
        icon: 'https://abhishekrazy.github.io/Exalere/plugins/vidsrc/icon.png',
        author: 'Exalere Community',
        isFeatured: true,
        tags: ['Free', 'Multi-Mirror', 'Embed', 'Movies', 'TV', 'Catalog'],
        version: '1.0.0',
      ),
      CommunityPluginItem(
        id: 'circleftp',
        name: 'CircleFTP (BDIX)',
        description:
            'High-speed local streaming on the Bangladesh Internet Exchange. Runs entirely inside the app.',
        manifestUrl: 'circleftp://engine',
        author: 'CircleFTP',
        isFeatured: false,
        tags: ['BDIX', 'Local', 'Movies', 'TV', 'Built-in'],
      ),
      CommunityPluginItem(
        id: 'moviesdrive',
        name: 'MoviesDrive',
        description:
            'Native in-app scraper for MoviesDrive with automatic domain refresh. '
            'Searches a JSON index and resolves HubCloud, PixelDrain and CDN sources.',
        manifestUrl: 'moviesdrive://engine',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Built-in', 'Movies', 'TV', 'Multi-Mirror'],
      ),
      CommunityPluginItem(
        id: 'uhdmovies',
        name: 'UHDMovies',
        description:
            'Native in-app scraper for UHDMovies with automatic domain refresh. '
            'Resolves HubCloud, PixelDrain and CDN sources.',
        manifestUrl: 'uhdmovies://engine',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Built-in', 'Movies', 'TV', 'Multi-Mirror'],
      ),
      CommunityPluginItem(
        id: 'moviesmod',
        name: 'MoviesMod',
        description:
            'Native in-app scraper for MoviesMod with automatic domain refresh. '
            'Resolves HubCloud, PixelDrain and CDN sources.',
        manifestUrl: 'moviesmod://engine',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Built-in', 'Movies', 'TV', 'Multi-Mirror'],
      ),
      CommunityPluginItem(
        id: 'hdhub4u',
        name: 'HDHub4u',
        description:
            'Native in-app scraper for HDHub4u with automatic domain refresh. '
            'Resolves HubCloud, PixelDrain and CDN sources.',
        manifestUrl: 'hdhub4u://engine',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Built-in', 'Movies', 'TV', 'Multi-Mirror'],
      ),
      CommunityPluginItem(
        id: 'movies4u',
        name: 'Movies4U',
        description:
            'Native in-app scraper for Movies4U with automatic domain refresh. '
            'Follows the release gateway to HubCloud, FastDL and CDN mirrors.',
        manifestUrl: 'movies4u://engine',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Built-in', 'Movies', 'TV', 'Multi-Mirror'],
      ),
      CommunityPluginItem(
        id: 'rogmovies',
        name: 'RogMovies',
        description:
            'Native in-app scraper for RogMovies with automatic domain refresh. '
            'Follows the Nexdrive mirror to the V-Cloud CDN source.',
        manifestUrl: 'rogmovies://engine',
        author: 'Exalere Community',
        isFeatured: false,
        tags: ['Built-in', 'Movies', 'TV', 'CDN'],
      ),
      CommunityPluginItem(
        id: 'com.stremio.torrentio.addon',
        name: 'Torrentio',
        description:
            'Multi-provider torrent stream scraper. Works best with a debrid account; without one, links open in an external player.',
        manifestUrl: 'https://torrentio.strem.fun/manifest.json',
        author: 'TheAddonBay',
        isFeatured: true,
        tags: ['P2P', '4K HDR', 'Debrid', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'com.stremio.thepiratebay.plus',
        name: 'ThePirateBay+ (TPB+)',
        description:
            'Peer-to-peer torrent index for movies and TV series. Links open in an external player.',
        manifestUrl: 'https://thepiratebay-plus.strem.fun/manifest.json',
        author: 'TPB Community',
        isFeatured: true,
        tags: ['P2P', 'Torrents', 'Movies', 'TV'],
      ),
      CommunityPluginItem(
        id: 'com.linvo.cinemeta',
        name: 'Cinemeta (Official)',
        description:
            'Official Stremio metadata catalogs and posters. Provides metadata only, never streams.',
        manifestUrl: 'https://v3-cinemeta.strem.io/manifest.json',
        author: 'Stremio',
        isFeatured: false,
        tags: ['Metadata', 'Official', 'No Streams'],
      ),
      CommunityPluginItem(
        id: 'community.anime.kitsu',
        name: 'Anime Kitsu',
        description:
            'Anime catalogs and metadata keyed by Kitsu, MyAnimeList and AniList ids. Provides metadata only, never streams.',
        manifestUrl: 'https://anime-kitsu.strem.fun/manifest.json',
        author: 'Community',
        isFeatured: false,
        tags: ['Anime', 'Metadata', 'No Streams'],
      ),
      CommunityPluginItem(
        id: 'org.stremio.opensubtitlesv3',
        name: 'OpenSubtitles v3',
        description:
            'Synced subtitles in 75+ languages, served for the exact episode you are playing.',
        manifestUrl: 'https://opensubtitles-v3.strem.io/manifest.json',
        author: 'OpenSubtitles.org',
        isFeatured: false,
        tags: ['Subtitles', 'Multi-Language'],
      ),
    ];

    final items = _withVegaWebCatalog(baseItems);

    // Badges the store derives from the plugin itself, not from hand-written
    // lists: a provider whose streams were proven earns `Verified`, one that
    // currently resolves nothing says `Unavailable` with a reason, and one that
    // cannot answer a search says `Catalogue only` instead of letting its chip
    // return empty forever.
    bool answersSearch(CommunityPluginItem item) {
      try {
        return createPlugin(
          ExalerePluginConfig(
            id: item.id,
            name: item.name,
            baseUrl: item.manifestUrl,
            addedAt: DateTime.now(),
          ),
        ).supportsSearch;
      } catch (_) {
        return true;
      }
    }

    CommunityPluginItem badge(CommunityPluginItem item) {
      final reason = VerifiedProviders.unavailableReason(item.id);
      final verified = VerifiedProviders.isVerified(item.id);
      final searchless = !answersSearch(item);
      final builtIn = builtInEngineFor(item.manifestUrl);
      final version = item.version ?? builtIn?.version;
      if (reason == null && !verified && !searchless) {
        if (version == null || version == item.version) return item;
        return CommunityPluginItem(
          id: item.id,
          name: item.name,
          description: item.description,
          manifestUrl: item.manifestUrl,
          icon: item.icon,
          author: item.author,
          isFeatured: item.isFeatured,
          tags: item.tags,
          version: version,
        );
      }

      final tags = <String>[
        if (reason != null) 'Unavailable' else if (verified) 'Verified',
        if (searchless) 'Catalogue only',
        ...item.tags.where(
          (tag) =>
              tag != 'Verified' &&
              tag != 'Unavailable' &&
              tag != 'Catalogue only',
        ),
      ];
      return CommunityPluginItem(
        id: item.id,
        name: item.name,
        description: reason == null
            ? item.description
            : 'Currently unavailable — $reason. ${item.description}',
        manifestUrl: item.manifestUrl,
        icon: item.icon,
        author: item.author,
        isFeatured: item.isFeatured,
        tags: tags,
        version: version,
      );
    }

    final mapped = [for (final item in items) badge(item)];

    // The store opens on what works: verified add-ons first, then the rest,
    // then the ones that currently resolve nothing. Stable by name inside a
    // rank so the order does not shuffle between launches.
    int rank(CommunityPluginItem item) {
      if (VerifiedProviders.unavailableReason(item.id) != null) return 2;
      if (VerifiedProviders.isVerified(item.id)) return 0;
      return 1;
    }

    final sorted = [...mapped];
    sorted.sort((a, b) {
      final byRank = rank(a).compareTo(rank(b));
      if (byRank != 0) return byRank;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return sorted;
  }

  /// Adds every Vega provider web fallback to the store directory (or replaces
  /// a same-id legacy entry so the private engine scheme always works).
  static List<CommunityPluginItem> _withVegaWebCatalog(
    List<CommunityPluginItem> items,
  ) {
    final byId = <String, CommunityPluginItem>{
      for (final item in items) item.id: item,
    };
    for (final provider in VegaWebProviderData.all) {
      byId[provider.id] = CommunityPluginItem(
        id: provider.id,
        name: provider.displayName,
        description: provider.description,
        manifestUrl: '${provider.id}://engine',
        icon: provider.iconUrl,
        author: 'Vega / Exalere Community',
        isFeatured: false,
        tags: provider.tags,
        version: provider.version,
      );
    }
    return byId.values.toList(growable: false);
  }
}
