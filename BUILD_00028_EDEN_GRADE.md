# Build 00028 "Public Release V3 — UI Beauty" — Eden Grade

**Grade: 98/100 — PASS**

Graded by Eden against Skye's build-00028 order (poster
cells lose the under-poster title text and the gray
banner — the poster alone is the cell), from the
uncommitted working tree on top of bcac603 (build 00027).
Evidence was gathered first-hand: the full diff read file
by file, every PosterCell creation site in the channel
inspected in context, a channel-wide sweep for titleText
writes and dead helper references, and the full suite
re-run by the grader end to end.

## Rubric breakdown

| Area | Score | Basis |
|---|---|---|
| Correctness | 30/30 | The cell matches the order exactly: poster [0,0] 176x220 scaleToFit, no tile Rectangle, no Label, no titleText field, no TextFit include. Resume bar math is right — `Int(176 * f)`, min-width 2 and the 0.01/0.99 hide thresholds untouched. All three PosterCell creation sites verified in context; the one surviving `titleText` write in the channel is TextCell's, which is supposed to keep it. |
| Completeness | 20/20 | Every element of the brief is present: cell rewritten, both screens stop feeding titles, the three dead TextFit helpers deleted, manifest at 00028, Account line reads exactly "Public Release V3 — UI Beauty (build 00028)", superseded tests rewritten with reasons, new build28 structural stage (25 pins), zip repackaged and byte-current. |
| Edge Cases & Error Handling | 14/15 | −1: a cover that fails to load now leaves a completely invisible cell. In 00027 the plate + title still identified the item; on Home the hero names the *focused* title, but GridScreen has no hero — a failed cover there is a hole in the wall, identifiable only by moving focus onto it and opening Details. This is a direct consequence of Skye's explicit order and the builder discloses the Home half of it honestly in PosterCell.brs; it is recorded here as the accepted cost, not a builder defect. |
| Security | 15/15 | No new endpoints, credentials, or data surface. Config.brs untouched. Credit still in exactly two places channel-wide (Home footer + Account, grader grep). #C1121F remains the accent; the progFill still uses it. The only remaining `0x16203AFF` in the channel is LiveGuideScreen's pre-existing channel-guide cell background — a different component, untouched by this diff and outside the brief. |
| Readability / Maintainability | 10/10 | PosterCell.brs/xml comments state *what* changed and *why* (title's two sanctioned homes, failed-cover behaviour, bar's new span). Superseded test expectations are annotated with the build number and reason rather than silently edited — the 00027 PosterCell pins in struct27_fit.sh and the retired corpus in test27_fit.brs both say exactly what replaced them. |
| Verification / It Runs | 9/10 | Grader re-ran tests/run_tests.sh end to end: **exit 0, 1,821 "ok" checks, BrighterScript 0 errors, package currency verified** (zip byte-matches the tree, manifest 00028) — the builder's numbers are exact (00027 baseline was 1,817; the retired 14-assert corpus is more than replaced by the 25 build28 pins). −1: the standing gap — cell rendering is pinned structurally and host-tested, not executed on a screen harness or hardware; and one build28 pin (the awk range check for GridScreen's poster branch) is loose: awk's range re-triggers on every `else` block in the file, so the pin proves the cover write exists inside *some* else block rather than scoping it to renderGrid. The TT_COUNT=1 pin beside it carries the real weight, so coverage holds. |
| **Total** | **98/100** | **PASS** |

## Probe-by-probe verification

### 1. Any remaining path that could paint text or a backing under a poster — NONE in PosterCell
- PosterCell.xml now declares exactly three children: the
  Poster, progTrack, progFill. No Rectangle tile, no
  Label, no Font node. PosterCell.brs touches only
  poster/progTrack/progFill.
- The focus frame on both walls is the 00017 edge-rectangle
  frame (never a filled backing), re-appended above the
  cells — unchanged, and its geometry pins hold.
- Row headers on Home/Grid are screen-level Labels for the
  *row* name, not per-poster text — pre-existing, not
  under any poster.

### 2. Removing the titleText field breaks no caller — VERIFIED
- Grader grep of the whole channel (excluding the out/
  staging copy): PosterCell is created at exactly three
  sites — HomeScreen renderRows, HomeScreen peek row,
  GridScreen renderGrid's else branch. All three now set
  only posterUrl (and progress where they always did).
- The single remaining `cell.titleText` write
  (GridScreen.brs:190) sits inside `if isTextCell(item)`
  on a TextCell node — confirmed by reading renderGrid in
  full. TextCell keeps its own titleText field and onTitle
  handler; nothing cross-wires the two components.
