# Build 00024 — Public Release V2 — Polished (Beta Prerelease, build 00024)

Release status: **BETA PRERELEASE.** This build does NOT
replace Public Release V2 (build 00023, GitHub v2.0.0,
marked Latest). It publishes alongside it as a beta
(v2.1.0-beta, prerelease flag set, NOT Latest). The
Account page reads "Version: Public Release V2 —
Polished Beta (build 00024)".

The owner's order: "now that everything is proven
working... optimize, polish, beautify. create an
interface that compares to modern streaming apps. make
it look perfect and add any final touches that come to
mind." A time-boxed pass (~1 hour of team work), run
under a hard regression line: build 00023 is PROVEN on
her TV ("it all works"), so this build polishes the
presentation layer only. No proven mechanism changed —
playback core, the player's focus discipline (screen
keeps focus, Video node never focused), PlayerKey rules
(D-pad menu-only, FF/RW seek, seek-bar scrub with OK
commit), the timer held-scroll (400 ms hold delay), the
guide, lists, login/save-login, the exactly-two credits
(structural count test intact), and Premium D:H:M all
ship byte-for-byte in mechanism; the only PlayerScreen
diff is status-line wording (§5).

## 1. Resume progress bars (poster richness)

Continue Watching posters now wear the Netflix-style
resume bar. `VideoToAA` carries two new fields —
`resumePos` / `resumeDur`, the viewer's place in
**milliseconds** (the verified wire unit) read from the
history shapes the service actually sends (`cur_time` /
`total_time`, the detail record's
`continue_watching_time`, plus tolerant aliases). The
pure `ResumeFraction` (lib/Parser.brs, host-tested)
turns them into a 0..1 fraction with honest edges: no
duration, no position, or a finished title all read 0 —
no bar. PosterCell gained a slate track + channel-red
fill riding the poster's bottom edge, painted only for
a genuinely in-progress title (fractions under 1% or
over 99% hide it too). Home and Grid feed
`cell.progress` wherever the item carries the fields;
list entries (which have no resume data) simply show
no bar. Whether her Continue Watching rows carry the
time fields on the wire is a data question only her TV
answers — the parser reads every verified spelling,
and rows without them degrade to exactly the 00023
look.

## 2. Hero crossfade (motion)

The Home billboard no longer hard-cuts between
backdrops. A second poster (`heroBackdropB`) loads the
incoming backdrop invisibly; only when it reports
`loadStatus` ready (or failed — a broken image must
not wedge the billboard) do the baked Animation nodes
fade the pair over 250 ms and swap roles.
`swapHeroBackdrop` is now the ONLY writer of backdrop
URIs — the basic paint and the detail enrichment both
route through it, pinned structurally (a direct
`m.heroBackdrop.uri =` write fails the suite). First
paint is direct (nothing to fade from); a settle
mid-fade finalizes the swap instantly (the finalize
path clears its flag before stopping animations, so
the synchronous state observer cannot re-enter and
double-swap); settling back onto the showing title
abandons a stale in-flight load. Animations are
cosmetic only — input is never gated on them.

## 3. Drawer slide (motion)

