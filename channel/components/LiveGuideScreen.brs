' LiveGuideScreen - cable-style Live TV guide.
'
' Build 00019 introduced the guide (preview pane, channel x
' time grid, NOW line, live search). Build 00020 restructures
' it around the owner's bugtest of 00019:
'   - NO CATEGORIES STAGE. The guide opens DIRECTLY on the
'     USA category (EpgPickDefaultTag over epg_tags.php;
'     unfiltered "All Channels" when no USA tag exists or the
'     tags fetch fails). Categories live in an overlay panel
'     opened ONLY by the header Categories action. In 00019
'     the categories list was a stage of its own - reachable
'     implicitly via Back and via search-from-tags - and its
'     hint label sat at y168 on top of the list's rows at
'     y120: it read on TV as an uninvited overlay with
'     overlapping text. Both paths are deleted here.
'   - NO DETAILS PAGE FROM THE GUIDE. OK on the airing
'     program fetches live-tv/links and hands the spec
'     straight to the player (the same links contract
'     DetailsScreen uses for live, minus the page in
'     between).
'   - * ON A PROGRAM opens the enlarged program-info overlay
'     (full summary + time details). Search moved to the
'     header Search Channels action. This screen remains a
'     scoped exception to the scene's * quick search, now
'     for info instead of search - documented in Tips.
'   - All guide times render 12-hour (EpgFormat12) and EPG
'     text is entity-decoded at parse time (lib/Epg.brs).
'
' Focus model: this screen holds focus itself and moves a
' hand-built frame cell to cell (no MarkupGrid, no focusable
' Button nodes - the poster-screen rule). Up from the top
' channel row moves focus into the header action row
' (Categories / Search Channels); Down returns to the grid.

sub init()
    m.token = SessionLoad().token
    m.title = m.top.FindNode("guideTitle")
    m.status = m.top.FindNode("guideStatus")
    m.hint = m.top.FindNode("guideHint")
    m.guideGroup = m.top.FindNode("guideGroup")
    m.pvMatte = m.top.FindNode("pvMatte")
    m.pvIcon = m.top.FindNode("pvIcon")
    m.pvTitle = m.top.FindNode("pvTitle")
    m.pvTime = m.top.FindNode("pvTime")
    m.pvDesc = m.top.FindNode("pvDesc")
    m.hdrCatBg = m.top.FindNode("hdrCatBg")
    m.hdrSearchBg = m.top.FindNode("hdrSearchBg")
    m.catPanel = m.top.FindNode("catPanel")
    m.catList = m.top.FindNode("catList")
    m.infoPanel = m.top.FindNode("infoPanel")
    m.infoTitle = m.top.FindNode("infoTitle")
    m.infoMeta = m.top.FindNode("infoMeta")
    m.infoDesc = m.top.FindNode("infoDesc")
    m.clockTimer = m.top.FindNode("clockTimer")
    m.clockTimer.ObserveField("fire", "onClockTick")
    m.catList.ObserveField("itemSelected", "onCatSelected")
    m.top.ObserveField("focusedChild", "onFocusChanged")
    ' Guide geometry (1280x720): channel column, then six
    ' 30-minute slots of program area 256..1228.
    m.CHAN_X = 48
    m.CHAN_W = 200
    m.PROG_X = 256
    m.SLOT_MIN = 30
    m.SLOT_W = 162
    m.WIN_MIN = 180
    m.ROW_Y = 228
    m.ROW_H = 64
    m.ROW_PITCH = 66
    m.ROWS_VIS = 6
    ' State.
    m.booted = false
    m.tags = []
    m.tagsLoaded = false
    m.catPending = false
    m.catOpen = false
    m.infoOpen = false
    m.focusZone = "guide"
    m.hdrIdx = 0
    m.tagValue = ""
    m.tagTitle = ""
    m.channels = []
    m.viewChannels = []
    m.focusChan = 0
    m.focusProg = -1
    m.chanStart = 0
    m.winStart = 0
    m.nowMin = 0
    m.searchQuery = ""
    m.inner = invalid
    m.frame = invalid
    m.nowLine = invalid
    m.searchDlg = invalid
    m.guideTask = invalid
    m.linksTask = invalid
    ' Timer-driven held scrolling (lib/Scroll.brs, build
    ' 00021), as Grid: machine owns press/hold/release,
    ' this screen owns the glide Timer.
    m.scroll = ScrollNewState()
    m.scrollTimer = m.top.FindNode("scrollTimer")
    m.scrollTimer.ObserveField("fire", "onScrollTick")
    m.top.ObserveField("visible", "onScrollVisibility")
    m.clockTimer.control = "start"
    boot()
end sub

function setParams(params as object) as void
    ' The drawer passes no params; init() already booted.
    ' boot() is guarded, so a setParams call is harmless.
    boot()
end function

' Boot fetches the category tags ONCE - they decide both the
' default category (USA) and the Categories panel contents.
sub boot()
    if m.booted then return
    m.booted = true
    m.guideGroup.visible = true
    setPreviewVisible(true)
    paintHeader()
    m.hint.text = "OK plays what is on now - * shows full program info"
    updateTitle()
    m.status.text = "Loading channels..."
    m.top.SetFocus(true)
    runRequest(ApiEpgTags(m.token), "onTagsResult", "guideTask")
end sub

sub onFocusChanged()
    if m.top.HasFocus() then refocus()
end sub

