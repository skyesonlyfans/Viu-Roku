# Build 00026 — Player Redesign (flat, no scrim) — worker notes

Owner's brief: the transparent shadow/scrim behind the player
controls "looks terrible" — REMOVE it. Redesign in the modern
streaming style (Apple TV / Netflix references). This file
covers ONLY the player; Details work in 00026 is another
worker's. Manifest not bumped, zip not packaged, nothing
committed — coordinator's steps.

## What changed

- **Scrim deleted.** `panelScrim` node gone from
  PlayerScreen.xml; `grad_glass_player.png` deleted from
  channel/images and its bake section deleted from
  assets-src/bake_glass.py (so re-running it cannot
  resurrect the asset). No replacement legibility scrim
  either — the brief's default: white/bold type floats
  directly over the video.
- **Glass pill buttons deleted.** `glass_btn.png`,
  `glass_btn_focus.png`, `glass_btn_disabled.png` deleted
  (files + bake sections). The six control slots are flat
  glyph (40px) + label only.
- **Focus without backgrounds:** focused control = glyph
  grows 40→44px, glyph+label turn full white, and a 32×3
  accent (#C1121F, via AccentRedARGB()) underline appears
  under the label. Disabled (plain-live −10s/+10s) shows
  the same underline in slate so focus position is never
  ambiguous. The seek bar's old translucent focus wash is
  now a 3px accent underline under the bar.
- **Title block moved to the top-left:** title at [72,40]
  (MediumBold), info line (live program / "Season N -
  Episode M") at [72,82]; the LIVE badge sits on the same
  top line at [72,45], title shifting right of it in live.
- **Seek bar:** ONE thin bar, 1136×4 at y586, fill accent
  #C1121F; knob (knob.png, kept) shrunk to 18px at rest /
  22px scrubbing, centred on the fill edge; elapsed at
  [72,600] (under the left end), remaining at [888,600]
  (under the right end). Scrub preview line unchanged
  above the bar.
- **Subtitle picker:** the 352×480 glass panel is now a
  compact 320×408 near-solid dark rounded card at
  [888,88] — `sub_card.png`, baked by the new
  assets-src/bake_sub_card.py (solid fill alpha 242, faint
  neutral edge, no sheen/glass). List rows 272×40 inside.

## Label-fit audit (pinned in the build26 stage)

- Control labels: measured from source — the longest label
  PlayerPanelLabel can emit is 9 glyphs ("Subtitles");
  slot is 140 wide at SmallSystemFont; even at a
  pessimistic 15px/glyph that is 135 ≤ 140. No ellipsize
  on any control label (asserted absent).
- Subtitle entries: rows 272 wide; selected entry carries
  the "✓ " prefix (2 glyphs) + the service's display name
  (fixture: English / Espanol) — ~24 glyphs fit at the
  list's small face. Empty-state/footer are fixed strings
  inside the same 272.
- Title/info keep ellipsizeMode by design (they are data,
  not controls).

## Mechanics preserved (evidence)

PlayerPanel.brs (PlayerKey) is byte-untouched; PlayerScreen
changes are paint/init only. The 00025 subtitle engine is
untouched: Iso6391ToRoku mapping, subEnforce() wanted
state, availableSubtitleTracks observer, registry "off"
sentinel, releaseSubFocus()-before-hide in all hide paths
(pin counts 4 sites incl. definition), focus watchdog.
Host suite: replay25 sequence green (all 8 checks incl.
"THE PANEL APPEARS after a subtitle pick"). Video node
still never focused. Accent still #C1121F via the Config
token; no FF3131 anywhere (00025 pin still green).

## Tests

Baseline (build 00025, commit d5f08f0): 1,259 checks green,
exit 0. After this work (plus the concurrent Details
worker's 00026 additions in the shared suite): 1,357 "ok"
lines, bsc 0 errors, every stage green EXCEPT package
currency — expected: the tree changed and the zip is the
coordinator's to repackage (this worker was told not to
package). Superseded pins updated in place with
"Superseded in build 00026" comments: build22 six-slot pin
(ctrlBg5 → ctrlFocus5), build23 scrim pin (now an absence
pin), build25 glass block (now survival/absence pins).
New build26 stage: 41 pins (no-scrim/panel/pill absence,
title/badge geometry, thin-bar + knob + underline
geometry, flat row + focus cues, subtitle card geometry,
label fit, mechanics re-pins).

## Unproven on hardware

- Flat type legibility over bright scenes with NO scrim at
  all (the brief's explicit default — her TV decides).
- Focus underline + glyph-grow readability at TV distance.
- The subtitle card's LabelList rendering/focus frame
  inside the smaller 272-wide card on her firmware.
- Knob/bar proportions (4px bar, 18px knob) at distance.
