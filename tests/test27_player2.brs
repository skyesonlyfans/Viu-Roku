' Build 00027 round 2 player tests (Skye-ordered):
' (2) PANEL OPEN ALWAYS DEFAULTS TO PLAY/PAUSE -
' PlayerPanelShow stays selection-neutral (it is the
' subtitle menu's clock-refresh call), while
' PlayerPanelOpen resets the selection to Play/Pause
' from every dirty state, for live and series lists.
' (3) SUBTITLE LABEL CLEANUP (presentation only) -
' "(*)" markers stripped, cross-source duplicates
' dropped keeping the sidecar (the source subEnforce
' activates via content.SubtitleTracks' caption URL),
' source numbering regrouped, kept trackNames
' byte-identical and pref resolution intact.
' Standalone harness copied from tests/test_lib.brs.
' Run: cp channel/components/lib/PlayerPanel.brs tests/
'      cp channel/components/lib/Parser.brs tests/
'      npx -y brs tests/test27_player2.brs tests/PlayerPanel.brs tests/Parser.brs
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

function JoinField(items as object, field as string) as string
    s = ""
    for i = 0 to items.Count() - 1
        if i > 0 then s = s + ","
        s = s + GetStrCI(items[i], field)
    end for
    return s
end function

function CountLabel(items as object, label as string) as integer
    n = 0
    for each it in items
        if GetStrCI(it, "label") = label then n = n + 1
    end for
    return n
end function

' A panel state dirtied exactly the way the bug report
' describes: focus left on a non-Play/Pause control, the
' subtitle mode latched, a scrub in flight.
function DirtyState(isLive as boolean, seekable as boolean, hasNext as boolean, focusId as string) as object
    st = PlayerPanelNew()
    if hasNext then PlayerPanelSetEpisodes(st, true)
    if seekable then PlayerPanelSetLiveSeekable(st, true)
    PlayerPanelShow(st, 1000)
    PlayerPanelFocusId(st, isLive, focusId)
    st["mode"] = "subs"
    PlayerPanelScrubBegin(st, 600, 0, 3600)
    return st
end function

