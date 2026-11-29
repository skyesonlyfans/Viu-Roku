' Scroll - TIMER-DRIVEN held-direction scrolling for the
' hand-built poster walls (polish build 00018; pace model
' replaced in 00021; hold-delay + cadence model replaced
' in build 00022).
'
' WHY THE OLD MODELS DIED:
' 00018/00020 inferred holds from the GAP between repeated
' press events, on the assumption that a held Roku key
' delivers a stream of press=true events at a steady
' cadence. That assumption came from the host brs
' interpreter's behaviour and from how Roku's BUILT-IN
' list/grid nodes behave (the firmware scrolls those on
' hold internally). For a custom onKeyEvent handler it is
' not true on the owner's hardware: holding a direction
' produced NO repeat press events she could scroll with -
' she was completely unable to hold-scroll at all. Roku's
' own docs guarantee only the two edges - press=true when
' a key goes down, press=false when it is released
' (developer.roku.com, "onKeyEvent()": "true if the key
' was pressed, and false if the key was released") - and
' Roku's SDK documentation describes the robust pattern
' for custom UIs as arming a "smooth-scroll hold timer"
' on the press (developer.roku.com, FocusBoundary:
' "arms a smooth-scroll hold timer from onUnhandledKey").
' Build 00021 shipped exactly that: press steps once and
' a 100 ms Timer steps until release.
'
' THE 00022 REFINEMENT (the owner's bugtest of 00021:
' "everything scrolls too fast now causing normal single
' presses to move two titles at a time"): with the Timer
' stepping from the first tick, a quick tap whose release
' event is processed a tick or two late still collected a
' Timer step on top of the press step - one tap, two
' cells. The machine now models the hold EXPLICITLY, in
' milliseconds, so a tap is one step BY CONSTRUCTION:
'
'   press=true   -> ScrollPressStart: take the FIRST step
'                   immediately, arm the hold, zero the
'                   hold clock; the screen starts its
'                   Timer (ScrollTimerMs ticks).
'   Timer fires  -> ScrollTick(state, ScrollTimerMs()):
'                   advance the hold clock. While the key
'                   has been down less than
'                   ScrollHoldDelayMs() the tick steps
'                   NOWHERE - the glide has not engaged.
'                   Past the delay, ticks accumulate
'                   toward one step per ScrollStepMs() -
'                   an EVEN pace by construction, no
'                   ramp, no bursts, no dependence on
'                   whether the remote/firmware sends
'                   repeat press events.
'   press=false  -> ScrollPressEnd: the hold stops; the
'                   screen stops its Timer.
'   A tap (press + release inside the hold delay) can
'   therefore produce EXACTLY ONE step no matter how the
'   ticks interleave with the release: every tick inside
'   the delay window returns "".
'   Repeat press events, IF a given remote/firmware does
'   deliver them mid-hold, are recognised (ScrollPressStart
'   returns "none") and ignored WITHOUT touching the hold
'   clock - the Timer owns the cadence, so repeats can
'   never double-step, speed the glide up, or restart the
'   hold delay. A press for a DIFFERENT direction while
'   held switches the hold cleanly (fresh first step in
'   the new direction, hold clock re-zeroed). ScrollCancel
'   is the kill switch for focus leaving, dialogs opening,
'   or the screen being hidden - no ghost scrolling, ever.
'
' The machine is PURE (state AA in, decisions out; the
' tick length is passed in, no clock, no nodes): the
' screens own the actual Timer node and the movement,
' this library owns the transitions, and the host suite
' pins every one of them.

' The screens' Timer period: the machine is fed one of
' these per Timer fire. 50 ms ticks let the hold delay
' and the step interval below both land on whole ticks.
function ScrollTimerMs() as integer
    return 50
end function

' How long a direction must be held before the glide
' engages at all. A tap lives and dies inside this
' window, which is what makes one tap = one step a
' guarantee instead of a race. ~0.4 s matches the
' hold-to-scroll delay of Roku's own list nodes closely
' enough to feel native.
function ScrollHoldDelayMs() as integer
    return 400
end function

' The glide's step interval once the hold has engaged:
' one step per 150 ms = ~6.7 steps/second - the calmer
' even pace the owner asked for in 00022 (00021 stepped
' every 100 ms, 10/second, on top of having no delay).
function ScrollStepMs() as integer
    return 150
end function

function ScrollNewState() as object
    return { "dir": "", "active": false, "heldMs": 0, "stepMs": 0 }
end function

' Forget any hold in progress. Returns the state for
' chaining. (Name kept from 00018; it is now the cancel.)
function ScrollReset(state as object) as object
    state.dir = ""
    state.active = false
    state.heldMs = 0
    state.stepMs = 0
    return state
end function

' A direction key went down (press=true). Returns:
'   "step" - start (or switch) the hold and take the
'            first step NOW; the caller starts its Timer.
'            This is the ONLY outcome a fresh tap produces,
'            so edge actions keyed off it (the left-edge
'            side menu) can only fire on a fresh press,
'            never from a hold or a tick.
'   "none" - this press event is a mid-hold repeat of the
'            direction already held: ignore it; the Timer
'            is already stepping, and the hold clock is
'            deliberately left untouched (a repeat must
'            not restart the hold delay).
function ScrollPressStart(state as object, key as string) as string
    if GetBoolCI(state, "active") and GetStrCI(state, "dir") = key then return "none"
    state.dir = key
    state.active = true
    state.heldMs = 0
    state.stepMs = 0
    return "step"
end function

' A direction key came up (press=false). Returns true
' when it ended the current hold (the caller stops its
' Timer); false when the released key was not the held
' one (a stale or unrelated release changes nothing).
function ScrollPressEnd(state as object, key as string) as boolean
    if GetBoolCI(state, "active") and GetStrCI(state, "dir") = key then
        state.dir = ""
        state.active = false
        state.heldMs = 0
        state.stepMs = 0
        return true
    end if
    return false
end function

' One Timer tick of tickMs milliseconds: the direction
' to step in, or "" when this tick steps nowhere - no
' hold is active, the hold is still inside its delay
' window (a tap in progress), or the glide's step
' interval has not yet accumulated. The caller passes
' ScrollTimerMs() as tickMs.
function ScrollTick(state as object, tickMs as integer) as string
    if not GetBoolCI(state, "active") then return ""
    state.heldMs = GetIntCI(state, "heldMs") + tickMs
    if GetIntCI(state, "heldMs") <= ScrollHoldDelayMs() then return ""
    state.stepMs = GetIntCI(state, "stepMs") + tickMs
    if GetIntCI(state, "stepMs") >= ScrollStepMs() then
        state.stepMs = GetIntCI(state, "stepMs") - ScrollStepMs()
        return GetStrCI(state, "dir")
    end if
    return ""
end function

' Cancel any hold (focus left, a dialog opened, the
' screen was hidden). Returns true when a hold was
' actually running - the caller stops its Timer either
' way; the return is for tests and logging.
function ScrollCancel(state as object) as boolean
    was = GetBoolCI(state, "active")
    state.dir = ""
    state.active = false
    state.heldMs = 0
    state.stepMs = 0
    return was
end function

' Is a hold currently running, and in which direction?
function ScrollIsHeld(state as object) as boolean
    return GetBoolCI(state, "active")
end function
