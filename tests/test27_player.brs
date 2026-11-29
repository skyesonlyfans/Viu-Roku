' Build 00027 player tests (Skye-ordered fixes):
' (1) the previous-episode control is REMOVED entirely;
' (2) the Play/Pause key NEVER selects - with the panel
' up in any mode it returns the single "playtoggle"
' action, and OK remains the only activating key.
' Standalone harness copied from tests/test_lib.brs.
' Run: cp channel/components/lib/PlayerPanel.brs tests/
'      cp channel/components/lib/Parser.brs tests/
'      npx -y brs tests/test27_player.brs tests/PlayerPanel.brs tests/Parser.brs
'      rm tests/PlayerPanel.brs tests/Parser.brs

function AssertEq(actual as dynamic, expected as dynamic, label as string) as void
    a = ""
    e = ""
    if type(actual) = "String" then a = actual else if actual = invalid then a = "<invalid>" else a = actual.ToStr()
    if type(expected) = "String" then e = expected else if expected = invalid then e = "<invalid>" else e = expected.ToStr()
    if a = e then
        print "ok - " + label
    else
        print "FAIL: " + label + " expected [" + e + "] got [" + a + "]"
        m.failures = m.failures + 1
    end if
end function

function JoinList(items as object) as string
    s = ""
    for i = 0 to items.Count() - 1
        if i > 0 then s = s + ","
        s = s + items[i]
    end for
    return s
end function

function ListHas(items as object, id as string) as boolean
    for each c in items
        if c = id then return true
    end for
    return false
end function

