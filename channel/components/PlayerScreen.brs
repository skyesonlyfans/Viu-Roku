' PlayerScreen - Roku Video node playback. The remote map
' is the owner's build-00021 spec, encoded as a pure state
' machine in lib/PlayerPanel.brs (PlayerKey): OK (or Play)
' is the ONLY pause/resume key; the control panel is up
' only while paused (OK while playing pauses and raises
' it); Left/Right choose panel items, Up/Down choose in
' the subtitle menu; Back dismisses menu/panel, then
' exits; an untouched panel/menu drops away after 20s.
' Build 00022: panel VISIBILITY is reconciled with the
' Video node's observed state in onVideoState
' (PlayerPanelReconcile) - a pause the node handled
' internally still raises the panel.
' Build 00023 - THE FOCUS FIX: the 00022 panel RENDERED
' but its selection could not move on the owner's TV
' ("I can't select any options in the menu"). Root cause:
' this screen handed focus to the Video node (playCurrent,
' onFocusChanged, closeSubMenu, the panel tick), and a
' FOCUSED Video node consumes the D-pad/transport keys in
' its own internal handlers - even with enableUI="false",
' which per Roku's Video node docs only suppresses most
' of its UI - so Left/Right never bubbled up the focus
' chain to this screen's onKeyEvent and PlayerKey never
' ran. (OK appeared to work because the node pauses
' internally and 00022's reconcile raised the panel from
' the observed state; captions worked because the
' subtitle LIST held real focus and its keys bubble
' correctly.) The fix follows the rule the open-source
' sashimi-roku player states outright - the screen NEVER
' gives remote focus to a child node; every key lands in
' the screen's handler. This screen now keeps focus for
' the whole session: the Video node is never focused,
' and the one child focus (the subtitle list, while its
' menu is open) returns focus to the SCREEN. Playback
' does not need focus - control/state/seek work the same.
' 00023 also: Netflix-shaped panel (baked scrim, title
' block, icon row, centre play/pause flash), the seek
' bar as a scrubbable panel item (preview + OK commit +
' Back cancel), EPG-synced live progress with honest
' seekability, and focus re-anchoring on list changes.
' Build 00026 - PLAYER REDESIGN (owner: the transparent
' shadow/scrim behind the controls "looks terrible -
' REMOVE it"): the panel is now FLAT, Apple TV / Netflix
' style. No scrim (grad_glass_player.png deleted), no
' glass pill buttons (glass_btn*.png deleted), no panel
' behind the controls at all - and no legibility scrim
' either; white/bold type floats directly over the
' video. Title (+ Season/Episode info) sits clean at
' the top-left; ONE thin 4px seek bar spans the width
' with a small round knob (20px focused / 22px
' scrubbing since build 00027 round 2),
' elapsed left / remaining right under its ends; the
' control row is flat glyph+label slots whose focus is
' an accent underline + a one-step glyph grow + white
' type (no backgrounds). The subtitle picker is a
' small near-solid rounded card (sub_card.png). EVERY
' proven mechanic is unchanged: PlayerKey still owns
' every key (D-pad never seeks, FF/RW seek, panel only
' while paused / on OK, 20s idle drop, scrub OK-commit /
' Back-cancel), and the 00025 subtitle engine (wanted
' state, subEnforce, availableSubtitleTracks observer,
' "off" sentinel, releaseSubFocus-before-hide, focus
' watchdog) is untouched - only paintPanel's geometry
' and textures moved.
' Build 00027 - TWO SKYE-ORDERED PLAYER FIXES (mechanics
' only; the approved 00026 design is untouched): (1) the
' previous-episode control is REMOVED entirely - Skye
' ruled it "isn't possible" - so the panel, the machine
' and this screen carry no trace of it; Next Ep stays.
' (2) The Play/Pause key NEVER selects: PlayerKey now
' returns a single "playtoggle" action for Play whenever
' the panel is up in any mode, and handlePlayToggle below
' cancels any scrub without committing, closes the
' subtitle menu without selecting, then toggles
' play/pause. OK is the only key that activates a panel
' control. (The chain-failed retry at the top of
' onKeyEvent still accepts Play/OK - that is pre-panel
' error recovery with no panel open, audited and kept.)
' Build 00027 round 2 - THREE MORE SKYE-ORDERED PLAYER
' FIXES from her TV test of the round-1 build:
' (1) SEEK BAR, PROFESSIONAL: her scrub photo showed the
' bar as DOUBLED parallel red lines - the 4px accent
' fill at y586 plus the focus underline at y594 read as
' one broken double stroke. The underline node is
' DELETED; the bar is one single line (slate track,
' lighter-slate buffer, accent fill, all at y586/4px)
' and the knob alone is the focus cue (20px focused,
' 22px scrubbing, always centred on the bar centre
' line y588 and the fill edge). The scrub preview label
' moves from mid-screen to above the knob.
' (2) PANEL OPEN ALWAYS DEFAULTS TO PLAY/PAUSE: the
' panel state persisted its focus across hide/show, so
' a reopen could land on the seek bar or +10s and the
' next OK would seek. Every genuine open now routes
' through lib PlayerPanelOpen (Show + selection reset
' to Play/Pause); the subtitle menu's clock-refresh
' calls keep plain PlayerPanelShow so browsing tracks
' never has its selection yanked.
' (3) SUBTITLE MENU CONTAINMENT + LABELS: the track
' list is hard-clipped to exactly 7 rows inside its
' card (it spilled below the card over the video and
' reached the footer hint on a 14+-track title), the
' hint is the card's footer, and the option labels are
' cleaned in the library (presentation only: "(*)"
' markers stripped, cross-source duplicates dropped,
' source numbering regrouped).
' Progress is written to the service every 15s and on exit
' (POST save/history) so Continue Watching stays honest; live
' streams (titleType 3) skip history because the API's history is
' for on-demand titles.

sub init()
    m.video = m.top.FindNode("video")
    m.timer = m.top.FindNode("historyTimer")
    m.pStatus = m.top.FindNode("playerStatus")
    m.fbTried = false
    m.video.ObserveField("state", "onVideoState")
    ' Build 00025: sideloaded subtitle tracks only become
    ' selectable once the OS has fetched and registered
    ' them, which the node reports through this field -
    ' the subtitle engine (subEnforce) re-asserts the
    ' viewer's choice every time the list changes.
    m.video.ObserveField("availableSubtitleTracks", "onAvailSubTracks")
    m.timer.ObserveField("fire", "onHistoryTick")
    m.token = SessionLoad().token
    m.savedFinal = false
    m.hasPlayable = false
    m.top.ObserveField("focusedChild", "onFocusChanged")
    ' Control panel (build 00020, lib/PlayerPanel.brs owns
    ' the state machine; this screen renders it).
    m.panelGroup = m.top.FindNode("panelGroup")
    m.panelTitle = m.top.FindNode("panelTitle")
    m.panelInfo = m.top.FindNode("panelInfo")
    m.progTrack = m.top.FindNode("progTrack")
    m.progFill = m.top.FindNode("progFill")
    m.progBuffer = m.top.FindNode("progBuffer")
    m.progThumb = m.top.FindNode("progThumb")
    m.panelTime = m.top.FindNode("panelTime")
    m.panelTimeR = m.top.FindNode("panelTimeR")
    m.panelScrub = m.top.FindNode("panelScrub")
    m.liveBadge = m.top.FindNode("liveBadge")
    m.liveBadgeTxt = m.top.FindNode("liveBadgeTxt")
    m.ctrlFocus = []
    m.ctrlTxt = []
    m.ctrlGlyph = []
    ' Six button slots since build 00022: a series panel
    ' can carry a Next Ep item among the base controls
    ' (build 00027 removed the previous-episode item, so
    ' five buttons is now the widest row; the sixth slot
    ' simply stays unused). paintPanel paints the slots
    ' DYNAMICALLY from PlayerPanelControlsFor and re-
    ' centres the row by the actual button count, so a
    ' removed item rebalances the row by itself - no slot
    ' geometry lives here or in the XML to adjust.
    ' (The seek bar is not a slot - it is the wide row
    ' above the buttons, build 00023.) Build 00026: the
    ' slots are FLAT - glyph + label + a focus underline
    ' rectangle (ctrlFocus) - the glass button background
    ' posters the slots used before are gone.
    for i = 0 to 5
        m.ctrlFocus.Push(m.top.FindNode("ctrlFocus" + i.ToStr()))
        m.ctrlTxt.Push(m.top.FindNode("ctrlTxt" + i.ToStr()))
        m.ctrlGlyph.Push(m.top.FindNode("ctrlGlyph" + i.ToStr()))
    end for
    m.subPanel = m.top.FindNode("subPanel")
    m.subList = m.top.FindNode("subList")
    m.subEmpty = m.top.FindNode("subEmpty")
    m.subList.ObserveField("itemSelected", "onSubSelected")
    m.subList.ObserveField("itemFocused", "onSubFocused")
    m.panelTimer = m.top.FindNode("panelTimer")
    m.panelTimer.ObserveField("fire", "onPanelTick")
    m.panel = PlayerPanelNew()
    m.panelClock = CreateObject("roTimespan")
    m.subOptions = []
    m.subSel = 0
    m.subPref = subPrefLoad()
    ' The subtitle engine's wanted state (build 00025):
    ' subWantSet = an explicit choice (a hand pick, or a
    ' stored preference incl. the "off" sentinel) exists to
    ' enforce; subWantTrack = the TrackName wanted (""
    ' means captions explicitly Off). With no want, the
    ' engine touches nothing and the viewer's system
    ' caption settings rule, per Roku's guidance.
    m.subWantSet = false
    m.subWantTrack = ""
    ' Build 00023 state: the scrub glide machine (the same
    ' lib/Scroll.brs press/hold/release machine the poster
    ' walls use), the centre-flash plumbing, the observed
    ' state tracker the flash keys off, and the live
    ' seekability latch (set once the node's window is
    ' known - see onVideoState).
    m.scrubScroll = ScrollNewState()
    m.scrubTimer = m.top.FindNode("scrubTimer")
    m.scrubTimer.ObserveField("fire", "onScrubTick")
    m.centreFlash = m.top.FindNode("centreFlash")
    m.flashGlyph = m.top.FindNode("flashGlyph")
    m.flashTimer = m.top.FindNode("flashTimer")
    m.flashTimer.ObserveField("fire", "onFlashTick")
    m.lastVideoState = ""
    m.liveLatchDone = false
