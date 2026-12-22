import 'stream_source.dart';

/// One browsable catalog row declared by a plugin manifest.
///
/// Catalogs are what allow a remote addon to feed the home screen directly, so
/// the titles it shows are the ones it can actually play.
class ExalerePluginCatalog {
  /// Content type this catalog serves: `movie`, `series`, or an addon-specific
  /// value such as `anime` or `channel`.
  final String type;

  /// Catalog identifier used in the request path, e.g. `top` or `year`.
  final String id;

  /// Human-readable row title.
  final String name;

  /// Optional extra path segments declared by some manifests.
  final List<String> extra;

  const ExalerePluginCatalog({
    required this.type,
    required this.id,
    required this.name,
    this.extra = const [],
  });

  bool get isSeriesType => type == 'series' || type == 'tv' || type == 'anime';

  bool get isMovieType => !isSeriesType;

  factory ExalerePluginCatalog.fromJson(Map<String, dynamic> json) {
    final rawExtra = json['extra'];
    return ExalerePluginCatalog(
      type: json['type']?.toString() ?? 'movie',
      id: json['id']?.toString() ?? 'top',
      name: json['name']?.toString() ?? 'Catalog',
      extra: rawExtra is List
          ? rawExtra.map((e) => e.toString()).toList(growable: false)
          : const [],
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'id': id,
    'name': name,
    if (extra.isNotEmpty) 'extra': extra,
  };
}

/// Representation of an Exalere Plugin manifest conforming to the Exalere Plugin Protocol.
class ExalerePluginManifest {
  final String id;
  final String name;
  final String version;
  final String description;
  final List<String> resources;
  final List<String> types;
  final List<String> idPrefixes;
  final String? icon;
  final String? background;

  /// Browsable catalogs declared by the manifest. Empty when the plugin only
  /// resolves streams for ids it is given.
  final List<ExalerePluginCatalog> catalogs;

  const ExalerePluginManifest({
    required this.id,
    required this.name,
    required this.version,
    this.description = '',
    this.resources = const ['stream'],
    this.types = const ['movie', 'series'],
    this.idPrefixes = const [],
    this.icon,
    this.background,
    this.catalogs = const [],
  });

  bool get supportsStreams => resources.contains('stream');
  bool get supportsCatalogResource => resources.contains('catalog');
  bool get supportsMetaResource => resources.contains('meta');
  bool get supportsMovies => types.contains('movie');
  bool get supportsSeries => types.contains('series');

  /// Whether this plugin can serve discovery rows.
  bool get hasCatalogs => catalogs.isNotEmpty;

  factory ExalerePluginManifest.fromJson(Map<String, dynamic> json) {
    // Resources can be a list of strings or list of objects e.g. [{"name": "stream", ...}]
    final rawResources = json['resources'] as List<dynamic>? ?? const [];
    final parsedResources = rawResources
        .map<String>((r) {
          if (r is String) return r;
          if (r is Map && r['name'] != null) {
            return r['name'].toString();
          }
          return '';
        })
        .where((r) => r.isNotEmpty)
        .toList();

    final rawTypes = json['types'] as List<dynamic>? ?? const [];
    final parsedTypes = rawTypes.map((t) => t.toString()).toList();

    final rawPrefixes = json['idPrefixes'] as List<dynamic>? ?? const [];
    final parsedPrefixes = rawPrefixes.map((p) => p.toString()).toList();

    // Catalogs were previously dropped entirely, which silently disabled every
    // catalog-capable community addon.
    final rawCatalogs = json['catalogs'] as List<dynamic>? ?? const [];
    final parsedCatalogs = rawCatalogs
        .whereType<Map>()
        .map((c) => ExalerePluginCatalog.fromJson(Map<String, dynamic>.from(c)))
        .where((c) => c.id.isNotEmpty)
        .toList();

    return ExalerePluginManifest(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Unnamed Plugin',
      version: json['version']?.toString() ?? '1.0.0',
      description: json['description']?.toString() ?? '',
      resources: parsedResources.isNotEmpty
          ? parsedResources
          : const ['stream'],
      types: parsedTypes.isNotEmpty ? parsedTypes : const ['movie', 'series'],
      idPrefixes: parsedPrefixes,
      icon: json['icon']?.toString() ?? json['logo']?.toString(),
      background: json['background']?.toString(),
      catalogs: parsedCatalogs,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'version': version,
    'description': description,
    'resources': resources,
    'types': types,
    'idPrefixes': idPrefixes,
    if (icon != null) 'icon': icon,
    if (background != null) 'background': background,
    if (catalogs.isNotEmpty)
      'catalogs': catalogs.map((c) => c.toJson()).toList(),
  };
}

/// A playable media stream resolved from an Exalere Plugin or Stremio Addon.
class ExalerePluginStream {
  final String? name;
  final String? title;
  final String? description;
  final String url;
  final String? ytId;
  final String? externalUrl;
  final String? infoHash;
  final int? fileIdx;
  final Map<String, String> requestHeaders;
  final List<SubtitleOption> subtitles;
  final Map<String, dynamic>? behaviorHints;

