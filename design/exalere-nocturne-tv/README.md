# Exalere — TV design, Signal Red edition

**Design only. TV only for now. Target: Android TV / Fire TV at 1920 × 1080 (960 × 540 dp at xhdpi).**

This folder is the current Exalere TV direction. It started as the green “Nocturne” TV redesign and was then pushed further in a second pass requested by the user: add the missing TV destinations, and move from an all-green art-directed theme to the familiar streaming look — a black room, white type, a single red action, big cinematic rows. The theme is called **Signal Red**. It is Exalere's own wordmark, copy and artwork; no third-party logo, UI or artwork is copied.

Open a screen from this folder in the design workbench or a browser at 1920 × 1080:

| # | Screen | File | What it covers | Focus ring drawn in capture (design mock) |
| --- | --- | --- | --- | --- |
| 01 | Home | [home.html](home.html) | Tonight's feature, Continue watching, New from your sources | Resume from 00:42:10 |
| 02 | Search & browse | [search.html](search.html) | Query “night”, voice/clear, result filters, 8 results with source tags | First result, The Quiet Hours |
| 03 | Live TV | [live.html](live.html) | Channel **categories** rail, category filters, M3U playlist management link, channels grid | First channel, Exalere Sport 1 |
| 04 | Film detail | [title.html](title.html) | Feature info, Resume/My List, Where to watch with source health, More like this | Resume from 00:42:10 |
| 05 | Player | [player.html](player.html) | Chaptered timeline, transport controls, Audio & Subtitles, More options open | Audio enhancements inside More |
| 06 | My Library | [library.html](library.html) | Watchlist grid, watchlist tabs, persistent Quick access Downloads panel | Low Meridian card |
| 07 | Downloads | [downloads.html](downloads.html) | Full Downloads manager, inside Library: filters, storage, offline play, pause/cancel, failed/retry | Play offline on The Quiet Hours |
| 08 | Sources | [sources.html](sources.html) | Source manager, inside Settings: four source-health states, details, Check now / Move up / Disable / Remove, Add source | Northlight row |
| 09 | Settings | [settings.html](settings.html) | Settings root with eight hash-targeted panels: seven real Exalere sections + Sources; Content & Playback is the default | Parental Controls toggle (each section has its own first-control focus when targeted) |

Exports: [exports/overview.jpg](exports/overview.jpg) and `exports/01-home.jpg` through `exports/09-settings.jpg`.

## What changed in this pass

### 1. From green-green to a streaming-style Signal Red theme

- Near-black room: `--bg #08080a`, surface steps `#141416 → #1d1d21 → #2a2a30`; borders are translucent white, not green.
- White ink and warm-neutral greys; one signal-red action colour: `--primary #e50914` (hover `#f6121d`). Primary buttons and focused primary buttons are red with white text; the focus ring stays white.
- Green is now reserved for **healthy/ready status dots and labels** only (`--lime #46d369`). Amber marks web-player items, red marks failures/live/progress.
- Display type is now **Roboto Bold**, not the old Noto Serif: film titles are big white sans headings with a red full-stop, and section headings are bold sans. Roboto (Regular/Medium/Bold) and Roboto Mono (Regular/Medium) are the only bundled faces, with licences in `fonts/`.
- Top bar is calmer: red Exalere wordmark, Home · Search · Live TV · Library, then a settings gear, clock and avatar. The old source-health pill was removed too; health lives in Settings → Sources (and the Where to watch panel).
- Original CSS/SVG still art was regraded into a wider cinematic palette (midnight blue, violet, crimson, amber) so the page no longer reads as a wall of green. The hero film frame `assets/quiet-hours-wide.svg` was recoloured from green/teal to midnight blue and amber.

### 2. Live TV is now built around TV channel categories

The current Exalere Live TV screen already filters IPTV channels by **Category**, Country, Languages, Favorites, M3U Playlists and Search (see `lib/ui/screens/live_tv_screen.dart` and `lib/models/live_channel.dart`). This design makes Category the primary way to browse:

