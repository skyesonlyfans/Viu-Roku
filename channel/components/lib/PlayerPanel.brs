' PlayerPanel - the playback control panel's pure logic
' (build 00020; input model REWORKED in build 00021;
' panel visibility reconciled with the Video node's
' OBSERVED state in build 00022 - see PlayerPanelReconcile).
' PlayerScreen renders what this library decides: which
' controls exist, which one is focused, when the panel
' auto-hides, what the subtitle menu offers, and - since
' 00021 - what every remote key DOES, via PlayerKey below.
' Everything here is PURE (plain values in, plain values out;
' no nodes, no registry, no network), like Epg.brs and
' Lists.brs, so the host suite can exercise all of it.
'
' The panel SUPERSEDES the Video node's native UI
' (PlayerScreen sets enableUI="false"): there is exactly one
' playback UI.
'
' THE INPUT MODEL (00021, refined bindingly in 00022):
'   * OK - and only OK - activates a panel control.
'     The remote's Play/Pause key ONLY toggles play/pause
'     and NEVER activates anything (build 00027, Skye-
'     ordered: with Next Ep highlighted, pressing Play
'     jumped episodes - Play had been treated as OK in
'     the panel branches below; that equivalence is now
'     confined to the panel-HIDDEN branch, where toggling
'     is all Play can do). Direction keys NEVER pause or
'     resume anything by themselves.
'   * The panel (context menu) is visible ONLY while paused:
'     OK while playing pauses AND raises it; it also stays
'     up while the subtitle menu is open. While playing with
'     the panel hidden, NO d-pad press summons it.
'   * The D-PAD IS FOR THE MENU ONLY (00022 refinement,
'     binding): Left/Right move the panel selection and do
'     NOTHING else in any state - they never seek and never
'     skip, hidden or open. Up/Down work the subtitle menu
'     (via its list) and do nothing elsewhere.
'   * SEEKING BELONGS TO THE FF/RW KEYS (00022): the
'     remote's dedicated fastforward/rewind keys seek
'     -10s/+10s directly, panel open or hidden. The only
'     other seek path is the panel's own -10s/+10s buttons,
'     activated with OK. (00021 put episode jumps on FF/RW
'     and Up/Down; the 00022 spec superseded that - the
'     jump actions no longer exist in this machine.)
'   * Panel open: Left/Right move the selection, OK
'     activates the focused item. Activating Play resumes
'     and drops the panel; seek items seek and keep the
'     panel (still paused); Subtitles (CC) opens the menu.
'     For a series episode the panel also carries a
'     Next Ep item (when the links reply offered one):
'     OK on it jumps - episode navigation lives HERE and
'     nowhere else (00022). (Build 00027, Skye-ordered:
'     the previous-episode item was REMOVED entirely -
'     Skye ruled a previous-episode jump "isn't possible"
'     for this service, so the control, its action and
'     all of its state plumbing are gone.)
'   * Subtitle menu: Up/Down choose (the screen's list owns
'     those keys), OK selects and returns to the panel,
'     Back returns to the panel.
'   * Back dismisses menu -> panel -> (hidden) exits the
'     player. An open panel/menu left untouched for
'     PlayerPanelTimeoutMs (20s) drops away by itself; any
'     key press restarts that clock. If it drops while
'     paused, playback stays paused and OK resumes.
'
' Panel state AA (quoted keys, the house rule):
'   { "visible": bool, "focus": int, "shownAtMs": int,
'     "mode": "bar" | "subs",
'     "hasNext": bool,
'     "liveSeekable": bool,
'     "scrubbing": bool, "scrubSec": int,
'     "scrubMin": int, "scrubMax": int }
' "focus" indexes PlayerPanelControlsFor(state, isLive);
' in "subs" mode the screen's own list focus applies and
' "focus" is left untouched so closing the menu returns
' to the Subtitles control. "hasNext" is the current
' episode's next neighbour (set by the screen from the
' links reply): it gates the Next Ep panel item - the
' ONLY episode navigation there is (build 00022; the
' previous-episode neighbour was removed in 00027).
'
' BUILD 00023 ADDITIONS:
'   * "seek" - the seek bar is a panel item (the panel's
'     top row, painted above the button row). When it is
'     the selected item, Left/Right SCRUB: a preview thumb
'     and target time move, playback does NOT jump until
'     OK commits; Back cancels to the pre-scrub position.
'     Scrubbing is operating the selected menu item - the
'     one sanctioned way the D-pad touches position, and
'     it never seeks directly (nothing plays from a new
'     position until the commit). Down from the bar steps
'     to the button row (Play/Pause); Up from a button
'     returns to the bar - the panel is two rows tall,
'     exactly as painted. Up/Down anywhere else in the
'     panel still do nothing.
'   * "liveSeekable" - whether THIS live stream may be
'     seeked at all, decided by PlayerLiveSeekable from
'     the service's own archive flag plus the Video
'     node's reported window. A plain live stream gets
'     the -10s/+10s items SHOWN BUT DISABLED and no seek
'     item: the panel says "Live" honestly instead of
'     pretending to seek. A seekable (DVR/archive) live
'     stream gets the seek item and live FF/RW.
'   * Focus RE-ANCHORING (Eden's carried 00022 defect):
'     when the control list changes shape under a shown
'     panel (episode neighbours after a jump, live
'     seekability latching), the setters below keep the
'     focus on the same control ID, not the same index.

