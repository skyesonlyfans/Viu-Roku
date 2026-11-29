# Build 00028 — Public Release V3 "UI Beauty"

Skye tested build 00027 on her TV, approved it ("good"), and
ordered one final touch, trusting the team with its
execution: poster cells lose their bottom text and the gray
banner. She also authorized publishing this build as the new
Latest release.

## The change — poster cells are pure poster

Her photo (My Lists grid) showed the 00027 state: posters
fit whole inside their boxes, but each cell still sat on the
gray-blue backing plate (0x16203A) with a title label under
the art ("Elf", "Home Alone 2: Lost in New Y…"). Both are
gone:

- **PosterCell.xml rewritten.** The `tile` Rectangle and the
  `cellTitle` Label (plus its `cellTitleSized` step-down
  Font) are deleted, as are the `titleText` interface field
  and the TextFit script include. The Poster now fills the
  whole 176×220 cell at [0,0], still `scaleToFit` — whole
  art, no crop (00027). Aspect slack inside the cell shows
  the screen background, never a backing plate.
- **PosterCell.brs rewritten.** The title handler and font
  step-down wiring are deleted. `onProgress` now measures
  the resume fill against the full cell width.
- **Resume bar kept, repositioned.** The Continue Watching
  progress bar (00024) now rides the cell's bottom edge:
  track and fill at [0,216], 176 wide, same slate track and
  #C1121F fill, same 1%/99% honesty edges.
- **Screens.** HomeScreen and GridScreen no longer write a
  title into poster cells (Home's main rows and the peek
  row; Grid's poster branch). GridScreen's one remaining
  `titleText` write is the TextCell branch — list names and
  the Rename/Delete action cards keep their text by design
  (they have no poster art to speak for them).
- **Geometry deliberately unchanged.** The 176×220
  footprint, 188 pitch, Home row pitch 264, Grid row pitch
  238, page size 12, and the 186×230 edge focus frame are
  exactly as before — the frame now hugs a pure poster.
  The poster art reclaims the 69px the title strip and
  insets used: portrait art renders ~146×220 instead of
  ~97×146.
- **Dead code removed.** TextFit's three poster-title
  helpers (the 00027 step-down decision) are deleted with
  the label they served.

Her design rule, now the channel's: a title is named in
exactly two places — the Home hero (beside its rating) and
the Details page. That is enough.

## Version surfaces

- manifest build_version 00027 → 00028.
- Account version line: "Public Release V3 — UI Beauty
  (build 00028)".
- README title updated to Public Release V3 — UI Beauty
  (build 00028).

## Tests

- New **build28 structural stage** in tests/run_tests.sh
  (25 pins): no tile node, no gray plate colour, no Label
  at all in PosterCell, no titleText field/handler, poster
  fills the cell scaleToFit, resume bar at the cell's
  bottom edge at full width, Home/Grid no longer feed
  titles to poster cells, hero + Details titles intact,
  wall geometry unchanged.
- struct27_fit.sh's PosterCell section superseded to the
  00028 shape (absence pins replace the tile/title pins);
  test27_fit.brs' poster-title corpus retired with the
  label (14 asserts) — the rest of the fit suite is
  untouched and green.
- Current-build pins (manifest, Account line) moved to
  00028 across the prod17/build21/build24 stages.
- **Full suite: exit 0, 1,821 checks** (00027 shipped at
  1,817; −14 retired title asserts, +18 net new pins),
  BrighterScript 0 errors, package currency verified.

## Release body (GitHub v2.3.0)

Title: Public Release V3 — UI Beauty (build 00028)

Body:
Public Release V3 is the UI beauty release: everything
from the Modern Player build and the UI Beauty Update,
plus Skye's final touch — poster cells are now just the
poster.

• No more titles under posters, and no gray banner behind
  them: the artwork fills the whole cell, uncropped. The
  title already appears in the hero beside its rating and
  again on the Details page — that is enough.
• Text never truncates anywhere: the drawer, dialogs,
  menus and rows were measured and fitted (the Premium
  countdown line included).
• Rename/Delete list cards are rounded; every poster in
  the app fits its box without cropping (the wide hero
  banner is the one deliberate exception).
• Tips & Help rebuilt as three short, styled pages in
  plain language.
• Player (from Public Release V2, unchanged here): flat
  modern controls with no scrim, a professional seek bar,
  the panel always opens on Play/Pause, the pause button
  only ever pauses (OK is the only select), FF/RW seek —
  the arrow keys never do — and a subtitle menu that keeps
  its list inside its card with clean language names.
  "Prev Ep" is removed; seasons show their episodes the
  moment you highlight them.

Eden-graded 98/100 PASS, 1,821 checks green. Builds
00026–00027 were tested by the owner on her TV (player
approved, beauty items verified from her photos); the
poster-cell change itself is new in this build.

## Hardware-unproven

- The pure-poster cells themselves: focus-frame legibility
  against busy poster art at TV distance, and the resume
  bar's new full-width position over art.
- Carried over from 00026/00027: flat-control legibility
  over bright scenes, PosterCell-era font rendering (now
  moot for cells), subtitle-list clippingRect behaviour on
  the owner's firmware, the real many-track subtitle node
  shape vs the fixture, trailer playback on device.
