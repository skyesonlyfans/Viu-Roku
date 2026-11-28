# Build 00021 — Player controls rework, timer-driven held scrolling, Premium counter

Eden grade: **95/100 PASS** (Correctness 28/30,
Completeness 19/20, Edge Cases 14/15, Security 15/15,
Readability 9/10, Verification 10/10). She re-ran the
suite herself (886 ok lines, exact match), re-verified
the zip independently, and read all changed code in
full. Her two minor defects were BOTH FIXED in-build
after grading, with the suite re-run green and the zip
repackaged (the facts below are the post-fix package):
(1) `m.subPicked` was never set - `applySubtitle` now
raises it, so a hand pick is truly final for the title;
(2) subtitle-menu browsing did not reset the 20s idle
clock (the list consumes its own Up/Down) - `itemFocused`
now refreshes it. Suite: **888 checks green, bsc 0
errors**. Package: viu-channel.zip, 647,142 bytes, md5
`8a468c95855421ebbd1e9ffc6178faed`, byte-identical to
`channel/` (suite package stage). Manifest
`build_version=00021`.

Built from the owner's reports on 00020: the player's
controls "don't work" (Up paused - only OK should), the
panel's show/hide rules were wrong, subtitles needed
Up/Down choice - and, escalated mid-build, held scrolling
did not work AT ALL on her TV.

## 1. Held scrolling is TIMER-DRIVEN now (headline defect)

**Why the old approach failed on hardware.** Builds
00018-00020 inferred a hold from the GAP between repeated
press events, assuming a held Roku key delivers a stream
of press=true events to `onKeyEvent`. That assumption came
from the host `brs` interpreter's behaviour and from Roku's
built-in list/grid nodes (the firmware scrolls THOSE on
hold internally). On the owner's hardware, a custom
handler receives no usable repeat stream: she was
completely unable to hold-scroll. The 00018 mistake -
trusting the host model's behaviour over the device's -
is not repeated here.

