# Build 00026 — Modern Player

Public Release V2 line. Manifest `build_version=00026`; Account
version line "Version: Public Release V2 — Modern Player
(build 00026)". Built from the owner's TV photos of 00025:
Details action buttons truncating, Season 2 focused while
Season 1's episodes still showed, and the glass shadow band
behind the player controls called "terrible". Eden grade:
**95/100 PASS** (BUILD_00026_EDEN_GRADE.md). NOT published —
private test build; no GitHub push, no release, no Timeline
update.

## Item 1 — Menu fit

- New pure library `lib/TextFit.brs`: conservative per-character
  width estimator (wide 88% / capitals 68% / digits 56% /
  lowercase 52% / narrow+space 32% of font size, +48px button
  padding) and the single-source width constants.
- Details buttons sized by measurement, not minWidth hope:
  playBtn 180→**220**, favBtn 220→**384** ("Remove from
  Favorites" now fits), listBtn 230→**240**; row total 868 ≤
  944 available. `DetailsScreen.brs` init re-applies the same
  constants at runtime; the build26 structural stage pins
  XML == constants.
- Episode head/rows widened 500/560→**820**. Every label
  variant on the screen (Play/Resume/Watch Live/Unavailable,
  Add/Remove from Favorites, Add to List / "In My List ✓",
  season/episode heads, heart-marked long rows) is asserted
  to fit in the host suite (`textfit26`). Dialogs on the
  screen are system dialogs, which auto-size.
- Player side: control labels measured and pinned (longest,
  "Subtitles", fits its 140px slot at a pessimistic
  15px/glyph); control labels carry no ellipsizeMode;
  subtitle rows (272px) fit display names incl. long locale
  names (verified by Eden independently).
- Eden's non-blocking notes for the hardware pass:
  "Remove from Favorites" has 7px headroom and "In My List ✓"
  8px under the estimator's model (76px row slack available);
  drawer "Premium: Needs Payment" / countdown label (~289–341
  est. vs 272px, pre-existing) — check both on TV.

## Item 2 — Season hover episodes

- New pure library `lib/SeasonHover.brs`: focus registers a
  request and bumps a token; per-season cache (re-hover
  answers "cached", no new load); `SeasonHoverShouldApply`
  lets only the latest token for the currently focused season
  paint, discarding stale/out-of-order completions.
- `DetailsScreen.brs`: `seasonList` observes `itemFocused` →
  `onSeasonFocused()` paints episodes for the focused season
  immediately. Episodes ride inside the `seasons/v2` record
  (no per-season endpoint exists), so the load is the same
  `GetArr(season, "episodes")` extraction the click path
  used, factored into shared `paintEpisodes()`; hover and
  selection both bank results via `SeasonHoverStore`; a fresh
  seasons reply resets the hover epoch. Selection/play
  behaviour unchanged and re-pinned. Host tests (`hover26`)
  cover focus→load, cache hit, stale-token and wrong-season
  rejection.

## Item 3 — Player redesign (details: BUILD_00026_PLAYER_NOTES.md)

- The scrim is GONE: `grad_glass_player.png`, `glass_btn.png`,
  `glass_btn_focus.png`, `glass_btn_disabled.png`,
  `glass_panel.png` deleted from `channel/images/`, and their
  bake sections deleted from `assets-src/bake_glass.py` so
  they cannot be resurrected. No legibility band of any kind —
  controls float directly over the video.
- Title block top-left ([72,40], info [72,82]); LIVE badge +
  channel name on the same top line for live TV.
- One thin seek bar: 1136×4, #C1121F fill, small round knob
  (18px, 22px while scrubbing); elapsed time left, remaining
  right, under the bar ends.
- Flat control row: six slots, glyph + label only; focus =
  glyph grows 40→44px, white glyph/label, 3px accent
  underline (disabled shows a slate underline so focus
  position is never ambiguous). No pill backgrounds.
- Subtitle picker: small clean card — `sub_card.png`
  (320×408, near-solid dark, rounded; baked at 2x by new
  `assets-src/bake_sub_card.py`) replacing the 352×480 glass
  panel.
- Mechanics preserved exactly: `lib/PlayerPanel.brs` is
  byte-untouched (D-pad Left/Right never seek, FF/RW seek,
  panel only when paused or OK pressed, 20s auto-hide, scrub
  OK-commit / Back-cancel); the 00025 subtitle engine is
  intact (Iso6391ToRoku, subEnforce, availableSubtitleTracks
  observer, "off" sentinel, releaseSubFocus-before-hide at
  all sites, focus watchdog); replay25 green; the Video node
  is still never focused.

## Item 4 — General improvements

- Safe-area-consistent 72px margins carried through the new
  player layout (title, bar, times, control row).
- Snappier episode switching via the per-season cache.
- Focus position is never ambiguous in the player (slate
  underline on disabled slots).

## Verification

- Full host suite green after packaging (see the delivery
  report for the final count); BrighterScript 0 errors.
- Eden 95/100 PASS — she re-ran the suite, re-computed the
  TextFit estimator independently, verified PlayerPanel.brs
  byte-untouched via git diff, and confirmed no FF3131,
  credits in exactly two places, trailers/Continue Watching
  untouched.

## Unproven on hardware (the owner's TV is the arbiter)

- Flat no-scrim type legibility over bright scenes (the
  brief's explicit design default) and focus underline /
  glyph-grow readability at TV distance.
- The two thin-margin Details labels and the drawer Premium
  label at the TV's real font metrics.
- Subtitle-card (LabelList in 272px rows) rendering on her
  firmware; 4px bar / 18px knob proportions at distance.
- `itemFocused` behaviour when the season list first takes
  focus.
- Everything carried over as unproven from 00025 (subtitle
  rendering itself, trailer playback on device) still stands
  until her TV confirms it.