' How long the panel/menu stays up with no key press
' (20 seconds, per the owner's 00021 spec).
function PlayerPanelTimeoutMs() as integer
    return 20000
end function

function PlayerPanelNew() as object
    return { "visible": false, "focus": 0, "shownAtMs": 0, "mode": "bar", "hasNext": false, "liveSeekable": false, "scrubbing": false, "scrubSec": 0, "scrubMin": 0, "scrubMax": 0 }
end function

' The control ids on the bar, left to right. VOD leads
' with "seek" - the seek bar itself, the panel's top row
' (build 00023) - then the seek buttons around Play/Pause.
' Live's base list is the seek buttons + Play/Pause +
' Subtitles: on a plain live stream the seek buttons are
' present but DISABLED (PlayerPanelControlEnabled), so
' the panel's shape stays stable and honest; the "seek"
' item joins only when the stream proves seekable (see
' PlayerPanelControlsFor). Subtitles is ALWAYS present:
' a stream with no tracks opens a menu that says so
' honestly instead of the control silently missing.
function PlayerPanelControls(isLive as boolean) as object
    if isLive then return ["rew", "playpause", "ff", "subs"]
    return ["seek", "rew", "playpause", "ff", "subs"]
end function

' The control list for a specific panel state: the base
' list plus, for series playback, the episode item the
' state flag offers - "nextep" just before Subtitles
' (build 00027: the previous-episode item that used to
' lead the list was removed entirely, Skye-ordered).
' Live never carries
' episode items; a seekable live stream gains the "seek"
' item at the head. This is the list "focus" indexes,
' the list PlayerKey moves within, and the list the
' screen paints - one source, so they can never
' disagree.
function PlayerPanelControlsFor(state as object, isLive as boolean) as object
    ctrls = PlayerPanelControls(isLive)
    if isLive then
        if GetBoolCI(state, "liveSeekable") then
            out = ["seek"]
            for each c in ctrls
                out.Push(c)
            end for
            return out
        end if
        return ctrls
    end if
    out = []
    for each c in ctrls
        if c = "subs" and GetBoolCI(state, "hasNext") then out.Push("nextep")
        out.Push(c)
    end for
    return out
end function

' Whether a control can be ACTIVATED in this state. The
' one disabled case (build 00023): a plain live stream's
' -10s/+10s buttons - shown (dimmed, under a LIVE badge)
' but inert, because there is no seekable window behind
' them. Everything else is always enabled.
function PlayerPanelControlEnabled(state as object, isLive as boolean, id as string) as boolean
    if isLive and not GetBoolCI(state, "liveSeekable") then
        if id = "rew" or id = "ff" then return false
    end if
    return true
end function

' True when this panel's list carries the seek bar item.
function PlayerPanelHasSeek(state as object, isLive as boolean) as boolean
    for each c in PlayerPanelControlsFor(state, isLive)
        if c = "seek" then return true
    end for
    return false
end function

' The display label for one control id. Play/Pause is the
' only state-dependent one; the caller passes the video
' state ("playing" shows Pause, anything else shows Play).
function PlayerPanelLabel(id as string, videoState as string) as string
    if id = "playpause" then
        if videoState = "playing" then return "Pause"
        return "Play"
    end if
    if id = "rew" then return "-10s"
    if id = "ff" then return "+10s"
    if id = "seek" then return "Seek"
    if id = "subs" then return "Subtitles"
    if id = "nextep" then return "Next Ep"
    return id
end function

' Show the panel (or keep it up) and restart the idle
' clock. Any d-pad/OK press during playback routes here.
' Build 00027 round 2: Show is SELECTION-NEUTRAL by
' design - it is also the clock-refresh call the subtitle
' menu paths (open/close/browse) use, and a refresh must
' never yank the selection. Genuine OPENS go through
' PlayerPanelOpen below instead.
sub PlayerPanelShow(state as object, nowMs as integer)
    state["visible"] = true
    state["shownAtMs"] = nowMs
