# Production Release — build 00017

The production-ready release of the Viu Roku channel. The
playback/data core is the one proven on the owner's TV in
build 00015 ("perfect! this functions!") and polished in
00016; this build replaces the navigation layer and the list
features per the owner's production order after her 00016
test, and fixes the two visual defects her photos showed.

Created by @SkyeProbably on Instagram.

## What changed

1. **Left side menu replaces the top-row menus.** The top
   menus kept stealing OK presses meant for posters (on the
   search screen, selecting a movie popped the keyboard). The
   fix is by construction: the poster screens now contain no
   menu/search Button nodes at all — HomeScreen's menu is
   deleted, GridScreen's New Search button is deleted — so
   focus on those screens can only be the content, and OK can
   only open the focused poster. Navigation lives in a
   Netflix-style left drawer owned by the scene (Home, Search,
   My Lists, Live TV, Account): press Left at a screen's left
   edge to open it; while open, the scene consumes every key,
   so nothing leaks to the screen underneath.
2. **\* is quick search.** No screen consumes the \* key
   anymore; it bubbles to the scene, which opens the search
   keyboard from anywhere (except Login and the Player) and
   submits into the normal results flow — reusing the results
   grid when one is already on screen.
3. **Add to List on Details.** A third actions button opens a
   list picker: each list shows a check mark if the title is
   in it, picking toggles membership, and "New List..." names
   a new list (keyboard) and adds the title to it. The button
   reads "In My List ✓" when the title is in any list. Play
   and Favorites are unchanged.
4. **My Lists replaces Categories.** The Categories entry and
   the tags/taglist grid modes are removed. Users create
   named lists (keyboard dialog), rename them, delete them
   (with confirmation), browse a list's titles as posters that
   open Details normally, and remove titles from Details or by
   re-picking in the picker. Storage is a general lists store
   in the channel registry (`lib/Lists.brs`); **existing Watch
   Later saves migrate automatically** into a list named
   "Watch Later" on first run — nothing saved is lost.
5. **Focus frame, not a red box.** The focused-poster
   indicator was a solid rectangle that covered the poster
   art (owner's photos, Continue Watching). It is now four
   thin edge rectangles forming an outline — on Home, search
   results, My Lists, and Live TV alike — so the poster stays
   fully visible inside the frame.
6. **Episode picker cleanup.** The season/episode heads
   overlapped the actions row by 10px; the picker block moved
   down clear of the buttons and the reply strip, list heights
   fit exactly two rows, and episode rows show just
   "number. title" (they already did — the debug-ish extra was
   the V8 received-params dump at the bottom of Details, now
   removed; the fail-loud diagnostic for a genuinely broken
   open remains).

## Verification

- `tests/run_tests.sh`: BrighterScript validation **0
  errors**; library suite **272 assertions, all passing**
  (47 new tests for the Lists store: entry validation,
  cleaning/cap, create/rename/delete rules, add/dedupe/order,
  remove, membership, serialize/parse round trip, the Watch
  Later migration resolver, and the store bounds — max 20
  lists, 60-char names); structural guard stages all hold,
  including a new production stage pinning the no-Button
  shape of the poster screens, the scene-owned menu and
  quick search, the Lists API surface, the edge-only focus
  frame, and the episode picker geometry; **388 checks in
  total**.
- Package verified byte-identical to the source tree after
  zipping — and the suite now carries a package-currency
  stage that fails the run if the zip ever drifts from the
  tree again (added in the Eden grade round: the first
  grading pass caught the zip still at build 00016; the
  repackage is what this file ships with).
- Eden grading: 89/100 on the first pass (sole blocking
  defect: the stale zip, above); fix round applied and
  re-graded — see the release record (gate is 95+).

## Honest hardware status

Proven on the owner's TV: sign-in, home rows, details,
playback, search, favorites, resume (builds 00015/00016).
New in this build and **not yet hardware-proven**: the side
menu's open/close and focus return, \* quick search, the My
Lists screens and dialogs, the Add to List picker, the Watch
Later migration against a real 00016 registry, and the edge
focus frame's appearance. The data/playback paths those
features call are the proven ones; the new surface is
navigation and local storage only.
