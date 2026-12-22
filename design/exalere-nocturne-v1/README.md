# Exalere — Nocturne

**A late-night repertory cinema, in software.**

This is a design direction created from scratch in the OpenDesign / `ui-design` workbench. It is intentionally design-only: no Flutter source, theme tokens, playback code or production assets were changed.

---

## The design proposition

- **For whom:** night-owl film lovers who want one good film to settle into — not an endless feed of thumbnails.
- **The moment to remember:** arriving at a screen that feels like walking into a small, velvet-dark cinema: a single programme card under an arched proscenium, one title taking up real space, and the rest of the evening waiting quietly below.
- **Where it comes from:** a darkened movie theatre — bottle-green velvet walls, warm lamp-cream light, the orange of a projector flame, and a small acid-lime signal that the link is healthy.

Nocturne treats **sources and playback as part of the atmosphere**. A healthy stream is “Projection ready”, the selected source is a lit exit sign, and the player’s advanced settings — audio enhancements, sync delays, subtitle appearance, playback speed — live where they belong: tucked into **More**, within reach, never in the middle of the frame.

---

## The screens

All desktop screens are designed at **1280 × 800**. The mobile companion is **390 × 844**.

| Screen | File | What it shows |
| --- | --- | --- |
| Tonight | [home.html](home.html) | An editorial “tonight only” feature hero with an arched frame, a clear resume state and a quiet four-film programme strip underneath. |
| Discover | [discover.html](discover.html) | A searchable collection with mood filters, a featured collection, four original one-sheet posters and a short editorial notes strip. |
| Film detail | [title.html](title.html) | *The Quiet Hours* — synopsis, credits, resume progress, a bespoke one-sheet and a **Where to watch** shelf that makes source health legible. |
| Player | [player.html](player.html) | An immersive playback frame with chaptered timeline, subtitle preview, accessible transport controls, fullscreen at bottom-right, and the **More player options** flyout open. |
| Library | [library.html](library.html) | The watchlist as a calm list, with tabs for Continue watching / Already watched / Playlists / Downloads and an offline downloads panel showing ready and in-progress items. |
| Mobile — Tonight | [mobile.html](mobile.html) | The same voice at thumb scale: 54 px status area, editorial hero, two-tap primary action, four-tab bottom bar and 34 px home indicator safe area. |

Open the folder in the design workbench and the screens sit side by side. Every navigation link between the screens works as a real link, so the core loop can be walked by hand: **Tonight → film → player → back**, and **Discover → film**, **Library → player**.

---

## Design system

### Colour

All colour comes from tokens in [tokens.css](tokens.css). No screen paints a raw hex value outside that token sheet.

| Token | Value | Role |
| --- | --- | --- |
| `--bg` | `#07110F` | Evening velvet — the base room |
| `--bg-deep` | `#040B09` | Deep edge / player floor |
| `--surface` | `#0D1A17` | Card and field surface |
| `--surface-2` | `#132521` | Raised surface / art base |
| `--surface-3` | `#1A302A` | Quiet highlight |
| `--text` | `#F2EDDF` | Lamplight cream — primary ink |
| `--text-soft` | `#CDD5C8` | Reading text |
| `--muted` | `#94A79D` | Secondary ink |
| `--faint` | `#6F8379` | Tertiary ink |
| `--line` | `#253A33` | Hairline borders |
| `--primary` | `#FF6B3D` | Projector flame — the one action / selected state |
| `--primary-ink` | `#220D05` | Ink on the flame |
| `--lime` | `#B9E56D` | Healthy source / ready state |
| `--amber` | `#F1C27A` | Lamp glow inside artwork |
| `--danger` | `#FF8E7A` | Error reserve |
| `--info` | `#8FB7E8` | Informational reserve |

The accent is deliberately rationed: orange is for the primary action, the live/selected state and the film’s punctuation. Lime means “working” or “ready”. Everything else is cream on dark green, so the eye always knows where the evening’s next action is.

### Typography

Nocturne uses four **local system faces**, written into a token stack with graceful fallbacks. (The design plugin’s font and photo libraries were offline for this session; no network fonts or stock imagery were injected.)

- **Display — `Bodoni MT`** with Didot / Georgia fallback. High-contrast, editorial, poster-like. Used for film titles, big page statements and the chrome on one-sheets.
- **Body and UI — `Candara`** with Corbel / Segoe UI fallback. Warm humanist sans; used for synopsis copy, controls and lists.
- **Labels — `Franklin Gothic Medium`** with Bahnschrift / Segoe UI fallback. Tracked uppercase for navigation, eyebrow labels, buttons and state tags.
- **Metadata — `Cascadia Mono`** with Consolas fallback. Timecodes, frame notes, credits and tabular numbers.

