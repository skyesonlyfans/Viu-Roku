# Build 00023 — player selection fix, Netflix-style player, UI polish

Release line: **Public Release V2 (build 00023)**. Zip:
`viu-channel.zip` (byte-identical to `channel/`, pinned by
the suite's package-currency stage).

The owner's 00022 bugtest, verbatim problems: "I can't
select any options in the menu" (the player panel rendered
— title, seek bar, buttons, −10s highlighted — but
Left/Right never moved the highlight and nothing could be
activated); the Home hero backdrop/gradient rendered
"chunky" (visible vertical banding); the hero meta read
"IMDb 6.4 • Rated 6.8" (a score wearing a classification's
label); the "Opening…" status crowded the footer credit.

## 1. Panel selection fix (headline) — the focus root cause

**Diagnosis.** PlayerScreen handed remote focus to the
Video node in four places: `playCurrent()` and
`onFocusChanged()` (`m.video.SetFocus(true)`),
`closeSubMenu()`, and the subtitle-timeout branch of
`onPanelTick()`. A **focused** Video node consumes the
D-pad/transport keys in its own internal handlers, so the
events never bubble up the focus chain to
`PlayerScreen.onKeyEvent` — `PlayerKey` never ran, the
highlight never moved. The panel *appeared* to half-work
because of two side paths: OK paused inside the node
itself and build 00022's observed-state reconcile raised
the panel anyway; captions worked because the subtitle
`LabelList` held real focus and a list's unconsumed keys
bubble correctly. Roku's Video node documentation is
consistent with this: `enableUI=false` means "most of the
Video node user interface will not be shown, and the
application is expected to implement the UI" — it
suppresses the UI, not the node's key handling — and the
onKeyEvent documentation delivers a key to a component
only when it bubbles up the focus chain unhandled. The
open-source sashimi-roku player states the resulting
design rule outright: "The screen NEVER gives remote
focus to a child node. Every key lands in [the screen's
handler]."

**Fix.** The screen now keeps focus for the entire
session. The Video node is never focused (a structural
pin greps `m.video.SetFocus` out of PlayerScreen.brs);
playback, seeking, state observation and caption
rendering do not need focus. The one sanctioned child
focus remains the subtitle `LabelList` while its menu is
open, and it now returns focus to the **screen**
(`m.top.SetFocus(true)`) on close and on the idle-timeout
drop. `onFocusChanged` is deliberately empty, with the
reasoning recorded in its comment so the discipline is
not "helpfully" restored later. All 00022 behaviour is
preserved: the panel still reconciles with the node's
observed state, OK alone pauses, FF/RW seek directly,
episode jumps exist only as panel items.

**Tests.** The suite cannot press keys on a TV, so the
focus/event path is pinned as closely as the host allows:
the state machine's full key×state sweep (extended for
the new panel shape), a structural absence pin on the
focus hand-off itself, and pins that the sanctioned list
focus and the screen-return calls exist. The hardware
proof — Left/Right visibly moving the highlight — is
Skye's next sideload, and is claimed nowhere here.

## 2. Netflix-style player beautification

