// GENERATED FILE - DO NOT EDIT BY HAND.
// Source: .tmp_vega/vega-providers-main manifest/urls + docs/vega-triage.json
// Regenerate: python tool/generate_vega_web_providers.py

/// A Vega provider shipped with a browser-based fallback instead of a
/// dedicated native scraper.
class VegaWebProviderData {
  final String id;
  final String upstreamValue;
  final String displayName;
  final String version;
  final String iconUrl;
  final String siteUrl;
  final String kind;
  final String reason;
  final String description;
  final List<String> tags;

  const VegaWebProviderData({
    required this.id,
    required this.upstreamValue,
    required this.displayName,
    required this.version,
    required this.iconUrl,
    required this.siteUrl,
    required this.kind,
    required this.reason,
    required this.description,
    required this.tags,
  });

  static VegaWebProviderData? byId(String id) {
    final key = id.trim().toLowerCase();
    for (final entry in all) {
      if (entry.id == key) return entry;
    }
    return null;
  }

  static VegaWebProviderData? byUpstreamValue(String value) {
    for (final entry in all) {
      if (entry.upstreamValue == value) return entry;
    }
    return null;
  }

  static const List<VegaWebProviderData> all = [
    VegaWebProviderData(
      id: '1cinevood',
      upstreamValue: '1cinevood',
      displayName: 'Cinewood',
      version: '1.38',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/1cinevood.png',
      siteUrl: 'https://one.cinevood.business',
      kind: 'direct-hub',
      reason: 'hubcloud/nexdrive family (scraper-shaped)',
      description:
          'Web Player add-on for Cinewood from the Vega provider bundle. Opens https://one.cinevood.business inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'world4u',
      upstreamValue: 'world4u',
      displayName: 'World4uFree',
      version: '1.8',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/world4u.png',
      siteUrl: 'https://world4ufree.vu',
      kind: 'open-api',
      reason: 'public JSON/HTML API',
      description:
          'Web Player add-on for World4uFree from the Vega provider bundle. Opens https://world4ufree.vu inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'katmovies',
      upstreamValue: 'katmovies',
      displayName: 'KatMoviesHd',
      version: '1.39',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/katmovies.png',
      siteUrl: 'https://new.katmoviehd.top',
      kind: 'gated',
      reason: 'GDFlix shortlink',
      description:
          'Web Player add-on for KatMoviesHd from the Vega provider bundle. Opens https://new.katmoviehd.top inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV', 'Browser fallback'],
    ),
    VegaWebProviderData(
      id: 'protonmovies',
      upstreamValue: 'protonMovies',
      displayName: 'ProtonMovies',
      version: '1.7',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/protonmovies/icon.png',
      siteUrl: 'https://m.protonmovies.space',
      kind: 'gated',
      reason: 'Turnstile ticket (unsolvable)',
      description:
          'Web Player add-on for ProtonMovies from the Vega provider bundle. Opens https://m.protonmovies.space inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV', 'Browser fallback'],
    ),
    VegaWebProviderData(
      id: 'cinemaluxe',
      upstreamValue: 'cinemaLuxe',
      displayName: 'CinemaLuxe',
      version: '1.21',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/cinemaluxe/icon.png',
      siteUrl: 'https://cinemalux.cyou',
      kind: 'gated',
      reason: 'GDFlix shortlink',
      description:
          'Web Player add-on for CinemaLuxe from the Vega provider bundle. Opens https://cinemalux.cyou inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV', 'Browser fallback'],
    ),
    VegaWebProviderData(
      id: 'filmyfly',
      upstreamValue: 'filmyfly',
      displayName: 'FilmyFly',
      version: '1.10',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/filmyfly/icon.png',
      siteUrl: 'https://filmyfiy.co.in',
      kind: 'gated',
      reason: 'GDFlix shortlink',
      description:
          'Web Player add-on for FilmyFly from the Vega provider bundle. Opens https://filmyfiy.co.in inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV', 'Browser fallback'],
    ),
    VegaWebProviderData(
      id: 'movieboxweb',
      upstreamValue: 'movieBoxWeb',
      displayName: 'MovieBox Web',
      version: '2.7',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/movieBoxWeb.png',
      siteUrl: 'https://officialmoviebox.com',
      kind: 'open-api',
      reason: 'public JSON/HTML API',
      description:
          'Web Player add-on for MovieBox Web from the Vega provider bundle. Opens https://officialmoviebox.com inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'dramacool',
      upstreamValue: 'dramacool',
      displayName: 'DramaCool',
      version: '1.4',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/dramacool.png',
      siteUrl: 'https://asianc.id',
      kind: 'html-scrape',
      reason: 'server-rendered listing',
      description:
          'Web Player add-on for DramaCool from the Vega provider bundle. Opens https://asianc.id inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'mkvdrama',
      upstreamValue: 'mkvDrama',
      displayName: 'MKVDrama',
      version: '1.74',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/mkvdrama/icon.png',
      siteUrl: 'https://mkvdrama.net',
      kind: 'gated',
      reason: 'GDFlix shortlink',
      description:
          'Web Player add-on for MKVDrama from the Vega provider bundle. Opens https://mkvdrama.net inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV', 'Browser fallback'],
    ),
    VegaWebProviderData(
      id: 'eonmovies',
      upstreamValue: 'eonMovies',
      displayName: 'EonMovies',
      version: '1.18',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/eonMovies.png',
      siteUrl: 'https://new4.eonmovies.click',
      kind: 'direct-hub',
      reason: 'hubcloud/nexdrive family (scraper-shaped)',
      description:
          'Web Player add-on for EonMovies from the Vega provider bundle. Opens https://new4.eonmovies.click inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'kmmovies',
      upstreamValue: 'kmMovies',
      displayName: 'KmMovies',
      version: '2.35',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/kmMovies.png',
      siteUrl: 'https://kmmovies.quest',
      kind: 'direct-hub',
      reason: 'hubcloud/nexdrive family (scraper-shaped)',
      description:
          'Web Player add-on for KmMovies from the Vega provider bundle. Opens https://kmmovies.quest inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'katmoviefix',
      upstreamValue: 'katMovieFix',
      displayName: 'KatMovieFix',
      version: '1.18',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/katmoviefix/icon.png',
      siteUrl: 'https://katmoviefix.study',
      kind: 'direct-hub',
      reason: 'hubcloud/nexdrive family (scraper-shaped)',
      description:
          'Web Player add-on for KatMovieFix from the Vega provider bundle. Opens https://katmoviefix.study inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'ringz',
      upstreamValue: 'ringz',
      displayName: 'Ringz',
      version: '1.2',
      iconUrl: 'https://abhishekrazy.github.io/Exalere/plugins/ringz/icon.png',
      siteUrl: 'https://privatereporz.pages.dev',
      kind: 'open-api',
      reason: 'public JSON/HTML API',
      description:
          'Web Player add-on for Ringz from the Vega provider bundle. Opens https://privatereporz.pages.dev inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'netflixmirror',
      upstreamValue: 'netflixMirror',
      displayName: 'NetflixMirror',
      version: '2.11',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/netflixMirror.webp',
      siteUrl: 'https://net52.cc',
      kind: 'unknown',
      reason: 'no clear signal',
      description:
          'Web Player add-on for NetflixMirror from the Vega provider bundle. Opens https://net52.cc inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'primemirror',
      upstreamValue: 'primeMirror',
      displayName: 'PrimeMirror',
      version: '2.10',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/primeMirror.webp',
      siteUrl: 'https://net52.cc',
      kind: 'unknown',
      reason: 'no clear signal',
      description:
          'Web Player add-on for PrimeMirror from the Vega provider bundle. Opens https://net52.cc inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'disneymirror',
      upstreamValue: 'disneyMirror',
      displayName: 'DisneyMirror',
      version: '2.2',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/disneyMirror.webp',
      siteUrl: 'https://net52.cc',
      kind: 'unknown',
      reason: 'no clear signal',
      description:
          'Web Player add-on for DisneyMirror from the Vega provider bundle. Opens https://net52.cc inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'ogomovies',
      upstreamValue: 'ogomovies',
      displayName: 'Ogomovies',
      version: '1.1',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/ogomovies/icon.png',
      siteUrl: 'https://ogomovies.mobi',
      kind: 'html-scrape',
      reason: 'server-rendered listing',
      description:
          'Web Player add-on for Ogomovies from the Vega provider bundle. Opens https://ogomovies.mobi inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'a111477',
      upstreamValue: 'a111477',
      displayName: 'A.111477',
      version: '1.8',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/a111477/icon.png',
      siteUrl: 'https://a.111477.xyz',
      kind: 'html-scrape',
      reason: 'server-rendered listing',
      description:
          'Web Player add-on for A.111477 from the Vega provider bundle. Opens https://a.111477.xyz inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'vadapav',
      upstreamValue: 'vadapav',
      displayName: 'VadaPav',
      version: '1.1',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/vadapav/icon.png',
      siteUrl: 'https://vadapav.mov',
      kind: 'html-scrape',
      reason: 'server-rendered listing',
      description:
          'Web Player add-on for VadaPav from the Vega provider bundle. Opens https://vadapav.mov inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'moviesapi',
      upstreamValue: 'moviesApi',
      displayName: 'MoviesApi',
      version: '1.1',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/moviesapi/icon.png',
      siteUrl: 'https://vidspark.to',
      kind: 'encrypted',
      reason: 'decrypt API with passphrase',
      description:
          'Web Player add-on for MoviesApi from the Vega provider bundle. Opens https://vidspark.to inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'moviezwap',
      upstreamValue: 'moviezwap',
      displayName: 'MoviezWap',
      version: '1.4',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/moviezwap.png',
      siteUrl: 'https://www.moviezwap.ing',
      kind: 'html-scrape',
      reason: 'server-rendered listing',
      description:
          'Web Player add-on for MoviezWap from the Vega provider bundle. Opens https://www.moviezwap.ing inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'showbox',
      upstreamValue: 'showbox',
      displayName: 'ShowBox',
      version: '1.8',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/showbox.png',
      siteUrl: 'https://www.showbox.media',
      kind: 'html-scrape',
      reason: 'server-rendered listing',
      description:
          'Web Player add-on for ShowBox from the Vega provider bundle. Opens https://www.showbox.media inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'ridomovies',
      upstreamValue: 'ridoMovies',
      displayName: 'RidoMovies',
      version: '1.4',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/ridomovies/icon.png',
      siteUrl: 'https://ridomovies.tv',
      kind: 'open-api',
      reason: 'public JSON/HTML API',
      description:
          'Web Player add-on for RidoMovies from the Vega provider bundle. Opens https://ridomovies.tv inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'flixhq',
      upstreamValue: 'flixhq',
      displayName: 'FlixHQ',
      version: '1.1',
      iconUrl: 'https://abhishekrazy.github.io/Exalere/plugins/flixhq/icon.png',
      siteUrl: 'https://flixhq.to',
      kind: 'open-api',
      reason: 'public JSON/HTML API',
      description:
          'Web Player add-on for FlixHQ from the Vega provider bundle. Opens https://flixhq.to inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'primewire',
      upstreamValue: 'primewire',
      displayName: 'Primewire',
      version: '1.4',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/primewire/icon.png',
      siteUrl: 'https://primewire.pw',
      kind: 'html-scrape',
      reason: 'server-rendered listing',
      description:
          'Web Player add-on for Primewire from the Vega provider bundle. Opens https://primewire.pw inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'hianime',
      upstreamValue: 'hiAnime',
      displayName: 'HiAnime',
      version: '1.2',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/hianime/icon.png',
      siteUrl: 'https://hianime.to',
      kind: 'unknown',
      reason: 'no clear signal',
      description:
          'Web Player add-on for HiAnime from the Vega provider bundle. Opens https://hianime.to inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Anime', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'animetsu',
      upstreamValue: 'animetsu',
      displayName: 'Animetsu',
      version: '1.10',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/animetsu/icon.png',
      siteUrl: 'https://animetsu.net',
      kind: 'open-api',
      reason: 'public JSON/HTML API',
      description:
          'Web Player add-on for Animetsu from the Vega provider bundle. Opens https://animetsu.net inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Anime', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'tokyoinsider',
      upstreamValue: 'tokyoInsider',
      displayName: 'TokyoInsider',
      version: '1.1',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/tokyoinsider/icon.png',
      siteUrl: 'https://www.tokyoinsider.com',
      kind: 'html-scrape',
      reason: 'server-rendered listing',
      description:
          'Web Player add-on for TokyoInsider from the Vega provider bundle. Opens https://www.tokyoinsider.com inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'dooflix',
      upstreamValue: 'dooflix',
      displayName: 'Dooflix',
      version: '1.5',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/dooflix/icon.png',
      siteUrl: 'https://dooflix.com',
      kind: 'unknown',
      reason: 'no clear signal',
      description:
          'Web Player add-on for Dooflix from the Vega provider bundle. Opens https://dooflix.com inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'topmovies',
      upstreamValue: 'topmovies',
      displayName: 'TopMovies',
      version: '1.18',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/topmovies.png',
      siteUrl: 'https://moviesleech.help',
      kind: 'gated',
      reason: 'leechpro -> thenaukriadda gate',
      description:
          'Web Player add-on for TopMovies from the Vega provider bundle. Opens https://moviesleech.help inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV', 'Browser fallback'],
    ),
    VegaWebProviderData(
      id: 'guardahd',
      upstreamValue: 'guardahd',
      displayName: 'GuardaHD',
      version: '2.0',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/guardahd/icon.png',
      siteUrl: 'https://guardahd.stream',
      kind: 'open-api',
      reason: 'public JSON/HTML API',
      description:
          'Web Player add-on for GuardaHD from the Vega provider bundle. Opens https://guardahd.stream inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'skymoviehd',
      upstreamValue: 'skyMovieHD',
      displayName: 'SkyMovieHD',
      version: '1.18',
      iconUrl:
          'https://abhishekrazy.github.io/Exalere/plugins/skymoviehd/icon.png',
      siteUrl: 'https://skymovieshd.xyz',
      kind: 'direct-hub',
      reason: 'hubcloud/nexdrive family (scraper-shaped)',
      description:
          'Web Player add-on for SkyMovieHD from the Vega provider bundle. Opens https://skymovieshd.xyz inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'joya9tv',
      upstreamValue: 'Joya9tv',
      displayName: 'Joya9tv',
      version: '1.20',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/Joya9tv.png',
      siteUrl: 'https://joya9tv1.com',
      kind: 'gated',
      reason: 'GDFlix shortlink',
      description:
          'Web Player add-on for Joya9tv from the Vega provider bundle. Opens https://joya9tv1.com inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV', 'Browser fallback'],
    ),
    VegaWebProviderData(
      id: 'cinefreak',
      upstreamValue: 'cinefreak',
      displayName: 'CineFreak',
      version: '1.99',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/cinefreak.png',
      siteUrl: 'https://cinefreak.net',
      kind: 'direct-hub',
      reason: 'hubcloud/nexdrive family (scraper-shaped)',
      description:
          'Web Player add-on for CineFreak from the Vega provider bundle. Opens https://cinefreak.net inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'everything',
      upstreamValue: 'everything',
      displayName: 'Everything',
      version: '1.5',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/everything.png',
      siteUrl: 'https://downloadeverythingfromeverywhere.com',
      kind: 'gated',
      reason: 'Turnstile ticket (unsolvable)',
      description:
          'Web Player add-on for Everything from the Vega provider bundle. Opens https://downloadeverythingfromeverywhere.com inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV', 'Browser fallback'],
    ),
    VegaWebProviderData(
      id: 'movielinkdb',
      upstreamValue: 'movielinkdb',
      displayName: 'MovieLinkBD',
      version: '1.01',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/movielinkdb.png',
      siteUrl: 'https://ex5wfv.movielinkbd.li',
      kind: 'direct-hub',
      reason: 'hubcloud/nexdrive family (scraper-shaped)',
      description:
          'Web Player add-on for MovieLinkBD from the Vega provider bundle. Opens https://ex5wfv.movielinkbd.li inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'mxplayer',
      upstreamValue: 'mxplayer',
      displayName: 'MX Player',
      version: '1.3',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/mxplayer.png',
      siteUrl: 'https://www.mxplayer.in',
      kind: 'open-api',
      reason: 'public JSON/HTML API',
      description:
          'Web Player add-on for MX Player from the Vega provider bundle. Opens https://www.mxplayer.in inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'youtube',
      upstreamValue: 'youtube',
      displayName: 'YouTube',
      version: '1.4',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/youtube.png',
      siteUrl: 'https://www.youtube.com',
      kind: 'html-scrape',
      reason: 'server-rendered listing',
      description:
          'Web Player add-on for YouTube from the Vega provider bundle. Opens https://www.youtube.com inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'kartoons',
      upstreamValue: 'kartoons',
      displayName: 'Kartoons',
      version: '1.10',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/kartoons.png',
      siteUrl: 'https://kartoons.to',
      kind: 'encrypted',
      reason: 'WebCrypto/encrypted ids',
      description:
          'Web Player add-on for Kartoons from the Vega provider bundle. Opens https://kartoons.to inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Anime', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: '1flex',
      upstreamValue: '1flex',
      displayName: '1Flex',
      version: '1.0.6',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/1flex.png',
      siteUrl: 'https://www.1flex.org',
      kind: 'unknown',
      reason: 'no clear signal',
      description:
          'Web Player add-on for 1Flex from the Vega provider bundle. Opens https://www.1flex.org inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'rareanimes',
      upstreamValue: 'rareanimes',
      displayName: 'Rareanimes',
      version: '1.0',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/rareanimes.png',
      siteUrl: 'https://www.rareanimes.foo',
      kind: 'gated',
      reason: '3-step link-safety gate',
      description:
          'Web Player add-on for Rareanimes from the Vega provider bundle. Opens https://www.rareanimes.foo inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Anime', 'Movies', 'TV', 'Browser fallback'],
    ),
    VegaWebProviderData(
      id: 'durbinlive',
      upstreamValue: 'durbinLive',
      displayName: 'DurbinLive',
      version: '1.4',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/durbinLive-square.jpg',
      siteUrl: 'https://durbinlive.live',
      kind: 'html-scrape',
      reason: 'server-rendered listing',
      description:
          'Web Player add-on for DurbinLive from the Vega provider bundle. Opens https://durbinlive.live inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'livetgtv',
      upstreamValue: 'liveTgTv',
      displayName: 'LiveTG TV',
      version: '1.6',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/liveTgTv.jpg',
      siteUrl: 'https://livetgtv.lovable.app',
      kind: 'open-api',
      reason: 'public JSON/HTML API',
      description:
          'Web Player add-on for LiveTG TV from the Vega provider bundle. Opens https://livetgtv.lovable.app inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Movies', 'TV'],
    ),
    VegaWebProviderData(
      id: 'anidream',
      upstreamValue: 'aniDream',
      displayName: 'AniDream',
      version: '1.2',
      iconUrl:
          'https://cdn.jsdelivr.net/gh/Zenda-Cross/vega-providers@main/assets/aniDream.png',
      siteUrl: 'https://anidream.to',
      kind: 'open-api',
      reason: 'public JSON/HTML API',
      description:
          'Web Player add-on for AniDream from the Vega provider bundle. Opens https://anidream.to inside Exalere so the site\'s own search and player can run in the embedded web player.',
      tags: ['Web Player', 'Web', 'Anime', 'Movies', 'TV'],
    ),
  ];
}