end sub

' The persisted subtitle preference: the TrackName of the
' track the viewer last picked, in the same device registry
' the session and lists live in (section "viu").
' Device-local, like everything in the registry.
' Build 00025: the stored value distinguishes three cases
' the old ""-means-everything scheme could not:
'   absent/""  - the viewer never chose; system rules.
'   "off"      - the viewer explicitly chose Off; that
'                choice is enforced on every title until
'                she picks a track (a TrackName is a URL,
'                so the sentinel can never collide).
'   <TrackName>- enforce that track wherever a title
'                offers it.
function subPrefLoad() as string
    sec = CreateObject("roRegistrySection", "viu")
    v = sec.Read("subtitlePref")
    if v = invalid then return ""
    return v
end function

sub subPrefSave(trackName as string)
    stored = trackName
    if stored = "" then stored = "off"
    sec = CreateObject("roRegistrySection", "viu")
    sec.Write("subtitlePref", stored)
    sec.Flush()
    m.subPref = stored
end sub

function setParams(params as object) as void
    m.spec = params
    ' Episode neighbourhood from the links reply (series
    ' only): next season+episode, 0 when there is none.
    ' Build 00027 (Skye-ordered): the previous-episode
    ' fields the Details handoff still sends are no
    ' longer read - the previous-episode jump they fed
    ' was removed as impossible, so nothing here keeps
    ' state for it.
    m.nextS = GetIntCI(params, "nextSeason")
    m.nextE = GetIntCI(params, "nextEpisode")
    ' Fallback chain: the spec's urls list (best quality first) is
    ' walked one by one whenever the Video node errors, so a dead
    ' or malformed rendition falls through to the next instead of
    ' ending playback. The single "url" is the head of the chain.
    m.urlQueue = NormalizeQueue(GetArr(params, "urls"))
    head = GetStrCI(params, "url")
    if m.urlQueue.Count() = 0 and head <> "" then m.urlQueue.Push({ "url": head, "format": "", "headers": {} })
    m.urlIdx = 0
    m.subtitles = GetArr(params, "subtitles")
    if m.urlQueue.Count() = 0 then
        ' Never sit on a silent black screen: say what happened.
        ' m.hasPlayable stays false, so onFocusChanged will not
        ' focus the content-less Video node behind the dialog.
        scene = m.top.getScene()
        if scene <> invalid then scene.callFunc("showError", "No playable URL was provided for this title.")
        return
    end if
    m.hasPlayable = true
    m.chainFailed = false
    ' Fresh panel state per title: hidden, bar mode, and the
    ' subtitle selection re-derived from the stored
    ' preference against THIS title's tracks in playCurrent.
    m.subPicked = false
    m.subPrefDone = false
    m.subWantSet = false
    m.subWantTrack = ""
    m.panel = PlayerPanelNew()
    ' The next-episode neighbour becomes a PANEL item
    ' (build 00022): the library reads this flag off the
    ' panel state to build the control list - Next Ep
    ' exists only here, never on a remote key. Set
    ' through the library setter (build 00023) so the
    ' focus re-anchors by control ID whenever the list
    ' changes shape. (Build 00027: the setter's previous-
    ' episode parameter is gone with its control.)
    PlayerPanelSetEpisodes(m.panel, (m.nextE <> invalid and m.nextE > 0))
    ' A live panel opens focused on Play/Pause (build
    ' 00023, Eden's grade note): a plain live stream's
    ' first item is the DISABLED rewind button, and
    ' landing the viewer on an inert control is a poor
    ' first impression even though Right moves on. If
    ' the stream latches seekable, the seek item appears
    ' at the head and Up reaches it like anywhere else.
    if GetInt(params, "titleType") = 3 then PlayerPanelFocusId(m.panel, true, "playpause")
    m.liveLatchDone = false
    m.lastVideoState = ""
    m.panelGroup.visible = false
    m.subPanel.visible = false
    m.subSel = 0
    playCurrent()
    m.panelTimer.control = "start"
    if GetInt(params, "titleType") <> 3 then m.timer.control = "start"
end function

sub playCurrent()
    if m.urlQueue = invalid or m.urlIdx >= m.urlQueue.Count() then return
    entry = m.urlQueue[m.urlIdx]
    url = ""
    fmt = ""
    hdrs = {}
    if type(entry) = "roAssociativeArray" then
        url = GetStrCI(entry, "url")
        fmt = GetStrCI(entry, "format")
        h = LookupCI(entry, "headers")
        if type(h) = "roAssociativeArray" then hdrs = h
    else if IsStrVal(entry) then
        url = entry
    end if
    if url = "" then return
    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.title = GetStrCI(m.spec, "title")
    if fmt <> "" then content.StreamFormat = fmt else content.StreamFormat = StreamFormat(url)
    ' The Video node fetches through its own HTTP stack
    ' (roHttpAgent), not roUrlTransfer: present the same
    ' User-Agent the API client and the Android app send, in
    ' case the stream host applies the one client contract the
    ' service knows. Per-entry headers (build 00015 fallback:
    ' Referer + browser UA for the VixSrc playlist) merge over
    ' that default.
    merged = { "User-Agent": ApiUserAgent() }
    for each hk in hdrs
        hv = hdrs[hk]
        if IsStrVal(hv) and hv <> "" then merged[hk] = hv
    end for
    content.HttpHeaders = merged
    startAt = GetLong(m.spec, "playStart")
    ' PlayStart is a Float field and playStart arrives as a
    ' LongInteger: coerce explicitly rather than relying on
    ' the assignment to convert (the GetLong lesson - return
    ' and field type mismatches are device runtime errors).
    if startAt > 0 then content.PlayStart = CDbl(startAt)
    ' ClosedCaptions here is only the metadata flag that
    ' lets the OS show a CC badge for the title - it is NOT
    ' a render switch (build 00025 research). Rendering is
    ' governed by the node's globalCaptionMode plus the
    ' selected subtitleTrack, which is the subtitle
    ' engine's job (subEnforce below).
    content.ClosedCaptions = true
    if m.subtitles <> invalid and m.subtitles.Count() > 0 then
        ' Roku's SubtitleTracks contract: each entry is
        ' {Language, Description, TrackName} with TrackName the
        ' caption file URL, assigned directly to the field.
        tracks = []
        for each s in m.subtitles
            tracks.Push({
                "TrackName": GetStr(s, "TrackName"),
                "Language": GetStr(s, "Language"),
                "Description": GetStr(s, "Description")
            })
        end for
        content.SubtitleTracks = tracks
    end if
    m.video.content = content
    ' NO SetFocus on the Video node (build 00023): the
    ' screen keeps focus so every key reaches onKeyEvent
    ' (see the header). Playback needs no focus.
    m.video.control = "play"
    applySubPref()
end sub

