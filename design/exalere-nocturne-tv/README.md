# Exalere — Nocturne TV

**The 10-foot redesign. A cinema you can drive with a remote.**

Design only — no Flutter code, app tokens, gradients or player logic were changed. The earlier desktop/mobile concept was captured in full and kept at [../exalere-nocturne-v1/](../exalere-nocturne-v1/) for comparison.

![Nocturne TV — all six screens](exports/overview.jpg)

---

## Why this replaced the first direction

The first Nocturne concept was made for a desktop window. It was editorial, but the controls were built for reading, not for a sofa: 11–15 px labels, small navigation, no visible remote focus, and a layout that hid the real decisions (resume, source, downloads) in small type.

The TV redesign keeps the room — bottle-green velvet, lamplight cream and projector orange — but rebuilds every interaction for Android TV / Fire TV:

- **10-foot type, mapped to TV units.** At 1920 × 1080 / Android TV xhdpi (960 × 540 dp): **28 px = 14 sp**, **32 px = 16 sp**, **40 px = 20 sp**, **64 px = 32 sp**, **112 px = 56 sp**. Nothing visible is smaller than 28 px; body copy is 32 px. Each screen uses 4–6 distinct sizes (the checker allows 7).
- **Open, bundled fonts — no Windows-only faces.** The screens render with **Noto Serif** (film titles, page titles), **Roboto** (UI, body, labels) and **Roboto Mono** (clocks, timecodes, sync values). Font files and their licence texts are in [fonts/](fonts/); all are open-licensed and locally bundled so the mockup, Android TV and Fire TV use the same families.
- **One obvious action per screen.** Home and Film detail focus **Resume from 00:42:10**. Search focuses the first result. Library focuses the first watchlist title. Player opens **More** with its first tool focused. Sources focuses the installed Northlight source.
- **A real focus state, not a hover state.** Focus is a 4 px lamplight-cream ring (`--focus: #fff8e8`), with a restrained scale/lift on cards and a warm orange halo on primary buttons. Active navigation is shown separately with an orange underline, so “where I am” and “what is selected” never look the same.
- **A persistent top bar with labels.** Home · Search · Library · Downloads · Sources appear on every browse screen, alongside live source health, the clock and a profile button. On a TV, labels stay visible; nothing collapses to an icon-only rail.
- **Content first.** Two rows of six 16:9 cards fill the viewport with progress bars, provider badges and large metadata. Supporting metadata on the 6-column shelves is shortened to `year · runtime` so titles and values stay complete and legible at 28 px.
- **The real Exalere decisions are visible.** Resume progress, four source-health states, a web-player source, source management (check / prioritise / disable / remove / add), in-library downloads with pause and cancel, storage budget and the grouped **More** player tools all have a place on the main path.

---

## Screen set — 1920 × 1080

| # | Screen | File | Focus in this capture | What it proves |
| --- | --- | --- | --- | --- |
| 01 | Home | [home.html](home.html) | **Resume from 00:42:10** | A hero with a clear next action, Continue watching with progress and time left, and a New from your sources shelf with 12 complete cards. |
| 02 | Search & browse | [search.html](search.html) | **First result card** | A real search state (“night”), Voice and Clear controls, source/type filters with counts, per-result provider/quality badges and eight readable results. |
| 03 | Film detail | [title.html](title.html) | **Resume from 00:42:10** | Film facts, synopsis and credits; four actionable sources at a glance (Working, Web player, Checking…, Not tested) and a More like this row. |
| 04 | Player | [player.html](player.html) | **Audio enhancements** inside the open More menu | Subtitle preview, chaptered timeline, large transport controls, Audio & Subtitles, More (open) with the five advanced tools, and a live source status pill that opens Sources. |
| 05 | My Library | [library.html](library.html) | **Low Meridian** card in Watchlist | Tabs for Watchlist / Continue watching / Already watched / Playlists / Downloads. The active Watchlist tab shows a six-title grid; the clearly labelled “Quick access” Downloads panel is persistent and contains playable offline rows, pause/cancel for an active download, storage readout and Manage downloads. |
| 06 | Sources | [sources.html](sources.html) | **Northlight** row in Installed sources | Real source management: Working / Web player / Checking… / Not tested states, a selected-source detail panel, Check now, Move up, Disable, Remove, and Add source. |

All internal links work as static links: Home → Search → Film detail → Player → back; Library cards → Film detail; player status pill → Sources; Downloads links point into the Library downloads panel.

### Final captures

