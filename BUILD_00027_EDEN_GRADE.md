# Build 00027 "UI Beauty Update" — Eden Grade

**Grade: 95/100 — PASS** (at threshold; the deductions below
are real but non-blocking — read the findings and the
hardware-risk list before calling this build finished on
the TV.)

Graded by Eden against Skye's nine-item checklist, from the
uncommitted working tree on top of 9dc3719 (build 00026).
Evidence was gathered first-hand: full diff read, full
suite re-run by the grader, the TextFit estimator and the
PosterCell font decisions re-computed independently in
Python, and the subtitle dedupe logic read line by line.

## Rubric breakdown

| Area | Score | Basis |
|---|---|---|
| Correctness | 28/30 | All nine items verified in source (below). −1: previous-episode data plumbing survives in DetailsScreen's play spec (dead, unread — see Item 5). −1: the subtitle cross-source dedupe can drop a genuinely distinct node track that shares a cleaned base label and language with a sidecar (see Item 9). |
| Completeness | 19/20 | Every one of the nine items is present and wired. −1: PosterCellTitleFontPx falls through to 16px *without verifying the title fits at 16* — a title beyond the measured corpus still clips in the three-line box (grader stress title needs 6 lines at 16). |
| Edge Cases & Error Handling | 14/15 | Pager edges, stale-focus replay, scrub cancel, dedupe fallbacks all handled and tested. −1: the PosterCell font decision uses TextFitLines only — it never checks the per-word overflow that TextFitFitsLines exists to catch, so a single word wider than 166px overflows its line at any decided size (the host tests check FitsLines on the corpus; the runtime decision does not). |
| Security | 15/15 | No new endpoints, credentials, or data surface in the diff. Config.brs untouched. #C1121F remains the single accent (XML literals are the pre-existing pattern; no new colour token introduced — the new TextCell fill is the old Rectangle's own 0x1C2947). Credit still in exactly two places channel-wide (Home footer + Account). |
| Readability / Maintainability | 10/10 | HelpPages.brs and the PlayerPanel additions are single-purpose and honestly commented, including *why* Play was decoupled from OK, why Open is separate from Show, and the dedupe's evidence chain. Superseded test expectations are rewritten with the build number and reason, not silently edited. |
| Verification / It Runs | 9/10 | Grader re-ran tests/run_tests.sh end to end: **exit 0, 1,817 "ok" checks, BrighterScript 0 errors, package currency verified** (zip byte-matches the tree, manifest 00027) — the coordinator's numbers are exact. −1: as in 00026, screen-level wiring (PosterCell font swap, Tips rendering, subList clip) is host-tested at the logic level and pinned structurally, not executed on a screen harness — no such harness exists; still a gap. |
| **Total** | **95/100** | **PASS** |

## Item-by-item verification

### 1. No truncated text — VERIFIED, with the standing data caveat
- Drawer 320→400 (panel, highlights, divider 336, Premium
  label 352). Grader re-computed the worst labels
  `PremiumLabel()` can emit under the channel's own
  estimator: "Premium: 999 d 23 h 59 m left" = **341 ≤ 352**,
  "Premium: Needs Payment" = 289, the as-tested
  "57 d 7 h 23 m" form = 314. All fit, all asserted.
- Categories dialog: panel [360,84] 560 wide, list/title/
  hint at x392 width 496 — inside the safe area, pinned.
- Channel-wide audit is real code, not a table of claims:
  TextFit step-downs wired into Grid (title), Details
  (title), LiveGuide (pvTitle, status lines at [64,1152]),
  hero meta widened 760→1000, hero title wraps two lines
  via TextFitHeroTitlePlan with meta/desc shift.
- PosterCell: three-line wrapped box, no ellipsizeMode.
  Grader independently re-implemented the estimator and
  wrap and reproduced every decision exactly: Home Alone 2
  → 24 (3 lines), LOTR Fellowship → 16 (4 lines at 24, 3
  at 16), Star Wars Ep III → 18, Deathly Hallows Pt 2 →
  18, Guardians Vol. 3 → 24; every corpus title satisfies
  TextFitFitsLines at its decided size.