' Apply the stored subtitle preference to the fresh
' content: rebuild the option list from BOTH track sources
' - this title's sidecars AND the Video node's embedded
' tracks - translate the stored preference into the
' engine's wanted state, and enforce it. A preference
' naming a track this title does not have selects nothing
' (PlayerSubPrefIndex falls back to Off) - never a random
' other track.
' Build 00021 fixes 00020's defect D-1: the 00020 version
' built from sidecars only, so a preference naming an
' EMBEDDED track resolved to Off at play start. Embedded
' tracks are only readable once the node has taken the
' content, and may land after playCurrent runs, so
' onVideoState re-calls this until it resolves
' (m.subPrefDone) or the viewer picks a track by hand
' (m.subPicked) - a manual pick is never overridden.
' Build 00025: this no longer assigns subtitleTrack
' directly and calls it done (the 00020-00024 engine did,
' and the assignment could land before the OS had even
' fetched the sideloaded track, so it evaporated). It now
' only sets the WANT; subEnforce does the applying, and
' keeps re-applying - read-back verified - until the node
' actually shows the wanted track.
sub applySubPref()
    nodeTracks = invalid
    t = m.video.availableSubtitleTracks
    if type(t) = "roArray" then nodeTracks = t
    m.subOptions = PlayerBuildSubOptions(m.subtitles, nodeTracks)
    if m.subPref = "off" then
        ' Explicit Off (build 00025 sentinel): an enforced
        ' want of "", not merely the absence of a choice.
        m.subSel = 0
        m.subWantSet = true
        m.subWantTrack = ""
        subEnforce()
        m.subPrefDone = true
    else if m.subPref <> "" then
        m.subSel = PlayerSubPrefIndex(m.subOptions, m.subPref)
        if m.subSel > 0 then
            m.subWantSet = true
            m.subWantTrack = m.subPref
            subEnforce()
            if m.video.subtitleTrack = m.subWantTrack then m.subPrefDone = true
        end if
        ' Not resolvable yet (the track list is still
        ' populating): subPrefDone stays false, so
        ' onVideoState and onAvailSubTracks keep retrying.
    else
        m.subPrefDone = true ' Never chose: system rules.
    end if
end sub

' The subtitle engine (build 00025): make the Video node
' match the wanted state, idempotently, and drive the
' viewer's GLOBAL caption mode alongside the track - the
' half every build up to 00024 missed. Roku renders a
' selected track only while captioning is on; the mode is
' the viewer's system setting by default, so with her
' system mode Off a "selected" track showed nothing at
' all. An explicit choice in this channel IS an intent to
' see (or not see) captions, so the engine sets the mode
' with the track: a track want turns captioning On, an
' Off want turns it Off. With NO want (never chose), the
' engine touches neither field and the system rules.
sub subEnforce()
    if m.subWantSet <> true then return
    cur = ""
    t = m.video.subtitleTrack
    if IsStrVal(t) then cur = t
    if m.subWantTrack <> "" then
        trackName = m.subWantTrack
        if cur <> trackName then m.video.subtitleTrack = trackName
        if m.video.globalCaptionMode <> "On" then m.video.globalCaptionMode = "On"
    else
        if cur <> "" then m.video.subtitleTrack = ""
        if m.video.globalCaptionMode <> "Off" then m.video.globalCaptionMode = "Off"
    end if
end sub

' Sideloaded tracks arrive asynchronously: the OS fetches
' each SRT from its URL and only then lists it in
' availableSubtitleTracks. That arrival is the moment an
' earlier selection can finally take - re-assert the want
' (and let the deferred preference resolve) here.
sub onAvailSubTracks()
    subEnforce()
    if m.subPrefDone <> true and m.subPicked <> true then applySubPref()
end sub

sub onFocusChanged()
    ' Build 00023: DELIBERATELY EMPTY. Up to 00022 this
    ' forwarded the screen's focus into the Video node -
    ' and a focused Video node consumes the D-pad and
    ' transport keys internally (its handlers run before
    ' the event can bubble up the focus chain; Roku's
    ' onKeyEvent documentation delivers a key to a
    ' component only when no focused descendant handled
    ' it), so the panel's keys never arrived and its
    ' selection could not move on hardware. The screen
    ' now KEEPS the focus it is given: this screen's
    ' onKeyEvent is the first handler every key meets.
    ' The observer stays wired so the discipline has a
    ' home if a future child ever needs focus discipline
    ' - the subtitle list is the only sanctioned case,
    ' and it takes/returns focus explicitly.
end sub

sub onVideoState()
    state = m.video.state
    ' Subtitle preference, deferred half (build 00021, D-1):
    ' embedded tracks may only become readable once the
    ' node is buffering/playing, so keep applying until the
    ' preference resolves - unless the viewer already
    ' picked a track for this title by hand.
    if m.subPrefDone <> true and m.subPicked <> true and state <> "error" and state <> "finished" then
        applySubPref()
    end if
    ' Centre flash (build 00023): keyed off OBSERVED
    ' transitions, like the panel itself - a pause or
    ' resume from ANY path (OK, the Play key, the node's
    ' own handling) flashes the state glyph once. The
    ' first play (buffering -> playing) is not a resume
    ' and does not flash.
    if state = "paused" and m.lastVideoState = "playing" then
        flashCentre("pause")
    else if state = "playing" and m.lastVideoState = "paused" then
        flashCentre("play")
    end if
    m.lastVideoState = state
    ' Live seekability latch (build 00023): once the node
    ' reports a real window (duration > 0), combine it
    ' with the service's archive flag from the spec and
    ' latch the panel's liveSeekable - re-anchoring the
    ' focus by ID, since a seekable stream's list gains
    ' the seek item at its head. Until the window is
    ' known the panel presents the honest plain-live
    ' shape (seek buttons disabled).
    if isLiveSpec() and not m.liveLatchDone then
        durNow = 0
        if m.video.duration <> invalid then durNow = Int(m.video.duration)
        if durNow > 0 then
            PlayerPanelSetLiveSeekable(m.panel, PlayerLiveSeekable(GetIntCI(m.spec, "liveArchive"), durNow))
            m.liveLatchDone = true
            if m.panel.visible then paintPanel()
        end if
    end if
    ' Panel sync (build 00022): a terminal state hides the
    ' panel (the error dialog / the pop owns the screen
    ' next). Every other state change is RECONCILED with
    ' the panel via lib/PlayerPanel.brs: the node's
    ' OBSERVED state is authoritative for visibility, so a
    ' pause that happened inside the node - its transport
    ' handling can consume OK/Play before the key bubbles
    ' to this screen, which is why 00021's key-only wiring
    ' never raised the panel on the owner's TV - still
    ' raises the panel here, and a resume drops it. When
    ' nothing changes, a visible panel just repaints so
    ' the Play/Pause label stays true.
    if state = "error" or state = "finished" then
        hidePanel()
    else
        wasSubs = (m.panel.mode = "subs")
        rec = PlayerPanelReconcile(m.panel, state, m.panelClock.TotalMilliseconds())
        if rec = "show" then
            ' Build 00027 round 2: an observed pause raising
            ' the panel is a genuine OPEN - reset the
            ' selection to Play/Pause (PlayerPanelOpen) on
            ' top of the reconcile's own Show, so a pause
            ' the Video node handled internally also lands
            ' on Play/Pause, never on a stale focus.
            PlayerPanelOpen(m.panel, m.panelClock.TotalMilliseconds(), isLiveSpec())
            m.panelGroup.visible = true
            paintPanel()
        else if rec = "hide" then
            ' If the subtitle menu was open, its list may
            ' hold focus: release it BEFORE hiding its
            ' container (build 00025 focus rule - see
            ' closeSubMenu for the hardware failure). The
            ' mode is read BEFORE the reconcile because the
            ' reconcile itself resets it to "bar".
            if wasSubs then releaseSubFocus()
            m.panelGroup.visible = false
            m.subPanel.visible = false
        else if m.panel.visible then
            paintPanel()
        end if
    end if
    if state = "error" then
        ' Try the next rendition before surfacing anything: most
        ' "playback failed" cases are one bad URL, not a bad title.
        if m.urlQueue <> invalid and m.urlIdx < m.urlQueue.Count() - 1 then
            m.urlIdx += 1
            ' Bank where the viewer actually is first:
            ' playCurrent restarts at spec.playStart, which
            ' otherwise still holds the ORIGINAL resume point -
            ' a rendition dying mid-play would throw the viewer
            ' back to where this session started, not to where
            ' it failed.
            if m.video.position <> invalid and m.video.position > 0 then
                m.spec["playStart"] = ToLong(m.video.position)
            end if
            playCurrent()
            return
        end if
        ' The chain is exhausted. Public Release 1: before
        ' declaring failure, engage the TMDB/VixSrc fallback
        ' ONCE when the spec carries fallback context and the
        ' queue was all-Viu (a fallback entry already in the
        ' queue means we are failing ON the fallback - stop).
        if m.fbTried <> true and m.spec <> invalid and GetIntCI(m.spec, "viuCode") > 0 and GetIntCI(m.spec, "titleType") <> 3 and not QueueHasFallback() then
            m.fbTried = true
            startPlayerFallback()
            return
        end if
        ' The chain is exhausted: stop the history timer so
        ' no pointless progress writes fire behind the dialog.
        m.timer.control = "stop"
        ' Bank where the viewer actually got to (the same
        ' pattern as the fall-through above): a retry resumes
        ' from here, not from the original resume point. And
        ' arm the retry: once the dialog is dismissed, Play/OK
        ' re-walk the chain from the first candidate
        ' (retryChain) instead of doing nothing on a stopped
        ' Video node.
        if m.video.position <> invalid and m.video.position > 0 then
            m.spec["playStart"] = ToLong(m.video.position)
        end if
        m.chainFailed = true
        msg = "Playback failed."
        if m.video.errorMsg <> "" then msg = msg + " " + m.video.errorMsg
        ' errorStr carries the failure CATEGORY (http / drm /
        ' mediaerror / mediaplayer) and errorInfo the debug
        ' message: together they divide "the server/CDN refused
        ' the stream" from "the player could not decode it" in
        ' one photo of this dialog.
        es = m.video.errorStr
        if es <> "" then msg = msg + " [" + es + "]"
        ei = m.video.errorInfo
        if type(ei) = "roAssociativeArray" then
            dbg = GetStr(ei, "dbgmsg")
            if dbg <> "" then msg = msg + " " + dbg
        end if
        scene = m.top.getScene()
        if scene <> invalid then scene.callFunc("showError", msg)
    else if state = "finished" then
        saveHistory(true)
        scene = m.top.getScene()
        if scene <> invalid then scene.callFunc("goBack")
    end if