end sub

' Open the panel FOR THE VIEWER (build 00027 round 2,
' Skye-ordered): EVERY user-visible open starts with the
' Play/Pause control selected. The bug this fixes: the
' panel state AA persisted its focus index across
' hide/show (PlayerPanelHide resets mode/scrubbing but
' not focus), so reopening could land on the seek bar or
' +10s and the next OK would seek instead of toggling
' play/pause. Open = Show + selection reset: mode out of
' "subs", any scrub dropped (never committed), and focus
' pointed at "playpause" through PlayerPanelFocusId -
' the same focus-by-id machinery setParams uses to open
' a live panel on Play/Pause (PlayerScreen, build 00023).
' The focus-by-id machinery indexes the control list for
' a given isLive, so Open takes isLive exactly as that
' setParams call does; "playpause" exists in every list
' shape (VOD, series, plain live, seekable live), so the
' reset lands on Play/Pause in all of them. The screen
' converts ONLY its genuine open paths to this call
' (the pauseshow key branch, the observed-pause
' reconcile "show", handlePlayToggle's pause branch,
' and the showPanel helper); the subtitle menu's
' clock-refresh calls keep plain PlayerPanelShow.
sub PlayerPanelOpen(state as object, nowMs as integer, isLive as boolean)
    PlayerPanelShow(state, nowMs)
    state["mode"] = "bar"
    state["scrubbing"] = false
    PlayerPanelFocusId(state, isLive, "playpause")
end sub

sub PlayerPanelHide(state as object)
    state["visible"] = false
    state["mode"] = "bar"
    ' Hiding mid-scrub CANCELS the scrub (build 00023):
    ' the target was never committed, playback never
    ' moved, so dropping the panel is a cancel by shape -
    ' including the idle-timeout drop.
    state["scrubbing"] = false
end sub

' Reconcile the panel with an OBSERVED Video state change
' (build 00022). Returns the visibility action the screen
' must apply to its nodes: "show", "hide", or "none".
'
' WHY THIS EXISTS (the owner's 00021 bugtest: "the menu
' options don't open when i pause anything"): in 00021
' the ONLY path that raised the panel was the key handler
' - PlayerKey returning "pauseshow" after the screen
' itself toggled the pause. But during playback focus
' sits on the Video node (PlayerScreen focuses it in
' playCurrent), and the node can consume transport keys
' internally - even with its native UI disabled - so a
' pause could happen entirely inside the node: playback
' paused, the key never bubbled to the screen, PlayerKey
' never ran, and the screen's panel bookkeeping sat at
' "hidden" while the node was really paused. The two
' could diverge because visibility was keyed off the
' screen's own bookkeeping instead of the node's state.
'
' The fix makes the OBSERVED state authoritative for
' visibility, with this function as the decision layer:
'   state "paused"  + panel hidden  -> "show" (any pause,
'     from any path - OK, the Play key, the node's own
'     handling - raises the panel, idle clock restarted)
'   state "paused"  + panel visible -> "none"
'   state "playing" + panel visible in bar mode -> "hide"
'     (resuming drops the panel, whoever resumed it)
'   state "playing" + subtitle menu open -> "none" (the
'     menu is a deliberate overlay; dropping it mid-pick
'     because playback resumed underneath would strand
'     the viewer's selection - it closes via OK/Back/the
'     idle timeout as before)
'   anything else (buffering, none, ...) -> "none": the
'     panel rides through transient states untouched.
' Terminal states ("error"/"finished") are NOT handled
' here - the screen hides the panel for those itself,
' as it did before.
function PlayerPanelReconcile(state as object, videoState as string, nowMs as integer) as string
    if videoState = "paused" then
        if GetBoolCI(state, "visible") then return "none"
        PlayerPanelShow(state, nowMs)
        return "show"
    end if
    if videoState = "playing" then
        if not GetBoolCI(state, "visible") then return "none"
        if GetStrCI(state, "mode") = "subs" then return "none"
        PlayerPanelHide(state)
        return "hide"
    end if
    return "none"
end function

' True when the panel is up and the idle timeout has
' elapsed - the screen's 1s timer hides it then.
function PlayerPanelExpired(state as object, nowMs as integer) as boolean
    if not GetBoolCI(state, "visible") then return false
    return (nowMs - GetIntCI(state, "shownAtMs")) >= PlayerPanelTimeoutMs()
end function