- A persistent **Categories** rail on the left with All channels (120), **Sports 26** (selected), News 20, Movies 22, Entertainment 18, Kids 10, Music 12, Documentary 12.
- A category-first channel grid on the right: 15 Sports channel cards visible (3 rows × 5), each 16:9 with resolution + LIVE tag, channel monogram, channel name and Sports / English meta.
- Category toolbar: **Worldwide** (country), **English** (language), **Favorites**, **Playlists**, and channel search.
- A “3 M3U playlists · Manage →” link goes to `settings.html#live-tv`, which selects the Live TV & Stream Plugins panel where Custom M3U Playlist / Live TV Playlist / Content Discovery Source live.
- Channel names, counts, logos/monograms and category numbers are fictional prototype data. The category model reflects the real app filter; real IPTV categories are generated from the M3U playlist and will vary. No fake “on now” schedules or programme data are used.

### 3. Settings — mapped to what Exalere actually has today

The current TV Settings implementation is `lib/ui/widgets/settings/tv_settings_view.dart`. It is a scrollable root list grouped into these sections:

| Current TV Settings section | Items in the current app |
| --- | --- |
| Profiles & Local Sync | Viewer Profiles · Local Wi-Fi Sync · Web Remote · Storage & Cache |
| Appearance & Themes | App Theme · Interface Scale · Corner Style · TV Interface Mode |
| Content & Playback | Parental Controls · External Player Handoff · Default Audio Language · Auto Skip Intro · Auto Next Episode · Auto-Play Trailers · Only Available Content · Video Decoder |
| Live TV & Stream Plugins | Custom M3U Playlist · Live TV Playlist · Content Discovery Source |
| Add-ons & Updates | Add-ons · Refresh Add-on Catalog · Check for Updates · Auto-Check for Updates |
| Diagnostics | View Captured Log |
| Support & About | Support & Donate · About Exalere |

The Settings design keeps those real section names and item counts in the left rail, and adds **Sources** as the entry point for the source manager that used to sit in the top bar. All eight root sections now have a preview panel. Pure-CSS `:target` hash switching shows the matching panel and moves the red active-rail highlight to that section — no script is used:

- `settings.html#profiles-sync` → Profiles & Local Sync (Viewer Profiles, Local Wi-Fi Sync, Web Remote, Storage & Cache)
- `settings.html#appearance` → Appearance & Themes (App Theme, Interface Scale, Corner Style, TV Interface Mode)
- `settings.html` / `#content-playback` → **Content & Playback** (default; the eight real items below)
- `settings.html#live-tv` → Live TV & Stream Plugins (Custom M3U Playlist, Live TV Playlist, Content Discovery Source)
- `settings.html#sources` → Sources panel (Northlight, VidSrc, Orion Streams, Local P2P with health states and an **Open Sources** button to [sources.html](sources.html))
- `settings.html#addons`, `#diagnostics`, `#support` → Add-ons & Updates, Diagnostics, Support & About

The default **Content & Playback** panel uses those eight real item labels, descriptions and control types:

- Parental Controls (filter 18+ titles from catalogues and search) — off, focused.
- External Player Handoff (forward streams to VLC or Just Player) — off.
- Default Audio Language (auto-select for movies & series) — English.
- Auto Skip Intro — on.
- Auto Next Episode (advance when current ends) — on.
- Auto-Play Trailers (backdrop trailers on details) — off.
- Only Available Content (filter feeds/search to active streaming plugins) — on.
- Video Decoder (Hardware, software, or automatic decoding) — Auto (Recommended).

Switch/select values shown are one example profile; the actual app defaults and saved values come from its providers. Item labels and counts on the seven real panels come from the current TV Settings code; Content & Playback uses exact source strings, while brief descriptions on the other panels are paraphrased where the app uses longer or dynamic copy. The current app opens each item in its own TV subpage; those deeper subpages are not drawn yet. The Sources panel is a design addition, not a current Flutter settings section.