end sub

' --- history -----------------------------------------------------------------

sub onHistoryTick()
    saveHistory(false)
end sub

sub saveHistory(final as boolean)
    if m.spec = invalid then return
    if GetInt(m.spec, "titleType") = 3 then return ' live: no history
    if final and m.savedFinal then return
    if final then m.savedFinal = true
    position = 0
    duration = 0
    if m.video.position <> invalid then position = m.video.position
    if m.video.duration <> invalid then duration = m.video.duration
    if duration = 0 then return
    ' The Video node reports seconds; the service's history
    ' times are MILLISECONDS (see Parser.brs, MsToSeconds).
    ' title_type files by is_series (0 movie / 1 series) in
    ' the app, not by the channel's internal 1/2/3 - sending
    ' our enum misfiles or refuses the write, silently
    ' (apk/API_CONFORMANCE.md S1.14).
    isSeriesVal = 0
    if GetInt(m.spec, "titleType") = 2 then isSeriesVal = 1
    payload = {
        title_id: GetInt(m.spec, "titleId"),
        title_type: isSeriesVal,
        episode_id: GetInt(m.spec, "episodeId"),
        cur_time: SecondsToMs(position),
        total_time: SecondsToMs(duration)
    }
    runRequest(ApiSaveHistory(payload, m.token), "onHistorySaved")
end sub