**What the research says.** Roku's own documentation
guarantees only the two edges of a key:
developer.roku.com's `onKeyEvent()` reference states the
`press` parameter is "true if the key was pressed, and
false if the key was released" - no repeat delivery is
promised to custom handlers. And Roku's SDK documentation
describes the established custom-UI pattern as arming a
"smooth-scroll hold timer" on the press
(developer.roku.com, FocusBoundary: "arms a smooth-scroll
hold timer from onUnhandledKey"). Established Roku apps
with hand-built UIs drive hold motion from a Timer for
exactly this reason.

**The implementation** (lib/Scroll.brs, rewritten as an
explicit press/hold/release machine; Home, Grid/search
walls and the Guide all drive through it identically):
- press=true -> `ScrollPressStart`: take the FIRST step
  immediately, arm the hold; the screen starts its
  `scrollTimer` Timer node (100 ms, repeating).
- Each Timer fire -> `ScrollTickDir`: exactly one step.
  Fixed cadence = the owner's even-pace requirement met by
  construction (10 steps/second, no ramp, no bursts).
- press=false for the held direction -> `ScrollPressEnd`:
  the screen stops the Timer outright; the glide stops
  within one tick.
- A repeat press event, IF a remote/firmware delivers one
  mid-hold, is recognised ("none") and ignored - the Timer
  owns the cadence, so repeats can never double-step.
- Pressing a different direction mid-hold switches cleanly
  (fresh first step in the new direction).
- Cancel paths (`ScrollCancel` + Timer stop): any
  non-direction key, a dialog/panel/overlay opening
  (Guide categories, program info, search dialog), a mode
  switch, and the screen being hidden (every screen
  observes its own `visible` field - the scene hides the
  screen underneath on navigation). No ghost scrolling.
- Single taps are exactly one step (press step; release
  stops the Timer before any tick).
- The left-edge side menu can only open from the fresh
  press outcome - never from a tick or a hold that glided
  to the edge.
- Guide specifics preserved: ticks of Left at the window
  edge slide the window back an hour per tick; a glide Up
  into the header zone cancels the hold as it enters.

**Remote audit (all screens).** Every other `onKeyEvent`
in the channel was re-read for the same class of mistake:
Details, Login, Account, Tips and the scene's drawer all
act only on press=true for discrete actions and ignore
releases correctly; none of them assumes repeat delivery
or arms state on a press that a release must clear. The
player (below) follows the same discipline: `PlayerKey`
runs on press=true only, its timing is clock-based, and
releases are inert. No further instances of the defect
class were found.

## 2. Player input model (lib/PlayerPanel.brs `PlayerKey`)

The exact state machine as shipped. State: panel
hidden/shown, mode bar/subs, plus the Video node's
playing/not-playing. `PlayerKey(state, key, isLive,
playing, nowMs)` is pure and returns the action the
screen performs; every key x state cell is host-tested.

- HIDDEN + PLAYING: OK/Play -> pause + show panel
  ("pauseshow"). Left/Right -> nothing (deliberate no-op:
  they select panel items and no panel is up; the 00020
  hidden-state seek is removed). Up/Down/FF/RW -> episode
  jumps, never pause. Back -> exit player.
- HIDDEN + PAUSED: OK/Play -> resume, panel stays hidden
  ("resume"). Directions as above.
- PANEL (bar) OPEN (paused): Left/Right move the
  selection (clamped). OK activates the focused item:
  Play/Pause -> resume and DROP the panel ("resumehide");
  -10s/+10s (VOD) -> seek, panel stays; Subtitles -> open
  the menu ("opensubs"). Up/Down -> nothing. FF/RW ->
  episode jumps (panel drops via the jump path). Play key
  behaves as OK. Back -> drop the panel, stay paused
  ("hidepanel").
- SUBTITLE MENU OPEN: Up/Down choose (the menu's list
  owns those keys; the machine swallows its copies), OK
  selects - applies the track, persists the preference,
  returns to the panel. Back -> return to the panel
  ("closemenu"). Left/Right swallowed.
- AUTO-HIDE: 20 seconds (was 5) of no key presses drops
  the panel OR the subtitle menu (the 00020 menu exemption
  is removed, per spec); any key press restarts the clock.
  Dropping the menu also returns focus to the Video node
  in the same tick. If it drops while paused, playback
  stays paused and hidden; OK resumes.
- Live bars carry Play/Pause + Subtitles and the
  channel/current-program info, as in 00020.
- Native Video UI remains disabled: exactly one UI.

**D-1 fixed** (00020's logged defect): the stored
subtitle preference is now applied against sidecar AND
embedded tracks at play start. `applySubPref` builds the
option list from both sources, and because embedded
tracks (`availableSubtitleTracks`) may only become
readable after the node takes the content, application is
deferred: `onVideoState` re-applies until the preference
resolves (`m.subPrefDone`) - and never overrides a track
the viewer picked by hand for that title
(`m.subPicked`). Episode jumps reset both flags.

## 3. Premium time counter (side menu)

A display row under "Tips and Help" in the drawer:
`Premium: X h Y m left` (TOTAL hours, never days), or
`Premium: Needs Payment`, or `Premium: —`.

**Data (evidence).** API_SPEC.md's AccountInfo record:
`GET accountinfo/{token}` returns `Your_Premium_Status`
and `Premium_Expires_on`, both Strings - the same record
AccountScreen already renders verbatim. lib/Premium.brs
owns the label rules as pure functions:
- Expiry parses (primary format "yyyy-MM-dd HH:mm:ss" -
  the service's stamp format, as in the EPG schedule; a
  date-only "yyyy-MM-dd" is read as expiring at that day's
  end) and is in the future -> "X h Y m left".
- Expiry parses and is now/past -> "Needs Payment".
- Expiry absent/unparseable AND status demonstrably not
  premium (explicit negatives only: none/free/expired/
  inactive/cancelled and their plain phrases) ->
  "Needs Payment".
- Expiry absent/unparseable with premium or unknown
  status -> "Premium: —". The remaining time is genuinely
  unknown in that case and is never fabricated. The exact
  `Premium_Expires_on` format is not guaranteed by the
  spec, which is why the parse is strict and the dash
  exists.
The scene fetches on drawer open when its cache is older
than five minutes (scene-owned task, attach-before-RUN,
consume-once), repaints from cache immediately, and keeps
the last known values on failure. The row is a plain
Label - NOT in `menuTargets`, so the drawer's selection
can never land on it and OK can never reach it (pinned
structurally). Tips and Help gained one line explaining
the counter, and its player lines were rewritten to the
00021 model.

## Honest unproven-on-hardware list
Nothing new in 00021 has touched the owner's TV: the
timer glide itself (cadence feel, Timer behaviour under
the real render thread, release-stops-within-one-tick),
every cancel path, the PlayerKey model against the real
Video node (including whether her remote's Up truly never
pauses now), the subtitle menu's 20s drop with a real
track list, the deferred embedded-track preference, and
the Premium counter against her real account record -
in particular whether her `Premium_Expires_on` arrives in
the strict stamp format (if it does not, the row honestly
shows the dash or Needs Payment per her status, and her
report of what the Account screen shows will pin the
format for a follow-up). Her TV remains the arbiter.