### 4. Navigation is decluttered; Sources and Downloads now live where they belong

- **Top bar:** Home · Search · Live TV · Library + Settings gear. Sources and Downloads are no longer top-bar tabs.
- **Sources → Settings:** Settings' left rail has a **Sources** entry (4 installed; red count) that opens the `#sources` panel; its **Open Sources** button (the control carrying the mock focus ring when that panel is targeted) opens [sources.html](sources.html). The source manager keeps the gear marked current and its **← Settings** crumb points back to `settings.html#sources`. In the player, the source pill is a status readout only; the separate “Choose a different source” circle button is the in-player control for that flow (its overlay is not drawn).
- **Downloads → Library:** The Library's **Downloads 6** tab, the Quick access panel's **Manage downloads** button and the per-item download rows all lead to [downloads.html](downloads.html). That screen keeps **Library** active in the top bar and shows a **← Library** crumb. The Library quick access rows now mirror the Downloads page: The Quiet Hours (Ready), A Room Facing North (Ready), Salt & Static (62% Downloading) and Night Bus 44 (Failed).
- **Live TV** remains a top-level tab because it is a channel source of its own; its M3U Playlist controls point to Settings.

## D-pad and focus model

Every screen has exactly one high-contrast white focus ring plus a red glow where the control is a primary action. In this static prototype the ring is drawn with the `.tv-focus` CSS class: it is a **design-only visual mock, not live DOM focus management** (the final HTML has no scripts). The `:focus-visible` selector is also defined for the eventual real UI. The order below is the focus-order specification for implementation; the eventual Flutter screen must move real D-pad focus into the active panel and restore it on Back.

- Home: first focus on Resume; Down moves into Continue watching; Right follows the shelf.
- Search: click/OK opens query; filters are a competing row group; Down enters results, first result focused.
- Live TV: focus starts on the selected category's first channel card; Left returns to Categories (selected = Sports); Up reaches filter tools; OK plays channel.
- Film detail: Resume is focused first; Down reaches Where to watch; source tiles keep their selected state distinct from focus.
- Player: focus on paused/playing controls; More opens as an overlay; Audio enhancements is the first focused tool; Back closes More.
- Library: tabs are a separate row group; Down enters the watchlist; the Quick access panel is reached from the right/tabs; Manage downloads opens the full Library → Downloads screen.
- Downloads: filters are Up; Down moves through rows; Row 1 Play offline is focused; row actions are Pause/Cancel, Retry/Remove or Play offline/Delete; Back returns to Library.
- Sources (Settings → Sources): row list is left; Down moves rows; Right reaches the detail actions; Add source sits below the list; Back returns to Settings.
- Settings: Up/Down moves along the left rail; OK follows the rail link (e.g. `#live-tv`, `#sources`), which shows that panel and moves the active highlight; Right must move actual focus into the panel. The mock draws its focus ring on the intended first control of each panel: Content & Playback → Parental Controls switch; Profiles & Local Sync → viewer-profile select; Appearance & Themes → App Theme select; Live TV & Stream Plugins → Custom M3U Playlist select; Sources → Open Sources; Add-ons & Updates → Add-ons select; Diagnostics → View log; Support & About → Donate. Back returns to the rail/item. Live focus handoff is implementation work, not wired in this design.

## Visual system