' The task MUST be a child of this screen before control="RUN":
' an unattached Task node's thread never starts (the V5 hardware
' failure - see V5_NOTES). History saves fire every 15s, so the
' accumulation policy matters here most: at most one save task
' is ever in the graph - runRequest detaches the previous save
' (a superseded progress write is worthless; the next tick
' retries) and the handler detaches the one it processes.
sub runRequest(req as object, handler as string)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", handler)
    if m.histTask <> invalid then m.top.RemoveChild(m.histTask)
    m.top.AppendChild(task)
    task.control = "RUN"
    m.histTask = task
end sub

sub onHistorySaved()
    ' Fire-and-forget: a failed progress write must never interrupt
    ' playback or surface UI. The next tick (or exit save) retries.
    ' The only bookkeeping is detaching the finished task.
    task = m.histTask
    if task = invalid or task.status = "running" then return
    m.histTask = invalid
    m.top.RemoveChild(task)
end sub

' --- next episode ------------------------------------------------------------
' The app's player can PlayNext when the links reply
' carried next_episode_*: it simply re-calls series/links
' with the new season/episode. Mirror: save the current
' episode's progress, fetch the target's resume position
' (history/{is_series}/{code}/{episode_number}), then its
' links, then rebuild the spec and play.
' HOW JUMPS ARE TRIGGERED (build 00022, binding remote
' spec): ONLY from the control panel - Next Ep is a panel
' item activated with OK (lib/PlayerPanel.brs emits
' "jumpnext" for nothing else). No remote key jumps: the
' D-pad works the panel only, and FF/RW seek within the
' current video. The target lives in m.nextS/m.nextE,
' refreshed by every links reply (setParams and
' onJumpLinksResult), and the panel's hasNext flag
' mirrors it. Build 00027 (Skye-ordered): the mirrored
' previous-episode jump was removed entirely - Skye
' ruled it "isn't possible" - so the links reply's
' previous_episode_* fields are no longer read anywhere
' in this screen.

sub jumpEpisode(s as integer, e as integer)
    if GetInt(m.spec, "titleType") <> 2 then return
    saveHistory(true)
    ' Bank the current position before stopping: if the jump
    ' FAILS, playback of THIS episode is restarted from here
    ' (see onJumpLinksResult) instead of leaving a stopped,
    ' black player that only Back can escape.
    if m.video.position <> invalid and m.video.position > 0 then
        m.spec["playStart"] = ToLong(m.video.position)
    end if
    m.timer.control = "stop"
    m.video.control = "stop"
    m.savedFinal = false
    m.jumpTarget = { season: s, episode: e }
    runEpRequest(ApiHistoryPosition(1, JumpCode(), e, m.token), "onJumpHistoryResult")
end sub

' The code segment for player-side fetches: the app keys
' them off the current links record's own `code`; the spec
' carries it as seriesCode, with the home code as fallback.
function JumpCode() as string
    cs = GetStr(m.spec, "seriesCode")
    if cs <> "" then return cs
    v = GetInt(m.spec, "videoId")
    if v > 0 then return v.ToStr()
    return GetInt(m.spec, "titleId").ToStr()
end function

' Same attach-before-RUN discipline as runRequest, on its own
' slot so a jump never disturbs a history save in flight.
sub runEpRequest(req as object, handler as string)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", handler)
    if m.epTask <> invalid then m.top.RemoveChild(m.epTask)
    m.top.AppendChild(task)
    task.control = "RUN"
    m.epTask = task
end sub

sub onJumpHistoryResult()
    task = m.epTask
    if task = invalid or task.status = "running" then return
    m.epTask = invalid
    m.top.RemoveChild(task)
    t = m.jumpTarget
    if t = invalid then return
    startAt = 0&
    if task.status = "done" then
        data = ParseJsonBody(task.responseBody)
        if data <> invalid and EnvelopeError(data) = "" then
            ' Wire time is milliseconds; PlayStart is seconds.
            startAt = MsToSeconds(GetLongCI(data, "time"))
        end if
    end if
    m.jumpStart = startAt
    runEpRequest(ApiSeriesLinks(ToLong(JumpCode()), t.season, t.episode, m.token), "onJumpLinksResult")
end sub

sub onJumpLinksResult()
    task = m.epTask
    if task = invalid or task.status = "running" then return
    m.epTask = invalid
    m.top.RemoveChild(task)
    t = m.jumpTarget
    m.jumpTarget = invalid
    scene = m.top.getScene()
    if task.status = "error" then
        if scene <> invalid then scene.callFunc("showError", task.errorMessage)
        recoverAfterFailedJump(scene)
        return
    end if
    data = ParseJsonBody(task.responseBody)
    if data = invalid or EnvelopeError(data) <> "" then
        if scene <> invalid then scene.callFunc("showError", "That episode is unavailable right now.")
        recoverAfterFailedJump(scene)
        return
    end if
    rec = UnwrapRecord(data)
    if type(rec) <> "roAssociativeArray" then rec = {}
    urls = PickStreamUrls(rec)
    if urls.Count() = 0 then
        if scene <> invalid then scene.callFunc("showError", "No playable stream was returned for that episode.")
        recoverAfterFailedJump(scene)
        return
    end if
    ' Rebuild the spec for the jumped episode (camelCase keys
    ' are written by bracket assignment so their exact case is
    ' what later Get*(m.spec, ...) reads expect - V7_NOTES).
    ' The links reply
    ' does not carry episode_id, so history saves for a jumped
    ' episode key episode_id 0; its resume still works because
    ' the resume fetch keys off the episode NUMBER.
    ' The reply's own code becomes the jump key going forward.
    sc = GetStrCI(rec, "code")
    if sc <> "" then m.spec["seriesCode"] = sc
    m.spec["episodeId"] = 0
    m.spec["season"] = t.season
    m.spec["playStart"] = m.jumpStart
    nm = GetStrCI(rec, "name")
    if nm <> "" then m.spec["title"] = nm
    m.nextS = GetIntCI(rec, "next_episode_season")
    m.nextE = GetIntCI(rec, "next_episode_number")
    ' The panel's episode item follows the NEW episode's
    ' next neighbour (build 00022), set through the
    ' library setter (build 00023) so a list that changed
    ' shape under a shown panel keeps the focus on the
    ' same control ID instead of sliding it by index -
    ' Eden's carried 00022 defect. (Build 00027: the
    ' reply's previous_episode_* fields are not read -
    ' the previous-episode jump is removed.)
    if m.panel <> invalid then
        PlayerPanelSetEpisodes(m.panel, (m.nextE > 0))
        if m.panel.visible then paintPanel()
    end if
    m.urlQueue = NormalizeQueue(urls)
    m.urlIdx = 0
    m.subtitles = ExtractSubtitles(rec)
    m.hasPlayable = true
    m.chainFailed = false
    ' A jumped-to episode is a new title for subtitle
    ' purposes: the stored preference re-applies (D-1 path).
    m.subPicked = false
    m.subPrefDone = false
    m.subWantSet = false
    m.subWantTrack = ""
    playCurrent()
    m.timer.control = "start"
end sub

' A jump failed AFTER jumpEpisode already stopped the current
' episode: without recovery the viewer is left on a stopped,
' black Video node where Play does nothing (its state is
' neither "playing" nor "paused") and only Back escapes.
' Restart the CURRENT episode from the position banked in
' jumpEpisode - m.urlQueue/m.urlIdx still describe it, since
' they are only replaced on a successful jump. The error
' dialog sits on top; playback resumes behind it. Guarded by
' scene validity: if the screen was popped mid-jump there is
' nothing to restart into (and SetFocus on a detached screen
' is a crash risk).
sub recoverAfterFailedJump(scene as dynamic)
    if scene = invalid then return
    if m.urlQueue = invalid or m.urlQueue.Count() = 0 then return
    if m.urlIdx >= m.urlQueue.Count() then m.urlIdx = m.urlQueue.Count() - 1
    playCurrent()
    m.timer.control = "start"
end sub

' Retry after the fallback chain was exhausted and its error
' dialog dismissed: re-walk the chain from the first
' candidate, starting at the position banked when the chain
' failed. Deliberately a key press, not an automatic restart
' on dismissal: restarting behind the dialog would re-error
' through the whole chain and replace the dialog the viewer
' is still reading with a fresh one. One Play/OK press once
' the dialog is gone is the recovery.
sub retryChain()
    if m.urlQueue = invalid or m.urlQueue.Count() = 0 then return
    m.chainFailed = false
    m.urlIdx = 0
    playCurrent()
    if m.spec <> invalid and GetInt(m.spec, "titleType") <> 3 then m.timer.control = "start"
end sub

' --- keys ----------------------------------------------------------------------

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then
        ' Releases matter to exactly one thing (build
        ' 00023): the scrub glide. Ending the held
        ' direction stops the glide Timer - the Scroll
        ' machine's press/release edges are the only hold
        ' signal Roku guarantees a custom handler.
        if m.scrubScroll <> invalid and ScrollPressEnd(m.scrubScroll, key) then
            if m.scrubTimer <> invalid then m.scrubTimer.control = "stop"
        end if
        return false
    end if
    ' Chain-exhausted retry (pre-panel behaviour, preserved):
    ' with the error dialog dismissed, Play/OK re-walks the
    ' chain. The panel never shows over a failed chain.
    if m.chainFailed = true and (key = "play" or key = "OK") then
        retryChain()
        return true
    end if
    ' Every other key is decided by the pure state machine
    ' (lib/PlayerPanel.brs PlayerKey; input model 00021,
    ' refined 00022): OK is the only pause/resume key, the
    ' panel lives only while paused, the D-pad only works
    ' the panel (Left/Right choose items, Up/Down belong
    ' to the subtitle list), FF/RW seek directly, and
    ' episode jumps exist solely as panel items. Nothing
    ' here re-implements a transition the library owns.
    ' Note the subtitle menu's list, when it holds focus,
    ' consumes its own Up/Down/OK before they reach this
    ' handler (a pick lands in onSubSelected); the keys
    ' that DO reach here in subs mode - Back, Left/Right,
    ' and every key in the no-tracks empty state where
    ' focus stays on this screen - are the machine's.
    ' Every other key reaches here directly: this screen
    ' holds focus for the whole session (build 00023 -
    ' the Video node is never focused, so nothing is
    ' consumed before it can bubble here).
    playing = (m.video.state = "playing")
    act = PlayerKey(m.panel, key, isLiveSpec(), playing, m.panelClock.TotalMilliseconds())
    if act = "pauseshow" then
        togglePlayPause()
        ' Build 00027 round 2: a genuine OPEN - the panel
        ' starts on Play/Pause every time (PlayerPanelOpen),
        ' never on whatever control the last session left
        ' focused.
        PlayerPanelOpen(m.panel, m.panelClock.TotalMilliseconds(), isLiveSpec())
        m.panelGroup.visible = true
        paintPanel()
    else if act = "resume" then
        togglePlayPause()
    else if act = "resumehide" or act = "pause" then
        activateControl("playpause")
    else if act = "playtoggle" then
        ' Build 00027: Play/Pause pressed with the panel
        ' up in some mode - it toggles and nothing else.
        handlePlayToggle()
    else if act = "move" then
        paintPanel()
    else if act = "scrubbegin" then
        beginScrub(key)
    else if act = "scrubmove" then
        scrubPressStep(key)
    else if act = "scrubcommit" then
        commitScrub()
    else if act = "scrubcancel" then
        stopScrubGlide()
        paintPanel()
    else if act = "seekback" then
        activateControl("rew")
    else if act = "seekfwd" then
        activateControl("ff")
    else if act = "opensubs" then
        activateControl("subs")
    else if act = "closemenu" then
        closeSubMenu()
    else if act = "hidepanel" then
        m.panelGroup.visible = false
        m.subPanel.visible = false
    else if act = "jumpnext" then
        if m.nextE <> invalid and m.nextE > 0 then
            hidePanel()
            jumpEpisode(m.nextS, m.nextE)
        end if
    else if act = "exit" then
        saveHistory(true)
        m.timer.control = "stop"
        m.panelTimer.control = "stop"
        m.video.control = "stop"
        return false ' let the scene pop the player
    end if
    ' "none" and "subselect" (the empty-state OK) fall
    ' through: the key is consumed, nothing acts behind
    ' the panel/menu, and the player keeps the key.
    return true
end function

' --- control panel (build 00020) ----------------------------------------------
' Rendering + activation for the panel whose state machine
' lives in lib/PlayerPanel.brs. The panel supersedes the
' Video node's native UI (enableUI="false" in the XML):
' exactly one playback UI, driven by the d-pad + OK.

function isLiveSpec() as boolean
    if m.spec = invalid then return false
    return GetInt(m.spec, "titleType") = 3
end function

sub showPanel()
    if m.hasPlayable <> true then return
    ' Build 00027 round 2: this helper IS an open path, so
    ' it opens via PlayerPanelOpen (Play/Pause selected).
    PlayerPanelOpen(m.panel, m.panelClock.TotalMilliseconds(), isLiveSpec())
    m.panelGroup.visible = true
    paintPanel()
end sub

sub hidePanel()
    if m.panel = invalid then return
    ' PlayerPanelHide cancels any scrub in progress
    ' (build 00023): a dropped panel never commits.
    PlayerPanelHide(m.panel)
    stopScrubGlide()
    m.panelGroup.visible = false
    m.subPanel.visible = false
end sub

' The panel painter (build 00023 shape; FLAT geometry
' since build 00026): title block + LIVE badge at the
' top-left, the thin seek bar row (1136 wide, 4px:
' buffered layer where the node exposes it, red
' progress, small knob when the bar is focused or
' scrubbing, elapsed left / remaining right under the
' bar's ends), a scrub preview line while scrubbing,
' and the centred flat icon+label control row. All
' state decisions stay in lib/PlayerPanel.brs; this
' only renders them.
sub paintPanel()
    if m.spec = invalid then return
    live = isLiveSpec()
    focusedId = PlayerPanelFocusedId(m.panel, live)
    scrubbing = GetBoolCI(m.panel, "scrubbing")
    posSec = 0
    if m.video.position <> invalid then posSec = Int(m.video.position)
    durSec = 0
    if m.video.duration <> invalid then durSec = Int(m.video.duration)
    ' --- title block + badge
    badgeW = 0
    if live then
        chan = GetStrCI(m.spec, "liveChannel")
        if chan = "" then chan = GetStrCI(m.spec, "title")
        m.panelTitle.text = chan
        m.panelInfo.text = GetStrCI(m.spec, "liveProgram")
        badgeTxt = "LIVE"
        if GetBoolCI(m.panel, "liveSeekable") and durSec > 0 then
            behind = PlayerLiveBehindSec(durSec, posSec)
            if behind > 5 then badgeTxt = PlayerFormatClock(behind) + " behind"
        end if
        m.liveBadgeTxt.text = badgeTxt
        badgeW = 62
        if Len(badgeTxt) > 4 then badgeW = 150
        m.liveBadge.width = badgeW
        m.liveBadgeTxt.width = badgeW
        m.liveBadge.visible = true
        m.liveBadgeTxt.visible = true
        m.liveBadge.color = AccentRedARGB()
        if badgeTxt <> "LIVE" then m.liveBadge.color = "0x5F7194FF"
        m.panelTitle.translation = [72 + badgeW + 14, 40]
    else
        m.liveBadge.visible = false
        m.liveBadgeTxt.visible = false
        m.panelTitle.translation = [72, 40]
        m.panelTitle.text = GetStrCI(m.spec, "title")
        info = ""
        if GetIntCI(m.spec, "titleType") = 2 then
            sN = GetIntCI(m.spec, "season")
            eN = GetIntCI(m.spec, "episodeNumber")
            if sN > 0 and eN > 0 then info = "Season " + sN.ToStr() + " - Episode " + eN.ToStr()
        end if
        m.panelInfo.text = info
    end if
    ' --- the seek bar row
    showBar = false
    fillFrac = 0.0
    fillW = 0
    leftTxt = ""
    rightTxt = ""
    if live then
        ' Live progress is EPG-synced (build 00023): the
        ' bar spans the CURRENT PROGRAM, filled to the
        ' viewed moment - wall clock vs the program
        ' boundaries from the guide, shifted by however
        ' far behind the live edge the viewer sits. No
        ' boundaries in the spec (a channel opened away
        ' from the guide) -> no bar, honestly.
        pStart = GetIntCI(m.spec, "liveProgStartMin")
        pEnd = GetIntCI(m.spec, "liveProgEndMin")
        if pEnd > pStart then
            showBar = true
            if GetBoolCI(m.panel, "liveSeekable") and durSec > 0 then
                dispPos = posSec
                if scrubbing then dispPos = GetIntCI(m.panel, "scrubSec")
                prog = PlayerLiveViewedProgress(pStart, pEnd, playerNowMin(), PlayerLiveBehindSec(durSec, dispPos))
            else
                prog = PlayerLiveProgress(pStart, pEnd, playerNowMin())
            end if
            fillFrac = prog.frac
            leftTxt = PlayerFormatClock(prog.elapsedSec)
            rightTxt = "-" + PlayerFormatClock(prog.totalSec - prog.elapsedSec)
        end if
    else if durSec > 0 then
        showBar = true
        dispPos = posSec
        if scrubbing then dispPos = GetIntCI(m.panel, "scrubSec")
        fillFrac = dispPos / durSec
        leftTxt = PlayerFormatClock(dispPos)
        rightTxt = "-" + PlayerFormatClock(durSec - dispPos)
    end if
    m.progTrack.visible = showBar
    m.progFill.visible = showBar
    m.panelTime.visible = showBar
    m.panelTimeR.visible = showBar
    ' Build 00027 round 2: NO bar focus underline - the
    ' knob below is the bar's only focus cue (the deleted
    ' underline at y594 doubled the 4px bar's stroke on
    ' the owner's TV; see the header).
    m.progThumb.visible = showBar and (focusedId = "seek" or scrubbing)
    if showBar then
        if fillFrac < 0 then fillFrac = 0
        if fillFrac > 1 then fillFrac = 1
        fillW = Int(1136 * fillFrac)
        m.progFill.width = fillW
        ' The thumb is a baked ROUND knob (build 00025;
        ' build 00026 shrank it to the brief's "small
        ' round knob"; build 00027 round 2: 20px when the
        ' bar is focused, 22px while a scrub is in
        ' flight). ONE centred computation for both
        ' cases: centred on the fill edge (x = 72 +
        ' fillW) and on the thin 4px bar's centre line
        ' (y = 588) - translation is centre minus half
        ' the size on both axes.
        if scrubbing then kSize = 22 else kSize = 20
        m.progThumb.width = kSize
        m.progThumb.height = kSize
        m.progThumb.translation = [72 + fillW - (kSize \ 2), 588 - (kSize \ 2)]
        m.panelTime.text = leftTxt
        m.panelTimeR.text = rightTxt
        ' Buffered layer: painted only when the node
        ' exposes a buffered position (probed with
        ' HasField - the current Video field table does
        ' not document one, so on most firmware this
        ' layer simply never appears rather than the
        ' painter guessing).
        bufW = 0
        if not live and m.video.HasField("bufferedPosition") then
            bp = m.video.bufferedPosition
            if bp <> invalid and bp > 0 and durSec > 0 then
                bufW = Int(1136 * bp / durSec)
                if bufW > 1136 then bufW = 1136
                if bufW < fillW then bufW = fillW
            end if
        end if
        m.progBuffer.width = bufW
        m.progBuffer.visible = bufW > fillW
    else
        m.progBuffer.visible = false
    end if
    ' --- scrub preview line
    ' Build 00027 round 2: the preview sits ABOVE THE
    ' KNOB (260 wide, centred on the fill edge, clamped
    ' to the bar's span) instead of mid-screen, and the
    ' text is one shape for live and VOD alike - "Jump
    ' to " + the target clock (the live value is already
    ' program-relative via PlayerLiveViewedProgress, so
    ' the old live-only " in this program" suffix is
    ' dropped as a presentation tidy-up).
    if scrubbing then
        tgt = GetIntCI(m.panel, "scrubSec")
        if live then
            m.panelScrub.text = "Jump to " + PlayerFormatClock(PlayerLiveViewedProgress(GetIntCI(m.spec, "liveProgStartMin"), GetIntCI(m.spec, "liveProgEndMin"), playerNowMin(), PlayerLiveBehindSec(durSec, tgt)).elapsedSec)
        else
            m.panelScrub.text = "Jump to " + PlayerFormatClock(tgt)
        end if
        scrubX = 72 + fillW - 130
        if scrubX < 72 then scrubX = 72
        if scrubX > 948 then scrubX = 948
        m.panelScrub.translation = [scrubX, 548]
        m.panelScrub.visible = true
    else
        m.panelScrub.visible = false
    end if
    ' --- the button row (the seek item is the bar above,
    ' never a slot): centred as a group, FLAT glyph +
    ' label only (build 00026 - no background texture of
    ' any kind). Focus is carried by three background-
    ' free cues together: the glyph grows one step
    ' (40 -> 44px), glyph + label turn full white, and a
    ' 32x3 accent underline appears under the label.
    ' Disabled (plain-live seek buttons) stays slate,
    ' underline included, so a focused-but-inert control
    ' still shows where the focus sits.
    ctrls = PlayerPanelControlsFor(m.panel, live)
    buttons = []
    for each c in ctrls
        if c <> "seek" then buttons.Push(c)
    end for
    n = buttons.Count()
    startX = Int((1280 - (n * 152 - 12)) / 2)
    for i = 0 to 5
        if i < n then
            id = buttons[i]
            x = startX + i * 152
            enabled = PlayerPanelControlEnabled(m.panel, live, id)
            focused = (id = focusedId)
            m.ctrlFocus[i].visible = focused
            m.ctrlTxt[i].visible = true
            m.ctrlGlyph[i].visible = true
            m.ctrlFocus[i].translation = [x + 54, 698]
            m.ctrlTxt[i].translation = [x, 672]
            m.ctrlGlyph[i].uri = PlayerGlyphFor(id, m.video.state)
            m.ctrlTxt[i].text = PlayerPanelLabel(id, m.video.state)
            if focused then
                m.ctrlGlyph[i].width = 44
                m.ctrlGlyph[i].height = 44
                m.ctrlGlyph[i].translation = [x + 48, 624]
            else
                m.ctrlGlyph[i].width = 40
                m.ctrlGlyph[i].height = 40
                m.ctrlGlyph[i].translation = [x + 50, 626]
            end if
            if not enabled then
                m.ctrlFocus[i].color = "0x55617DFF"
                m.ctrlGlyph[i].blendColor = "0x55617DFF"
                m.ctrlTxt[i].color = "#55617D"
            else if focused then
                m.ctrlFocus[i].color = AccentRedARGB()
                m.ctrlGlyph[i].blendColor = "0xFFFFFFFF"
                m.ctrlTxt[i].color = "#FFFFFF"
            else
                m.ctrlGlyph[i].blendColor = "0xC9D4E8FF"
                m.ctrlTxt[i].color = "#C9D4E8"
            end if
        else
            m.ctrlFocus[i].visible = false
            m.ctrlTxt[i].visible = false
            m.ctrlGlyph[i].visible = false
        end if
    end for