' Move the bar focus by dir (-1/+1), clamped at both ends
' (no wrap: the ends are where the d-pad should stop).
' Returns the new focus index.
function PlayerPanelMove(state as object, dir as integer, count as integer) as integer
    f = GetIntCI(state, "focus") + dir
    if f < 0 then f = 0
    if f > count - 1 then f = count - 1
    if count <= 0 then f = 0
    state["focus"] = f
    return f
end function

' The focused control id, or "" when the index is stale.
function PlayerPanelFocusedId(state as object, isLive as boolean) as string
    ctrls = PlayerPanelControlsFor(state, isLive)
    f = GetIntCI(state, "focus")
    if f < 0 or f >= ctrls.Count() then return ""
    return ctrls[f]
end function

' Point the focus at a control ID (no-op when the ID is
' not in the current list).
sub PlayerPanelFocusId(state as object, isLive as boolean, id as string)
    ctrls = PlayerPanelControlsFor(state, isLive)
    for i = 0 to ctrls.Count() - 1
        if ctrls[i] = id then
            state["focus"] = i
            return
        end if
    end for
end sub

' Re-anchor the focus after the control list changed
' shape (build 00023, Eden's carried 00022 defect): keep
' the SAME control focused by ID; when that control is
' gone, clamp the old index into the new list's range.
sub PlayerPanelRefocus(state as object, isLive as boolean, keepId as string)
    ctrls = PlayerPanelControlsFor(state, isLive)
    if ctrls.Count() = 0 then
        state["focus"] = 0
        return
    end if
    if keepId <> "" then
        for i = 0 to ctrls.Count() - 1
            if ctrls[i] = keepId then
                state["focus"] = i
                return
            end if
        end for
    end if
    f = GetIntCI(state, "focus")
    if f < 0 then f = 0
    if f > ctrls.Count() - 1 then f = ctrls.Count() - 1
    state["focus"] = f
end sub

' Set the episode-neighbour flag (the screen calls this
' from setParams and after every episode jump) WITHOUT
' stranding the focus: the 00022 screen poked the flags
' directly, so a jump that changed the list slid the
' highlight onto a different control than the one the
' viewer was looking at. Build 00027 (Skye-ordered):
' only the NEXT neighbour remains - the previous-
' episode flag and its parameter are gone with the
' control they gated.
sub PlayerPanelSetEpisodes(state as object, hasNext as boolean)
    keepId = PlayerPanelFocusedId(state, false)
    state["hasNext"] = hasNext
    PlayerPanelRefocus(state, false, keepId)
end sub

' Latch live seekability (the screen calls this when the
' Video node's window first proves itself) with the same
' re-anchoring: the "seek" item appearing at the head of
' the list must not slide the highlight off the control
' the viewer is on.
sub PlayerPanelSetLiveSeekable(state as object, seekable as boolean)
    if GetBoolCI(state, "liveSeekable") = seekable then return
    keepId = PlayerPanelFocusedId(state, true)
    state["liveSeekable"] = seekable
    PlayerPanelRefocus(state, true, keepId)
end sub

' --- seek-bar scrubbing (build 00023) ------------------------------
' The scrub state lives in the panel AA: "scrubbing",
' plus the target and its range in the Video node's own
' coordinate (seconds from the start of the stream - for
' a live DVR window, seconds from the window's start,
' which is exactly what Video.seek takes). The screen
' begins a scrub with the CURRENT position and the legal
' range, steps it on key presses and glide ticks, and
' seeks ONLY on the commit action.

sub PlayerPanelScrubBegin(state as object, posSec as integer, minSec as integer, maxSec as integer)
    t = posSec
    if t < minSec then t = minSec
    if t > maxSec then t = maxSec
    state["scrubbing"] = true
    state["scrubMin"] = minSec
    state["scrubMax"] = maxSec
    state["scrubSec"] = t
end sub

' Step the scrub target by dir * stepSec, clamped to the
' range fixed at begin. Returns the new target.
function PlayerPanelScrubStep(state as object, dir as integer, stepSec as integer) as integer
    t = GetIntCI(state, "scrubSec") + dir * stepSec
    lo = GetIntCI(state, "scrubMin")
    hi = GetIntCI(state, "scrubMax")
    if t < lo then t = lo
    if t > hi then t = hi
    state["scrubSec"] = t
    return t
end function

' --- live time sync (build 00023) ----------------------------------
' Live time displays derive from the WALL CLOCK against
' the EPG program boundaries the guide hands the player
' (program start/end in Epg minutes), never from the
' Video node's position: a live node's position is
' stream-relative and means nothing against a schedule.

' A live stream is seekable only when the SERVICE says
' the channel carries an archive (the EPG channel
' record's tv_archive flag) AND the node reports a real
' window (duration > 0). Either one saying no settles it.
function PlayerLiveSeekable(archiveFlag as integer, nodeDurationSec as integer) as boolean
    return archiveFlag > 0 and nodeDurationSec > 0