- [01-home.jpg](exports/01-home.jpg)
- [02-search.jpg](exports/02-search.jpg)
- [03-title.jpg](exports/03-title.jpg)
- [04-player.jpg](exports/04-player.jpg)
- [05-library.jpg](exports/05-library.jpg)
- [06-sources.jpg](exports/06-sources.jpg)
- [overview.jpg](exports/overview.jpg)

### Captured before the redesign

The first direction’s full-page captures are preserved, unmodified, at [../exalere-nocturne-v1/exports/](../exalere-nocturne-v1/exports/): Tonight, Discover, Film detail, Player, Library and Mobile. Those were the reference for this redesign.

---

## Remote / D-pad model

The design files show one focused element per screen. That is deliberate: on TV, focus is a single cursor, not a hover effect.

| Screen | On entry | D-pad order | OK | Back |
| --- | --- | --- | --- | --- |
| Home | Resume button | Left/right: Resume ↔ My List; Down: Continue watching row → New from your sources row; Up: top navigation | Opens the player or details | Returns to navigation / exits from top level |
| Search | First result | Left/right walks the result grid; Up returns to the filter chips and search field; Down reaches the second result row | Opens Film detail | Backs out one level; clears query when the field is focused |
| Film detail | Resume button | Left/right: Resume ↔ My List; Down: source tiles; then More like this row | Plays the selected source, or opens the related film | Returns to previous screen |
| Player | First More tool while the menu is open | Up/down through the five tools; Left leaves the menu to the transport row; Right enters values where available | Runs the focused action | Closes More, then exits playback |
| My Library | First Watchlist card | Left/right through cards; Down: next row; Up: tabs; the Downloads quick-access panel sits on the right | Opens film detail, plays a downloaded title, or pauses/cancels an active download | Returns to previous top-level tab |
| Sources | First installed source | Up/down through sources and Add source; Right: selected-source details → Check now / Move up / Disable / Remove | Opens detail / runs the action | Returns to previous screen |

Rules applied to every control:

- Minimum focusable target is **66 × 66 px**; primary buttons are 72 px high; the pause control is 80 px; the `Check now` / single-row actions are 64 px.
- Focus rings use `outline`, never a layout-shifting border, so the grid stays still when focus moves.
- Focused cards lift at 1.035× (1.025× in the denser Library grid) with an opaque shadow; nothing depends on colour alone.
- `prefers-reduced-motion` removes the breathing lamp and blink transitions.
- Hover styling exists for the design-workbench mouse, but no control depends on hover.

---

## Design tokens, type and TV scale

All visual values are in [tokens.css](tokens.css). The final 10-foot type/layout pass is appended to the end of [app.css](app.css).

| Role | Token | Value |
| --- | --- | --- |
| Room | `--bg` / `--bg-deep` | `#06120f` / `#030b09` |
| Raised surfaces | `--surface` / `--surface-2` / `--surface-3` | `#0c1e19` / `#122a23` / `#1b3a30` |
| Primary ink | `--text` | `#f6f1e4` |
| Supporting ink | `--text-soft` / `--muted` / `--faint` | `#d8e0d3` / `#a9baaf` / `#8b9f93` |
| Projector flame | `--primary` / `--primary-ink` | `#ff7448` / `#241008` |
| Focus | `--focus` | `#fff8e8` |
| Healthy source | `--lime` | `#c4ed78` |
| Warning / accent inside art | `--amber` | `#f3c782` |
| Fragile/error reserve | `--danger` | `#ff9c88` |

**Font stacks (bundled in `fonts/`):**

- Display: `Noto Serif` (regular, semibold, italic).
- UI and labels: `Roboto` (regular, medium, bold).
- Clocks, timecodes and sync values: `Roboto Mono` (regular, medium).

**Layout:** 1920 × 1080 fixed stage, 96 px side gutters (5% of width), 104 px top bar; a 6-column shelf grid (18 px gaps) on Home and Film detail, 4-column results grid on Search, 3-column Watchlist plus a 512 px quick-access panel on Library, and a 1080 px source list plus 620 px detail panel on Sources. 8–18 px radii; 2 px borders on interactive cards and buttons.

**Scaling and safe area:** the artboard is 1920 × 1080 = 960 × 540 dp at xhdpi; all screen sizes above are derived from that mapping. For 720p and 4K, implement the same dp/sp layout and let Android TV density scaling render it (no independent reflow): 28 px artboard text is 14 sp on every TV density. The mockups use 96 px title-safe side gutters and keep the top bar within 104 px. Android TV runtime window insets should be honoured for the outermost top and bottom 16 dp; this build has been validated at 1920 × 1080 only, not re-previewed at 720p or 4K.

