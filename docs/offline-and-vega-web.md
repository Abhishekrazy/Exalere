# Offline player and universal Vega web fallback

## Accent palette

Exalere now ships **12 accent colors** (Crimson, Cyan, Amber, Emerald, Violet,
Pink, Blue, Orange, Teal, Lime, Indigo, Gold) via `AppAccentPalette` in
`lib/ui/theme/app_tokens.dart`.

- Change the accent from **Settings → Appearance → Accent Color** or the
  profile editor swatches.
- The choice is stored per app (`ui_accent_color_index`) and applied to both
  light and dark themes as `primaryAccent`, `borderFocus` and `colorScheme`.
- The first four indexes keep the original semantic colors for compatibility.

## Offline player (device, SD card, USB / pendrive)

A dedicated **Offline** destination is available in desktop rails, the TV
sidebar and the mobile bottom navigation.

- Lists videos indexed by Android MediaStore across all external volumes
  (internal storage, SD cards and USB OTG drives).
- On Windows, scans removable drives in a background isolate, shows the
  detected removable roots, and opens picked files immediately.
- **Open videos** invokes the native picker:
  - Android / Android TV: Storage Access Framework (`ACTION_OPEN_DOCUMENT`,
    `video/*`, multi-select, persistable URI permission).
  - Windows: Win32 multi-select video picker (`GetOpenFileNameW`).
- Android `content://` URIs are passed straight to `media_kit`, which opens
  them through its own `AndroidContentUriProvider` file-descriptor helper
  using the granted MediaStore/SAF read permission. Nothing is copied to the
  app cache and no `DATA` column path is required, so multi-GB USB videos play
  without extra storage. `preparePlayablePath` only normalizes `file://` URLs.
- Selecting a card launches `PlayerScreen` directly with an `Offline` stream
  source. No network resolution or metadata lookup is required.
- **Recently played and Back navigation.** The Offline tab shows a persistent
  Recently played section for local/USB videos, reconstructed from the active
  profile's watch history with resume position and progress bar. When a video is
  opened directly as the Windows root player, Back replaces it with the app's
  Offline tab instead of calling a dead `Navigator.pop`; normal tab-launched
  players still pop back to their previous route.

### Windows double-click / Open with

The Windows installer's opt-in **fileassoc** task registers the
`Exalere.VideoFile` ProgID and adds Exalere to the `Open with` lists for common
video extensions. It never overwrites an existing default video app and is
unchecked by default; uninstall removes the registered values. The runner
forwards command-line arguments to `main(List<String> args)`: when an existing
video file path is passed, `ExalereApp` uses `LocalVideoLauncher` as its home,
which returns `PlayerScreen` directly with no home/navigation screen in
between.

Exalere is single-instance on Windows. Launching a second time — for example
double-clicking another video while Exalere is already open — sends the new
path to the running window through `WM_COPYDATA`, which forwards it to Dart's
`com.exalere/local_media` `openLocalVideo` callback and pushes the player
directly. The window queues the path natively until Dart calls the
`readyForOpenPaths` handshake, so a launch arriving during startup is not lost;
the second process exits after the path is accepted.

### Android permissions

`AndroidManifest.xml` requests `READ_MEDIA_VIDEO` (Android 13+) and
`READ_EXTERNAL_STORAGE` (max SDK 32). Android 14+ also requests
`READ_MEDIA_VISUAL_USER_SELECTED`; a partial media grant is accepted and the
scan lists the videos the user allowed. The Offline screen detects that
partial state and shows a **Limited access** banner with **Allow all videos**
to request full `READ_MEDIA_VIDEO` access (or keep using **Open videos**/SAF
for files outside the selection). The permission prompt is requested from the
native `com.exalere/local_media` channel on first scan; its result resumes the
scan.

## All Vega providers

The upstream Vega provider bundle lists **68 providers**. Exalere now carries
all of them in its store catalog:

- **24 native engines** — existing native scrapers/API engines (including the
  updated MovieBox engine).
- **44 Web Player fallbacks** — generated into
  `lib/services/scrapers/vega_web_providers.g.dart` from the upstream manifest,
  `urls.json`, triage data and source-derived domains. Each has its own
  installable `<id>://engine` add-on.
  Regenerate this file (requires the Vega provider bundle checkout at
  `.tmp_vega/vega-providers-main`) with:

```powershell
python tool/generate_vega_web_providers.py
```

Web fallback add-ons (`VegaWebPlugin`) are explicitly homepage web-player
add-ons (`Catalogue only`, no fabricated title search) and work with the
existing in-app `WebPlayerScreen`:

- The provider's own site is loaded in the embedded browser (Android WebView
  or Windows WebView2), including JavaScript and media playback.
- Each declares one catalog row that opens the provider's own canonical
  `siteUrl` generated into the catalog. Exalere never quietly forwards a title
  query to a third-party search engine and does not pretend to resolve
  subject-specific streams for these sites; a provider with no canonical URL
  yields no stream rather than a guessed search page.
- The synthetic source uses `format: 'Web Player'`, so the player routes it
  directly to the Web Player without trying to resolve a direct media URL.
- Sites requiring a real browser session, Cloudflare challenge or native web
  player can therefore run as they do in a browser; native deprecation/URL
  safety policy still applies.

The checked-in `community_addons.json` and `docs/plugins.json` catalogs are
updated by the generator and the store adds a **Web Player** category filter.

## Validation status

- Automated: accent palette, provider coverage/catalog membership, web-player
  source routing, local item parsing, command-line path detection, local URI
  accessibility checks, Offline screen rendering/partial-access banner, and the
  Dart `openLocalVideo` callback path are covered by unit/widget tests.
- Builds: Windows debug runner and Android `github` debug APK compile cleanly.
- Windows: a smoke test launched two debug instances with spaced temp video
  paths; the first stayed alive and the second exited through the single-instance
  handoff. Native queueing until the `readyForOpenPaths` handshake prevents an
  early launch from being dropped.
- **Still requires a physical-device pass before release:** Android MediaStore
  and SAF `content://` playback through media_kit (including seek, restart and
  persisted SAF permission after app restart) has been compile- and
  unit-validated here, but no Android device/emulator was connected in this
  environment. The 44 web fallback add-ons are homepage browser shortcuts, not
  native scrapers; interactive playback on each site depends on that site's
  behavior inside WebView/WebView2.