- Caveats (the −1s above): the decision function returns
  16 unconditionally as its last step, and never checks
  single-word overflow. Titles are *data* — beyond the
  corpus extremes, truncation is still possible. Same
  class of limit as 00026's episode titles, now narrower.

### 2. Rounded list cards — VERIFIED
- channel/images/text_cell.png confirmed first-hand:
  352×440 RGBA, baked by assets-src/bake_text_cell.py with
  radius 28 at 2x (= 14 at 1x) and fill (28, 41, 71) =
  exactly the old Rectangle's 0x1C2947, faint edge like
  the subtitle card. TextCell's tile is now a Poster of
  that PNG; the focus frame node is untouched in the diff.

### 3. Posters fit without crop — VERIFIED, exception upheld
- scaleToFit on PosterCell, Details cover, Details
  backdrop (diff-confirmed). Grader grep of channel/
  (excluding the out/ staging copy): the ONLY remaining
  scaleToZoom posters are heroBackdrop and heroBackdropB
  in HomeScreen.xml, both 1280×336, and a structural pin
  asserts exactly that exclusivity (suite green).
- The exception's justification holds: the hero is a
  full-bleed ultra-wide banner background with a baked
  gradient; scaleToFit would letterbox 16:9 art into the
  centre and break the billboard. This is a background,
  not a poster being presented for inspection. Upheld.

### 4. Tips & Help — VERIFIED
- lib/HelpPages.brs: three pages of typed blocks plus a
  pure pager. HelpPagerKey returns "menu" for Left on
  page 1 (the channel-wide edge rule), "page" on a turn,
  "" at the right edge; TipsScreen routes "menu" to the
  drawer. Dots + "N of 3" + hint rendered; every block
  fit-asserted against the 1152 safe column in
  test27_tips.brs (147 checks).