**Long-title handling:** shelf and card titles are one line with a designed ellipsis (`white-space: nowrap; overflow: hidden; text-overflow: ellipsis`) and tighter tracking on the dense 6-column shelves. The long fictional title **The Glasshouse Tapes** fits the 6-column card at 28 px, and the full name is always available on Film detail. Hero titles use `white-space: normal; text-wrap: balance; overflow-wrap: break-word`; the hero block grows from its min-height instead of clipping, with the shelves following below. For unusually long hero titles, the shelves should scroll in implementation.

---

## File map

```
design/exalere-nocturne-tv/
├── tokens.css                 palette, bundled @font-face, TV primitives, original thumbnail art
├── app.css                    per-screen layouts, focus / D-pad states, final type/scale pass
├── home.html                  Home / Continue watching / New from your sources
├── search.html                Search & browse with filters and results
├── title.html                 Film detail with Where to watch
├── player.html                TV player with More options open
├── library.html               Watchlist + persistent Downloads quick access
├── sources.html               Installed sources + selected-source actions
├── fonts/
│   ├── NotoSerif-*.ttf, Roboto-*.ttf, RobotoMono-*.ttf
│   └── *-OFL.txt              open-font licence texts
├── assets/
│   └── quiet-hours-wide.svg   wide film frame, re-used from the captured direction
├── exports/
│   ├── 01-home.jpg … 06-sources.jpg
│   └── overview.jpg
└── README.md
```

## Validation

- `check_design` at **1920 × 1080** on all six screens: **no issues** — no overflow, overlap, contrast, tiny-text or broken-link findings; every page is exactly one viewport tall (`1080`).
- Type audited per screen: **28 px minimum; 4–5 distinct sizes per screen** (Home, Search, Title, Library, Sources), Player uses 28 / 32 / 40 px. The final `fonts/` bundle is Noto Serif + Roboto + Roboto Mono so no system-only face is required.
- All internal destination files exist: `home.html`, `search.html`, `title.html`, `player.html`, `library.html`, `sources.html`.
- **Focus coverage:** every capture shows one focused control: Home → Resume button; Search → first result card; Film detail → Resume button; Player → Audio enhancements tool inside More; Library → Low Meridian card; Sources → Northlight row. The shared `:focus-visible` / `.tv-focus` style is also defined for top-bar tabs, chips, buttons, source tiles, library tabs and mini download buttons, so the same lamplight ring and orange halo apply wherever focus moves.
- Selected, open, downloading, ready and source-health states are each drawn explicitly on the screen where they matter, distinct from the focus ring.

## Scope, fixed items and honest limits

- **Design only for TV now.** No mobile, tablet or desktop layouts are in this folder; the previous cross-device draft is kept as the v1 record. Nothing under `lib/`, `test/`, `android/` or `windows/` was changed.
- **Review pass addressed:** the type scale was raised from 22/26 px to 28/32 px after a 10-foot usability review; fonts were changed from Windows-only faces to bundled Noto Serif / Roboto / Roboto Mono; a Sources screen and player-source link were added; downloads gained per-item pause/cancel and offline play links inside a persistent but clearly separate “Quick access” panel; the redundant Watchlist-page playlist strip was removed so tab content is unambiguous; card and hero titles have explicit overflow rules.
- **Not wired yet.** This is a static HTML/CSS design handoff for the TV experience; the focus order above describes intent for the eventual TV implementation. Sources actions and download actions are designed affordances, not live logic.
- **Asset note.** Stock photography is not used. The wide film frame is original SVG art carried over from v1; supporting thumbnails are original CSS studies. Film titles, people, durations, ratings and source names are fictional prototype data.
- **Known missing destinations (next design scope):** the `Add source` control on Sources and `Manage downloads` on Library are present as designed affordances but their full flows are not drawn yet. Next screens would cover an Add source sheet (URL / manifest, type, quality, validation, cancel and error states) and a dedicated Downloads manager (active, ready and failed states, retry, remove, storage limits). Audio sync, subtitle style and storage settings sub-sheets, the closed-More player state and empty/error states are also still to design. In this static capture those controls link back to their current screen or play a downloaded row; they are not live logic.
- **Not yet previewed:** 1280 × 720 and 3840 × 2160 rendering. These should be checked on target devices before implementation handoff.
