# Exalere design explorations

Two folders, in order of the conversation:

- **[exalere-nocturne-v1/](exalere-nocturne-v1/)** — the first desktop/mobile concept. Every screen was captured before the redesign (see its `exports/`). Kept as the “before” record; it is not the current TV direction.
- **[exalere-nocturne-tv/](exalere-nocturne-tv/)** — **current direction: TV only for now.** A 10-foot, 1920 × 1080 redesign in the new **Signal Red** streaming theme: near-black room, white type, red action, bold sans titles. Nine screens cover Home, Search, Live TV, Film detail, Player, My Library, Library → Downloads, Settings, and Settings → Sources.

## Current TV deliverable

Open [exalere-nocturne-tv/home.html](exalere-nocturne-tv/home.html) in a browser or in the design workbench.

Top bar: **Home · Search · Live TV · Library** + Settings gear. **Downloads** now lives under Library (Library → Downloads tab / Quick access → Manage downloads). **Sources** now lives under Settings (Settings → Sources). Both subpages keep their parent tab active and carry a back crumb.

| Screen | File | Focus ring drawn (design mock) |
| --- | --- | --- |
| Home | [home.html](exalere-nocturne-tv/home.html) | Resume from 00:42:10 |
| Search & browse | [search.html](exalere-nocturne-tv/search.html) | First result, The Quiet Hours |
| Live TV | [live.html](exalere-nocturne-tv/live.html) | First Sports channel, Exalere Sport 1 |
| Film detail | [title.html](exalere-nocturne-tv/title.html) | Resume from 00:42:10 |
| Player | [player.html](exalere-nocturne-tv/player.html) | Audio enhancements (More open) |
| My Library | [library.html](exalere-nocturne-tv/library.html) | Low Meridian card |
| Library → Downloads | [downloads.html](exalere-nocturne-tv/downloads.html) | Play offline on The Quiet Hours |
| Settings → Sources | [sources.html](exalere-nocturne-tv/sources.html) | Northlight source row |
| Settings | [settings.html](exalere-nocturne-tv/settings.html) | Parental Controls toggle |

### Notes on the TV pass

- **Settings follows the real app.** The section list, item labels and counts come from the current TV Settings implementation (`tv_settings_view.dart`); the eight Content & Playback items use its exact source strings. Sources is added as a category because it was moved out of the top bar. All eight root sections have a panel switched by hash target (`settings.html#live-tv`, `#sources`, `#profiles-sync`, `#appearance`, `#content-playback`, `#addons`, `#diagnostics`, `#support`); the Sources panel links out to the full source manager. Deeper Settings subpages and the Add source dialog are still to design.
- **Live TV is a channel-category browser.** Categories rail: All channels, Sports (selected, 26), News, Movies, Entertainment, Kids, Music, Documentary; toolbar filters for country, language, favorites, M3U playlists and search; 15 visible Sports channel cards from a 120-channel, 3-playlist example. Names, counts and artwork are fictional prototype data matching the shape of the real IPTV category filter.
- **Theme:** Signal Red `#e50914`, white ink, near-black neutral surfaces; green only for healthy/ready status. Roboto/Roboto Mono bundled; Noto Serif removed. Original hero SVG and CSS thumbnail studies regraded to midnight blue / violet / crimson / amber.

Full notes, real-settings mapping, D-pad model, tokens and validation: [exalere-nocturne-tv/README.md](exalere-nocturne-tv/README.md).

Overview image: [exalere-nocturne-tv/exports/overview.jpg](exalere-nocturne-tv/exports/overview.jpg).

**No Flutter implementation files were changed.** This is a design-only handoff. Only 1920×1080 has been validated; deeper Settings subpages, the Add source dialog and 720p/4K remain next scope.

The rings in these static HTML files are visual mock states drawn with the `.tv-focus` class, not live DOM focus. Real D-pad focus handoff (especially from the Settings rail into the active panel and back) is implementation work; the focus-order specification is in the TV README.