end function

' Seconds the viewer is behind the live edge, from the
' node's window: position counts from the window start,
' the edge is the window's end.
function PlayerLiveBehindSec(durationSec as integer, positionSec as integer) as integer
    b = durationSec - positionSec
    if b < 0 then b = 0
    if b > durationSec then b = durationSec
    return b
end function

' Program progress at the LIVE EDGE (now): elapsed and
' total in seconds, frac in [0,1]. A program whose
' boundaries are missing or inverted yields zeros - the
' screen hides the bar rather than inventing progress.
function PlayerLiveProgress(progStartMin as integer, progEndMin as integer, nowMin as integer) as object
    total = (progEndMin - progStartMin) * 60
    if total <= 0 then return { "elapsedSec": 0, "totalSec": 0, "frac": 0.0, "behindSec": 0, "atLive": true }
    elapsed = (nowMin - progStartMin) * 60
    if elapsed < 0 then elapsed = 0
    if elapsed > total then elapsed = total
    return { "elapsedSec": elapsed, "totalSec": total, "frac": elapsed / total, "behindSec": 0, "atLive": true }
end function

' Program progress at the VIEWED moment: the live-edge
' progress shifted back by however far behind the edge
' the viewer is (seeked back in the window, or paused -
' a paused live viewer falls behind at one second per
' second, which is exactly the node's growing gap).
function PlayerLiveViewedProgress(progStartMin as integer, progEndMin as integer, nowMin as integer, behindSec as integer) as object
    total = (progEndMin - progStartMin) * 60
    if total <= 0 then return { "elapsedSec": 0, "totalSec": 0, "frac": 0.0, "behindSec": behindSec, "atLive": behindSec <= 5 }
    elapsed = (nowMin - progStartMin) * 60 - behindSec
    if elapsed < 0 then elapsed = 0
    if elapsed > total then elapsed = total
    return { "elapsedSec": elapsed, "totalSec": total, "frac": elapsed / total, "behindSec": behindSec, "atLive": behindSec <= 5 }
end function