sub Main()
    m.failures = 0

    ' --- (2a) PlayerPanelShow does NOT reset focus -----
    ' Refresh neutrality: the subtitle paths (openSubMenu,
    ' closeSubMenu, onSubFocused) call plain Show while
    ' the viewer browses - focus, mode and scrub state
    ' must all survive it untouched.
    sh = DirtyState(false, false, true, "ff")
    PlayerPanelShow(sh, 5000)
    AssertEq(PlayerPanelFocusedId(sh, false), "ff", "27r2: Show keeps the focus where it was (refresh neutrality)")
    AssertEq(GetStrCI(sh, "mode"), "subs", "27r2: Show does not touch the mode")
    AssertEq(GetBoolCI(sh, "scrubbing"), true, "27r2: Show does not cancel a scrub")
    AssertEq(GetIntCI(sh, "shownAtMs"), 5000, "27r2: Show only restarts the idle clock")
    shL = DirtyState(true, false, false, "subs")
    PlayerPanelShow(shL, 5000)
    AssertEq(PlayerPanelFocusedId(shL, true), "subs", "27r2: Show keeps live focus too")

    ' --- (2b) PlayerPanelOpen resets from dirty states -
    ' Every dirty focus x every list shape: VOD plain,
    ' VOD series (+Next), live plain, live seekable.
    for each fid in ["seek", "ff", "subs", "rew"]
        d = DirtyState(false, false, false, fid)
        PlayerPanelOpen(d, 9000, false)
        AssertEq(PlayerPanelFocusedId(d, false), "playpause", "27r2: Open from focus " + fid + " (VOD) lands on Play/Pause")
        AssertEq(GetStrCI(d, "mode"), "bar", "27r2: Open from focus " + fid + " (VOD) leaves subs mode")
        AssertEq(GetBoolCI(d, "scrubbing"), false, "27r2: Open from focus " + fid + " (VOD) drops the scrub")
        AssertEq(GetBoolCI(d, "visible"), true, "27r2: Open shows the panel")
        AssertEq(GetIntCI(d, "shownAtMs"), 9000, "27r2: Open restarts the idle clock")
    end for
    for each fid in ["nextep", "seek", "ff"]
        d = DirtyState(false, false, true, fid)
        PlayerPanelOpen(d, 9000, false)
        AssertEq(PlayerPanelFocusedId(d, false), "playpause", "27r2: Open from focus " + fid + " (series) lands on Play/Pause")
        AssertEq(GetStrCI(d, "mode"), "bar", "27r2: Open (series) leaves subs mode")
        AssertEq(GetBoolCI(d, "scrubbing"), false, "27r2: Open (series) drops the scrub")
    end for
    for each fid in ["rew", "ff", "subs"]
        d = DirtyState(true, false, false, fid)
        PlayerPanelOpen(d, 9000, true)
        AssertEq(PlayerPanelFocusedId(d, true), "playpause", "27r2: Open from focus " + fid + " (plain live) lands on Play/Pause")
        AssertEq(GetStrCI(d, "mode"), "bar", "27r2: Open (plain live) leaves subs mode")
        AssertEq(GetBoolCI(d, "scrubbing"), false, "27r2: Open (plain live) drops the scrub")
    end for
    for each fid in ["seek", "ff", "subs"]
        d = DirtyState(true, true, false, fid)
        PlayerPanelOpen(d, 9000, true)
        AssertEq(PlayerPanelFocusedId(d, true), "playpause", "27r2: Open from focus " + fid + " (seekable live) lands on Play/Pause")
    end for
    ' The bug itself, end to end: focus left on +10s, the
    ' panel hides (Hide never reset focus), the viewer
    ' reopens - and OK must now toggle play/pause, never
    ' seek.
    bug = PlayerPanelNew()
    PlayerPanelShow(bug, 1000)
    PlayerPanelFocusId(bug, false, "ff")
    PlayerPanelHide(bug)
    AssertEq(PlayerPanelFocusedId(bug, false), "ff", "27r2: Hide still leaves the stale focus (the reported bug's precondition)")
    PlayerPanelOpen(bug, 2000, false)
    AssertEq(PlayerKey(bug, "OK", false, false, 3000), "resumehide", "27r2: OK after a reopen activates Play/Pause (resume), never +10s seek")

    ' --- (3) subtitle label cleanup --------------------
    ' Fixture replicating Skye's photo: one Danish
    ' sidecar; node tracks "English 1".."English 5",
    ' "Spanish 0".."Spanish 5", "(*)Danish" (the node's
    ' re-report of the sidecar, its own trackName); plus
    ' one exact trackName duplicate (emb_en_1 again).
    fxSide = [{ "TrackName": "https://x/da.srt", "Language": "dan", "Description": "Danish" }]
    fxNode = []
    for i = 1 to 5
        fxNode.Push({ "TrackName": "emb_en_" + i.ToStr(), "Language": "eng", "Description": "English " + i.ToStr() })
    end for
    for i = 0 to 5
        fxNode.Push({ "TrackName": "emb_es_" + i.ToStr(), "Language": "spa", "Description": "Spanish " + i.ToStr() })
    end for
    fxNode.Push({ "TrackName": "emb_da_1", "Language": "dan", "Description": "(*)Danish" })
    fxNode.Push({ "TrackName": "emb_en_1", "Language": "eng", "Description": "English 1" })
    fx = PlayerBuildSubOptions(fxSide, fxNode)
    AssertEq(fx.Count(), 13, "27r2 subs: Off + 1 Danish + 5 English + 6 Spanish (node Danish and the exact duplicate dropped)")
    AssertEq(JoinField(fx, "label"), "Off,Danish,English,English 2,English 3,English 4,English 5,Spanish,Spanish 2,Spanish 3,Spanish 4,Spanish 5,Spanish 6", "27r2 subs: labels cleaned and regrouped (bare name first, then Language 2.. in original order)")
    AssertEq(JoinField(fx, "trackName"), ",https://x/da.srt,emb_en_1,emb_en_2,emb_en_3,emb_en_4,emb_en_5,emb_es_0,emb_es_1,emb_es_2,emb_es_3,emb_es_4,emb_es_5", "27r2 subs: kept trackNames byte-identical, in original order")
    AssertEq(CountLabel(fx, "Danish"), 1, "27r2 subs: exactly one Danish (cross-source duplicate dropped)")
    AssertEq(GetStrCI(fx[1], "trackName"), "https://x/da.srt", "27r2 subs: the kept Danish is the SIDECAR (the trackName subEnforce activates)")
    hasMarker = false
    for each o in fx
        if InStr(1, GetStrCI(o, "label"), "(*)") > 0 then hasMarker = true
    end for
    AssertEq(hasMarker, false, "27r2 subs: no (*) marker survives in any label")
    AssertEq(PlayerSubPrefIndex(fx, "https://x/da.srt"), 1, "27r2 subs: a saved pref for the sidecar Danish still resolves")
    AssertEq(PlayerSubPrefIndex(fx, "emb_es_3"), 10, "27r2 subs: a saved pref for a kept node track still resolves in the cleaned list")
    AssertEq(PlayerSubPrefIndex(fx, "emb_da_1"), 0, "27r2 subs: a pref naming the dropped node duplicate falls back to Off, never a random track")
    AssertEq(PlayerHasSubTracks(fx), true, "27r2 subs: cleaned options still report tracks present")

    ' The pre-existing shapes from test_lib still build
    ' identically under the cleanup (single tracks per
    ' language keep their bare labels).
    ppSide = [{ "TrackName": "https://x/en.vtt", "Language": "en", "Description": "English" }, { "TrackName": "https://x/es.vtt", "Language": "es", "Description": "Espanol" }]
    ppNode = [{ "TrackName": "https://x/en.vtt", "Language": "en", "Description": "English" }, { "TrackName": "eavtt_1", "Language": "fr", "Description": "" }]
    ppOpts = PlayerBuildSubOptions(ppSide, ppNode)
    AssertEq(ppOpts.Count(), 4, "27r2 subs: legacy fixture still yields Off + 2 sidecars + 1 embedded")
    AssertEq(JoinField(ppOpts, "label"), "Off,English,Espanol,fr", "27r2 subs: legacy labels unchanged")
    AssertEq(PlayerSubPrefIndex(ppOpts, "eavtt_1"), 3, "27r2 subs: legacy embedded pref still resolves")

    ' A lone decorated node track (no sidecar twin) is
    ' kept - cleaned, not dropped: dedupe is cross-source
    ' only.
    lone = PlayerBuildSubOptions([], [{ "TrackName": "emb_da_9", "Language": "dan", "Description": "(*)Danish" }])
    AssertEq(lone.Count(), 2, "27r2 subs: a lone node Danish is kept")
    AssertEq(GetStrCI(lone[1], "label"), "Danish", "27r2 subs: the lone Danish label is cleaned to the bare name")
    AssertEq(GetStrCI(lone[1], "trackName"), "emb_da_9", "27r2 subs: the lone Danish trackName is untouched")

    if m.failures = 0 then
        print "ALL TESTS PASSED"
    else
        print "TESTS FAILED: " + m.failures.ToStr()
    end if
end sub