sub refocus()
    if m.catOpen then
        m.catList.SetFocus(true)
    else
        m.top.SetFocus(true)
    end if
end sub

' --- requests --------------------------------------------------------------
' The task MUST be a child of this screen before control="RUN":
' an unattached Task node's thread never starts (the V5 hardware
' failure - see V5_NOTES). Accumulation policy: at most one task
' per slot is ever in the graph - runRequest detaches the slot's
' previous task, and handlers detach the task they process
' (consume-once), so overlapping loads never pile up. Two slots:
' guideTask (tags + EPG) and linksTask (live stream links).

sub runRequest(req as object, handler as string, slot as string)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", handler)
    old = invalid
    if slot = "linksTask" then old = m.linksTask else old = m.guideTask
    if old <> invalid then m.top.RemoveChild(old)
    m.top.AppendChild(task)
    task.control = "RUN"
    if slot = "linksTask" then m.linksTask = task else m.guideTask = task
end sub

sub sessionExpired(msg as string)
    SessionClear()
    scene = m.top.getScene()
    if scene <> invalid then
        scene.callFunc("showError", msg)
        scene.callFunc("resetTo", "login")
    end if
end sub

' --- tags: default category + the Categories panel data ----------------------

sub onTagsResult()
    ' Consume-once: slot cleared + task detached before
    ' processing (see runRequest).
    task = m.guideTask
    if task = invalid or task.status = "running" then return
    m.guideTask = invalid
    m.top.RemoveChild(task)
    aas = []
    if task.status <> "error" then
        data = ParseJsonBody(task.responseBody)
        if data <> invalid and EnvelopeError(data) = "" then
            for each t in UnwrapList(data)
                if type(t) = "roAssociativeArray" then
                    param = GetStrCI(t, "parameter_name")
                    title = GetStrCI(t, "displayname")
                    if title = "" then title = param
                    if param <> "" then aas.Push({ "title": title, "tagValue": param })
                end if
            end for
        end if
    end if
    m.tags = aas
    m.tagsLoaded = true
    if m.catPending then
        ' The Categories action was pressed before the tags
        ' landed: open the panel now (or say why not).
        m.catPending = false
        if aas.Count() > 0 then
            showCategories()
        else
            m.status.text = "Categories are unavailable right now."
        end if
        return
    end if
    ' Boot path: open the guide directly on the USA category;
    ' no match (or no tags at all) falls back to unfiltered.
    idx = EpgPickDefaultTag(aas)
    if idx >= 0 then
        tg = aas[idx]
        loadGuide(GetStrCI(tg, "tagValue"), GetStrCI(tg, "title"))
    else
        loadGuide("", "All Channels")
    end if
end sub

' --- categories panel ----------------------------------------------------------
' Opened ONLY from the header Categories action. While it is
' open the LabelList holds focus and this screen's key
' handler consumes everything except the list's own keys and
' Back (which closes the panel) - the guide underneath is
' inert, and no other path in the channel can show it.

sub openCategories()
    stopScroll() ' a dialog/panel opening cancels any glide (build 00021)
    if m.catOpen then return
    if not m.tagsLoaded then
        m.catPending = true
        m.status.text = "Loading categories..."
        runRequest(ApiEpgTags(m.token), "onTagsResult", "guideTask")
        return
    end if
    if m.tags.Count() = 0 then
        m.status.text = "Categories are unavailable right now."
        return
    end if
    showCategories()
end sub

sub showCategories()
    content = CreateObject("roSGNode", "ContentNode")
    for each tg in m.tags
        item = content.CreateChild("ContentNode")
        item.title = GetStrCI(tg, "title")
    end for
    m.catList.content = content
    m.catPanel.visible = true
    m.catOpen = true
    m.catList.SetFocus(true)
end sub

sub closeCategories()
    m.catPanel.visible = false
    m.catOpen = false
    m.top.SetFocus(true)
end sub

sub onCatSelected()
    idx = m.catList.itemSelected
    if idx < 0 or idx >= m.tags.Count() then return
    tg = m.tags[idx]
    closeCategories()
    loadGuide(GetStrCI(tg, "tagValue"), GetStrCI(tg, "title"))
end sub

' --- guide data ----------------------------------------------------------------

sub loadGuide(tag as string, tagTitle as string)
    m.tagValue = tag
    m.tagTitle = tagTitle
    m.searchQuery = ""
    updateTitle()
    m.status.text = "Loading channels..."
    m.top.SetFocus(true)
    runRequest(ApiEpg(m.token, tag), "onGuideResult", "guideTask")
end sub

sub onGuideResult()
    ' Consume-once: slot cleared + task detached before
    ' processing (see runRequest).
    task = m.guideTask
    if task = invalid or task.status = "running" then return
    m.guideTask = invalid
    m.top.RemoveChild(task)
    if task.status = "error" then
        if task.responseCode = 401 or task.responseCode = 403 then
            sessionExpired("Your session has expired. Please sign in again.")
            return
        end if
        m.status.text = task.errorMessage
        return
    end if
    data = ParseJsonBody(task.responseBody)
    if data = invalid then
        m.status.text = "No live channels available."
        return
    end if
    err = EnvelopeError(data)
    if err <> "" then
        code = GetIntCI(data, "error")
        if code = 3 or code = 4 then
            sessionExpired(err)
        else
            m.status.text = err
        end if
        return
    end if
    m.channels = EpgParseChannels(data)
    m.viewChannels = m.channels
    m.searchQuery = ""
    m.nowMin = nowMinutes()
    m.winStart = ToMin(EpgWindowStart(m.nowMin))
    m.chanStart = 0
    m.focusChan = 0
    m.focusProg = -1
    m.focusZone = "guide"
    paintHeader()
    if m.viewChannels.Count() > 0 then
        m.focusProg = ToMin(EpgProgramNear(m.viewChannels[0], m.nowMin))
    end if
    if m.viewChannels.Count() = 0 then
        m.status.text = "No live channels available."
    else
        m.status.text = ""
    end if
    updateTitle()
    renderGuide()
end sub

' --- time helpers --------------------------------------------------------------

' Coerce an Epg time value to a native integer minute count
' (the values fit comfortably in 32 bits; this only unboxes).
function ToMin(v as dynamic) as integer
    if IsNumVal(v) then return Int(v)
    return 0
end function

function nowMinutes() as integer
    dt = CreateObject("roDateTime")
    dt.ToLocalTime()
    return ToMin(EpgMinutesFromParts(dt.GetYear(), dt.GetMonth(), dt.GetDayOfMonth(), dt.GetHours(), dt.GetMinutes()))
end function

function chanSchedule(chan as dynamic) as object
    if type(chan) = "roAssociativeArray" then
        v = LookupCI(chan, "schedule")
        if type(v) = "roArray" then return v
    end if
    return []
end function

function focusedChannel() as dynamic
    if m.viewChannels = invalid then return invalid
    if m.focusChan < 0 or m.focusChan >= m.viewChannels.Count() then return invalid
    return m.viewChannels[m.focusChan]
end function

function focusedProgram() as dynamic
    chan = focusedChannel()
    if chan = invalid then return invalid
    sched = chanSchedule(chan)
    if m.focusProg < 0 or m.focusProg >= sched.Count() then return invalid
    return sched[m.focusProg]
end function

sub updateTitle()
    t = "Live TV"
    if m.tagTitle <> "" then t = "Live TV - " + m.tagTitle
    if m.searchQuery <> "" then t = t + " - Search: " + m.searchQuery
    m.title.text = t
end sub

sub setPreviewVisible(v as boolean)
    m.pvMatte.visible = v
    m.pvIcon.visible = v
    m.pvTitle.visible = v
    m.pvTime.visible = v
    m.pvDesc.visible = v
end sub

' --- header actions --------------------------------------------------------------
' The header row holds two actions (Categories, Search
' Channels). Focus enters from the grid's top row (Up) and
' leaves downward; the focused action's background paints
' red, the other stays dark. Neither is a focusable node -
' this screen keeps manual focus throughout.

sub paintHeader()
    catBg = "0x1C2947FF"
    searchBg = "0x1C2947FF"
    if m.focusZone = "header" then
        if m.hdrIdx = 0 then catBg = AccentRedARGB() else searchBg = AccentRedARGB()
    end if
    m.hdrCatBg.color = catBg
    m.hdrSearchBg.color = searchBg
end sub

sub activateHeader()
    if m.hdrIdx = 0 then
        openCategories()
    else
        openSearchDialog()
    end if
end sub

' --- guide rendering -----------------------------------------------------------
' Rebuilds the time header, the visible channel rows and their
' program cells, the NOW line and the focus frame. Called on
' data load, window shifts, filter changes and clock refresh -
' never on a plain focus move inside the current windows.

sub renderGuide()
    if m.inner <> invalid then m.guideGroup.RemoveChild(m.inner)
    inner = CreateObject("roSGNode", "Group")
    m.guideGroup.AppendChild(inner)
    m.inner = inner
    m.frame = invalid
    m.nowLine = invalid
    ' Time header: one label per 30-minute slot, 12-hour.
    for i = 0 to (m.WIN_MIN \ m.SLOT_MIN) - 1
        lab = CreateObject("roSGNode", "Label")
        lab.translation = [m.PROG_X + i * m.SLOT_W, 196]
        lab.width = m.SLOT_W
        lab.height = 24
        lab.color = "0x8FA3C8FF"
        lab.font = "font:SmallSystemFont"
        lab.text = EpgFormat12(m.winStart + i * m.SLOT_MIN)
        inner.AppendChild(lab)
    end for
    ' Rows for the visible channel window.
    winEnd = m.winStart + m.WIN_MIN
    lastChan = m.chanStart + m.ROWS_VIS - 1
    if lastChan > m.viewChannels.Count() - 1 then lastChan = m.viewChannels.Count() - 1
    for ci = m.chanStart to lastChan
        chan = m.viewChannels[ci]
        rowY = m.ROW_Y + (ci - m.chanStart) * m.ROW_PITCH
        cellBg = CreateObject("roSGNode", "Rectangle")
        cellBg.translation = [m.CHAN_X, rowY]
        cellBg.width = m.CHAN_W
        cellBg.height = m.ROW_H
        cellBg.color = "0x16203AFF"
        inner.AppendChild(cellBg)
        icon = CreateObject("roSGNode", "Poster")
        icon.translation = [m.CHAN_X + 8, rowY + 8]
        icon.width = 64
        icon.height = 48
        icon.loadDisplayMode = "scaleToFit"
        icon.uri = GetStrCI(chan, "icon")
        inner.AppendChild(icon)
        nameLab = CreateObject("roSGNode", "Label")
        nameLab.translation = [m.CHAN_X + 80, rowY + 22]
        nameLab.width = 112
        nameLab.height = 20
        nameLab.color = "0xFFFFFFFF"
        nameLab.font = "font:SmallSystemFont"
        nameLab.ellipsizeMode = "on"
        nameLab.text = GetStrCI(chan, "name")
        inner.AppendChild(nameLab)
        ' Program cells overlapping the window. EpgCellSpan
        ' clamps each program to the window, so a program
        ' continuing from a previous window starts at PROG_X.
        sched = chanSchedule(chan)
        for pi = 0 to sched.Count() - 1
            prog = sched[pi]
            span = EpgCellSpan(prog, m.winStart, winEnd)
            if span = invalid or not GetBoolCI(span, "visible") then
                ' not in this window
            else
                sMin = EpgMinField(span, "startMin")
                eMin = EpgMinField(span, "endMin")
                x = m.PROG_X + ((sMin - m.winStart) * m.SLOT_W) \ m.SLOT_MIN
                w = ((eMin - sMin) * m.SLOT_W) \ m.SLOT_MIN - 4
                if w >= 24 then
                    rect = CreateObject("roSGNode", "Rectangle")
                    rect.translation = [x, rowY]
                    rect.width = w
                    rect.height = m.ROW_H
                    if EpgIsAiring(prog, m.nowMin) then
                        rect.color = "0x24406EFF"
                    else
                        rect.color = "0x1C2947FF"
                    end if
                    inner.AppendChild(rect)
                    plab = CreateObject("roSGNode", "Label")
                    plab.translation = [x + 8, rowY + 22]
                    plab.width = w - 16
                    plab.height = 20
                    plab.color = "0xE8EEF8FF"
                    plab.font = "font:SmallSystemFont"
                    plab.ellipsizeMode = "on"
                    plab.text = GetStrCI(prog, "name")
                    inner.AppendChild(plab)
                end if
            end if
        end for
    end for
    ' NOW line: appended AFTER the cells (top z-order).
    nl = CreateObject("roSGNode", "Rectangle")
    nl.width = 3
    nl.height = (m.ROW_Y + m.ROWS_VIS * m.ROW_PITCH - 2) - 196
    nl.color = AccentRedARGB()
    inner.AppendChild(nl)
    m.nowLine = nl
    positionNowLine()
    ' Focus frame last of all (z-order), sized to the cell.
    if m.viewChannels.Count() > 0 and m.focusZone = "guide" then
        frame = buildCellFrame(focusedCellRect())
        inner.AppendChild(frame)
        m.frame = frame
    end if
    updatePreview()
end sub

sub positionNowLine()
    if m.nowLine = invalid then return
    if m.nowMin >= m.winStart and m.nowMin < m.winStart + m.WIN_MIN then
        m.nowLine.visible = true
        x = m.PROG_X + ((m.nowMin - m.winStart) * m.SLOT_W) \ m.SLOT_MIN
        m.nowLine.translation = [x, 196]
    else
        m.nowLine.visible = false
    end if
end sub

' The rect (absolute coords) of the focused cell: the focused
' program's clamped cell, or the channel cell when there is
' no focused program in this window.
function focusedCellRect() as object
    rowY = m.ROW_Y + (m.focusChan - m.chanStart) * m.ROW_PITCH
    prog = focusedProgram()
    if prog <> invalid then
        span = EpgCellSpan(prog, m.winStart, m.winStart + m.WIN_MIN)
        if span <> invalid and GetBoolCI(span, "visible") then
            sMin = EpgMinField(span, "startMin")
            eMin = EpgMinField(span, "endMin")
            x = m.PROG_X + ((sMin - m.winStart) * m.SLOT_W) \ m.SLOT_MIN
            w = ((eMin - sMin) * m.SLOT_W) \ m.SLOT_MIN - 4
            if w >= 24 then return { "x": x, "y": rowY, "w": w, "h": m.ROW_H }
        end if
    end if
    return { "x": m.CHAN_X, "y": rowY, "w": m.CHAN_W, "h": m.ROW_H }
end function

' The focus indicator is a FRAME of thin edge rectangles,
' built like GridScreen.buildFocusFrame (soft glow outset
' 3px, red edges) but sized to the focused CELL, whose width
' varies with the program's span. Edges only - the cell's
' content stays fully visible underneath.
function buildCellFrame(rect as object) as object
    w = rect.w
    h = rect.h
    g = CreateObject("roSGNode", "Group")
    glow = [
        [-3, -3, w + 6, 2],
        [-3, h - 2, w + 6, 2],
        [-3, -3, 2, h + 3],
        [w + 1, -3, 2, h + 3]
    ]
    for each e in glow
        r = CreateObject("roSGNode", "Rectangle")
        r.translation = [e[0], e[1]]
        r.width = e[2]
        r.height = e[3]
        r.color = "0xC1121F40"
        g.AppendChild(r)
    end for
    edges = [
        [0, 0, w, 5],
        [0, h - 5, w, 5],
        [0, 0, 5, h],
        [w - 5, 0, 5, h]
    ]
    for each e in edges
        r = CreateObject("roSGNode", "Rectangle")
        r.translation = [e[0], e[1]]
        r.width = e[2]
        r.height = e[3]
        r.color = AccentRedARGB()
        g.AppendChild(r)
    end for
    g.translation = [rect.x, rect.y]
    return g
end function

' A focus move inside the current windows: rebuild ONLY the
' frame (sized to the newly focused cell) and the preview.
sub refreshFrame()
    if m.inner = invalid then return
    if m.frame <> invalid then m.inner.RemoveChild(m.frame)
    m.frame = invalid
    if m.viewChannels.Count() > 0 and m.focusZone = "guide" then
        frame = buildCellFrame(focusedCellRect())
        m.inner.AppendChild(frame)
        m.frame = frame
    end if
    updatePreview()
end sub

sub updatePreview()
    chan = focusedChannel()
    if chan = invalid then
        m.pvIcon.uri = ""
        m.pvTitle.text = ""
        m.pvTime.text = ""
        m.pvDesc.text = ""
        return
    end if
    chanName = GetStrCI(chan, "name")
    m.pvIcon.uri = GetStrCI(chan, "icon")
    prog = focusedProgram()
    bullet = " " + Chr(8226) + " "
    if prog <> invalid then
        pname = GetStrCI(prog, "name")
        if pname = "" then pname = GetStrCI(chan, "currentShow")
        if pname = "" then pname = chanName
        m.pvTitle.text = pname
        t = chanName + bullet + GetStrCI(prog, "startTxt") + " - " + GetStrCI(prog, "endTxt")
        if EpgIsAiring(prog, m.nowMin) then t = t + bullet + "On now"
        m.pvTime.text = t
        m.pvDesc.text = GetStrCI(prog, "desc")
    else
        t2 = GetStrCI(chan, "currentShow")
        if t2 = "" then t2 = chanName
        m.pvTitle.text = t2
        m.pvTime.text = chanName
        m.pvDesc.text = ""
    end if
    fitPvTitle()
end sub

' Preview title fit (build 00027, lib/TextFit.brs): pvTitle
' is MediumBold in a 1000px box with ellipsize on; a corpus
' of long programme titles overflows that box under the
' estimator, so an overflowing title steps down to
' SmallBold in place rather than truncating at Medium.
sub fitPvTitle()
    if TextFitEstWidth(m.pvTitle.text, TextFitMediumPx()) <= 1000 then
        m.pvTitle.font = "font:MediumBoldSystemFont"
    else
        m.pvTitle.font = "font:SmallBoldSystemFont"
    end if
end sub

' Shift the time window (in 60-minute steps) until the
' focused program overlaps it; the window never goes below
' the current half-hour floor. Returns true if it moved.
function ensureFocusVisible() as boolean
    prog = focusedProgram()
    if prog = invalid then return false
    changed = false
    pStart = EpgMinField(prog, "startMin")
    pEnd = EpgMinField(prog, "endMin")
    floorMin = ToMin(EpgWindowStart(m.nowMin))
    guard = 0
    while pStart >= m.winStart + m.WIN_MIN and guard < 48
        m.winStart += 60
        changed = true
        guard += 1
    end while
    guard = 0
    while pEnd <= m.winStart and m.winStart > floorMin and guard < 48
        m.winStart -= 60
        if m.winStart < floorMin then m.winStart = floorMin
        changed = true
        guard += 1
    end while
    return changed
end function

' --- focus movement --------------------------------------------------------------

sub moveProgram(dir as integer)
    chan = focusedChannel()
    if chan = invalid then return
    sched = chanSchedule(chan)
    if sched.Count() = 0 then return
    ni = m.focusProg + dir
    if ni < 0 then ni = 0
    if ni > sched.Count() - 1 then ni = sched.Count() - 1
    if ni = m.focusProg then return
    m.focusProg = ni
    if ensureFocusVisible() then
        renderGuide()
    else
        refreshFrame()
    end if
end sub

sub moveChannel(dir as integer)
    if m.viewChannels.Count() = 0 then return
    ni = m.focusChan + dir
    if ni < 0 then ni = 0
    if ni > m.viewChannels.Count() - 1 then ni = m.viewChannels.Count() - 1
    if ni = m.focusChan then return
    ' The target channel's program is the one at (or nearest)
    ' the program we are leaving.
    anchor = m.nowMin
    prog = focusedProgram()
    if prog <> invalid then anchor = EpgMinField(prog, "startMin")
    m.focusChan = ni
    target = m.viewChannels[ni]
    m.focusProg = ToMin(EpgProgramNear(target, anchor))
    winChanged = false
    if ni < m.chanStart then
        m.chanStart = ni
        winChanged = true
    else if ni > m.chanStart + m.ROWS_VIS - 1 then
        m.chanStart = ni - m.ROWS_VIS + 1
        winChanged = true
    end if
    if ensureFocusVisible() then winChanged = true
    if winChanged then
        renderGuide()
    else
        refreshFrame()
    end if
end sub

function isAtLeftEdge() as boolean
    if m.viewChannels.Count() = 0 then return true
    if focusedProgram() = invalid then return true
    return m.focusProg <= 0
end function

' --- program info overlay (* on a program) --------------------------------------
' The enlarged summary: full title, channel, full start-end
' range (12-hour) and the complete untruncated description.
' Opened ONLY by * on the guide; closed by Back, * or OK.

sub openProgramInfo()
    stopScroll() ' an overlay opening cancels any glide (build 00021)
    chan = focusedChannel()
    if chan = invalid then return
    chanName = GetStrCI(chan, "name")
    prog = focusedProgram()
    bullet = " " + Chr(8226) + " "
    if prog <> invalid then
        pname = GetStrCI(prog, "name")
        if pname = "" then pname = GetStrCI(chan, "currentShow")
        if pname = "" then pname = chanName
        m.infoTitle.text = pname
        t = chanName + bullet + GetStrCI(prog, "startTxt") + " - " + GetStrCI(prog, "endTxt")
        if EpgIsAiring(prog, m.nowMin) then t = t + bullet + "On now"
        m.infoMeta.text = t
        d = GetStrCI(prog, "desc")
        if d = "" then d = "No description available for this program."
        m.infoDesc.text = d
    else
        t2 = GetStrCI(chan, "currentShow")
        if t2 = "" then t2 = chanName
        m.infoTitle.text = t2
        m.infoMeta.text = chanName
        m.infoDesc.text = "No program details available for this channel."
    end if
    m.infoPanel.visible = true
    m.infoOpen = true
end sub

sub closeProgramInfo()
    m.infoPanel.visible = false
    m.infoOpen = false
    m.top.SetFocus(true)
end sub

' --- direct playback (no Details page) -------------------------------------------
' OK on the airing program plays the channel immediately:
' live-tv/links resolves the stream (the same endpoint and
' reply contract DetailsScreen uses for live channels), and
' the spec goes straight to the player via the scene's
' playVideo - DetailsScreen is never in this path.

sub playChannelDirect(chan as object, prog as dynamic)
    streamId = GetIntCI(chan, "streamId")
    m.pendingPlayChan = chan
    m.pendingPlayProg = prog
    m.status.text = "Loading stream..."
    runRequest(ApiLiveLinks(streamId, m.token), "onLiveLinksResult", "linksTask")
end sub

sub onLiveLinksResult()
    task = m.linksTask
    if task = invalid or task.status = "running" then return
    m.linksTask = invalid
    m.top.RemoveChild(task)
    m.status.text = ""
    chan = m.pendingPlayChan
    prog = m.pendingPlayProg
    m.pendingPlayChan = invalid
    m.pendingPlayProg = invalid
    if chan = invalid then return
    ' Scene calls are guarded: this handler can fire after the
    ' screen was popped, when getScene() is invalid.
    scene = m.top.getScene()
    if task.status = "error" then
        if task.responseCode = 401 or task.responseCode = 403 then
            sessionExpired("Your session has expired. Please sign in again.")
            return
        end if
        if scene <> invalid then scene.callFunc("showError", task.errorMessage)
        return
    end if
    data = ParseJsonBody(task.responseBody)
    if data = invalid then
        if scene <> invalid then scene.callFunc("showError", "The service sent an unreadable reply.")
        return
    end if
    err = EnvelopeError(data)
    if err <> "" then
        ' Envelope errors 3/4 are session expiry (the same
        ' rule DetailsScreen applies to its links replies).
        code = GetIntCI(data, "error")
        if code = 3 or code = 4 then
            sessionExpired(err)
        else if scene <> invalid then
            scene.callFunc("showError", err)
        end if
        return
    end if
    rec = UnwrapRecord(data)
    if type(rec) <> "roAssociativeArray" then rec = {}
    url = GetStrCI(rec, "live_link")
    if url = "" then url = PickStreamUrl(rec)
    if url = "" then
        if scene <> invalid then scene.callFunc("showError", "No stream was returned for this channel.")
        return
    end if
    chanName = GetStrCI(chan, "name")
    streamId = GetIntCI(chan, "streamId")
    progInfo = ""
    progStartMin = 0
    progEndMin = 0
    if prog <> invalid then
        pn = GetStrCI(prog, "name")
        if pn <> "" then progInfo = pn + "  " + GetStrCI(prog, "startTxt") + " - " + GetStrCI(prog, "endTxt")
        progStartMin = EpgMinField(prog, "startMin")
        progEndMin = EpgMinField(prog, "endMin")
    end if
    ' Keys QUOTED (the V7 lesson); titleType 3 = live, so the
    ' player skips history writes. liveChannel/liveProgram
    ' feed the player's control-panel info line. Build
    ' 00023 adds the program's EPG boundaries (minutes, the
    ' Epg frame) and the channel's archive flag: the
    ' player's live panel syncs its progress bar and time
    ' readouts to the SCHEDULE (wall clock vs boundaries),
    ' and only offers seeking when the service says this
    ' channel carries an archive.
    spec = {
        "url": url,
        "urls": PickStreamUrls(rec),
        "subtitles": ExtractSubtitles(rec),
        "title": chanName,
        "titleId": streamId,
        "videoId": streamId,
        "titleType": 3,
        "episodeId": 0,
        "streamId": streamId,
        "season": 0,
        "playStart": 0,
        "liveChannel": chanName,
        "liveProgram": progInfo,
        "liveProgStartMin": progStartMin,
        "liveProgEndMin": progEndMin,
        "liveArchive": GetIntCI(chan, "archive")
    }
    if scene <> invalid then scene.callFunc("playVideo", spec)
end sub

sub selectFocused()
    chan = focusedChannel()
    if chan = invalid then return
    prog = focusedProgram()
    if prog = invalid then
        ' A channel with no schedule entries: there is no
        ' program to judge, but the channel itself is still
        ' watchable - play it directly instead of leaving OK
        ' a dead key.
        playChannelDirect(chan, invalid)
        return
    end if
    if EpgIsAiring(prog, m.nowMin) then
        playChannelDirect(chan, prog)
    else if EpgMinField(prog, "startMin") > m.nowMin then
        m.status.text = "Starts at " + GetStrCI(prog, "startTxt")
    else
        m.status.text = "This program has already ended."
    end if
end sub

' --- channel search --------------------------------------------------------------
' Screen-owned KeyboardDialog, the GridScreen.openNameDialog
' shape (scene dialog slot, invalidate-before-Close). Opened
' from the header Search Channels action (build 00020; in
' 00019 it hung off *). It filters the CURRENT category's
' channels by name and program title; picking a category
' reloads and clears the filter.

sub openSearchDialog()
    stopScroll() ' a dialog opening cancels any glide (build 00021)
    if m.searchDlg <> invalid then return
    dlg = CreateObject("roSGNode", "KeyboardDialog")
    dlg.title = "Search Channels"
    dlg.text = ""
    dlg.buttons = ["Search", "Cancel"]
    dlg.ObserveField("buttonSelected", "onSearchDone")
    dlg.ObserveField("wasClosed", "onSearchClosed")
    scene = m.top.getScene()
    if scene <> invalid then scene.dialog = dlg
    m.searchDlg = dlg
end sub

sub onSearchDone()
    dlg = m.searchDlg
    if dlg = invalid then return
    idx = dlg.buttonSelected
    query = StrTrim(dlg.text)
    ' Invalidate BEFORE Close (the established dialog pattern):
    ' wasClosed re-enters onSearchClosed and acting must
    ' happen exactly once, here.
    m.searchDlg = invalid
    dlg.Close = true
    if idx = 0 and query <> "" then applySearch(query)
    refocus()
end sub

sub onSearchClosed()
    if m.searchDlg <> invalid then
        m.searchDlg = invalid
        refocus()
    end if
end sub

sub applySearch(query as string)
    r = EpgFilterChannels(m.channels, query)
    chans = invalid
    if type(r) = "roAssociativeArray" then chans = LookupCI(r, "channels")
    noChans = true
    if type(chans) = "roArray" then
        if chans.Count() > 0 then noChans = false
    end if
    if noChans then
        m.status.text = "No channels or programs match '" + query + "'."
        return
    end if
    m.viewChannels = chans
    m.searchQuery = query
    m.chanStart = 0
    m.focusChan = 0
    m.focusProg = -1
    if chans.Count() > 0 then
        m.focusProg = ToMin(EpgProgramNear(chans[0], m.nowMin))
    end if
    matches = invalid
    if type(r) = "roAssociativeArray" then matches = LookupCI(r, "programMatches")
    matchCount = 0
    if type(matches) = "roArray" then matchCount = matches.Count()
    if matchCount > 0 then
        first = matches[0]
        sid = GetIntCI(first, "streamId")
        pIdx = GetIntCI(first, "progIdx")
        for i = 0 to chans.Count() - 1
            if GetIntCI(chans[i], "streamId") = sid then
                m.focusChan = i
                m.focusProg = pIdx
                exit for
            end if
        end for
        if m.focusChan > m.ROWS_VIS - 1 then
            m.chanStart = m.focusChan - m.ROWS_VIS + 1
        end if
        ensureFocusVisible()
    end if
    countTxt = chans.Count().ToStr() + " channels match"
    if chans.Count() = 1 then countTxt = "1 channel matches"
    msg = countTxt + " '" + query + "'."
    if matchCount = 1 then
        msg = countTxt + " '" + query + "' - 1 program match."
    else if matchCount > 1 then
        msg = countTxt + " '" + query + "' - " + matchCount.ToStr() + " program matches."
    end if
    m.status.text = msg + " Pick a category to clear the search."
    updateTitle()
    renderGuide()
end sub

' --- clock -----------------------------------------------------------------------
' Every minute: recompute "now". If the half-hour window
' rolled over or the focused program stopped airing, rebuild
' the guide preserving focus by (streamId, program startMin);
' otherwise just slide the NOW line (and refresh the
' preview's "On now" marker).

sub onClockTick()
    oldNow = m.nowMin
    sid = -1
    pStart = 0
    hasProg = false
    chan = focusedChannel()
    if chan <> invalid then sid = GetIntCI(chan, "streamId")
    prog = focusedProgram()
    if prog <> invalid then
        hasProg = true
        pStart = EpgMinField(prog, "startMin")
    end if
    m.nowMin = nowMinutes()
    if m.viewChannels.Count() = 0 then return
    winChanged = ToMin(EpgWindowStart(m.nowMin)) <> ToMin(EpgWindowStart(oldNow))
    stopped = false
    if hasProg and m.nowMin >= EpgMinField(prog, "endMin") then stopped = true
    if winChanged or stopped then
        if winChanged then m.winStart = ToMin(EpgWindowStart(m.nowMin))
        if sid >= 0 then
            for i = 0 to m.viewChannels.Count() - 1
                if GetIntCI(m.viewChannels[i], "streamId") = sid then
                    m.focusChan = i
                    sched = chanSchedule(m.viewChannels[i])
                    m.focusProg = -1
                    if hasProg then
                        for j = 0 to sched.Count() - 1
                            if EpgMinField(sched[j], "startMin") = pStart then
                                m.focusProg = j
                                exit for
                            end if
                        end for
                    end if
                    if m.focusProg < 0 then
                        m.focusProg = ToMin(EpgProgramNear(m.viewChannels[i], m.nowMin))
                    end if
                    exit for
                end if
            end for
        end if
        if m.focusChan < m.chanStart then m.chanStart = m.focusChan
        if m.focusChan > m.chanStart + m.ROWS_VIS - 1 then
            m.chanStart = m.focusChan - m.ROWS_VIS + 1
        end if
        ensureFocusVisible()
        renderGuide()
    else
        positionNowLine()
        updatePreview()
    end if
end sub

' --- keys ------------------------------------------------------------------------
' Held directions glide via the timer-driven Scroll
' machine (lib/Scroll.brs, build 00021), exactly as on
' Grid/Home. Key routing order matters (the 00020 audit):
'   1. Categories panel open: the list owns navigation; this
'      handler only closes it on Back and swallows the rest,
'      so guide keys can never act behind the panel.
'   2. Info overlay open: Back / * / OK close it; everything
'      else is swallowed.
'   3. Header focus zone: Left/Right switch actions, Down
'      returns to the grid, OK activates, Back falls through
'      to the scene (pop).
'   4. Grid: directions move (timer glide), OK plays/info,
'      * opens program info, Left at the left edge on a fresh
'      press opens the side menu, Back falls through to the
'      scene, which pops back to where Live TV was chosen.

' Timer-driven held scrolling (lib/Scroll.brs; hold-delay
' model build 00022): the press steps once and starts the
' glide Timer, ticks step only once the hold delay has
' passed - a tap is exactly one step - then at the fixed
' pace; the release stops it. Repeat press events, if
' any arrive, are recognised by the machine and ignored
' - never a double step.

' Kill any running glide (cancels: panels/dialogs opening,
' zone changes, the screen being hidden).
sub stopScroll()
    ScrollCancel(m.scroll)
    if m.scrollTimer <> invalid then m.scrollTimer.control = "stop"
end sub

sub onScrollVisibility()
    if not m.top.visible then stopScroll()
end sub

sub onScrollTick()
    dir = ScrollTick(m.scroll, ScrollTimerMs())
    if dir = "" then return
    stepOnce(dir)
end sub

' Exactly one cell of movement in a direction - the unit
' the press takes immediately and the Timer repeats.
sub stepOnce(dir as string)
    if dir = "right" then
        moveProgram(1)
    else if dir = "left" then
        if isAtLeftEdge() then
            ' Nowhere further left to focus: slide the
            ' window back instead (never below the floor).
            floorMin = ToMin(EpgWindowStart(m.nowMin))
            if m.winStart > floorMin then
                m.winStart -= 60
                if m.winStart < floorMin then m.winStart = floorMin
                renderGuide()
            end if
        else
            moveProgram(-1)
        end if
    else if dir = "up" then
        if m.focusChan = 0 then
            ' Top row: the glide ends in the header action
            ' row - entering the zone cancels the hold.
            stopScroll()
            m.focusZone = "header"
            paintHeader()
            refreshFrame()
        else
            moveChannel(-1)
        end if
    else if dir = "down" then
        moveChannel(1)
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then
        if ScrollPressEnd(m.scroll, key) then m.scrollTimer.control = "stop"
        return false
    end if
    if m.catOpen then
        if key = "back" then
            closeCategories()
            return true
        end if
        ' Up/Down/OK belong to the focused LabelList; anything
        ' else is swallowed so nothing acts behind the panel.
        if key = "up" or key = "down" or key = "OK" then return false
        return true
    end if
    if m.infoOpen then
        if key = "back" or key = "options" or key = "OK" then
            closeProgramInfo()
            return true
        end if
        return true
    end if
    if key = "options" then
        openProgramInfo() ' (stops any glide itself)
        return true
    end if
    if m.focusZone = "header" then
        if key = "left" or key = "right" then
            stopScroll()
            if m.hdrIdx = 0 then m.hdrIdx = 1 else m.hdrIdx = 0
            paintHeader()
            return true
        else if key = "down" then
            stopScroll()
            m.focusZone = "guide"
            paintHeader()
            refreshFrame()
            return true
        else if key = "OK" then
            stopScroll()
            activateHeader()
            return true
        else if key = "up" then
            return true
        end if
        ' Back falls through: the scene pops this screen.
        return false
    end if
    if key = "back" then
        ' Back leaves Live TV (scene pops). Categories are no
        ' longer a stage, so there is nothing to fall back to.
        return false
    else if key = "left" or key = "right" or key = "up" or key = "down" then
        if ScrollPressStart(m.scroll, key) = "step" then
            ' A FRESH press (or direction switch). The one
            ' edge action: Left at the left edge with the
            ' window already at its floor opens the side
            ' menu - and only here, never from a tick or a
            ' hold that glided to the edge.
            if key = "left" and isAtLeftEdge() then
                floorMin = ToMin(EpgWindowStart(m.nowMin))
                if m.winStart <= floorMin then
                    stopScroll()
                    scene = m.top.getScene()
                    if scene <> invalid then scene.callFunc("openSideMenu")
                    return true
                end if
            end if
            stepOnce(key)
            ' stepOnce may have cancelled the hold itself
            ' (Up into the header zone): only run the Timer
            ' for a hold that is still armed.
            if ScrollIsHeld(m.scroll) then m.scrollTimer.control = "start"
        end if
        ' "none" = a repeat press event mid-hold: swallowed;
        ' the Timer is already stepping at the fixed cadence.
        return true
    else if key = "OK" then
        stopScroll()
        selectFocused()
        return true
    end if
    return false
end function