' --- the key state machine (build 00021) ---------------------------
' PlayerKey is the single decision point for remote keys in
' the player. It mutates the panel state and returns the
' ACTION the screen must perform:
'   "none"      swallow the key, do nothing else
'   "pauseshow" OK while playing: pause, then show the panel
'   "resume"    OK while paused + panel hidden: resume only
'   "pause"     panel Play/Pause item while playing: pause,
'               panel stays up
'   "resumehide" panel Play/Pause item while paused: resume
'               and drop the panel
'   "move"      panel focus moved (repaint)
'   "seekback" / "seekfwd"  a seek: emitted by OK on the
'               panel's -10s/+10s items (panel stays) AND
'               directly by the remote's rewind/fastforward
'               keys in any non-menu state (00022 - the
'               FF/RW keys are the only direct seek source;
'               Left/Right NEVER produce these actions)
'   "jumpnext"  OK on the panel's Next Ep item - the ONLY
'               source of this action (00022): no remote
'               key emits it
'   "playtoggle"  the remote's Play/Pause key while the
'               panel is visible in ANY mode (build 00027,
'               Skye-ordered): Play ONLY toggles play/
'               pause and NEVER activates the focused
'               control - before 00027 the panel branches
'               treated Play as OK, so Play on a focused
'               Next Ep jumped episodes, Play in the
'               subtitle menu selected a track, and Play
'               could begin/commit a scrub. The screen
'               answers this action by cancelling any
'               scrub WITHOUT committing, closing the
'               subtitle menu WITHOUT selecting, then
'               toggling play/pause. (With the panel
'               HIDDEN, Play keeps its toggle actions -
'               "pauseshow"/"resume" - which are play/
'               pause behaviour, not selection.)
'   "opensubs"  panel Subtitles item: open the subtitle menu
'   "subselect" OK in the subtitle menu: apply the list's pick
'   "closemenu" Back in the subtitle menu: return to the panel
'   "hidepanel" Back in the panel: drop it (still paused)
'   "exit"      Back with the panel hidden: leave the player
'   "scrubbegin" / "scrubmove" / "scrubcommit" /
'   "scrubcancel"  the seek-bar scrub (build 00023): begin
'               starts the preview at the current position,
'               move steps it, commit performs the seek,
'               cancel drops it - playback only ever moves
'               on commit.
' "playing" is the screen's read of the Video node state
' (state = "playing"); every other state counts as not
' playing, matching togglePlayPause's own test.
function PlayerKey(state as object, key as string, isLive as boolean, playing as boolean, nowMs as integer) as string
    visible = GetBoolCI(state, "visible")
    mode = GetStrCI(state, "mode")
    ' Any key press while anything is open restarts the
    ' 20-second idle clock.
    if visible then state["shownAtMs"] = nowMs
    if visible and mode = "subs" then
        if key = "back" then
            state["mode"] = "bar"
            return "closemenu"
        end if
        ' Build 00027: Play in the subtitle menu is a
        ' play/pause toggle ONLY - it must never select
        ' the list's pick (it returned "subselect" before,
        ' as OK's twin). The screen closes the menu
        ' without selecting, then toggles.
        if key = "play" then return "playtoggle"
        if key = "OK" then return "subselect"
        ' Up/Down belong to the menu's list; Left/Right and
        ' everything else are swallowed behind the menu.
        return "none"
    end if
    if visible then
        ' Bar mode. Invariant: the panel is up only while
        ' paused (or in the instant OK raised it).
        if key = "back" then
            if GetBoolCI(state, "scrubbing") then
                ' Back cancels the scrub: the target is
                ' dropped, playback never moved (00023).
                state["scrubbing"] = false
                return "scrubcancel"
            end if
            PlayerPanelHide(state)
            return "hidepanel"
        end if
        if GetBoolCI(state, "scrubbing") then
            ' Scrubbing the seek bar (00023): Left/Right
            ' (and FF/RW, in bigger steps) move the preview
            ' target; OK commits the seek; everything else
            ' is swallowed - the scrub is modal until it is
            ' committed or cancelled.
            if key = "left" or key = "right" or key = "fastforward" or key = "rewind" then return "scrubmove"
            ' Build 00027: Play while scrubbing CANCELS
            ' the scrub (the preview target is dropped,
            ' exactly as Back's cancel drops it) and then
            ' toggles play/pause - it must never COMMIT
            ' the seek (it shared OK's branch before).
            if key = "play" then
                state["scrubbing"] = false
                return "playtoggle"
            end if
            if key = "OK" then
                state["scrubbing"] = false
                return "scrubcommit"
            end if
            return "none"
        end if
        ' The remote's FF/RW keys seek directly even with
        ' the panel up (00022); the panel stays where it
        ' is. On a plain live stream there is nothing to
        ' seek - the keys honestly do nothing (00023).
        if key = "fastforward" then
            if isLive and not GetBoolCI(state, "liveSeekable") then return "none"
            return "seekfwd"
        end if
        if key = "rewind" then
            if isLive and not GetBoolCI(state, "liveSeekable") then return "none"
            return "seekback"
        end if
        ' Build 00027: with the panel up, the Play/Pause
        ' key is intercepted HERE - before any focused-
        ' control logic - so it can only ever toggle.
        ' Whatever has focus (seek bar, Next Ep, the
        ' seek buttons, Subtitles), Play returns the one
        ' "playtoggle" action and nothing else.
        if key = "play" then return "playtoggle"
        id = PlayerPanelFocusedId(state, isLive)
        if id = "seek" then
            ' The seek bar is selected (00023): Left/Right
            ' or OK start scrubbing it. Down steps down to
            ' the button row; Up is already at the top row.
            if key = "left" or key = "right" or key = "OK" then return "scrubbegin"
            if key = "down" then
                PlayerPanelFocusId(state, isLive, "playpause")
                return "move"
            end if
            return "none"
        end if
        if key = "left" then
            PlayerPanelMove(state, -1, PlayerPanelControlsFor(state, isLive).Count())
            return "move"
        end if
        if key = "right" then
            PlayerPanelMove(state, 1, PlayerPanelControlsFor(state, isLive).Count())
            return "move"
        end if
        if key = "up" then
            ' Up from the button row returns to the seek
            ' bar when this panel has one (00023); with no
            ' bar it remains the swallowed no-op of 00022.
            if PlayerPanelHasSeek(state, isLive) then
                PlayerPanelFocusId(state, isLive, "seek")
                return "move"
            end if
            return "none"
        end if
        if key = "OK" then
            if not PlayerPanelControlEnabled(state, isLive, id) then return "none"
            if id = "playpause" then
                if playing then return "pause"
                PlayerPanelHide(state)
                return "resumehide"
            end if
            if id = "rew" then return "seekback"
            if id = "ff" then return "seekfwd"
            if id = "nextep" then return "jumpnext"
            if id = "subs" then
                state["mode"] = "subs"
                return "opensubs"
            end if
            return "none"
        end if
        ' Down in the button row (and anything unlisted):
        ' swallowed, and it never pauses.
        return "none"
    end if
    ' Panel hidden. OK (or Play) is the ONLY pause/resume
    ' key. Build 00027 keeps Play here deliberately: with
    ' nothing open there is no control to activate, so
    ' Play's toggle IS play/pause behaviour, not selection.
    if key = "OK" or key = "play" then
        if playing then
            PlayerPanelShow(state, nowMs)
            return "pauseshow"
        end if
        return "resume"
    end if
    ' The remote's FF/RW keys are the direct seek source
    ' (00022): -10s/+10s, playing or paused. On a plain
    ' live stream (no seekable window) they honestly do
    ' nothing (00023); on a seekable live stream they
    ' step within the window like VOD.
    if key = "fastforward" then
        if isLive and not GetBoolCI(state, "liveSeekable") then return "none"
        return "seekfwd"
    end if
    if key = "rewind" then
        if isLive and not GetBoolCI(state, "liveSeekable") then return "none"
        return "seekback"
    end if
    if key = "back" then return "exit"
    ' The whole D-pad with the panel hidden: a deliberate
    ' no-op. Left/Right select panel items and Up/Down
    ' work the subtitle menu - with neither open they do
    ' nothing at all: no seek, no skip, no pause (00020
    ' sought on hidden Left/Right and 00021 jumped
    ' episodes on Up/Down/FF/RW; both models are retired).
    return "none"
