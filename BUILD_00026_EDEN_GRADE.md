# Build 00026 "Modern Player" — Eden Grade

**Grade: 95/100 — PASS** (at threshold; findings below are
non-blocking but real — read the hardware-risk list before
calling this build finished on the TV.)

Graded by Eden against Skye's four-item brief, from the
working tree on top of d5f08f0 (build 00025). Evidence was
gathered first-hand: full diff read, suite run by the
grader, estimator re-computed independently in Python.

## Rubric breakdown

| Area | Score | Basis |
|---|---|---|
| Correctness | 28/30 | Player redesign, hover wiring and fit math all verified in source (below). −2: the fit margins on the two widest Details labels are thin under the estimator's own model (see Findings). |
| Completeness | 19/20 | All four brief items delivered. −1: fit assertions do not cover every labelled control channel-wide (audit list below); the uncovered fixed labels fit by the same estimator, so this is a coverage gap, not a known truncation. |
| Edge Cases & Error Handling | 14/15 | Token guard, cache, bounds guards on every new path. −1: subtitle fit is asserted only against fixture names, and long episode *data* titles can still exceed even 820px. |
| Security | 15/15 | No new network, credential, or data surface. No FF3131 anywhere in channel/. Accent in new code only via AccentRed()/AccentRedARGB(). Credits still in exactly two places (Home footer + Account). |
| Readability / Maintainability | 10/10 | TextFit.brs and SeasonHover.brs are small, single-purpose, and honestly commented — including *why* the estimator exists and why the token guard exists. Superseded pins are marked "Superseded in build 00026" rather than silently rewritten. |
| Verification / It Runs | 9/10 | Grader ran tests/run_tests.sh: **1,357 "ok" checks, BrighterScript 0 errors, exit 1 from exactly one stage — package currency**, which is the coordinator's known packaging step (zip still holds 00025; manifest/pins still 00025 — expected state, no deduction). −1: hover focus→paint is host-tested at the state-machine level and pinned structurally at the screen level, not executed end-to-end (no host screen harness exists — established pattern, still a gap). |
| **Total** | **95/100** | **PASS** |

## Item-by-item verification

### 1. Menu fit — VERIFIED for Details + Player, with an audit gap elsewhere
- TextFit.brs estimator: per-glyph classes (wide 88%, capitals
  68%, digits 56%, lowercase 52%, narrow/space 32%, non-ASCII
  70%) at a 30px stand-in for the Button font, +48px padding.
  Grader re-computed every asserted label independently:
  Play 110, Resume 158, Watch Live 202, Unavailable 207,
  Add to Favorites 278, **Remove from Favorites 377 of 384**,
  Add to List 200, **In My List ✓ 232 of 240** (est+padding vs
  width). The estimator is directionally conservative
  (percentages sit above typical system-sans averages), and
  XML minWidth == constants == runtime minWidth are pinned
  three ways (host asserts, structural pins, init re-apply).
- Player control labels: longest emittable label "Subtitles"
  (9 glyphs) in a 140px slot, no ellipsizeMode — pinned.
  Subtitle rows 272 wide; grader's estimator puts even
  "✓ Português (Brasil)" (233) and "✓ Traditional Chinese"
  (241) inside 272 at the 24px stand-in.
- **NOT covered by any fit assertion (grader audit of the
  whole channel):**
  - Drawer rows in MainScene.xml (Home / Search / My Lists /
    Live TV / Account / Tips and Help, 256px at
    MediumBoldSystemFont). Grader estimate: worst case
    "Tips and Help" ≈227px — fits, unpinned.
  - Drawer `menuPremium` display label (272px,
    SmallBoldSystemFont, no ellipsizeMode). The estimator
    puts "Premium: Needs Payment" at ≈289px and countdown
    forms ("Premium: 99 d 23 h 59 m left") at ≈314–341px —
    **over the width under the channel's own conservative
    model.** Pre-existing (build 00021/22, untouched by
    00026) and a display row, not a button — reported, not
    deducted as a 00026 defect, but it should be checked on
    the TV and either widened, shrunk, or pinned.
  - Account `signOutBtn` "Sign Out" (240px; estimate ≈165 —
    fits, unpinned). Login buttons (500px; fixed labels fit
    by a wide margin; the email row is user data).
  - System dialog buttons (StandardMessageDialog /
    KeyboardDialog in Details/Grid/LiveGuide/Login/
    MainScene): the dialogs auto-size, and the longest
    Details episode-actions label is host-asserted against a
    900px usable width; the remaining fixed dialog labels
    (HD/SD, Create/Cancel, Delete/Cancel, Search/Cancel, OK)
    are short. List-pick dialog buttons carry user list
    names — data, auto-sized dialog, out of fit scope.
  - LiveGuide catList (536px) and Home rows carry data
    titles, not fixed menu labels.
  - Episode rows: widened to 820 and a 45-glyph fixture row
    is asserted, but episode *titles are data* — a ~70-glyph
    title estimates ≈1,231px and will still truncate in the
    LabelList on TV. The brief's "no truncation" is met for
    menus/buttons; it cannot be met for arbitrary data.