- Artboard: **1920 × 1080**, 96 px side gutters, 104 px top bar. 8–14 px radii; 2 px interactive borders.
- Text scale at 1920: **28 / 32 / 40 / 64 / 112 px** = **14 / 16 / 20 / 32 / 56 sp** at Android TV xhdpi. Minimum visible text 28 px; body/synopsis 28–32 px; page titles 64 px; Home/Film detail hero title 112 px.
- Card titles: single-line with ellipsis on dense shelves; hero titles wrap and the hero grows from its min-height rather than clipping. The full title is always on Film detail.
- Spacing & states: focus ring `outline: 4px solid #ffffff; outline-offset: 5px`; selected source/channel rows use a red border and tinted background; progress bars and played timeline use signal red; failure states use `--danger #ff5c5c`.
- Tokens live in [tokens.css](tokens.css); page layouts, theme override, component states and the three new pages' styles live in [app.css](app.css).
- Fonts are local: `fonts/Roboto-Regular.ttf`, `Roboto-Medium.ttf`, `Roboto-Bold.ttf`, `RobotoMono-Regular.ttf`, `RobotoMono-Medium.ttf`, with Roboto-OFL.txt and RobotoMono-OFL.txt. No system-only font is required.
- App artwork is original CSS studies plus one SVG hero frame carried over from the earlier design; film titles, people, channels, counts, download sizes and source names are fictional prototype data. No stock photography.

### Readability and measured contrast

**Minimum text at 1920×1080:** 28 px (14 sp on an Android TV xhdpi 960×540 dp layout). Body/synopsis 28–32 px; labels/buttons/chips 28–32 px; section headings 40 px; page titles 64 px; film hero titles 112 px. Settings, Live TV, Downloads and Player stay within 28/32/40/64 px (plus the 112 px hero only on Home/Film detail). The workbench `check_design` pass found no tiny-text issues.

**Measured WCAG 2.x relative-luminance contrast** (sRGB values from the actual tokens):

| Pair | Ratio | Use |
| --- | --- | --- |
| `#ffffff` on `#08080a` near-black | 20.01:1 | primary text |
| `#ffffff` on `#141416` card surface | 18.40:1 | titles/labels on cards |
| `#a7a7b0` muted text on `#141416` | 7.71:1 | metadata/descriptions |
| `#84848d` faint text on `#141416` | 4.96:1 | tertiary notes (≥ 4.5:1) |
| `#ff7a80` accessible red text on `#141416` | 7.31:1 | menus/links/active counts where red is text |
| `#ff666d` accessible red text on `#141416` | 6.46:1 | progress %, live-status text, tool values |
| `#ff5c5c` failure red on `#141416` | 6.08:1 | Failed/error text |
| `#46d369` healthy green on `#141416` | 9.45:1 | Working/Ready status |
| `#f5c56b` amber on `#141416` | 11.46:1 | Web player state/rating |
| `#ffffff` on `#e50914` signal red | 4.79:1 | primary button/chip labels |

`#e50914` on `#08080a` is 4.17:1. It is therefore **not** used for normal-sized body copy: raw signal red is restricted to the ≥ 32 px bold wordmark, the 112 px hero full-stop, filled action backgrounds with white labels, and non-text accents. Red text at small sizes uses `#ff7a80` / `#ff666d` / `#ff5c5c` above. The focus ring is `#ffffff` at 4 px with a 5 px offset: 20.01:1 against the page near-black and 18.40:1 against card surfaces; on focused primary red buttons the offset leaves the white ring over the dark surrounding room. `check_design` reported no contrast findings; these ratios are computed from the token hex values for the evidence the automated checker does not print.

**Scaling:** the 1920×1080 artboard equals 960×540 dp at Android TV xhdpi; logical dp/sp values (28 px → 14 sp, 32 → 16, 40 → 20, 64 → 32, 112 → 56) are the implementation contract. At 720p the same logical 960×540 dp layout relies on TV density/OS scaling; at 4K it should render the same logical layout and let the platform scale. Neither 720p nor 4K has been independently rendered/previewed here.

## What is designed vs. what is real

**Real, read from the Flutter app to ground this design (no Flutter files changed):**

- TV Settings section names, item labels/counts, descriptions and Yes/No option semantics from `tv_settings_view.dart`; settings module list from `settings_screen.dart`.
- Live TV's category/country/language/favorites/playlists/search filter model from `live_tv_screen.dart`, `live_tv_filter_bar.dart` and `live_channel.dart`; IPTV channel fields (category, language, country, resolution, logo, stream URL).

**Design prototype (static HTML/CSS, not wired):**