end function

' --- subtitle menu ------------------------------------------------
' Build the subtitle menu options from BOTH real sources:
'   sidecars - the links payload's subtitle list, already in
'              Roku SubtitleTracks shape via Parser's
'              ExtractSubtitles: [{TrackName, Language,
'              Description}] (TrackName is the caption URL);
'   nodeTracks - the Video node's availableSubtitleTracks
'              at playback time (embedded tracks), same
'              shape when the firmware provides it; invalid
'              or empty is fine.
' The result always starts with Off, then each distinct
' track once (dedupe by TrackName - a sidecar the node also
' reports appears once), labelled by Description, else
' Language, else "Track N". Each option:
'   { "label", "trackName", "language" }
' trackName "" is Off (applying it clears subtitleTrack).
'
' Build 00027 round 2 (Skye-ordered, PRESENTATION ONLY -
' every kept option's trackName stays byte-identical and
' the engine mapping is untouched): her TV photo of a
' 14+-track title showed raw source labels - "English 1"
' through "English 5", "Spanish 0" through "Spanish 5",
' and "(*)Danish" TWICE. The Danish doubling is the two
' sources meeting with no cross-source dedupe: the Danish
' sidecar is registered with the node via
' content.SubtitleTracks (playCurrent), the OS fetches
' the SRT and then RE-REPORTS that same track in
' availableSubtitleTracks under its own trackName with a
' decorated "(*)Danish" description - a different
' TrackName string, so the by-TrackName dedupe above
' kept both. The cleanup below therefore:
'   1. strips leading "(*)" markers (and stray
'      whitespace) from display labels;
'   2. drops cross-source duplicates - same language,
'      same cleaned base label, one sidecar + one node
'      track - keeping the SIDECAR: subEnforce activates
'      a track by assigning its trackName to
'      video.subtitleTrack verbatim, and for a sideloaded
'      track the value the node was registered with (and
'      accepts) is the sidecar's caption URL from
'      content.SubtitleTracks; the node entry is the OS's
'      re-report of that same file (see the
'      onAvailSubTracks note in PlayerScreen: sideloaded
'      tracks are listed only once the OS has fetched
'      them from their URLs). Exact-TrackName duplicates
'      are still dropped first, as before;
'   3. regroups numbering: source numbering is ignored
'      ("English 1", "Spanish 0"); within each language
'      a single kept track shows the bare language name,
'      and multiple genuinely distinct kept tracks (same
'      source, distinct trackNames) show "Language",
'      "Language 2", "Language 3", ... in original order.
function PlayerBuildSubOptions(sidecars as dynamic, nodeTracks as dynamic) as object
    raw = []
    seen = {}
    PlayerCollectSubOptions(raw, seen, sidecars, "side")
    PlayerCollectSubOptions(raw, seen, nodeTracks, "node")
    ' Cross-source dedupe (rule 2 above): a candidate is
    ' dropped when an already-kept option from the OTHER
    ' source carries the same cleaned base label and a
    ' compatible language (equal codes, or either side
    ' silent about its language).
    kept = []
    for each cand in raw
        drop = false
        for each k in kept
            if k.source <> cand.source and LCase(k.base) = LCase(cand.base) then
                if k.langKey = cand.langKey or k.language = "" or cand.language = "" then drop = true
            end if
        end for
        if not drop then kept.Push(cand)
    end for
    ' Regroup numbering (rule 3 above) and emit.
    out = [{ "label": "Off", "trackName": "", "language": "" }]
    counts = {}
    for each cand in kept
        gk = cand.langKey + "|" + LCase(cand.base)
        n = 1
        if counts.DoesExist(gk) then n = counts[gk] + 1
        counts[gk] = n
        label = cand.base
        if n > 1 then label = cand.base + " " + n.ToStr()
        out.Push({
            "label": label,
            "trackName": cand.trackName,
            "language": cand.language
        })
    end for
    return out
