---
name: ui-work
description: Use when building or modifying Flutter UI, widgets, player sheets, library lists, color and surface styling, icons or glyphs, superellipse shapes and corner radii, Liquid Glass panes, navigation surfaces, async feedback, or user-facing interactions in the Liquid Glass Lossless Music Player.
---

# UI Work Skill (Adapted from FlClash / Prism UI)

## When To Use

Use this skill for all user-facing Flutter UI work in `lib/` and `packages/prism_ui/` (or `lib/ui/`), including:
- Main navigation shell (desktop window chrome + sidebar rail, mobile floating glass dock, mini-player bar)
- Expanded Now Playing sheet, synchronized bilingual lyrics view, queue sheet, and metadata candidate picker
- Library lists/grids (songs, albums, artists, genres, folders, playlists, stats)
- Settings screens (Liquid Glass quality tier switch, Volcengine AK/SK configuration, audio engine settings)
- Surface coloring, dynamic album-art theming, superellipse corner radii, and 120 Hz frame budget compliance

---

## Core Conventions

1. **Draw Structure with Fills, Reserve Color for State (`SurfaceLevel`)**:
   - Every surface steps one level deeper than its parent via `SurfaceScope` and `context.raisedSurfaceLevel`:
     - `page` -> `card` -> `block` -> `inset` (4 levels maximum; `inset` is the floor).
   - Never pick a surface fill via ad-hoc `isInBottomSheet` branches or manual tonal containers (`primaryContainer`, `secondaryContainer`, `tertiaryContainer` are forbidden on cards, rows, and navigation indicators).
   - In dark mode, surfaces only step lighter (`tones 6 -> 15 -> 21 -> 27`) so layers never read as holes. Bottom sheets wrap their content in `ElevatedSurfaceTheme` so dark sheets step one level above the page they cover.
   - Structural borders are forbidden except for:
     1. Keyboard / remote focus rings (`2 dp` primary stroke via `FocusRing`).
     2. Standalone outlined inputs (`AppInputBorder`) or focused form fields.
     3. Desktop window chrome dividers (`Divider.colorOf`: `onSurface` at `14%`, never `outlineVariant`).

2. **Superellipse (Continuous Corner / Squircle) Everywhere**:
   - Every rounded corner MUST use Flutter's continuous superellipse primitives from `shape.dart`:
     - Shapes: `RoundedSuperellipseBorder` (`AppShape.*`), never `RoundedRectangleBorder` or `StadiumBorder`.
     - Clips: `ClipRSuperellipse`, never `ClipRRect`.
     - Decorations: `ShapeDecoration(shape: RoundedSuperellipseBorder(...))`, never `BoxDecoration(borderRadius: ...)`.
     - Canvas: `canvas.drawRSuperellipse(...)`, never `canvas.drawRRect(...)`.
   - Use `AppShape.full` (`radius = 1000`) for pills, capsules, seekbar tracks, and circular buttons.

3. **Corner Radius Scale (Shortest-Side Rule)**:
   - Pick tokens from `AppCorner` / `AppRadius` / `AppShape` by the component's shortest side; never hardcode bare radius literals at call sites:
     | Token | Value (dp) | Shortest Side | Typical Music Player Use |
     | :--- | :--- | :--- | :--- |
     | `none` | `0` | - | Square edges, inner flat edges of grouped rows |
     | `xs` | `4` | Inset blocks | Small audio format badges (`FLAC`, `24/96`), mini spectrum bars |
     | `sm` | `8` | Up to `48 dp` | List row album thumbnails (`40–48 dp`), filter chips, swatches |
     | `md` | `16` | Up to `64 dp` | Interactive chrome: inputs, popup menus, buttons, mini-player artwork |
     | `lg` | `20` | `64` to `180 dp` | Album/artist grid cards, stats cards, candidate match cards |
     | `xl` | `24` | Full-bleed | Grouped song sections, settings sections, notification banners |
     | `xxl` | `28` | Over `200 dp` | Full-player artwork container, sheets, large containers |
     | `alert` | `34` | - | `AlertDialog` (`UIAlertController` continuous corner) |
     | `full` | `1000` | - | Pills and circles: floating dock, transport controls, seekbar pills |
   - Nested concentric corners MUST be derived (`outer = inner + inset`), never assigned a random token.