- All nine screens are static handoff mockups. Buttons like Check now, Pause, Cancel, Retry, Delete and preferences toggles are drawn states, not live logic. Clicking a channel card/Play button opens the existing player mockup. Links resolve to the correct designed screen, but repeated links to the same file are placeholders, not full routes.
- All eight Settings root sections have a preview panel (seven real sections + Sources). Not drawn yet: the deeper D-pad subpages that each setting opens in the current app; the Add source dialog; the audio sync/subtitle style/storage dialogs; the closed-More player state and the in-player source picker. Those remain the next design scope.
- Only **1920 × 1080** has been rendered and checked. The density mapping for 720p/4K is intent; it has not been independently previewed.
- No Flutter implementation was edited. `git show --stat` for this iteration should list only `design/`.

## File map

```
design/exalere-nocturne-tv/
├── tokens.css                 palette, bundled @font-face, TV primitives, original CSS artwork
├── app.css                    page layouts, focus/D-pad states, Signal Red theme, Live/Settings/Downloads styles
├── home.html                  Home / Continue watching / New from sources
├── search.html                Search & browse
├── live.html                  Live TV: channel categories + M3U channel grid
├── title.html                 Film detail / Where to watch / More like this
├── player.html                Player with More options open
├── library.html               My Library / Watchlist + Downloads quick access
├── downloads.html             Library → Downloads manager
├── sources.html               Settings → Sources manager
├── settings.html              Settings root: 8 hash-targeted panels (7 real + Sources)
├── assets/
│   └── quiet-hours-wide.svg   midnight-blue/amber hero frame
├── fonts/                     Roboto + Roboto Mono + OFL licences
├── exports/                   01-home.jpg … 09-settings.jpg + overview.jpg
├── page-settings.json         Design workbench metadata (bigscreen, 1920×1080)
└── README.md
```

## Validation

- `check_design` on all **9 screens × 1920 × 1080**: **no issues** — no overflow, overlap, text-out-of-box, contrast, tiny-text or broken-link findings; every page is exactly one viewport tall (1080 px). In addition, all seven non-default Settings panels were each loaded through a temporary hash-setting preview copy and passed the same layout checks at 1920×1080; those temporary copies (and their hash-setting scripts) were deleted. The final design source contains no scripts (pure HTML/CSS/SVG).
- Every default screen shows one mock focus ring drawn with the `.tv-focus` CSS class; every targeted Settings panel shows its ring on the intended first control. **These are static visual mock states, not real DOM focus:** the prototype has no script/runtime focus handoff. The D-pad section above is the focus-order specification for implementation. All internal links checked by the workbench resolve to an existing screen, including `settings.html#live-tv` and `settings.html#sources`.
- Type audited: minimum 28 px; per-screen distinct sizes 3–5 (limit 7).
- Measured contrast ratios are in the Readability table above; green is status-only, raw `#e50914` is fill/large-display only, and small red text uses the lighter accessible reds.
- Manual visual inspection at 1920×1080, per screen: all nine default screens in `exports/` were viewed. Per Settings panel: Content & Playback was viewed via the default capture; Profiles & Local Sync, Appearance & Themes, Live TV & Stream Plugins, Sources, Add-ons & Updates, Diagnostics and Support & About were each viewed via a temporary hash-target preview and also passed `check_design`. So all **8 Settings panels** have both visual inspection and layout checks; only the nine default screens are kept in `exports/`.

## Known limits / next scope

- Static prototype only; not connected to Flutter or provider APIs. Labels/controls are grounded in current TV Settings but values are illustrative example-profile state. All eight root Settings panels are drawn; deeper Settings subpages are still to design.
- Live TV names/counts/art are fictional; real categories are derived from the loaded M3U playlist. No programme-guide data or playback streams are included.
- Add source dialog, Settings subpages, in-player source picker and deeper player submenus are not drawn yet.
- 720p and 4K rendering have not been separately previewed.
- No Flutter implementation files were changed. This is a design-only handoff.