end function

' Collect one source's tracks into the raw candidate
' list, deduped by TrackName exactly as the pre-00027
' builder deduped (a sidecar the node also reports under
' the SAME TrackName appears once). Each candidate
' carries its presentation-cleaned base label and its
' language key alongside the untouched trackName.
sub PlayerCollectSubOptions(raw as object, seen as object, src as dynamic, source as string)
    if type(src) <> "roArray" then return
    for each t in src
        if type(t) = "roAssociativeArray" then
            tn = GetStrCI(t, "TrackName")
            if tn <> "" and not seen.DoesExist(tn) then
                seen[tn] = true
                label = GetStrCI(t, "Description")
                if label = "" then label = GetStrCI(t, "Language")
                if label = "" then label = "Track " + (raw.Count() + 1).ToStr()
                base = PlayerSubCleanBase(label)
                lang = GetStrCI(t, "Language")
                langKey = LCase(lang)
                if langKey = "" then langKey = LCase(base)
                raw.Push({
                    "trackName": tn,
                    "language": lang,
                    "base": base,
                    "langKey": langKey,
                    "source": source
                })
            end if
        end if
    end for
end sub

' Trim plain spaces from both ends (a local helper: this
' library's only Parser dependency stays the Get*CI
' getters, as in the rest of the file).
function PlayerSubTrim(s as string) as string
    while Left(s, 1) = " "
        s = Mid(s, 2)
    end while
    while Right(s, 1) = " " and Len(s) > 0
        s = Left(s, Len(s) - 1)
    end while
    return s
end function

' The cleaned base label for display and dedupe: strip
' leading "(*)" markers and stray whitespace (the node's
' decorated sidecar re-reports), then strip a trailing
' source number ("English 1" -> "English", "Spanish 0"
' -> "Spanish") - the regroup numbering in
' PlayerBuildSubOptions re-derives any numbering the
' menu actually needs. A label that is nothing but a
' marker/number keeps its trimmed original rather than
' cleaning away to empty.
function PlayerSubCleanBase(label as string) as string
    s = PlayerSubTrim(label)
    while Left(s, 3) = "(*)"
        s = PlayerSubTrim(Mid(s, 4))
    end while
    i = Len(s)
    while i > 0
        c = Mid(s, i, 1)
        if c >= "0" and c <= "9" then
            i = i - 1
        else
            exit while
        end if
    end while
    if i < Len(s) and i >= 1 and Mid(s, i, 1) = " " then
        t = PlayerSubTrim(Left(s, i - 1))
        if t <> "" then s = t
    end if
    if s = "" then s = PlayerSubTrim(label)
    return s
end function

' The option index matching a stored preference trackName
' (the subtitle choice persisted across plays), else 0
' (Off) - a preference for a track this stream does not
' have must not select a random other track.
function PlayerSubPrefIndex(options as object, prefTrack as string) as integer
    if prefTrack = "" then return 0
    for i = 0 to options.Count() - 1
        if GetStrCI(options[i], "trackName") = prefTrack then return i
    end for
    return 0
end function

' True when the options carry any real track (anything
' beyond the Off entry) - the menu's empty state keys off
' this: no tracks means the menu says so, honestly.
function PlayerHasSubTracks(options as dynamic) as boolean
    if type(options) <> "roArray" then return false
    return options.Count() > 1
end function

' --- clock formatting ----------------------------------------------
' Playback positions are SECONDS (the Video node's units).
' "m:ss" under an hour, "h:mm:ss" at or past one - for the
' panel's position/duration readout.
function PlayerFormatClock(totalSec as integer) as string
    if totalSec < 0 then totalSec = 0
    h = totalSec \ 3600
    mi = (totalSec mod 3600) \ 60
    se = totalSec mod 60
    if h > 0 then
        return h.ToStr() + ":" + PlayerPad2(mi) + ":" + PlayerPad2(se)
    end if
    return mi.ToStr() + ":" + PlayerPad2(se)
end function

function PlayerPad2(n as integer) as string
    if n < 10 then return "0" + n.ToStr()
    return n.ToStr()
end function