end sub

' The drawn glyph for a control (baked PNGs, build
' 00023): Play/Pause is state-dependent like its label.
function PlayerGlyphFor(id as string, videoState as string) as string
    if id = "playpause" then
        if videoState = "playing" then return "pkg:/images/glyph_pause.png"
        return "pkg:/images/glyph_play.png"
    end if
    if id = "rew" then return "pkg:/images/glyph_rew.png"
    if id = "ff" then return "pkg:/images/glyph_ff.png"
    if id = "subs" then return "pkg:/images/glyph_subs.png"
    if id = "nextep" then return "pkg:/images/glyph_next.png"
    return ""
end function

' Wall-clock now in the Epg minute frame (local time),
' the same frame the guide's program boundaries use.
function playerNowMin() as integer
    dt = CreateObject("roDateTime")
    dt.ToLocalTime()
    return EpgMinutesFromParts(dt.GetYear(), dt.GetMonth(), dt.GetDayOfMonth(), dt.GetHours(), dt.GetMinutes())
end function

' --- centre flash (build 00023) ---------------------------------------

sub flashCentre(kind as string)
    if kind = "pause" then
        m.flashGlyph.uri = "pkg:/images/glyph_pause.png"
    else
        m.flashGlyph.uri = "pkg:/images/glyph_play.png"
    end if
    m.centreFlash.visible = true
    m.flashTimer.control = "stop"
    m.flashTimer.control = "start"