The panel is rebuilt in the Netflix arrangement, keeping
exactly one player UI (the node's stays disabled):

- **Scrim:** full-width baked gradient PNG
  (`grad_player.png`, 1280×340 smoothstep alpha ramp)
  replacing the flat rectangle.
- **Title block:** title in MediumBold beside a LIVE
  badge slot (live only); info line carries the program
  string (live) or "Season N – Episode M" (series).
- **Seek bar:** 1136-wide track with a buffered layer
  (see §3 note), red progress fill, a white thumb shown
  when the bar is focused or scrubbing, and a focus glow
  behind the bar when it is the selected item. Time
  readouts are Netflix-style: elapsed at the left,
  **remaining** ("−44:32") at the right.
- **Control row:** drawn glyph icons (baked PNGs: play,
  pause, −10s/+10s chevrons, Prev/Next Ep, CC) over a
  text label, in slots that re-centre as a group for
  however many buttons the current panel has. Focused =
  red; disabled = slate (see §4).
- **Centre flash:** a baked radial disc + the state
  glyph (play/pause) flashes for 0.7 s on every
  *observed* play/pause transition — state-driven like
  the panel itself, so it fires whichever path paused.
- Typography/spacing: one 72 px margin grid, title at
  444, info 490, bar 560, readouts 584, buttons 624–702;
  nothing overlaps.

## 3. Seek-bar dragging (scrub)

The seek bar is a panel item (the panel's top row).
When it is selected, Left/Right **scrub**: a preview
thumb + a "Jump to h:mm:ss" line move with the target,
and playback does **not** jump until OK commits
(`m.video.seek` is written from exactly one place — the
commit path — pinned structurally). Back cancels to the
pre-scrub position (nothing was ever seeked, so cancel
is free); the 20 s idle drop also cancels rather than
committing. A press steps 10 s (FF/RW 60 s); holding
glides through the same lib/Scroll.brs press/hold/
release machine the poster walls use (400 ms hold delay
— a tap is one step by construction), at a
duration-scaled pace (whole stream in ~60 glide steps,
floored at 10 s). Down steps from the bar to the button
row (Play/Pause); Up from a button returns to the bar —
the panel is two rows tall, exactly as painted, and Tips
says so. This is "operating the selected menu item",
the one sanctioned way the D-pad touches position;
Left/Right still never seek directly anywhere else.

**Buffered layer honesty:** Roku's current Video field
table documents no steady buffered-position field (only
the live pause-buffer trio, valid while paused). The
painter therefore *probes* with
`HasField("bufferedPosition")` and paints the layer only
when the node actually exposes a value; on firmware
whose field table lacks it, the layer simply never
appears. No fabricated buffer state.

**Scrub previews:** Netflix's scrub thumbnails are
pre-generated sprite sheets (BIF). The Viu links data
carries no trickplay imagery, so the preview is the
thumb + target time, not a picture — stated plainly
rather than faked.

## 4. Live seeking + time sync

- **Data:** the guide now hands the player the current
  program's EPG boundaries (`liveProgStartMin` /
  `liveProgEndMin`, Epg-frame minutes read exactly via
  `EpgMinField`) and the channel's archive flag
  (`liveArchive`, from the EPG record's `tv_archive`,
  which `EpgParseChannels` now carries through).
- **Time sync:** live time displays derive from the
  **wall clock vs the EPG boundaries**, never the node's
  position (stream-relative, meaningless against a
  schedule). The bar spans the current program; at the
  live edge it fills to now; when the viewer is behind
  (seeked back, or paused — a paused live viewer falls
  behind 1 s/s), it fills to the *viewed* moment
  (`PlayerLiveViewedProgress`), and the badge switches
  from red "LIVE" to slate "M:SS behind". All math is
  pure library code, host-tested at boundaries.
- **Seekability, honestly:** a stream is seekable only
  when the service says the channel carries an archive
  (`tv_archive > 0`) **and** the node reports a real
  window (duration > 0) — `PlayerLiveSeekable`, latched
  once known, with focus re-anchoring. Seekable live
  gets the seek item + window scrub + live FF/RW
  (∓10 s within the window). Plain live gets the
  −10s/+10s buttons **shown but disabled** (slate,
  inert — the machine returns "none" for their OK and
  for FF/RW) under the LIVE badge, instead of pretending.
- **Which case are Skye's channels?** Determinable only
  at runtime: the rule reads the live EPG reply's
  `tv_archive` per channel, which the VM cannot fetch
  (no authenticated capture path — the same limit noted
  in build 00019). The latch + both presentations are
  in place; which one her channels land on will be
  visible on her TV (badge + whether the seek item
  appears). Nothing is pre-claimed.

## 5. Preview banners + gradients

- **Chunkiness root cause:** the hero "gradient" was
  seven flat alpha rectangles at hard steps (vertical
  strips at E6/B3/80/4D, horizontal at 66/B3/E6) — the
  banding was the design, not the image. All gradient
  fakes are replaced by **baked multi-step PNG ramps**
  (`assets-src/bake_gradients.py`, PIL, smoothstep
  easing, 256 alpha steps): hero (`grad_hero.png`),
  Details title + lower scrims (Posters keeping the
  `titleScrim`/`lowerScrim` ids), player scrim, centre
  disc. A stepped composite is now impossible by
  construction; structural pins grep the old strip
  alphas out of HomeScreen.xml and require the assets.
  The Live Guide uses only solid mattes/panels (no
  gradient fake existed there to replace).
- **Backdrops:** the hero already prefers the detail
  record's `backdrop` (DetailFields maps
  backdrop→background) over the catalog cover, swapped
  in by the settle enrichment; the catalog mapping
  (cover from cover/poster/image/thumbnail/img,
  background from background/backdrop/image_landscape)
  was audited — the largest landscape field the data
  carries is the one painted. No tiling or striping is
  applied to imagery anywhere.

## 6. "Rated" meta bug

**Finding:** there is no content-classification field
to map. The complete verified field lists
(`apk/V6_DETAIL_FLOW.md` §1, API_SPEC "Key models") show
the detail record carries scores only: `imdb_vote`
(IMDb), `rating` (a third-party score the app itself
renders as "Rating: %s" beside its logo), `rotten_vote`.
The channel mislabelled the `rating` score as "Rated X"
in both meta builders — hence "IMDb 6.4 • Rated 6.8".