### 2. Season hover episodes — VERIFIED, wiring is real
- DetailsScreen init registers
  `m.seasonList.ObserveField("itemFocused", "onSeasonFocused")`
  alongside the unchanged itemSelected observer.
- onSeasonFocused → SeasonHoverFocus (token bump, cache
  lookup) → cached paints instantly via the shared
  paintEpisodes; uncached goes through loadHoverEpisodes,
  which banks via SeasonHoverStore and paints only if
  SeasonHoverShouldApply(token, season) passes. Selection
  path (showEpisodes) refactored onto the same
  store + paintEpisodes, semantics unchanged; a fresh
  seasons reply resets the hover epoch.
- Host tests genuinely exercise: first focus = load + token
  1, stale token discarded after focus moves, latest token
  cannot paint the wrong season, re-hover = cached with
  `loads` count unchanged (no refetch). Episodes correctly
  ride inside the seasons/v2 record — no invented endpoint.
- Honest caveat: because extraction from the held record is
  synchronous, the token guard can never actually fire in
  the current wiring — it is a correct, tested guard for
  the day the fetch becomes async, not a path today's TV
  can exercise. The workers' notes do not overclaim this.

### 3. Player redesign — VERIFIED, mechanics intact
- Deleted and unreferenced in code: panelScrim node,
  grad_glass_player.png, glass_btn.png / glass_btn_focus.png
  / glass_btn_disabled.png, glass_panel.png; the bake
  sections are also deleted from assets-src/bake_glass.py
  so the assets cannot be resurrected by a re-bake. (The
  filenames survive only in explanatory comments.)
- Geometry as briefed: title top-left [72,40] with info at
  [72,82] and LIVE badge on the same line; ONE seek bar
  1136×4 at y586, fill #C1121F via the Config token, knob
  18px rest / 22px scrubbing centred on the fill edge;
  elapsed [72,600] left, remaining [888,600] right; flat
  glyph+label slots (40px, 44px focused) with a 32×3 accent
  underline as the focus cue (slate underline when
  disabled, so focus position is never ambiguous);
  subtitle picker on sub_card.png, 320×408 at [888,88],
  rows 272×40 (the PNG is baked at 2×, 640×816, per its
  bake script — correct).
- **lib/PlayerPanel.brs is byte-untouched** (git diff empty)
  — PlayerKey still owns every key, D-pad Left/Right never
  seek, panel only while paused / on OK, 20s auto-hide,
  scrub OK-commit / Back-cancel. PlayerScreen changes are
  paint/init only. 00025 subtitle engine verified present
  and unchanged in the diff: Iso6391ToRoku, subEnforce,
  availableSubtitleTracks observer, "off" sentinel,
  releaseSubFocus-before-hide (4 sites + definition
  pinned), focus watchdog; replay25 sequence green in the
  grader's own run. Video node still never focused.
- Trailers and Continue Watching: HomeScreen untouched by
  this diff; trailer pins green.

### 4. General
Scope is sane: two new small libs, two screens, one new
bake script, tests. No drive-by changes. The three
pre-existing hardcoded `0xC1121F40` alpha-variant literals
(Home/Grid/LiveGuide focus washes, from 00025) remain — not
introduced by this build and not the AccentRed() token;
noted for a future sweep, not a 00026 deduction.

## Defects that must change before packaging

**None proven.** No blocking defect list — packaging
(manifest bump, Account version line, pin updates,
repackage, suite re-run) may proceed as the coordinator
planned.

## Findings / recommended follow-ups (non-blocking)

1. **Thin fit margins.** "Remove from Favorites" has 7px of
   headroom and "In My List ✓" 8px *under the estimator's
   own model*. If the TV's Button font renders wider than
   the 30px stand-in, these are the first labels to clip.
   Watch exactly these two on the hardware pass; if either
   clips, widen favBtn/listBtn (row has 76px slack) rather
   than shrinking type.
2. **menuPremium drawer label** may overflow its 272px
   under the conservative estimator (pre-existing). Check
   on TV; widen, allow a second line, or pin it with a
   TextFit assertion either way.
3. **Fit-assertion coverage** should be extended to the
   drawer rows, Account Sign Out, and Login fixed labels
   in a later build so "every label fits" is a suite
   property, not a grader audit.

## Residual hardware-only risks

- Flat white type with NO scrim over bright scenes — the
  brief's explicit default; only Skye's TV can judge it.
- Focus underline + glyph-grow readability at TV distance.
- Subtitle card / LabelList rendering inside the smaller
  272px card on her firmware; real service subtitle names
  longer than the fixtures.
- The two thin-margin Details labels (Finding 1) and the
  drawer Premium label (Finding 2) at real font metrics.
- Season hover: itemFocused behaviour on her firmware when
  the season list first takes focus (host tests model the
  machine; the observer registration is structural-pin
  verified only).

**Verdict: PASS — 95/100.** Grade at the threshold because
the margins and coverage gaps above are real, but every
brief item is delivered, every mechanic re-verified, and
the suite is green apart from the coordinator's own
packaging step.