The side menu glides: 200 ms in from the left edge on
open, 200 ms out on close (Vector2D interpolators on
the drawer's translation). The logical state and focus
change IMMEDIATELY in both directions — keys return to
the content the moment the drawer closes logically;
only the pixels trail. A hide timer removes the group
when the slide-out lands, and it re-checks the logical
open state, so a reopen inside the window can never be
hidden under the viewer. The hard-hide paths used when
a destination is chosen are unchanged (instant, as
before).

## 4. Design-system sweep (applied where it was free)

The channel already shared one spacing rhythm (48 px
margins, 228 px poster pitch, 312 px row pitch — the
00018 pass); this round closed the two type
inconsistencies the audit found: the Grid screen's
title now uses the same LargeBold as the Home hero and
Details titles (was MediumBold), and poster-cell titles
are SmallBold everywhere (was Small), matching the
weight modern apps give artwork labels. Everything
else already agreed; inventing churn there would have
spent the regression budget for nothing.

## 5. Micro-copy sweep (one voice)

One pattern everywhere: state what happened plainly,
then the next action. "Opening failed - please try
again." → "Could not open that title. Please try
again." The Grid's invalid-reply branch no longer
mislabels a parse failure as "Nothing found." (it now
matches Home: "The service sent an unreadable
reply."). Search's empty state gained its next action:
"Nothing matched that search. Press * to try
another." The player's TMDB-fallback status lines —
user-visible during fallback playback — were rewritten
from diagnostic flavour ("Viu stream failed -
resolving TMDB...", one even showed the raw TMDB id)
to the same plain voice ("Could not play the Viu
stream - trying TMDB instead."). Loading lines already
shared the "Loading..." shape and were left alone.

## 6. Performance audit (host-side findings)

Poster cells display at 204×230 and the hero at
1280×296 — exactly the sizes the screens ask the
device to paint; `loadDisplayMode="scaleToZoom"` was
already correct everywhere, and no screen fetches the
same art twice (the hero settle debounce means a held
scroll issues ONE backdrop load, now also the only
load the crossfade performs). Row/window rebuilds
already happen only on window shifts, never on focus
moves. The crossfade's second poster is the one added
decode, and it is bounded to the hero. Frame-level
cost on her hardware is a device question (§9).

## Cut for time (logged, not shipped)

- **Details backdrop Ken Burns zoom** — needs the same
  interrupt/race care as the crossfade, inside the
  screen with the richest task lifecycle; not worth
  the regression risk inside the box.
- **Skeleton/shimmer loading rows** — the walls paint
  from parsed data in one step; a skeleton layer means
  a second paint path per wall. The branded status
  line carries the wait today.
- **Screen-to-screen transitions** beyond the drawer
  and hero (full-stack fades) — navigation replaces
  screens instantly by design; masking that honestly
  needs a scene-level fade wrapper and hardware feel
  testing.
- **"New / recently added" badges** — no verified
  recency field exists in the catalog data; inventing
  one would be decoration lying about the data.
- **Player panel rise animation** — the player is the
  most proven surface in the channel; its panel motion
  was deliberately not touched in a polish pass.

## Verification

- **bsc: 0 errors.**
- **Host suite: fully green — 1,185 passing checks**
  (build 00023: 1,148; +11 library asserts for the
  resume fraction and field mapping, +26 build-24
  structural pins, and the three current-build pins
  superseded in place with reasons recorded: manifest
  build, Account version line ×2).
- Package: `viu-channel.zip`, build_version=00024,
  byte-identical to `channel/` (suite-pinned).

## Unproven on hardware (Skye's TV is the arbiter)

- Crossfade smoothness and timing (250 ms on her
  firmware; a fade into a FAILED backdrop swaps to the
  tile background by design).
- Whether her Continue Watching data carries the
  resume time fields — if it does, bars appear; if it
  does not, the walls look exactly like 00023.
- Drawer slide feel, and the hide-timer interplay on
  real firmware timing (the logical close is instant
  regardless; worst case is a visual trail, never an
  input trap — the timer re-checks the open state).
- Animation frame cost on her Roku model (two
  full-width poster fades + one drawer glide are the
  only added motion).
- Grid title at LargeBold in the real layout (44 px
  band; the font is ~37 px and ellipsizes).

## Research-desk distillate (applied / logged)

Skye's Roku research desk (4 agents, side chat) fed
certification findings into this pass. Applied where
cheap, logged where not — scope was NOT expanded:

- **Performance beacons — APPLIED.**
  `AppLaunchComplete` now fires once at boot, after the
  first navigation lands (MainScene init; pinned). The
  guide-specific EPG beacons and the cert thresholds
  (15 s home render, 3 s transitions, 250 ms remote
  response, 8 s playback start, ≤4 MB package — we are
  ~1.4 MB) are noted as the yardsticks; the channel is
  sideloaded, so these are correctness courtesies, not
  gates.
- **Safe areas — AUDITED, logged as a future item.**
  The desk's two tiers (controls inside the 5%
  action-safe inset = 64 px at 1280 wide; text inside
  the stricter title-safe inset) sit slightly outside
  the channel's proven 48 px (3.75%) margins. Her panel
  displays the 48 px layout without loss (every build
  since 00018), and modern TVs overscan minimally — so
  the margins were deliberately NOT moved inside a
  polish pass. If a future TV clips edges, the fix is
  a margin move to 64 px, costed and logged here.
- **Typography floor — AUDITED, passes.** The channel
  uses five system sizes (Large/Medium/Small, bold and
  regular) — inside the desk's 5–6 step scale — and the
  smallest (SmallSystemFont at the 720p render
  resolution) scales to ~30 px at 1080p, above the
  ~28 px floor.
- **Poster sizing at load time — noted.** SceneGraph's
  Poster offers no decode-size control; the service
  art already arrives at display-appropriate sizes
  (§6). Nothing to apply host-side.
- **Content hand-off — already compliant.** Screens
  receive plain AAs natively (the V8 lesson) and build
  their nodes once per window; no large AA is dribbled
  through SceneGraph fields.
- **Registry ceiling — noted.** The registry is 32 KB
  total (compressed) for the whole channel: lists
  (≤20 lists × ≤50 entries), favourites, subtitle and
  login preferences live there. Payloads are small id/
  title records and stay lean by design; the ceiling
  is recorded here for any future registry feature.
- **SGDEX — not used anywhere in the channel** (and
  its support ends Jan 31, 2027); nothing to migrate.
- **Deep linking — FUTURE ITEM, out of scope here.**
  A certification requirement (string contentId via
  launch args); the manifest already declares
  `supports_input_launch=1`. A dedicated build should
  wire launch-arg routing end to end and prove it on
  hardware.

## Eden grade

**96/100 — PASS** (Correctness 29/30, Completeness
19/20, Edge Cases 14/15, Security 15/15, Readability
9/10, Verification 10/10). She ran the suite herself,
read the full diff line by line, and attacked the
crossfade and drawer state machines with hostile
interleavings (settle mid-fade, same-URI repaint,
failed backdrop, enrichment racing a settle, drawer
hard-hides vs the slide timer) — no stuck state found,
and the regression line confirmed intact (PlayerScreen
diff copy-only; PlayerPanel/Scroll/Epg/Lists/Login
zero diff; credits untouched at exactly two). Her
three superseded-pin verdicts: LEGITIMATE, all three.
Her minor findings were applied in-build: the
hard-hide paths now share `hideDrawerNow()` (stops the
slide machinery, resets translation), and this file's
check split was corrected to her audited count. One
device-watch item stands in §9's spirit: the
crossfade's direct `loadStatus` check assumes the
status resets promptly when a new URI is assigned to
the back poster; if her firmware lags that reset, one
fade could start a beat early — cosmetic only, and
her first TV look settles it.