  const ExalerePluginStream({
    this.name,
    this.title,
    this.description,
    required this.url,
    this.ytId,
    this.externalUrl,
    this.infoHash,
    this.fileIdx,
    this.requestHeaders = const {},
    this.subtitles = const [],
    this.behaviorHints,
  });

  factory ExalerePluginStream.fromJson(Map<String, dynamic> json) {
    final rawHeaders =
        json['behaviorHints']?['proxyHeaders']?['request']
            as Map<String, dynamic>?;
    final headers = <String, String>{};
    if (rawHeaders != null) {
      rawHeaders.forEach((k, v) => headers[k] = v.toString());
    }

    final rawSubs = json['subtitles'] as List<dynamic>? ?? const [];
    final parsedSubs = rawSubs
        .map<SubtitleOption>((s) {
          if (s is Map<String, dynamic>) {
            final lang = s['lang']?.toString() ?? 'en';
            final subUrl = s['url']?.toString() ?? '';
            return SubtitleOption(
              language: lang,
              name: s['name']?.toString() ?? lang.toUpperCase(),
              url: subUrl,
            );
          }
          return const SubtitleOption(language: 'en', name: 'English', url: '');
        })
        .where((s) => s.url.isNotEmpty)
        .toList();

    final rawUrl = json['url']?.toString() ?? '';
    final ytId = json['ytId']?.toString();
    final externalUrl = json['externalUrl']?.toString();
    final infoHash = json['infoHash']?.toString();
    final fileIdx = json['fileIdx'] is int ? json['fileIdx'] as int : null;

    String resolvedUrl = rawUrl;
    if (resolvedUrl.isEmpty) {
      if (externalUrl != null && externalUrl.isNotEmpty) {
        resolvedUrl = externalUrl;
      } else if (ytId != null && ytId.isNotEmpty) {
        resolvedUrl = 'https://www.youtube.com/watch?v=$ytId';
      } else if (infoHash != null && infoHash.isNotEmpty) {
        final dn =
            json['title']?.toString() ?? json['name']?.toString() ?? 'Stream';
        resolvedUrl =
            'magnet:?xt=urn:btih:$infoHash&dn=${Uri.encodeComponent(dn)}';
      }
    }

    return ExalerePluginStream(
      name: json['name']?.toString(),
      title: json['title']?.toString(),
      description: json['description']?.toString(),
      url: resolvedUrl,
      ytId: ytId,
      externalUrl: externalUrl,
      infoHash: infoHash,
      fileIdx: fileIdx,
      requestHeaders: headers,
      subtitles: parsedSubs,
      behaviorHints: json['behaviorHints'] as Map<String, dynamic>?,
    );
  }