end sub

sub onFlashTick()
    m.centreFlash.visible = false
end sub

' --- seek-bar scrubbing (build 00023) ---------------------------------
' The state machine (lib/PlayerPanel.brs) decides; this
' screen owns the target's motion: a press steps 10s
' (60s for FF/RW), a HOLD glides through the Scroll
' machine at a duration-scaled pace, and the Video node
' is seeked ONLY by commitScrub - never during the drag.

sub beginScrub(key as string)
    durSec = 0
    if m.video.duration <> invalid then durSec = Int(m.video.duration)
    if durSec <= 0 then return
    posSec = 0
    if m.video.position <> invalid then posSec = Int(m.video.position)
    PlayerPanelScrubBegin(m.panel, posSec, 0, durSec)
    scrubPressStep(key)
    paintPanel()
end sub

sub scrubPressStep(key as string)
    dir = 0
    stepSec = 10
    if key = "left" then
        dir = -1
    else if key = "right" then
        dir = 1
    else if key = "rewind" then
        dir = -1
        stepSec = 60
    else if key = "fastforward" then
        dir = 1
        stepSec = 60
    end if
    if dir = 0 then return ' OK began the scrub: target = current position
    ' A mid-hold repeat press is not a new step (the
    ' Scroll machine owns the pace once held).
    if ScrollPressStart(m.scrubScroll, key) = "none" then return
    PlayerPanelScrubStep(m.panel, dir, stepSec)
    m.scrubTimer.control = "start"
    paintPanel()
end sub

sub onScrubTick()
    if m.panel = invalid or not GetBoolCI(m.panel, "scrubbing") then
        m.scrubTimer.control = "stop"
        return
    end if
    dirKey = ScrollTick(m.scrubScroll, ScrollTimerMs())
    if dirKey = "" then return
    dir = 0
    if dirKey = "left" or dirKey = "rewind" then dir = -1
    if dirKey = "right" or dirKey = "fastforward" then dir = 1
    if dir = 0 then return
    ' Glide pace: the whole stream crosses in ~60 steps
    ' (about nine seconds of holding), floored at the
    ' tap step so short streams stay precise.
    stepSec = 10
    if m.video.duration <> invalid and m.video.duration > 0 then
        gs = Int(m.video.duration) \ 60
        if gs > stepSec then stepSec = gs
    end if
    PlayerPanelScrubStep(m.panel, dir, stepSec)
    paintPanel()
end sub

sub commitScrub()
    stopScrubGlide()
    ' The one and only seek of a scrub: OK committed it.
    m.video.seek = GetIntCI(m.panel, "scrubSec")
    paintPanel()
end sub

sub stopScrubGlide()
    if m.scrubScroll <> invalid then ScrollCancel(m.scrubScroll)
    if m.scrubTimer <> invalid then m.scrubTimer.control = "stop"
end sub

sub onPanelTick()
    ' Focus watchdog (build 00025): the second half of the
    ' subtitle menu-break fix. If focus is ever stranded -
    ' neither this screen nor (while the menu is open) the
    ' subtitle list holds it, and no scene dialog is up -
    ' take it back. Without this, one lost hand-off
    ' silenced the panel for the whole session (the
    ' owner's report); with it, the worst case self-heals
    ' within a tick. Runs whether or not the panel is up:
    ' a hidden panel with stranded focus is exactly the
    ' broken state. Guards: only while this screen is the
    ' visible top of the stack with playable content, and
    ' never against a dialog (the dialog owns focus then).
    if m.hasPlayable = true and m.top.visible and m.panel <> invalid and m.panel.mode <> "subs" and not m.top.HasFocus() then
        scene = m.top.getScene()
        if scene <> invalid and scene.dialog = invalid then m.top.SetFocus(true)
    end if
    if m.panel = invalid or not m.panel.visible then return
    ' Build 00021: the 20-second idle drop applies to the
    ' subtitle menu too (the owner's spec - the 00020
    ' exemption is gone). When the drop takes the menu,
    ' focus must come back to this SCREEN in the same
    ' tick: a hidden-but-focused list could otherwise
    ' still fire a selection on a stray OK. (Build 00023:
    ' the return target is the screen, never the Video
    ' node - see the focus fix in the header. Build 00025:
    ' the release now happens BEFORE the hide, per the
    ' focus rule in releaseSubFocus.) A drop mid-scrub
    ' cancels the scrub (hidePanel via PlayerPanelHide):
    ' the target is simply never committed.
    if PlayerPanelExpired(m.panel, m.panelClock.TotalMilliseconds()) then
        wasSubs = (m.panel.mode = "subs")
        if wasSubs then releaseSubFocus()
        hidePanel()
        return
    end if
    if m.panel.mode = "subs" then return
    ' Keep the progress bar and Play/Pause label honest
    ' while the panel is up.
    paintPanel()
end sub

sub togglePlayPause()
    if m.video.state = "playing" then
        m.video.control = "pause"
    else if m.video.state = "paused" then
        m.video.control = "resume"
    end if
end sub

' Build 00027 (Skye-ordered): the screen's answer to
' PlayerKey's "playtoggle" - the remote's Play/Pause key
' pressed while the panel was up in ANY mode (bar focus,
' scrubbing, subtitle menu open incl. its no-tracks empty
' state; the subtitle LIST holds focus when it has tracks
' and does not consume Play, so the key still reaches
' onKeyEvent and PlayerKey - see the note there). The
' rule is absolute: Play ONLY toggles play/pause; OK is
' the only key that activates a panel control. Before
' 00027 the machine treated Play as OK in the panel, so
' Play on a focused Next Ep jumped episodes (Skye's
' report), Play in the subtitle menu selected a track,
' and Play could begin or commit a scrub.
'   * A scrub in progress is cancelled WITHOUT
'     committing: PlayerKey already dropped the scrub
'     flag on this path, so the preview target is simply
'     never seeked to; the glide machinery stops exactly
'     as it does for the scrubcancel action.
'   * The subtitle menu closes WITHOUT selecting, via
'     the ordinary closeSubMenu path, so its focus
'     release (releaseSubFocus-before-hide) and bar-mode
'     restoration are preserved exactly.
'   * Then play/pause toggles, and panel visibility
'     follows the standing model the "pauseshow" /
'     "resumehide" actions already produce: pausing
'     shows the panel, resuming drops it.
sub handlePlayToggle()
    if GetBoolCI(m.panel, "scrubbing") then m.panel["scrubbing"] = false
    stopScrubGlide()
    if GetStrCI(m.panel, "mode") = "subs" then closeSubMenu()
    wasPlaying = (m.video.state = "playing")
    togglePlayPause()
    if wasPlaying then
        ' Build 00027 round 2: Play toggling to paused
        ' RAISES the panel - a genuine open, so the
        ' selection resets to Play/Pause (PlayerPanelOpen)
        ' even though the toggle itself never selects.
        PlayerPanelOpen(m.panel, m.panelClock.TotalMilliseconds(), isLiveSpec())
        m.panelGroup.visible = true
        paintPanel()
    else
        hidePanel()
    end if
end sub

sub activateControl(id as string)
    if id = "playpause" then
        wasPlaying = (m.video.state = "playing")
        togglePlayPause()
        if wasPlaying then
            ' Pausing from the panel: the panel stays up
            ' (it lives while paused).
            paintPanel()
        else
            ' Resuming from the panel: the panel drops -
            ' it is never up over playing video (00021).
            m.panelGroup.visible = false
            m.subPanel.visible = false
        end if
    else if id = "rew" then
        seekBy(-10)
        paintPanel()
    else if id = "ff" then
        seekBy(10)
        paintPanel()
    else if id = "subs" then
        openSubMenu()
    end if
end sub

