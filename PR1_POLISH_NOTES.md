# Public Release 1 — Polish Build 00016 Notes

Build: `viu-channel.zip`, 93,157 bytes, md5 `0aad2d17461fa64062d778b797180809`,
manifest `build_version=00016`. Zip verified byte-identical to `channel/`
(unzip + `diff -r` clean, excluding `bsconfig.json` and `channel/out/`).
Tests: **293 checks green, bsc 0 errors** (full `tests/run_tests.sh`).

No PR1 behaviour was regressed: Parser's boxing-proof getters, the
TMDB/VixSrc fallback, native callFunc navigation, the red `#FF3131`
accent and the menu credit "Created by @SkyeProbably on Instagram"
are untouched, and their existing guards still pass.

## Item 1 — Overlap fixes

Root cause R-1: `MainScene.navigate()` appended new screens without
hiding the previous one, and Home/Grid/Account/Login had no opaque
background, so the screen underneath showed through (Home's logo,
menu, status, row header, poster titles and credit visible over the
search Grid in Skye's video). Fixes:

- `MainScene.brs navigate()`: previous stack top gets `visible = false`
  after the new screen is appended; `goBack()` sets the revealed
  screen `visible = true` before focusing it.
- `<Rectangle id="screenBg" 1280×720 color="0x0B1020FF"/>` added as the
  first child of HomeScreen, GridScreen, AccountScreen, LoginScreen XML
  (Details already had one).
- MainScene M-1: the scene-level `statusLabel` (full width at y340,
  drawn over every screen, only ever set to `""` — verified: the sole
  caller was `updateStatus("")` in `navigate()`) was **deleted**, along
  with `updateStatus()` and its call.

Per screen:

- **Details D-1/D-2:** season/episode heads moved to y352; season and
  episode lists to y384 with `height="94"` (they previously had no
  height and steamrolled the raw strip/status); `rawLabel` to
  [48,490] with height 168; `detailStatus` to [48,670] with
  `ellipsizeMode="on"`. The 120-char body cap in `showRaw` is unchanged.
- **Details D-3:** meta line now labels its parts — `IMDb X` and
  `Rated Y` — joined with `" • "` instead of adjacent bare numbers;
  `metaLabel` gained `ellipsizeMode="on"`.
- **Details D-4:** two scrims — [284,44] 952×224 `0x0B1020B3` behind the
  title/meta/description block, and [36,340] 1208×372 `0x0B1020CC`
  behind the season/episode/raw/status block — so small text no longer
  sits directly on the bright backdrop photo (the audit confirmed there
  was no duplicate label; the "double render" was the photo).
- **Details D-5:** the fail-loud screen now keeps a two-line human
  message in `descLabel`; the verbatim params dump and failing-step
  diagnostic go to `detailStatus` and the raw strip instead of
  overflowing the 130px description box.
- **Details D-7:** cover Poster gained `loadDisplayMode="scaleToZoom"`.
- **Home H-1:** `homeStatus` moved from [700,32] (which overlapped the
  menu Account button) to [700,696], width 532, height 20, right-aligned
  with ellipsize; credit width narrowed to 620 so the two bottom lines
  don't collide. The status text "…Press * for the raw reply." was
  reworded (the * key no longer opens a raw-reply page — see Item 3).
- **Home H-3 / Grid G-6:** the focus Rectangle is re-appended after the
  cells in `renderRows()`/`renderGrid()`, so neighbouring cells can no
  longer paint over its side strips.
- **Home H-4:** dynamically created row headers now set
  `font="font:SmallBoldSystemFont"`.
- **Grid G-5:** `gridStatus` gained `ellipsizeMode="on"`.
- **Account A-1:** `acctBody` gained `wrap="true"` (plus the R-1 bg).
- **Login L-1/L-2:** `maxWidth="500"` on email/pass/sign-in buttons;
  `height="28"` on email/pass labels.
- **Player P-1:** `playerStatus` moved from y676 (inside the native
  Video trick-play band) to [48,628], with `ellipsizeMode="on"`.
- **TextCell nit:** `cellTitle` moved to [12,84] with height 104.

## Item 2 — Search focus fix

Mechanism (from the investigation): the New Search button's
`showFocusFootprint="true"` drew a white footprint while it was *not*
focused, indistinguishable from focus; real focus was asserted exactly
once, synchronously inside `closeQueryDlg()`, and never when results
rendered — so after a search, true focus stayed on the button while
arrow keys bubbled to the grid's `onKeyEvent`. Pressing OK was then
consumed by the focused button and re-opened the KeyboardDialog (the
accidental dialog in Skye's video).

Fixes in GridScreen:

- One `applyFocus()` helper holds the focus logic; it is called from
  `onFocusChanged()`, `closeQueryDlg()`, and `setItems()` (after
  `renderGrid()`). When results load with items, `m.focusTarget="grid"`
  and focus is asserted on the grid.
- Footprint: the permanent variant was chosen — `showFocusFootprint`
  is now `"false"` in GridScreen.xml, consistently. (Home's menu
  footprints were deliberately left alone; they are the intended
  landing indicator there.)
- Empty/error search results deliberately restore the button
  (`focusTarget="newSearch"` + `applyFocus()`), with status text that
  makes the landing intentional. In `onVideosResult()` the restore is
  present in all three error branches — transport error, invalid
  (unparseable) reply, and the non-session envelope-error branch —
  because `onQueryDone` has already set `focusTarget="grid"` by then,
  so any error return without the restore would leave focus asserted
  on an empty/stale grid. (The envelope branch originally lacked it;
  that was Eden defect D-1, fixed below.)
- `closeQueryDlg()` re-entrancy: `m.queryDlg` is invalidated **before**
  `Close=true` is set (mirroring DetailsScreen's quality-dialog
  pattern), and focus is restored exactly once, after invalidation.
- Preserved: Down button→grid, Up top-row→button, Back pops via
  MainScene. The Down-escape and Up-to-button transitions now also go
  through `applyFocus()`.

## Item 3 — * help page removed; * is now Watch Later

**Why local:** there is no native watch-later endpoint. API_SPEC.md's
favorites surface is only `save/favorite`, `remove/favorite` and the
`save/stream/favorite` / `remove/stream/favorite` variants
(ApiUrls.ApiFavorite) — a different feature with different semantics,
so Watch Later was **not** aliased to it. The list is stored locally
in the registry section `SessionSection()` ("viu") under the single
key `"watchlater"`.

- New `channel/components/lib/WatchLater.brs`:
  `WatchLaterLoad()` (defensive — empty/invalid stored value → `[]`;
  parses via `ParseJsonBody`; keeps only AA entries with
  `GetIntCI(videoId) ≠ 0`; also returns `[]` if the registry section
  itself is ever invalid), `WatchLaterSave()` (Write + Flush),
  `WatchLaterContains(id)`, `WatchLaterToggle(item)` → true if the
  item is in the list after the call. Entries are stored in the
  VideoToAA shape `{title, cover, background, year, videoId, isSeries,
  isLive, liveUrl}`, deduped by videoId, newest first (Unshift),
  capped at 50 with oldest evicted.
- `WatchLater.brs` is loaded after Parser.brs in Home/Grid/Details XML
  and is in the `run_tests.sh` brs invocation file list.
- * handlers (`key="options"`):
  - Home: toggles the focused row item (guarded on empty rows), status
    "Added to Watch Later: …" / "Removed from Watch Later: …".
  - Grid: if focus is on New Search → "Pick a title first, then press
    * for Watch Later."; in tags mode (or live tags stage) → "Watch
    Later works on titles, not categories."; otherwise toggles the
    focused item; in `mode="watchlater"` the grid reloads in place
    after a toggle.
  - Details: toggles the current title, built from screen state
    (painted detail name preferred over the nav title); the fail-loud
    state is guarded with an explanatory status.
- Reachability: a 5th Home menu button "Watch Later" navigates to
  `grid` with `{"mode":"watchlater"}`; GridScreen's new branch titles
  it "Watch Later" and loads the local list with the empty message
  "Your Watch Later list is empty - press * on any title to add it."
  Opening an entry needs no new code (the stored shape is exactly what
  `selectFocused()` already navigates with). GridScreen
  `onFocusChanged()` refreshes the list in place if its count changed
  while away (e.g. a toggle made on Details).

DebugScreen removal checklist, as executed:

- [x] `debug` removed from MainScene `ScreenComponent()` map.
- [x] `showDebug()` deleted from MainScene.brs; `debugTitle`/`debugBody`
      fields and the `showDebug` function entry deleted from
      MainScene.xml.
- [x] `channel/components/DebugScreen.brs` and `DebugScreen.xml` deleted.
- [x] Write-only debug stashes stripped in the same pass:
      `m.debugBody`/`m.debugPath` (Home, Grid), `m.debugNav` (Home,
      Grid), `m.debugDetail`/`m.debugLinks`/`m.debugSeasons`/
      `m.debugTmdb` (Details). Details' on-screen raw strip
      (`showRaw`/`rawLabel`) is untouched — it is a visible Details
      feature, not the * page. Details' `m.debugNavParams` remains
      because the visible raw strip and the fail-loud diagnostic use it.
- [x] Guard: no `showDebug` or `DebugScreen` references remain anywhere
      in `channel/` (structural check in the suite).
- DebugScreen audit item DB-1 is moot — the screen no longer exists.

## Tests

- Full suite green: **293 checks** (`grep -c "^ok -"` over the run),
  bsc 0 errors, exit 0.
- New structural stage "build 00016 polish guards" (35 checks, incl. the 6 Eden-round guards):
  navigate/goBack visibility, screenBg in all four XMLs, no
  showDebug/DebugScreen anywhere in `channel/`, `applyFocus()` exists
  and is called from `setItems`, footprint `"false"` in GridScreen.xml,
  WatchLater functions/key/cap-50/Unshift/id-filter, WatchLaterToggle
  call sites in all three screens, WatchLater.brs script tags, the
  watchlater menu/grid wiring, Details list height 94 / rawLabel
  height 168, and the `Rated ` meta label.
- Watch Later *library* assertions could not run under the host `brs`
  interpreter: `CreateObject("roRegistrySection", …)` returns invalid
  there (verified by probe — `.Write` errors), the same limitation
  Session.brs has always had. Per the brief, the library is covered by
  the structural guards above instead; its load/save paths are on the
  unproven-on-hardware list below.
- Failing-on-old-code evidence: run against the PR1 (build 00015) zip,
  the new guards fail — the old tree contains `showDebug` in
  MainScene/HomeScreen, ships `components/DebugScreen.brs`, and has no
  `visible = false` in MainScene.brs.

## Eden re-grade fix round (87/100 → fixes for D-1/D-2/D-3)

Eden graded the first 00016 package 87/100 (FAIL) with three bounded
defects; only those were touched:

- **D-1 — search focus divergence on envelope errors:** the
  non-3/4 envelope branch of GridScreen `onVideosResult()` now has the
  same `if m.mode = "search"` restore (`focusTarget="newSearch"` +
  `applyFocus()`) as the transport-error and invalid-reply branches.
  A structural guard counts exactly 3 such restores inside
  `onVideosResult`. The overclaiming sentence in the Item 2 section
  above was corrected to match.
- **D-2 — Details lowerScrim painted over the buttons:** the
  `lowerScrim` node moved from after the actions LayoutGroup to right
  after `titleScrim`, before `cover`. Final DetailsScreen.xml children
  order: screenBg, backdrop, titleScrim, lowerScrim, cover, titleLabel,
  metaLabel, descLabel, actions, seasonHead, seasonList, episodeHead,
  episodeList, rawLabel, detailStatus. Geometry unchanged
  ([36,340] 1208×372); the scrim is now behind the buttons, the heads,
  lists, raw strip and status — and, as a side benefit, behind the
  cover poster whose bottom 40px it also used to cover. A structural
  guard pins lowerScrim's line number before the actions group's.
- **D-3 — * toggle misreported no-ops:** Home and Grid * handlers now
  mirror the Details guard — an item with `videoId <= 0` and
  `liveUrl = ""` gets "This title cannot be saved to Watch Later." and
  the toggle result is never interpreted. Home additionally refuses
  while `m.onMenu` is true ("Pick a title in the rows first, then
  press * for Watch Later."), and Grid on an empty list now says
  "Nothing here yet - press * on a title to add it to Watch Later."
  instead of staying silent. Structural guards pin all four.

After the fix round: **293 checks green, bsc 0 errors**; zip rebuilt
from the fixed tree (manifest still 00016), 93,157 bytes, md5
`0aad2d17461fa64062d778b797180809`, byte-identical verified
(unzip + `diff -r` clean).

**Eden re-grade of the fixed package: 97/100 — PASS** (Correctness
29/30, Completeness 20/20, Edge Cases 14/15, Security 15/15,
Readability 9/10, Verification 10/10). Eden independently re-ran the
suite (293 checks, bsc 0 errors) and the byte-identical zip check,
verified D-1/D-2/D-3 fixed in source with no regressions and no new
defects. Her only deductions: the D-1/D-3 structural guards pin counts
and strings rather than control flow (logic verified correct in
source; guard-strength debt), and Home's empty-rows * press still
returns silently (pre-existing, outside the bounded fix scope).
Build 00016 is cleared on code; Skye's TV is the next gate.

## Unproven on hardware (nothing here is claimed as hardware-verified)

- Everything in this build: it has not run on Skye's TV.
- The R-1 visibility hide/show and the new scrims/backgrounds (layout
  is pinned by geometry + structural guards only).
- Search focus behaviour after results render, and the KeyboardDialog
  close/re-entry path.
- Watch Later end-to-end: registry persistence across channel restarts,
  the 50-item cap, refresh-on-return, and opening a stored entry.
- Details' remapped season/episode/raw/status layout with a real
  many-episode series.
- All of PR1's still-unproven items (details/playback/search on device)
  remain unproven.
