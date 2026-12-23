/// Providers whose end-to-end stream resolution has been verified live.
///
/// The bar is deliberately mechanical: `test/live_vega_probe_test.dart` must
/// list the provider **and** resolve at least one playable source from it
/// (`flutter test test/live_vega_probe_test.dart --dart-define=LIVE=true`).
/// Anything that cannot resolve a stream stays out of this list and out of the
/// store, per the porting rule in AGENTS.md.
///
/// Adding an id here has consequences that `test/verified_providers_test.dart`
/// enforces: a built-in manifest, a community-catalog entry, a Pages docs folder
/// with icon, an entry in docs/plugins.json and a createPlugin branch.
library;

class VerifiedProviders {
  VerifiedProviders._();

  /// Verified provider ids, in the order they were ported.
  static const Set<String> ids = {
    // Wave 1 — HubCloud-family config ports.
    'zeefliz',
    // Resolves again once its post pages' mdrive.lol/archive hops were linked
    // (checked 2026-11-20, 11 sources).
    'moviesdrive',
    // Back in the badge: the site answers at .vet and its mdisk pages resolve
    // through nexdrive, 10 sources for "dune" (22 x fixed).
    'movies4u',
    // Back in the badge: its real index is rogmovies.cyou (the .one mirror
    // answers 200 with an empty payload), 7 sources for "dune" (22 x fixed).
    'rogmovies',
    // Back in the badge: m1.multimovies.courses answers again after the 504s
    // (checked 2026-11-20, 1 HLS source through the Cineverse proxy).
    'multimovies',
    // Wave 2 — mirror/API engines.
    'internetarchive',
    'torrentio',
    'kisskh',
    // Back in the badge after porting MovieBox-TUI's current API: the
    // `x-client-build` request tag plus resource/v2, resource-position/v2 and
    // `resourceDetectors` parsing replaced the shared 23-second upgrade clip.
    // Live self-test resolves Dune and One Piece (checked 2026-12-23).
    'moviebox',
    // Wave 3 — anime.
    'kickassanime',
    'animestream',
    'animeworld',
    'animesub',
    'anikoto',
    'castle',
    'gokuhd',
    'extraflix',
    'fourkhdhub',
    'vegamovies',
    // Movy's seed endpoint answers again after returning an empty seed
    // (checked 2026-11-20, 1 HLS source).
    'autoembed',
  };

  /// Verified add-ons that only resolve from a residential connection.
  ///
  /// Measured on a GitHub cloud runner (provider monitor, 2026-11-20): these
  /// answer 403 or an empty catalogue from a datacenter IP while playing fine
  /// from home. The monitor therefore reports instead of gating, and a red
  /// nightly run naming one of these is not evidence of a dead site.
  static const Set<String> ipSensitive = {
    'zeefliz',
    'kickassanime',
    'animeworld',
    'extraflix',
    'fourkhdhub',
    'vegamovies',
    'autoembed',
    // Added after the 2026-11-20 monitor run, which resolved 11 of 20 from a
    // GitHub runner while all 20 resolve from home. GokuHD is catalogue-only
    // and its index host is blocked from datacenter IPs; Movies4U and RogMovies
    // answer 403 there.
    'gokuhd',
    'movies4u',
    'rogmovies',
  };

  /// Providers that are listed in the store but currently resolve nothing.
  /// The store tags them so a user is not promised a stream that a dead mirror
  /// cannot deliver. Re-check with the headless self-test before removing an
  /// entry; add the date and what failed.
  static const Map<String, String> unavailable = {
    // Shipped in earlier waves but never verified: each of these fails the
    // four-stage self-test today, so the store tags them instead of offering a
    // play button that cannot deliver. Re-check with
    // `flutter test test/provider_selftest_test.dart --dart-define=PROVIDERS=<id>`.
    'uhdmovies':
        'Catalogue (12 items) and search (8 hits) work, but every download '
        'button is an en.thenaukriadda.in/?sid=<opaque> shortlink — the gate we '
        'do not solve (checked 2026-11-20)',
    'moviesmod':
        'Catalogue (20 items) and search (7 hits) work, but a post leads to '
        'episodes.modpro.blog/archives/<id>, whose HTML and wp-json carry no '
        'mirrors at all (ads and JS only, checked 2026-11-20)',
    'hdhub4u':
        'catalogue parses 41 posts and a stale post host (new2.hdhub4u.free) is '
        'now retargeted to the live one, but the live post page carries no '
        'mirror links at all — only image-host links (catimages.co/image/…) — '
        'so nothing resolves (checked 2026-11-20)',
    // Its store row is keyed by the Exalere namespace, not the engine id.
    'org.exalere.dramachi':
        'Search returns hits, but the post resolves no playable source '
        '(checked 2026-11-20)',

    'circleftp':
        'No declared rows and search returns 0, so nothing can be offered '
        '(checked 2026-11-20)',
    'org.exalere.vidsrc':
        'what it returns are web-player pages (vidsrc.sh/embed/…, nine mirrors), '
        'never a media stream — the app deliberately excludes /embed/ links from '
        'playable sources (checked 2026-11-20)',
    // Its manifest no longer exists, so the add-on cannot even install.
    'com.stremio.thepiratebay.plus':
        'its manifest.json (thepiratebay-plus.strem.fun) no longer answers, so '
        'the install fails (checked 2026-11-20)',

    'animesalt':
        'Series and episode pages answer again (/series/one-piece is 416 KB with '
        'episode links) but the site exposes no catalogue and its search returns '
        '"No results found", so an add-on has nothing to list (checked 2026-11-20)',
  };

  static String? unavailableReason(String providerId) =>
      unavailable[providerId.toLowerCase()];

  static bool isVerified(String providerId) =>
      ids.contains(providerId.toLowerCase());
}
