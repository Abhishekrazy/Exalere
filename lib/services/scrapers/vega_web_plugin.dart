import '../../models/media_item.dart';
import '../../models/provider_catalog_row.dart';
import '../../models/stream_source.dart';
import '../media_provider_plugin.dart';
import '../web_player_policy.dart';
import 'vega_web_providers.g.dart';

/// Universal web-player add-on for a Vega provider without a native scraper.
///
/// The provider's own site runs in Exalere's embedded Web Player
/// ([WebPlayerScreen]); this keeps JS-heavy, Cloudflare-gated and embed-only
/// providers usable instead of dropping them from the store. Search entries
/// open a site-scoped web lookup, while the Home row opens the provider itself.
class VegaWebPlugin extends MediaProviderPlugin {
  VegaWebPlugin(this.provider);

  final VegaWebProviderData provider;

  static const String markerPrefix = 'vegaweb:';

  @override
  String get id => provider.id;

  @override
  String get name => provider.displayName;

  @override
  int get priority => 35;

  @override
  bool get supportsMovies => true;

  @override
  bool get supportsSeries => true;

  @override
  bool get supportsSearch => false;

  @override
  bool get supportsCatalogFeeds => true;

  @override
  bool get supportsMetadata => false;

  @override
  bool get supportsStreams => true;

  @override
  List<ProviderCatalogRow> get catalogs => [
    ProviderCatalogRow(id: 'open', title: 'Open ${provider.displayName}'),
  ];

  String _marker() => '$markerPrefix${provider.upstreamValue}:home';

  MediaItem _item() {
    return MediaItem(
      id: _marker(),
      title: 'Open ${provider.displayName}',
      mediaType: MediaType.movie,
      providerId: provider.id,
      posterUrl: provider.iconUrl,
      genre: 'Web Player',
    );
  }

  @override
  Future<List<MediaItem>> getCatalogFeed({
    String? category,
    int page = 1,
  }) async {
    if (page > 1) return const [];
    return [_item()];
  }

  /// Public URL loaded inside the embedded web player for a synthetic item.
  String targetUrlForSubject(String subjectId) {
    final prefix = '$markerPrefix${provider.upstreamValue}:';
    if (!subjectId.startsWith(prefix)) return '';
    final site = provider.siteUrl.trim();
    if (site.isEmpty) return '';
    return site;
  }

  @override
  Future<List<StreamSource>> getStreams({
    required String subjectId,
    String? title,
    String? year,
    String? imdbId,
    int? season,
    int? episode,
    String? originProviderId,
    bool? isSeries,
  }) async {
    final url = targetUrlForSubject(subjectId);
    if (url.isEmpty || !WebPlayerPolicy.canLoadUrl(url)) return const [];
    return [
      StreamSource(
        quality: 'Web Player',
        resolution: 'Web',
        format: 'Web Player',
        url: url,
        server: '${provider.displayName} Web',
        providerId: provider.id,
        providerName: provider.displayName,
      ),
    ];
  }
}