- No ContentNode / content-contract path sets fields on
  PosterCell anywhere in the channel.

### 3. Progress bar position vs the poster art — AS ORDERED
- Track and fill sit at [0,216], height 4: the bottom
  four pixels of the 220-tall cell, spanning the full
  176 width. For portrait art (height-limited under
  scaleToFit) the bar overlays the art's bottom edge,
  Netflix-style — the same relationship the 00027 bar had
  to its smaller poster box (y147 inside the 5..151 box).
  For art narrower than the cell the bar extends past the
  art's side edges onto the background; that is the
  brief's specified shape ("width 176, cell bottom
  edge"), not a builder deviation. Fill colour is still
  #C1121F; track slate unchanged.

### 4. The Home peek row still makes sense — VERIFIED, slightly cleaner
- The peek band is unchanged: clippingRect
  [0, ROW_PITCH, 1184, 48] shows the next row's 30px
  header plus the top 18px of its cells. Those 18px are
  now pure poster art; in 00027 they were 5px of plate
  plus 13px of art. The "more below" affordance is
  intact and reads better without the plate strip.

### 5. TextCell is UNCHANGED — VERIFIED
- `git diff HEAD` for TextCell.xml and TextCell.brs is
  empty. The rounded baked card (text_cell.png), the
  [10,66] 156x88 wrapped label, and its titleText field
  all stand exactly as 00027 shipped them. Rename/Delete
  cards and list names keep their text by design.

### 6. Dead references — NONE
- Channel-wide grep for PosterCellTitleFontPx,
  PosterCellTitleW, PosterCellTitleLines, cellTitle and
  onTitle returns only TextCell's own live members and
  explanatory comments in the tests recording the
  retirement. TextFit.brs keeps its remaining helpers
  (used by Grid/Details/hero paths); nothing orphaned
  points at the deleted three. bsc validates the whole
  channel at 0 errors, which would catch a dangling
  function call in any case.

## Regression surface — all clear

- The diff touches exactly ten files: PosterCell.xml/.brs,
  HomeScreen.brs, GridScreen.brs, TextFit.brs,
  AccountScreen.brs (version line only), manifest, and
  three test files. No Player, PlayerPanel, SeasonHover,
  subtitle-engine, Details, or Tips file is modified —
  the 00026/00027 feature set (player rules, season
  hover, subtitle engine, trailers, credits in exactly
  two places, #C1121F accent) is untouched by
  construction and the full suite's earlier-build stages
  all pass in the grader's own run.
- Wall geometry is byte-identical where it matters:
  PITCH_X 188, ROW_PITCH 264, HEADER_H 30, Grid PITCH_Y
  238, focus frame 186x230 hugging the same 176x220
  footprint. Nothing on either wall had to move.
- Hero and Details titles — the brief's sanctioned title
  homes — are intact and pinned (heroTitle/heroMeta in
  HomeScreen.xml, titleLabel in DetailsScreen.xml), and
  HomeScreen still writes the focused item's title into
  the hero beside the rating line.

## Defects that must change before packaging

**None proven.** No blocking defect list — the zip is
already current with the tree and the manifest reads
00028. The build may go to Skye for TV testing as-is.

## Findings / recommended follow-ups (non-blocking)

1. **Failed-cover invisibility (Edge Cases −1):** if
   Skye ever sees a mysterious gap in a Grid wall, a
   dead cover URL is the first suspect — there is no
   longer any on-cell fallback. Accepted under her
   order; revisit only if it bites on hardware.
2. **Loose awk pin:** scope the build28 GridScreen
   poster-branch pin to renderGrid (or drop it in favour
   of the TT_COUNT pin) next time that stage is touched.
   Cosmetic test hygiene; coverage is not actually open.

## Residual hardware-only risks

- Poster rendering at the full 176x220 scaleToFit box on
  her firmware (larger decode/scale than the 166x146
  box; no reason to expect trouble, unproven either way).
- The resume bar's legibility where it crosses busy
  poster art at the bottom edge, and where it extends
  past narrow art onto the screen background.
- Carried from 00027: LabelList clippingRect behaviour,
  the many-track subtitle fixture shape, and the other
  standing hardware-unproven items from that grade —
  none are affected by this build.

**Verdict: PASS — 98/100.** A small, surgical build that
does exactly what Skye ordered and nothing else: the
poster is the cell, the redundant title and the gray
plate are gone from every path that could paint them,
the resume bar survives at the bottom edge, TextCell
keeps its text untouched, and the full suite is green in
the grader's own run with the package current. The two
points come off for the standing no-harness gap (with a
loose pin) and the accepted failed-cover invisibility —
neither blocks delivery.