4. **Liquid Glass & Mandatory 3-Tier Degradation Switch**:
   - All glass surfaces (`NavigationDock`, floating Mini-Player, App Bar `TonalButtonGroup`, `GooSurface` search bar, `PopupMenu`, `AlertDialog`, and Now Playing overlay controls) read `LiquidGlassScope`.
   - Never apply per-widget `BackdropFilter(filter: ImageFilter.blur(...))` inside scrolling lists or grids. Glass panes register with a single ancestor `LiquidGlassHost` which captures and downsamples the backdrop once per frame.
   - Respect the 3 quality tiers in `LiquidGlassMode`:
     - `ultra`: Full shader refraction, bevel chromatic dispersion, dual-pass haze (`28%` sharp + `72%` sigma `15.6` blur), 128-ray `gooPairOutline` droplet morphing.
     - `standard`: Single downsampled frost capture (up to 8:1), no chromatic dispersion or lens warp copy, 64-ray goo outline.
     - `none` (Low-performance / battery-saver fallback): Replaces glass panes with `SurfaceLevel.floatingOf(colorScheme)` opaque fills (`card` in light, `block` in dark) and analytic `drawRSuperellipse` shadows.

5. **Typography, Glyphs & Units**:
   - All text styles come from `AppTextStyle` (`display`, `largeTitle`, `pageTitle`, `title1`, `title2`, `title3`, `headline`, `body`, `callout`, `subheadline`, `footnote`, `caption1`, `caption2`) with `emphasized: true/false`. Never write raw `fontSize:` or `fontWeight:` in feature widgets (except custom lyrics font-size scaling in the Lyrics View).
   - All icons use the vector `Glyph` / `GlyphIcon` / `AnimatedGlyph` system on a 24-unit grid (`body`, `detail`, `line` roles), outlined by default (`fill: 0`) and filled (`fill: 1`) inside filled buttons or active navigation destinations.
   - Always specify and document logical dimensions in **`dp`**, never `px` (reserve "physical pixel" for raw device-pixel calculations).

6. **Press, Hover & Motion Physics**:
   - List rows and cards use `PressSurface` with `PressLook.ink` (`10%` `onSurface` state layer over `200 ms`, plus `InkSparkle` shader on Android, and `4%` `onSurface` hover on desktop pointers). List cells and cards never scale on press.
   - Buttons use `PressLook.tint` (fading to `75%` opacity in light mode, mixing `20%` white in dark mode, with a `150 ms` touch delay inside scrollable views).
   - Floating glass controls, alerts, and bar button groups use `ElasticPress` / `ElasticHover`.
   - Navigation transitions (`CardPageRoute`), bottom sheets (`SnapSheetRoute`, `mass: 3, stiffness: 1000`), and alerts (`stiffness: 522.35, damping: 45.71`) use critically damped springs. Modals dim with `ColorScheme.modalScrim` (`20%` light / `48%` dark) and never blur the full screen behind them.

7. **120 Hz UI Frame Budget (`8 ms` per frame)**:
   - Anything that moves drops **0 frames while moving** and **at most 1 frame at start**.
   - **Lazy Lists Only**: Library song lists, album grids, lyrics lines, and candidate lists MUST use lazy slivers (`SliverPrismList` / `PrismListView` with fixed `itemExtent` or `estimatedItemExtent`), never `Column` or eager `ListView(children:)`.
   - **Narrow Rebuild Scopes**: Watch specific fields with `provider.select(...)` or `MemoBuilder`. The playback position ticker (`positionMs`) and audio spectrum/waveform MUST be isolated inside their own `RepaintBoundary` and `Consumer` widgets so 60/120 Hz progress updates never rebuild the Now Playing sheet or song list.
   - **Transition Holds**: Hold live library scan refreshes while a route is moving (`RouteMotionHoldMixin`), keep `cacheExtent: 0` until route motion settles (`ArrivalCacheExtentMixin`), and freeze inactive page keyboard insets with `KeyboardInsetHold`.
   - **Off-Isolate Heavy Work**: Directory scanning, audio tag extraction, LRC parsing/merging, image resizing, and FLAC atomic write-back run in Rust worker threads via async `flutter_rust_bridge` calls—never synchronously on the UI isolate.

---

## Verification Checklist Before Completing UI Tasks

- [ ] No circular corner APIs (`RoundedRectangleBorder`, `ClipRRect`, `BoxDecoration(borderRadius:)`, `drawRRect`, `StadiumBorder`).
- [ ] All surfaces resolve fill colors from `SurfaceLevel` / `SurfaceScope`; no `primaryContainer` slabs on cards or rows.
- [ ] All 3 Liquid Glass tiers (`ultra`, `standard`, `none`) render cleanly in both Light and Dark (and Pure Black) themes.
- [ ] Async actions (LRCLIB search, MusicBrainz lookup, Volcengine connectivity test, FLAC write-back) separate domain state, minimum display hold (`600 ms`), tap policy while busy, and `finally` cleanup.
- [ ] `flutter analyze` passes with zero issues and widget tests verify light/dark rendering and interaction states.
