# Build 00027 — UI Beauty Update

Skye tested build 00026 on her TV (player redesign approved —
"good job on the player") and sent photos plus a nine-item
checklist. Every item below is hers; the build is NOT published
(no GitHub push, no release, no Timeline update) — she tests
first, as with 00026.

## Item 1 — No truncated text anywhere

- **Drawer Premium line:** the drawer widens 320 → 400
  (panel, all row highlights, divider 264 → 336, slide
  animations re-keyed to −400); the Premium label goes
  272 → 352 wide. The worst labels `PremiumLabel()` itself
  can generate — a 999-day countdown ("Premium: 999 d 23 h
  59 m left", est 341), "Premium: Needs Payment" (289) and
  the em-dash fallback — all fit, asserted in
  tests/test27_fit.brs against new TextFit constants
  (DrawerW / PremiumLabelW / PremiumFontPx).
- **TextFit goes channel-wide:** new stand-ins
  (TextFitSmallPx 24 / MediumPx 32 / LargePx 44),
  TextFitLines/TextFitFitsLines wrap estimation, and a full
  label audit (table in the W1 workstream notes): Live TV
  header actions pulled inside the safe edge (search ends
  exactly at 1216; the "Search Channels" label was indicted
  by 2px and its box widened to 188), guide/grid status
  lines moved to [64, w1152], programme titles and the
  Details title get code step-downs when the estimate
  overflows, grid titles step down for long list names
  (names are capped at 60 chars by lib/Lists.brs and still
  overflowed at Large), hero meta widened 760 → 1000
  (indicted by 4px).
- **Hero title:** no longer ellipsizes — it wraps to two
  lines (TextFitHeroTitlePlan), meta/desc shift down on
  two-line titles, and a title needing more than two lines
  at Large steps to Medium.
- **Categories dialog:** tightened to a strict safe inset —
  panel [360,84] 560 wide (360..920), list/title/hint at
  x392 width 496, itemSize [496,52]; the program-info panel
  was verified compliant and pinned. Every static label and
  a corpus of long category names fit under the estimator.
- **Poster row titles:** PosterCell's title is now a
  three-line wrapped box (poster 166×146, title [5,156]
  h60, progress bar riding the poster box at y147) and
  steps its font down for the longest titles via
  PosterCellTitleFontPx (24 → 18 → 16, sized system font):
  "Home Alone 2: Lost in New York" fits three lines at
  full size; LOTR fits at 16; the extended corpus
  (incl. Harry Potter, Star Wars Ep III) fits at its
  decided size. Nothing ellipsizes.
- **Account credit:** measured ~461px in its old 380 box
  (centred overflow could pass the screen edge). Box
  widened to 472, right-aligned to end at x1232 flush with
  the portrait. The placement — one of exactly two credit
  placements — did not move.

## Item 2 — Rounded list cards

TextCell's square Rectangle is now a baked rounded card:
assets-src/bake_text_cell.py (modelled on bake_sub_card.py)
renders channel/images/text_cell.png at 2x (352×440,
14px radius at 1x, exact old fill 0x1C2947, faint edge).
The focus frame is unchanged and reads cleanly around the
14px radius. No code depended on the old Rectangle.

## Item 3 — Posters fit without crop

loadDisplayMode scaleToZoom → scaleToFit on PosterCell,
Details cover, and Details backdrop (16:9 art in a 16:9
box renders identically). Live TV icons/preview and the
Account/Login avatars were already scaleToFit.
**Single justified exception, kept deliberately:** the
Home hero backdrops (heroBackdrop / heroBackdropB) stay
scaleToZoom — the hero is a 1280×336 ultra-wide banner
background, and fit would letterbox 16:9 art into the
centre ~600px, breaking the full-bleed billboard and its
baked gradient. A structural pin asserts these are the
ONLY two scaleToZoom posters left in the channel.

## Item 4 — Tips & Help redesigned

New pure-logic lib/HelpPages.brs holds all copy as three
pages of blocks plus a pager state machine; TipsScreen
builds styled labels per page (LargeBold title, MediumBold
section heads, Small body lines, 34px pitch) inside the
x64 / width-1152 safe column — every page ends above the
footer (computed ends 574/580/608 vs footer 632). Page
dots (accent for current) + "N of 3" + the hint "Left and
Right turn the page · Press Back to return." Navigation:
Right/Left turn pages; Left on page 1 still opens the side
menu (the channel-wide edge rule). Copy is the plain-
language rewrite from the brief — short lines, no jargon,
and it describes 00027 as built: episodes appear when a
season is highlighted, "The pause button only pauses. It
never chooses.", no previous-episode control is mentioned
(there isn't one). tests/test27_tips.brs asserts every
block of every page fits 1152 (worst page: 764) and the
full pager walk.

## Item 5 — "Prev Ep" removed (Skye-ordered)

Removed end to end: the "prevep" item, its label, the
"jumpprev" action, the hasPrev state and the
PlayerPanelSetEpisodes flag, the PlayerScreen handler and
m.prevS/m.prevE plumbing, and the prev glyph case. The
control row is painted dynamically from the items list and
re-centres itself; the widest row is now five controls.
**Next Ep verdict: genuinely works** — traced in source
from the links reply's next_episode_* fields through the
spec handoff to jumpEpisode(), which fetches and plays the
target and refreshes the next pointers so it chains. Its
one caveat is data: the item appears only when the
service's links reply carries next_episode_number > 0.

## Item 6 — Play/Pause never selects (Skye-ordered)

PlayerKey treated "play" as "OK" in four branches; with a
control highlighted, the remote's Play/Pause button fired
it (Skye's accidental episode jump). Now, with the panel
visible in any mode, "play" returns one new action,
"playtoggle": the screen cancels any scrub WITHOUT
committing, closes the subtitle menu WITHOUT selecting
(via the ordinary closeSubMenu, preserving the 00025
focus rules), then toggles play/pause with the existing
show/hide shapes. Panel-hidden Play behaviour and the
chain-failed retry branch are unchanged (audited, kept,
and commented as such). No "pause" key string exists —
Roku reports the key as "play". tests/test27_player.brs
pins Play at every focus position (including Next Ep) and
re-pins OK activation.

## Item 7 — Seek bar, professional (Skye-ordered)

The doubled red lines in her scrub photo were the accent
fill plus the barFocus underline 4px below it. barFocus is
deleted everywhere. Track/buffer/fill remain three layers
on ONE line ([72,586], height 4 — pinned). The knob is now
a single centred computation (20px focused, 22px
scrubbing, always centred on y588 and the fill edge) and
is the bar's only focus cue. The scrub preview label moved
from mid-screen to above the knob (260 wide, x clamped to
follow the fill edge); its text is unified to
"Jump to H:MM:SS" (the live variant's " in this program"
suffix dropped — the value is already program-relative).
Elapsed/remaining labels unchanged. Scrub mechanics
identical.

## Item 8 — Panel open defaults to Play/Pause (Skye-ordered)

The panel state persisted its focus index across
hide/show, so a reopen could land on the seek bar or +10s
and the next OK would seek. New lib entry point
PlayerPanelOpen(state, nowMs, isLive) = PlayerPanelShow +
selection reset to "playpause" (mode "bar", scrubbing
cleared, via the existing focus-by-id machinery). The four
genuine open paths use it (OK "pauseshow", the reconcile
"show" application, handlePlayToggle's show branch, the
showPanel helper); the three clock-refresh callers
(openSubMenu / closeSubMenu / onSubFocused) keep plain
PlayerPanelShow — pinned by scoped structural checks and
by host tests that replay the bug: stale focus on "ff" →
hide → open → OK returns "resumehide", never a seek.

## Item 9 — Subtitle menu fixed (Skye-ordered)

- **Containment:** the list was rendering past its card on
  her firmware. subList is now exactly 7 rows
  (height 292, bottom 440) AND carries
  clippingRect="[0,0,272,292]" — BrighterScript accepts
  the field on LabelList (0 errors), so the clip is hard
  on any firmware; the list scrolls natively inside it.
- **Footer:** the "OK selects - Back closes" hint stays at
  [912,456] as a true footer — geometry pinned:
  list bottom 440 < hint top 456 < hint bottom 478 <
  card bottom 496. It can never be overlapped again.
- **Labels cleaned (presentation only):** her list was the
  OS re-reporting the Danish sidecar under a decorated
  "(*)Danish" description with a different trackName, so
  the old by-trackName dedupe kept both. PlayerBuildSub-
  Options now strips "(*)" markers, drops exact-trackName
  duplicates, drops cross-source duplicates keeping the
  SIDECAR (subEnforce activates the track the node was
  registered with — the sidecar's caption URL), and
  regroups source numbering: one track per language shows
  the bare name; distinct multiples show "Language",
  "Language 2", … Kept trackNames are byte-identical, and
  PlayerSubPrefIndex still resolves saved preferences in
  the cleaned list (fixture-verified, incl. fallback to
  Off for a dropped duplicate).

## Verification

- Suite: tests/run_tests.sh — bsc 0 errors; library tests
  and every structural stage green; the four 00027 host
  suites (fit 89, tips 147, player 46, player2 64) and the
  five struct27 pin scripts are wired into the suite as a
  build-00027 stage. Final check count in the delivery
  report.
- Eden grade: see BUILD_00027_EDEN_GRADE.md.

## Hardware-unproven (as always, her TV decides)

Flat-control legibility items carried from 00026; the
sized-font step-down rendering in PosterCell (Font node
with font:SystemFontFile); LabelList clippingRect
behaviour on her firmware (bsc accepts the field);
knob-only seek-bar focus legibility; scrub label position
at bar extremes; whether a real many-track title's node
re-report matches the test fixture's shape (the dedupe
tolerates a silent language on either side, but not
mismatched code forms like "da" vs "dan" with differing
base labels); Tips page rendering (built labels/dots);
subtitle rendering and trailer playback carried from
00025/00026.