sub Main()
    m.failures = 0

    ' --- (1) the control list after the removal --------
    ' Series with a next episode: the full list is the
    ' base list with "nextep" inserted just before
    ' "subs"; the painted BUTTON row (the seek bar is
    ' the wide row above, never a slot) is exactly
    ' [rew, playpause, ff, nextep, subs].
    st = PlayerPanelNew()
    PlayerPanelSetEpisodes(st, true)
    ctrls = PlayerPanelControlsFor(st, false)
    AssertEq(JoinList(ctrls), "seek,rew,playpause,ff,nextep,subs", "27: series+next control list is base + nextep before subs")
    buttons = []
    for each c in ctrls
        if c <> "seek" then buttons.Push(c)
    end for
    AssertEq(JoinList(buttons), "rew,playpause,ff,nextep,subs", "27: series+next button row is exactly [rew, playpause, ff, nextep, subs]")
    AssertEq(ListHas(ctrls, "prevep"), false, "27: no previous-episode item in the series+next list")

    ' No state combination resurrects the removed item:
    ' next on/off x live on/off, plus a stray legacy
    ' previous flag poked straight onto the state AA.
    for each hasNext in [false, true]
        for each isLive in [false, true]
            s2 = PlayerPanelNew()
            PlayerPanelSetEpisodes(s2, hasNext)
            s2["hasPrev"] = true
            AssertEq(ListHas(PlayerPanelControlsFor(s2, isLive), "prevep"), false, "27: no previous-episode item for hasNext=" + hasNext.ToStr() + " live=" + isLive.ToStr())
        end for
    end for
    AssertEq(PlayerPanelNew().DoesExist("hasPrev"), false, "27: fresh panel state carries no previous-episode flag at all")
    AssertEq(PlayerPanelLabel("nextep", "paused"), "Next Ep", "27: Next Ep label intact")

    ' Live never gains episode items.
    lv = PlayerPanelNew()
    PlayerPanelSetEpisodes(lv, true)
    AssertEq(JoinList(PlayerPanelControlsFor(lv, true)), "rew,playpause,ff,subs", "27: live list stays without episode items")

    ' --- PlayerPanelSetEpisodes new (single-flag) signature ---
    se = PlayerPanelNew()
    PlayerPanelSetEpisodes(se, true)
    AssertEq(ListHas(PlayerPanelControlsFor(se, false), "nextep"), true, "27: setter with next offered -> nextep present")
    PlayerPanelSetEpisodes(se, false)
    AssertEq(ListHas(PlayerPanelControlsFor(se, false), "nextep"), false, "27: setter with next not offered -> nextep absent")
    se2 = PlayerPanelNew()
    PlayerPanelShow(se2, 1000)
    PlayerPanelFocusId(se2, false, "subs")
    PlayerPanelSetEpisodes(se2, true)
    AssertEq(PlayerPanelFocusedId(se2, false), "subs", "27: setter still re-anchors focus by control ID")

    ' --- (2) Play NEVER selects, panel visible ---------
    ' Every focus position of the series list, paused
    ' and (transiently) playing: Play returns only
    ' "playtoggle" - never jumpnext/subselect/seekback/
    ' seekfwd/opensubs/scrubbegin/scrubcommit.
    for each fid in ctrls
        for each playing in [false, true]
            s3 = PlayerPanelNew()
            PlayerPanelSetEpisodes(s3, true)
            PlayerPanelShow(s3, 1000)
            PlayerPanelFocusId(s3, false, fid)
            act = PlayerKey(s3, "play", false, playing, 2000)
            AssertEq(act, "playtoggle", "27: Play with focus on " + fid + " (playing=" + playing.ToStr() + ") only toggles")
        end for
    end for
    ' Every focus position of the plain live list too.
    for each fid in PlayerPanelControlsFor(PlayerPanelNew(), true)
        s4 = PlayerPanelNew()
        PlayerPanelShow(s4, 1000)
        PlayerPanelFocusId(s4, true, fid)
        AssertEq(PlayerKey(s4, "play", true, false, 2000), "playtoggle", "27: Play with live focus on " + fid + " only toggles")
    end for
    ' Bar mode with the seek bar focused: Play must not
    ' begin a scrub.
    sb = PlayerPanelNew()
    PlayerPanelShow(sb, 1000)
    AssertEq(PlayerPanelFocusedId(sb, false), "seek", "27: panel opens on the seek bar")
    AssertEq(PlayerKey(sb, "play", false, false, 2000), "playtoggle", "27: Play on the seek bar does NOT begin a scrub")
    AssertEq(GetBoolCI(sb, "scrubbing"), false, "27: no scrub was begun by Play")
    ' Scrubbing: Play cancels the scrub (flag dropped,
    ' target never committed) and toggles - never commits.
    sc = PlayerPanelNew()
    PlayerPanelShow(sc, 1000)
    PlayerPanelScrubBegin(sc, 600, 0, 3600)
    AssertEq(PlayerKey(sc, "play", false, false, 2000), "playtoggle", "27: Play while scrubbing only toggles (no scrubcommit)")
    AssertEq(GetBoolCI(sc, "scrubbing"), false, "27: Play while scrubbing cancels the scrub")
    ' Subtitle menu open: Play must not select. This one
    ' machine state covers BOTH screen cases - with
    ' tracks, the list holds focus and does not consume
    ' Play, so the key bubbles to PlayerKey; in the
    ' no-tracks empty state focus stays on the screen
    ' and the key reaches PlayerKey directly.
    sm = PlayerPanelNew()
    PlayerPanelShow(sm, 1000)
    sm["mode"] = "subs"
    AssertEq(PlayerKey(sm, "play", false, false, 2000), "playtoggle", "27: Play in the subtitle menu only toggles (no subselect)")
    AssertEq(GetStrCI(sm, "mode"), "subs", "27: the machine leaves menu closing to the screen's closeSubMenu path")
    sm2 = PlayerPanelNew()
    PlayerPanelShow(sm2, 1000)
    sm2["mode"] = "subs"
    AssertEq(PlayerKey(sm2, "play", false, true, 2000), "playtoggle", "27: Play in the subtitle empty state only toggles")

    ' Panel HIDDEN: Play keeps its toggle actions (that
    ' is play/pause behaviour, not selection).
    hd = PlayerPanelNew()
    AssertEq(PlayerKey(hd, "play", false, true, 1000), "pauseshow", "27: Play while hidden+playing pauses and raises the panel")
    hd2 = PlayerPanelNew()
    AssertEq(PlayerKey(hd2, "play", false, false, 1000), "resume", "27: Play while hidden+paused resumes")

    ' --- OK still activates (regression pins) ----------
    ok1 = PlayerPanelNew()
    PlayerPanelSetEpisodes(ok1, true)
    PlayerPanelShow(ok1, 1000)
    PlayerPanelFocusId(ok1, false, "nextep")
    AssertEq(PlayerKey(ok1, "OK", false, false, 2000), "jumpnext", "27: OK on Next Ep still jumps")
    ok2 = PlayerPanelNew()
    PlayerPanelShow(ok2, 1000)
    PlayerPanelFocusId(ok2, false, "subs")
    AssertEq(PlayerKey(ok2, "OK", false, false, 2000), "opensubs", "27: OK on Subtitles still opens the menu")
    AssertEq(PlayerKey(ok2, "OK", false, false, 3000), "subselect", "27: OK in the subtitle menu still selects")
    ok3 = PlayerPanelNew()
    PlayerPanelShow(ok3, 1000)
    PlayerPanelFocusId(ok3, false, "rew")
    AssertEq(PlayerKey(ok3, "OK", false, false, 2000), "seekback", "27: OK on -10s still seeks back")
    PlayerPanelFocusId(ok3, false, "ff")
    AssertEq(PlayerKey(ok3, "OK", false, false, 2000), "seekfwd", "27: OK on +10s still seeks forward")
    ok4 = PlayerPanelNew()
    PlayerPanelShow(ok4, 1000)
    AssertEq(PlayerKey(ok4, "OK", false, false, 2000), "scrubbegin", "27: OK on the seek bar still begins a scrub")
    PlayerPanelScrubBegin(ok4, 600, 0, 3600)
    AssertEq(PlayerKey(ok4, "OK", false, false, 3000), "scrubcommit", "27: OK while scrubbing still commits the seek")

    if m.failures = 0 then
        print "ALL TESTS PASSED"
    else
        print "TESTS FAILED: " + m.failures.ToStr()
    end if
end sub