  /// Convert ExalerePluginStream to Exalere's native [StreamSource] model.
  StreamSource toStreamSource({String? fallbackName, String? providerId}) {
    final combined = '${name ?? ''} ${title ?? ''} ${description ?? ''}'
        .toLowerCase();

    // Determine quality label & resolution
    String quality = '1080p';
    String resolution = '1920x1080';
    if (combined.contains('4k') || combined.contains('2160p')) {
      quality = '4K';
      resolution = '3840x2160';
    } else if (combined.contains('1080p')) {
      quality = '1080p';
      resolution = '1920x1080';
    } else if (combined.contains('720p')) {
      quality = '720p';
      resolution = '1280x720';
    } else if (combined.contains('480p')) {
      quality = '480p';
      resolution = '854x480';
    }

    // Determine stream format
    String format = 'MP4';
    final lowerUrl = url.toLowerCase();
    if (lowerUrl.startsWith('magnet:') ||
        (infoHash != null && infoHash!.isNotEmpty)) {
      format = 'Torrent';
    } else if (lowerUrl.contains('.m3u8') || lowerUrl.contains('/hls/')) {
      format = 'HLS';
    } else if (lowerUrl.contains('.mpd')) {
      format = 'DASH';
    } else if ((ytId != null && ytId!.isNotEmpty) ||
        lowerUrl.contains('youtube.com/watch') ||
        lowerUrl.contains('youtu.be/')) {
      format = 'YouTube';
    } else if (RegExp(r'\.(?:mkv)(?:$|[?#&])').hasMatch(lowerUrl)) {
      format = 'MKV';
    } else if (RegExp(r'\.(?:webm)(?:$|[?#&])').hasMatch(lowerUrl)) {
      format = 'WEBM';
    } else if (RegExp(r'\.(?:mp4|m4v|mov)(?:$|[?#&])').hasMatch(lowerUrl)) {
      format = 'MP4';
    } else if ((externalUrl != null &&
            externalUrl!.isNotEmpty &&
            externalUrl == url) ||
        lowerUrl.contains('/embed/')) {
      // A browser page, not a media container: the player resolves this to a
      // direct stream (or opens it in a browser) instead of handing it to mpv.
      format = 'Web Embed';
    } else if (lowerUrl.startsWith('http://') ||
        lowerUrl.startsWith('https://')) {
      // Extension-less HTTP endpoints are common CDN links; the player probes
      // them once and uses the declared content type or resolves the page.
      format = 'Link';
    }

    // Prefer clean name / provider title
    final displayName = name?.trim().isNotEmpty == true
        ? name!.trim()
        : (fallbackName ?? 'Stream');

    final qualityLabel = (title != null && title!.trim().isNotEmpty)
        ? '$displayName - ${title!.trim()}'
        : '$displayName $quality'.trim();

    return StreamSource(
      quality: qualityLabel,
      resolution: resolution,
      format: format,
      url: url,
      headers: requestHeaders,
      subtitles: subtitles,
      server: displayName,
      providerId: providerId,
      providerName: fallbackName,
    );
  }
}

/// Persisted configuration for an installed Exalere Plugin.
class ExalerePluginConfig {
  final String id;
  final String name;
  final String baseUrl;
  final bool isEnabled;
  final DateTime addedAt;
  final ExalerePluginManifest? manifest;

  const ExalerePluginConfig({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.isEnabled = true,
    required this.addedAt,
    this.manifest,
  });

  ExalerePluginConfig copyWith({
    String? id,
    String? name,
    String? baseUrl,
    bool? isEnabled,
    DateTime? addedAt,
    ExalerePluginManifest? manifest,
  }) => ExalerePluginConfig(
    id: id ?? this.id,
    name: name ?? this.name,
    baseUrl: baseUrl ?? this.baseUrl,
    isEnabled: isEnabled ?? this.isEnabled,
    addedAt: addedAt ?? this.addedAt,
    manifest: manifest ?? this.manifest,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'baseUrl': baseUrl,
    'isEnabled': isEnabled,
    'addedAt': addedAt.toIso8601String(),
    if (manifest != null) 'manifest': manifest!.toJson(),
  };

  factory ExalerePluginConfig.fromJson(Map<String, dynamic> json) =>
      ExalerePluginConfig(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? 'Plugin',
        baseUrl: json['baseUrl']?.toString() ?? '',
        isEnabled: json['isEnabled'] as bool? ?? true,
        addedAt: json['addedAt'] != null
            ? DateTime.tryParse(json['addedAt'].toString()) ?? DateTime.now()
            : DateTime.now(),
        manifest: json['manifest'] != null
            ? ExalerePluginManifest.fromJson(
                json['manifest'] as Map<String, dynamic>,
              )
            : null,
      );
}

/// A community-maintained or recommended plugin available for 1-click installation.
class CommunityPluginItem {
  final String id;
  final String name;
  final String description;
  final String manifestUrl;
  final String? icon;
  final String author;
  final bool isFeatured;
  final List<String> tags;

  /// Version advertised by the add-on directory, when it publishes one.
  ///
  /// Older catalogues did not carry a version; a null value simply means the
  /// store cannot promise which release is current and must ask the manifest.
  final String? version;

  const CommunityPluginItem({
    required this.id,
    required this.name,
    required this.description,
    required this.manifestUrl,
    this.icon,
    this.author = 'Community',
    this.isFeatured = false,
    this.tags = const [],
    this.version,
  });

  factory CommunityPluginItem.fromJson(Map<String, dynamic> json) =>
      CommunityPluginItem(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        manifestUrl: json['manifestUrl']?.toString() ?? '',
        icon: json['icon']?.toString(),
        author: json['author']?.toString() ?? 'Community',
        isFeatured: json['isFeatured'] == true,
        tags:
            (json['tags'] as List<dynamic>?)
                ?.map((t) => t.toString())
                .toList() ??
            const [],
        version: json['version']?.toString(),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'description': description,
    'manifestUrl': manifestUrl,
    if (icon != null) 'icon': icon,
    'author': author,
    'isFeatured': isFeatured,
    'tags': tags,
    if (version != null && version!.isNotEmpty) 'version': version,
  };
}
