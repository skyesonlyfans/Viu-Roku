# Build 00022 — Public Release V2

Fourth release in the public series, cut from the owner's
bugtest of build 00021 on her TV: the control panel did not
appear when she paused, single remote presses moved two
titles at a time, and the Premium counter needed to read in
days. Plus a branding pass: the release title, and the
creator credit reduced to exactly two sanctioned places with
the owner's portrait joining the Account page.

Suite: 1,011 checks green (library assertions + all
structural stages + package currency), bsc 0 errors. Zip
byte-identical to `channel/`.

## A. The panel follows the Video node's real state

Root cause of "the menu options don't open when I pause":
focus sits on the Video node during playback, and the node
can act on transport keys internally (its own pause) even
with its UI disabled. In that path the pause is real but the
key never becomes a screen decision, so 00021's key-only
wiring never raised the panel — the screen's bookkeeping
said "playing" while the node sat paused.

Fix: panel visibility is now reconciled with the OBSERVED
state. `PlayerPanelReconcile(state, videoState, nowMs)` in
lib/PlayerPanel.brs runs from `onVideoState` on every
non-terminal state change: observed `paused` with the panel
down raises it (idle clock starts at the pause), observed
`playing` drops it — unless the subtitle menu is open, which
a resume must not tear down. Buffering changes nothing. The
PlayerKey machine stays the decision layer for keys; the
reconciler is the decision layer for reality, and the unit
tests pin the headline case: an external pause event raises
the panel with no key ever pressed.

## B. One tap, one step — by construction

"Everything scrolls too fast, single presses move two
titles." Two mechanisms compounded: the 100 ms glide timer's
first tick could land before a quick tap's release was
processed (press step + tick step = two), and any repeat
press events were a second double-step risk.

lib/Scroll.brs is rewritten around a HOLD DELAY: the press
takes its single step and starts a 50 ms timer; ticks
accumulate held time but step NOWHERE until the key has
been held 400 ms; only then do glide steps begin, on an
even 150 ms beat (~6.7 steps/second, down from 10). A tap
therefore moves exactly one title no matter when the
release is processed — pinned by a test that fires every
delay-window tick before releasing and counts the movement.
Repeat press=true events mid-hold are recognised and
ignored WITHOUT resetting the hold clock (a remote that
repeats would otherwise never glide). A direction switch
mid-hold steps immediately in the new direction and re-arms
the delay there. All three scrolling screens (Home, Grid,
Live guide) pass the tick length in explicitly, and their
timers now run at 0.05 s to match the machine. The
left-edge menu still opens only on a genuine fresh tap:
repeat presses return "none" from the machine, and the
screens' menu logic keys off press steps only.

## C. Premium reads days : hours : minutes

Premium is bought in months, so the counter under Tips and
Help now splits the remaining time into whole days first:
"Premium: 45 d 3 h 12 m left". Under a day the day field is
omitted — "Premium: 12 h 5 m left" — and an elapsed term
still reads "Premium: Needs Payment". Same source
(`Premium_Expires_on` from the account record), same honest
dash when the record can't be read; only lib/Premium.brs'
split and label changed, with the tests updated to match
(including the date-only end-of-day case: "1 d 11 h 59 m").

## D. Title and credits

- The release is **Public Release V2**: README title,
  Account page version line ("Version: Public Release V2
  (build 00022)"), package build_version=00022.
- The credit "Created by @SkyeProbably on Instagram" now
  appears in EXACTLY two places in the app: (1) the Home
  screen footer, unchanged; (2) beside the portrait on the
  Account page. The side drawer's instance is removed, and
  a structural test counts occurrences across the app
  source and fails the build unless the count is exactly
  two.
- The portrait: the owner's cinematic side profile
  (assets-src/skye-avatar-account.png) baked with the same
  liquid-glass treatment as the login greeting — frost
  layer from the image's own blurred edge colours, milky
  overlay, feathered inner melt, highlight rim, rounded
  alpha-feathered edge (assets-src/bake_account_glass.py)
  — placed on the RIGHT side of the Account page, credit
  line directly under it. The login greeting is untouched.

## Player remote spec — refined (binding)

Per the owner's direction during this build, superseding
the 00021 model wherever they differed:

- The D-pad and OK operate the context menu ONLY.
  Left/Right are not seek or skip controls in any state;
  in the panel they move the selection, elsewhere they do
  nothing. Up/Down belong to the subtitle list while it is
  open and do nothing otherwise.
- Seeking lives ONLY on the remote's FF/RW buttons (∓10s
  per press, panel open or closed) and on the panel's own
  -10s/+10s buttons, activated with OK.
- Episode jumps are no longer a D-pad action (00021 had
  them on Up/Down and FF/RW). Episode navigation survives
  ONLY as panel items: for a series episode the panel gains
  Prev Ep / Next Ep (when the links reply offered a
  neighbour either side), and OK on one runs the same
  save-progress → resume-position → links → play chain as
  before. The panel widened from four to six control slots
  to hold them; `PlayerPanelControlsFor(state, isLive)` is
  the single control list the key machine, the focus
  resolver and the painter all read, so they cannot
  disagree about what an index means.
- Tests sweep every key against every machine state and
  pin the rules: Left/Right never emit a seek or jump
  action; no key other than FF/RW ever seeks directly; no
  key other than OK on an episode item ever jumps.

Tips and Help teaches the refined model (FF/RW skip; arrows
never skip; Prev Ep / Next Ep in the panel).

## Regression posture

Guide, lists, save-login, search, hero/rail and the data
core are untouched except where noted (scroll timing in the
three scrolling screens; Account page layout gained the
portrait column and its body text narrowed to fit). The
full suite — including every prior build's structural
stage — is green, and the zip is byte-identical to the
source tree.

## Honest limits — unproven until the owner's TV says so

- Panel-on-pause is now state-driven, but whether her
  firmware reports the internally-handled pause through
  `video.state` promptly is a hardware behaviour the suite
  cannot prove.
- Whether her remote's FF/RW presses reach the screen for
  direct seeking (vs. being consumed for native trickplay
  on her model) is likewise unproven; the panel's seek
  buttons cover the same actions either way.
- The 50 ms-tick glide's feel — and how quickly a release
  stops it on her firmware — needs her hand on the remote;
  the model guarantees the counts, not the feel.
- The D:H:M counter is verified against synthetic account
  records; her real `Premium_Expires_on` value gets its
  first read on her account.
- The Account portrait's baked glass is verified as an
  asset; its blend against the page on her panel is hers
  to judge.