**Fix (the brief's fallback branch):** the score is now
labelled "Rating" (the app's own label); "Rated" appears
only from a real classification. `DetailFields` maps a
`cert` from classification-shaped keys when a record
carries one, and the one source in the chain that really
has one — TMDB — now supplies it: `TmdbDetailUrl`
appends `release_dates,content_ratings`, the new
`TmdbCertification` extracts the US cert (movies) /
rating (TV), and `MergeDetailFields` fills an empty
cert. When nothing exists, "Rated" is omitted. Parser
tests pin the Grinch case (vote 6.4, rating 6.8,
cert ""), a cert-carrying record, both TMDB shapes, and
the merge. The stale polish16 pin that asserted the
buggy label was superseded in place, with the reason
recorded at the pin.

## 7. Polish pass + Eden's carried defect

- **Home status/footer:** the status label moved from
  the footer line (y696, shared with the credit) into
  its own band at y664, right-aligned, between the rows
  window and the footer — it can no longer crowd the
  credit at any length (ellipsize is on).
- **Focus re-anchoring (Eden's carried 00022 defect):**
  the screen used to poke `hasPrev`/`hasNext` directly,
  so a list change after an episode jump slid the
  highlight by index. All flag changes now go through
  `PlayerPanelSetEpisodes` / `PlayerPanelSetLiveSeekable`,
  which re-anchor by control ID (same control stays
  focused; a vanished control clamps to the nearest
  slot). Host-tested, including the Subtitles-stays-put
  cases.
- **Consistency:** truncation is ellipsizeMode="on" on
  every panel/hero/meta label; the panel's focus frame
  language (red fill) now matches the rest of the
  channel; spacing follows the 72 px margin grid in the
  rebuilt panel, and the Details scrims' soft fades
  replace two hard-edged blocks.
- **Tips** updated for the scrub model ("operating the
  selected seek bar"), the two-row panel, and the live
  archive/plain-live distinction.

## Research (cited per the brief)

- Roku Video node documentation (developer.roku.com,
  crawled 2026-11-28): `enableUI=false` semantics;
  `duration` "may change if the video is dynamic
  content, such as a live event"; `position` is "UTC
  time or elapsed since start of stream depending on
  content type"; `seek` is seconds from stream start;
  `pauseBufferStart/End/Position` + `pauseBufferEpoch
  Offset` (live only); `enableLiveAvailabilityWindow`
  ("scrubbing of the trickplay bar during the
  availability window of live linear streams");
  `streamingSegment.latency` (ms behind live edge).
- Roku onKeyEvent documentation: keys reach a
  component's handler only when they bubble up the
  focus chain unhandled; several node classes handle
  keys automatically when focused.
- sashimi-roku (open-source Roku player,
  github.com/bitstorm-labs/sashimi-roku): "The screen
  NEVER gives remote focus to a child node."
- Jellyfin for Roku (release notes): OSD raised by
  Up/Down/OK/Pause; the 2.0 OSD bar was informational
  only and 3.1.9 made the "OSD seekbar fully
  functional"; trickplay preview images while seeking.
- Netflix player UX patterns (published teardowns):
  chrome-free playback, auto-hiding controls, bottom
  gradient scrim, sprite-sheet scrub previews,
  elapsed/remaining readouts, progressive disclosure.

## Verification

- **bsc: 0 errors** (brighterscript validation of the
  whole package).
- **Host suite: fully green** — 1,148 passing checks
  across the whole run (counted as printed `ok` lines,
  Eden's audit): the brs-interpreter library suites
  (test_lib + test_epg + V6 flags), every structural
  stage including the new build23 stage (focus hand-off
  absence pin, scrub machine incl. cancel, live
  progress math from EPG boundaries, re-anchor,
  gradient assets packaged, Rated mapping), and the
  package-currency stage (zip byte-matches `channel/`).
- Package: `viu-channel.zip`, build_version=00023.

## Unproven on hardware (Skye's TV is the arbiter)

- That Left/Right now move the panel selection (the
  headline fix is code- and doc-verified, structurally
  pinned, and the mechanism is the standard one — but
  only her TV proves it).
- Scrub feel: glide pace, preview paint rate under the
  1 s panel tick + 50 ms scrub tick, commit latency.
- The centre flash and glyph rendering at TV distance.
- Which live case her channels fall into (archive vs
  plain) — runtime-determined by design (§4).
- The live "behind" figure specifically: it is computed
  from the node's `position` within its reported
  window, and Roku's docs note `position` may be
  UTC-based rather than window-relative for some live
  content; if her streams report it that way, the
  behind math clamps to zero and the badge would read
  LIVE for a behind viewer (the EPG-synced bar itself
  is unaffected — it is wall-clock based). Named by
  Eden in the grade round; only her TV settles it.
- Whether her firmware exposes `bufferedPosition`
  (probed at runtime; the layer is invisible if not).
- Gradient smoothness on her panel (baked ramps cannot
  band by construction, but the *backdrop image itself*
  is service data at whatever resolution it ships).
- TMDB cert fill on a real stub title (extraction is
  fixture-tested; the live TMDB detail call for cert
  data rides the existing fallback path).