- Copy read in full: plain, short, and accurate for 00027
  as built — "On a show's page, highlight a season and
  its episodes appear", the pause button described as
  pause-only, no previous-episode control mentioned
  anywhere (there isn't one).

### 5. Prev Ep removed — VERIFIED in the player; one dead residue outside it
- Grader grep: zero `prevep`, `jumpprev`, "Prev Ep", or
  `hasPrev` in PlayerPanel.brs / PlayerScreen.brs /
  PlayerScreen.xml. Label, glyph case, action, and the
  PlayerPanelSetEpisodes parameter are all gone. A host
  test even sets a legacy `hasPrev` flag on the state AA
  and asserts no control resurrects (6 controls, seek
  leads). Removal is genuinely end-to-end *in the player*.
- **Residue (−1):** DetailsScreen.brs still builds
  `pendingNextPrev` with prevS/prevE (lines 776–780) and
  still writes `spec["prevSeason"]` / `spec["prevEpisode"]`
  (lines 914–915). PlayerScreen no longer reads those
  keys — the data is inert — but "removed entirely,
  plumbing included" is not literally true channel-wide.
  Non-blocking; delete it in the next build for hygiene.
- **Next Ep verdict: genuinely works.** Chain spot-checked
  in source: links reply's next_episode_* fields →
  onJumpLinksResult refreshes m.nextS/m.nextE (PlayerScreen
  .brs:805–806) → panel item gated by hasNext → OK returns
  "jumpnext" → handler (line 949) calls jumpEpisode
  (line 700), which re-fetches series/links for the target
  and plays it, refreshing the next pointers so it chains.
  Its only gate is data: no next_episode_number > 0, no
  item. The builders' claim holds.

### 6. Play/Pause never selects — VERIFIED; retry branch accepted
- PlayerKey: "play" returns "playtoggle" in subs mode,
  cancels (never commits) a scrub, and is intercepted
  before any focused-control logic in bar mode — every
  focus position, Next Ep included, is pinned in
  test27_player.brs, and OK activation is re-pinned
  alongside. The screen's playtoggle handler cancels the
  scrub without committing, closes the subtitle menu via
  the ordinary closeSubMenu (00025 focus rules preserved),
  then toggles.
- The chain-failed retry branch keeping "play"
  (PlayerScreen.brs:886) is **acceptable**: the panel never
  shows over a failed chain, so there is no control Play
  could activate — retrying the chain *is* play behaviour,
  not selection. Audited, commented, kept. Correct call.

### 7. Seek bar — VERIFIED; text simplification accepted
- barFocus is absent from all channel code (it survives
  only in test comments/pins asserting its absence).
  Track/buffer/fill pinned on one line [72,586] h4; the
  knob is a single centred computation (20 focused / 22
  scrubbing, centred on y588 and the fill edge); the scrub
  preview sits above the knob, 260 wide, x clamped
  72..948. The doubled-line defect from Skye's photo is
  structurally impossible now.
- Dropping the live variant's " in this program" suffix:
  **accepted.** The scrub value is computed from the
  programme window (PlayerLiveViewedProgress) either way;
  the suffix was the only difference between the two text
  paths, and one code path beats two. "Jump to H:MM:SS"
  over a live programme bar does not mislead.

### 8. Panel open defaults to Play/Pause — VERIFIED; isLive justified
- PlayerPanelOpen = Show + mode "bar" + scrub dropped +
  focus reset via PlayerPanelFocusId. Exactly four call
  sites in PlayerScreen (grader-counted: pauseshow branch,
  reconcile "show", handlePlayToggle, showPanel helper);
  openSubMenu / closeSubMenu / onSubFocused keep plain
  PlayerPanelShow, pinned by scoped structural checks.
  Host tests replay the original bug end-to-end: stale
  focus on "ff" → hide → open → OK returns "resumehide",
  never a seek.
- **The added isLive parameter is justified.** Focus-by-id
  indexes PlayerPanelControlsFor(state, isLive), and the
  live and series lists genuinely differ in shape, so the
  index of "playpause" differs; the pre-existing setParams
  live-open call already passed isLive to the same
  machinery for the same reason. "playpause" exists in
  every list shape, so the reset lands correctly in all
  of them. Not scope creep — a necessary parameter.

### 9. Subtitle menu — VERIFIED, with two named residual risks
- Containment: subList height 292 (7 rows, bottom 440)
  with clippingRect="[0,0,272,292]" in PlayerScreen.xml —
  grader-confirmed; bsc accepts it (0 errors). Hint is a
  true footer at [912,456]; geometry pinned
  440 < 456 < 478 < 496. The overlap in Skye's photo
  cannot recur structurally.
- Labels: PlayerBuildSubOptions strips "(*)", drops
  exact-trackName duplicates, drops cross-source
  duplicates keeping the sidecar, and regroups numbering
  ("Language", "Language 2", …). The sidecar-keep is the
  right call on the evidence: subEnforce activates a track
  by assigning its registered trackName verbatim, and the
  registered value for a sideloaded track is the sidecar's
  caption URL — the node entry is the OS's re-report of
  that same file. Kept trackNames are byte-identical to
  the pre-00027 builder's, and PlayerSubPrefIndex still
  resolves saved preferences in the cleaned list,
  including fallback to Off for a dropped duplicate
  (fixture-tested in test27_player2.brs).
- **Residual risks (−1 across Correctness):** (a) the
  builders' own disclosed caveat stands — mismatched code
  forms ("da" vs "dan") with differing base labels defeat
  the language-compatibility check and a duplicate
  survives; (b) one the builders did *not* name: two
  genuinely distinct tracks with the same cleaned base
  label and language from different sources (e.g. a
  sidecar "English" and a node "English" that is actually
  an SDH variant) dedupe to one — the dropped track
  becomes unselectable. Both are bounded, presentation-
  layer risks against real service data; neither breaks
  the common case, and the fixture shape matches the
  observed on-TV behaviour. Accepted for this build;
  if Skye's TV shows a missing or doubled track on a
  many-track title, this logic is the first suspect.

## Regression surface — all clear

- lib/SeasonHover.brs: **byte-untouched** (no diff).
- 00025 subtitle engine: Iso6391ToRoku, subEnforce, the
  availableSubtitleTracks observer, the "off" sentinel and
  releaseSubFocus are unmodified — the PlayerScreen diff
  touches the engine only in comments; the only builder
  change is PlayerBuildSubOptions, sanctioned by Item 9.
- Trailer previews: HomeScreen player-adjacent code
  untouched in behaviour; build25 structural stage green
  in the grader's own run.
- PlayerPanel.brs changes confined to the sanctioned
  items (5, 6, 8, and the Item 9 options builder) plus
  their comments — read in full.
- Config.brs untouched; no new credentials or endpoints
  anywhere in the diff (grader grep of added lines).
- tests/Premium.brs deletion is benign: it was a staged
  copy of lib/Premium.brs; the harness now copies it in
  transiently for test27_fit and removes it after.

## The coordinator's two judgement calls

**(a) PosterCell titles — UPHELD.** The original two-line
delivery demonstrably clipped the two longest titles; the
three-line box plus PosterCellTitleFontPx step-down fixes
the measured corpus, and the grader reproduced every
decision independently (Item 1). The sized-Font-node
approach is sound Roku practice: a Font node with
uri="font:SystemFontFile" and an explicit size is the
documented way to render the system font at a non-named
size, and PosterCell.brs correctly restores the default
face for titles at full size. The only flags are the
unverified 16px fall-through and the unchecked single-word
overflow (deductions above) — follow-ups, not a reversal.

**(b) Account credit geometry — UPHELD.** The rule is
*placement*: the credit appears in exactly two places.
Grader grep confirms exactly two credit labels
channel-wide (Home footer, Account), with the same text.
What changed is the box *within* the Account placement:
380→472 wide, centre→right-aligned, ending at x1232 flush
with the portrait's right edge (932+300). The old centred
box let a ~461px line overflow toward the screen edge;
the new geometry keeps the same placement honest. That is
a fit fix under Item 1, not a third placement or a move.

## Defects that must change before packaging

**None proven.** No blocking defect list — the zip is
already current with the tree and the manifest reads
00027. The build may go to Skye for TV testing as-is.

## Findings / recommended follow-ups (non-blocking)

1. **DetailsScreen prev-spec residue** (Item 5): delete
   prevS/prevE from pendingNextPrev and the spec write.
   Inert today; exactly the kind of dead plumbing that
   resurrects a removed feature by accident later.
2. **PosterCellTitleFontPx fall-through:** make the 16px
   step verify TextFitFitsLines like the tests do, and
   decide an explicit behaviour (a fourth line's height,
   or a smaller floor) for titles that still fail — at
   present the failure is silent.
3. **Subtitle dedupe watch:** on the first many-track
   title Skye plays, compare the menu against 00026's.
   A missing distinct track or a surviving duplicate
   points at the Item 9 risks named above.

## Residual hardware-only risks

- LabelList clippingRect behaviour on her firmware (bsc
  accepts the field; the clip itself is unproven on TV) —
  though the 7-row height now contains the list even if
  the clip were ignored.
- Sized system font rendering in PosterCell
  (font:SystemFontFile at 18/16) on her firmware.
- Knob-only seek-bar focus legibility; scrub preview
  label position at the bar's extremes.
- Whether a real many-track title's node re-report matches
  the dedupe fixture's shape (Item 9 risks).
- Tips page rendering (built labels, dots) and the
  widened drawer's slide animation at the new −400 key.
- Carried from 00026: flat-control legibility over bright
  scenes; the two thin-margin Details labels.

**Verdict: PASS — 95/100.** At the threshold because the
dedupe's un-named drop risk, the unverified 16px
fall-through, and the dead prev-spec plumbing are real —
but all nine of Skye's items are delivered and verified,
both coordinator judgement calls hold up under independent
re-computation, the regression surface is clean, and the
full suite is green in the grader's own run with the
package current.