' --- subtitle menu --------------------------------------------------------------
' Options are rebuilt at open time from BOTH real sources:
' the links payload's sidecars (m.subtitles, Roku
' SubtitleTracks shape) and the Video node's own
' availableSubtitleTracks (embedded tracks, when the
' firmware exposes them). No tracks -> the honest empty
' state, not a menu of nothing.

sub openSubMenu()
    nodeTracks = invalid
    t = m.video.availableSubtitleTracks
    if type(t) = "roArray" then nodeTracks = t
    m.subOptions = PlayerBuildSubOptions(m.subtitles, nodeTracks)
    m.panel.mode = "subs"
    PlayerPanelShow(m.panel, m.panelClock.TotalMilliseconds())
    m.subPanel.visible = true
    if PlayerHasSubTracks(m.subOptions) then
        m.subEmpty.visible = false
        m.subList.visible = true
        content = CreateObject("roSGNode", "ContentNode")
        for i = 0 to m.subOptions.Count() - 1
            item = content.CreateChild("ContentNode")
            label = GetStrCI(m.subOptions[i], "label")
            if i = m.subSel then label = Chr(10003) + " " + label
            item.title = label
        end for
        m.subList.content = content
        if m.subSel > 0 then m.subList.jumpToItem = m.subSel
        m.subList.SetFocus(true)
    else
        m.subList.visible = false
        m.subEmpty.visible = true
    end if
end sub

' Browsing the subtitle list IS using the menu: the list
' consumes its own Up/Down before they reach onKeyEvent,
' so PlayerKey never sees them - refresh the 20-second
' idle clock here instead, or the menu would auto-drop
' mid-browse (build 00021, Eden defect 2).
sub onSubFocused()
    if m.panel <> invalid and m.panel.visible then
        PlayerPanelShow(m.panel, m.panelClock.TotalMilliseconds())
    end if
end sub

sub onSubSelected()
    idx = m.subList.itemSelected
    if idx < 0 or idx >= m.subOptions.Count() then return
    applySubtitle(idx)
    closeSubMenu()
end sub

sub applySubtitle(idx as integer)
    m.subSel = idx
    ' A hand pick is final for this title: the deferred
    ' preference application (onVideoState) must never
    ' override it (build 00021, Eden defect 1).
    m.subPicked = true
    trackName = GetStrCI(m.subOptions[idx], "trackName")
    ' Build 00025: a pick becomes the engine's WANT (the
    ' track, or "" for Off) and is enforced - track plus
    ' global caption mode, read-back verified, re-asserted
    ' as the node's track list settles (subEnforce). The
    ' choice persists (registry; Off persists as the "off"
    ' sentinel) and is re-applied by applySubPref on the
    ' next play.
    m.subWantSet = true
    m.subWantTrack = trackName
    subPrefSave(trackName)
    subEnforce()
end sub

' Build 00025 focus rule: focus leaves the subtitle list
' BEFORE anything hides the list's container. The old
' order - hide the panel, then SetFocus - ran inside the
' list's own itemSelected event; on hardware the return
' could fail to take against the just-hidden focused
' node, stranding focus on an invisible list. From there
' no key ever reached this screen's onKeyEvent again:
' playback (which needs no focus) continued, but the
' control panel could never be raised for the rest of
' the session - the owner's "choosing subtitles breaks
' the menu" report. Releasing first makes the hand-off
' unconditional.
sub releaseSubFocus()
    if m.subList.HasFocus() then m.subList.SetFocus(false)
    m.top.SetFocus(true)
end sub

sub closeSubMenu()
    releaseSubFocus()
    m.subPanel.visible = false
    m.panel.mode = "bar"
    PlayerPanelShow(m.panel, m.panelClock.TotalMilliseconds())
    paintPanel()
end sub

sub seekBy(delta as integer)
    if m.video.duration = invalid or m.video.duration = 0 then return
    target = m.video.position + delta
    if target < 0 then target = 0
    if target > m.video.duration then target = m.video.duration
    m.video.seek = target
end sub

' --- queue entry normalisation (build 00015) ----------------------
' Queue entries are AAs {url, format, headers}; plain strings
' (every Viu caller) are wrapped with an empty format/headers
' so playCurrent has exactly one shape to read.
function NormalizeQueue(urls as object) as object
    out = []
    if type(urls) = "roArray" then
        for each u in urls
            if IsStrVal(u) and u <> "" then
                out.Push({ "url": u, "format": "", "headers": {} })
            else if type(u) = "roAssociativeArray" and GetStrCI(u, "url") <> "" then
                out.Push(u)
            end if
        end for
    end if
    return out
end function

function QueueHasFallback() as boolean
    if m.urlQueue = invalid then return false
    for each e in m.urlQueue
        if type(e) = "roAssociativeArray" and GetStrCI(e, "format") = "hls" then
            h = LookupCI(e, "headers")
            if type(h) = "roAssociativeArray" and GetStrCI(h, "Referer") <> "" then return true
        end if
    end for
    return false
end function

' --- player-side TMDB/VixSrc fallback (build 00015) ---------------
' Engaged once when the Viu chain errors out. The trail is
' written to the on-screen status label; the final outcome is
' either playback (label clears) or the ordinary chain-failure
' dialog via fbPlayerFailed(). Requests ride the epTask slot
' (attach-before-RUN via runEpRequest), sequentially.

sub fbStatus(msg as string)
    if m.pStatus <> invalid then m.pStatus.text = msg
end sub

sub startPlayerFallback()
    fbStatus("Could not play the Viu stream - trying TMDB instead.")
    viuCode = GetIntCI(m.spec, "viuCode")
    cached = TmdbCacheGet(viuCode)
    if cached > 0 then
        m.fbTmdbId = cached
        fbPlayerResolved()
        return
    end if
    title = GetStrCI(m.spec, "tmdbTitle")
    if title = "" then
        fbPlayerFailed()
        return
    end if
    isSer = GetIntCI(m.spec, "titleType") = 2
    runEpRequest(TmdbSearchRequest(title, GetIntCI(m.spec, "tmdbYear"), isSer), "onFbSearchResult")
end sub

sub fbPlayerResolved()
    TmdbCacheSet(GetIntCI(m.spec, "viuCode"), m.fbTmdbId)
    fbStatus("Found a TMDB match - fetching its stream.")
    isSer = GetIntCI(m.spec, "titleType") = 2
    s = GetIntCI(m.spec, "season")
    e = GetIntCI(m.spec, "episodeNumber")
    runEpRequest(VixSrcPageRequest(m.fbTmdbId, isSer, s, e), "onFbPageResult")
end sub

sub onFbSearchResult()
    task = m.epTask
    if task = invalid or task.status = "running" then return
    m.epTask = invalid
    m.top.RemoveChild(task)
    matched = invalid
    if task.status = "done" then
        data = ParseJsonBody(task.responseBody)
        if type(data) = "roAssociativeArray" then
            isSer = GetIntCI(m.spec, "titleType") = 2
            matched = TmdbPickMatch(GetArr(data, "results"), GetStrCI(m.spec, "tmdbTitle"), GetIntCI(m.spec, "tmdbYear"), isSer)
        end if
    end if
    if matched <> invalid and TmdbIdOf(matched) > 0 then
        m.fbTmdbId = TmdbIdOf(matched)
        fbPlayerResolved()
        return
    end if
    fbStatus("TMDB search found nothing - trying the website search.")
    runEpRequest(TmdbWebSearchRequest(GetStrCI(m.spec, "tmdbTitle")), "onFbWebResult")
end sub

sub onFbWebResult()
    task = m.epTask
    if task = invalid or task.status = "running" then return
    m.epTask = invalid
    m.top.RemoveChild(task)
    id = 0
    if task.status = "done" then id = TmdbWebSearchId(task.responseBody, GetIntCI(m.spec, "titleType") = 2, GetStrCI(m.spec, "tmdbTitle"), GetIntCI(m.spec, "tmdbYear"))
    if id > 0 then
        m.fbTmdbId = id
        fbPlayerResolved()
        return
    end if
    fbPlayerFailed()
end sub

sub onFbPageResult()
    task = m.epTask
    if task = invalid or task.status = "running" then return
    m.epTask = invalid
    m.top.RemoveChild(task)
    streamUrl = ""
    if task.status = "done" then streamUrl = BuildVixSrcStreamUrl(ExtractMasterPlaylist(task.responseBody))
    if streamUrl = "" then
        fbPlayerFailed()
        return
    end if
    m.fbStreamUrl = streamUrl
    fbStatus("Stream found - checking it plays.")
    runEpRequest(VixSrcPlaylistRequest(streamUrl), "onFbPlaylistResult")
end sub

sub onFbPlaylistResult()
    task = m.epTask
    if task = invalid or task.status = "running" then return
    m.epTask = invalid
    m.top.RemoveChild(task)
    if task.status = "done" and IsPlaylistBody(task.responseBody) then
        fbStatus("Stream ready.")
        m.urlQueue = [VixSrcFallbackEntry(m.fbStreamUrl)]
        m.urlIdx = 0
        m.hasPlayable = true
        m.chainFailed = false
        playCurrent()
        if GetIntCI(m.spec, "titleType") <> 3 then m.timer.control = "start"
        return
    end if
    fbPlayerFailed()
end sub

sub fbPlayerFailed()
    fbStatus("")
    m.timer.control = "stop"
    if m.video.position <> invalid and m.video.position > 0 then
        m.spec["playStart"] = ToLong(m.video.position)
    end if
    m.chainFailed = true
    msg = "Playback failed."
    if m.video.errorMsg <> "" then msg = msg + " " + m.video.errorMsg
    scene = m.top.getScene()
    if scene <> invalid then scene.callFunc("showError", msg)
end sub