Each screen uses at most **seven distinct font sizes**, with nothing below **11 px** on desktop. Titles carry the scale; everything else resolves into a small, calm set of label, body, and sub-head sizes.

### Space, shape and material

- 4 / 8 px base rhythm; 44 px desktop side gutters and a 72 px top bar (92 px left inset to clear the desktop window controls).
- Mostly sharp, 2–4 px corners; the only large curves are the **arched proscenium** (hero artwork and featured collection) and the circular player controls. This makes the artwork feel projected into a proscenium rather than filed into a card grid.
- Thin cream hairlines at 10–22 % opacity; raised panels use layered green surface steps before any shadow.
- **Grain** is a low-opacity procedural SVG noise overlay, not a bitmap. There is no frosted-glass clutter; blur is reserved for the player flyout and floating chrome.
- Art direction is entirely **original CSS / inline SVG artwork**: rain on glass, sodium streetlamps, wet rails, lit windows and graphic one-sheet typography. It gives the product a recognisable hand and avoids the generic stock-poster carousel.

### Signature motifs

1. **The arch** — a lit proscenium containing one film frame.
2. **Perforation rules & frame numbers** — programme counts are “03 more tonight”, shots are “Frame 001 · 35mm · 1.66:1”, and columns are separated by film-strip rules.
3. **Programme language** — Tonight, After the feature, Where to watch, Projection, Offline for later. The app speaks like a cinema programme, not a content feed.
4. **Status as light** — source health uses luminous dots and small signal bars: lime `Working`, orange `Web Player`, hollow `Checking…`, grey `Not tested`.

### Motion

Motion is feedback only: a slow breathing pulse on the orange signal lamp in artwork, 180–240 ms hover transitions on buttons and cards, a 120 ms press compress, and the player timeline tooltip. `prefers-reduced-motion` collapses everything to near-instant. No content fades in from zero on load.

### Interaction model

- **Tonight:** Play feature → player; View notes or the arched still → detail; programme cards → detail; full programme → Discover; search → Discover.
- **Discover:** the collection card and all four posters → detail; mood chips and filter button are shown in a selected/all state with a visible count; notes → detail.
- **Detail:** Play film → player; each source tile → player. Four realistic states are shown together: selected direct·4K, web-player, checking, and not tested, so the design handles the real source-health problem rather than pretending every source is equal.
- **Player:** click-to-toggle transport, chapter ticks and a timestamp tooltip, Audio & Subtitles, More (shown open), and fullscreen at the far bottom-right. **More** contains Audio enhancements, Audio sync delay, Subtitle sync delay, Subtitle appearance & styling, and Playback speed — exactly the settings that should stay out of the main transport row.
- **Library:** Watchlist / Continue watching / Already watched / Playlists / Downloads tabs; downloads live inside the library rather than as a separate destination. Offline panel shows ready and 62 % in-progress downloads and storage budget.
- **Mobile:** 44 px minimum touch targets, four-tab bottom bar, fixed 34 px safe-area inset, and vertically scrollable content inside the viewport (no page-level overflow).

---

## Validation

Checked with the design workbench’s headless browser:

- `home.html`, `discover.html`, `title.html`, `player.html`, `library.html` — **1280 × 800: pass**, no overflow, contrast, tap-target, window-control or navigation issues.
- `mobile.html` — **390 × 844 in app preview: pass**, touch targets ≥44 px, content scroll has 32 px breathing room above the tab bar.
- All internal screen links resolve to existing files.

Screenshots of every screen are in [exports/](exports/).

---

## Notes, limits and what is intentionally untouched

- **Design only.** Nothing in `lib/`, `test/`, `android/`, `windows/` or any production design token file was modified.
- **Offline asset libraries.** The design plugin’s built-in photo and font libraries were unavailable because “素材库不联网” is on. Turning that switch off would allow the workbench’s bundled photos and fonts to be used; this concept instead leans into bespoke CSS/SVG artwork and local system faces. The artwork is fictional, and so are the film titles, directors and cast.
- **Fonts on other platforms.** The mock-ups name Windows-resident faces in [tokens.css](tokens.css). Fallbacks (Didot / Georgia, Corbel / Segoe UI, Consolas) keep the hierarchy intact elsewhere. Production use should choose appropriately licensed equivalents.
- **Not yet designed here:** a 10-foot TV layout, settings screens, playlist detail, live TV and additional player states. The system is built so those can follow without a new visual language.

---

## Files

```
design/exalere-nocturne/
├── tokens.css     colour, type and shared primitives
├── app.css        screen layouts, original art, motion, responsive mobile rules
├── home.html
├── discover.html
├── title.html
├── player.html
├── library.html
├── mobile.html
├── exports/       rendered screenshots (1280×800 and 390×844)
└── README.md
```
