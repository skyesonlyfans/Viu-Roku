' HomeScreen - the service's own home rows, rendered
' as a HAND-BUILT poster wall: plain PosterCell nodes created and
' populated by this screen, with a manually positioned focus
' frame. No RowList, no MarkupGrid, no list item components.
'
' Production build 00017: the top-row menu is GONE (it kept
' stealing OK presses meant for posters). Navigation lives in
' the scene's left side menu - Left at the wall's left edge
' opens it - and * is quick search (scene-handled). This screen
' contains no Button nodes at all, so focus here can only ever
' be the wall itself.
'
' Why: on Skye's hardware, no list-based home ever displayed
' working rows - not RowList's default rendering (v1), not a
' custom item component fed by ObserveField (v2), not one fed by
' interface onChange (v4). Rather than bet V5 on a third list
' contract, the wall uses only primitives whose behavior is
' directly set by this code: if ParseHomeRows returns titles,
' their tiles and title labels are on screen by construction.
' The status line always reports how many rows/titles parsed,
' so a shape mismatch reads as "0 titles", never a silent blank.
'
' Layout: 5 columns x 2 rows visible; focus moves cell by cell,
' the visible window shifts when focus crosses its edge, and
' cells are rebuilt only when the window changes (posters are
' not reloaded on plain focus moves).
' Data: GET home/{token} -> ParseHomeRows (Parser.brs).

sub init()
    m.rowsGroup = m.top.FindNode("rowsGroup")
    m.status = m.top.FindNode("homeStatus")
    m.token = SessionLoad().token
    ' Hero billboard (polish build 00018): one reused node set
    ' showing the focused title big at the top of the screen.
    m.heroBackdrop = m.top.FindNode("heroBackdrop")
    m.heroTitle = m.top.FindNode("heroTitle")
    m.heroMeta = m.top.FindNode("heroMeta")
    m.heroDesc = m.top.FindNode("heroDesc")
    m.heroTimer = m.top.FindNode("heroTimer")
    m.heroTimer.ObserveField("fire", "onHeroSettle")
    m.heroItem = invalid
    m.heroForId = 0
    ' Hero crossfade (build 00024): two backdrop posters
    ' alternate front/back. The BACK poster loads the next
    ' backdrop invisibly; when it reports ready, the XML
    ' Animation pair fades front out / back in over 250ms
    ' and the roles swap. First paint and same-URI paints
    ' skip the machinery entirely. Animations are purely
    ' cosmetic - input is never gated on them, and a new
    ' settle mid-fade finalizes the swap instantly.
    m.heroBack = m.top.FindNode("heroBackdropB")
    m.heroFadeA = m.top.FindNode("heroFadeA")
    m.heroFadeB = m.top.FindNode("heroFadeB")
    m.heroFrontIsA = true
    m.heroFading = false
    m.heroPainted = false
    m.heroFrontUri = ""
    m.heroPendingUri = ""
    m.heroBackdrop.ObserveField("loadStatus", "onHeroLoadStatus")
    m.heroBack.ObserveField("loadStatus", "onHeroLoadStatus")
    m.heroFadeA.ObserveField("state", "onHeroFadeState")
    m.heroFadeB.ObserveField("state", "onHeroFadeState")
    m.top.ObserveField("focusedChild", "onFocusChanged")
    ' Poster wall geometry (matches PosterCell 176x220).
    ' Build 00025 shrank the tiles (216x272 -> 176x220) so
    ' the hero billboard could grow to 336px and the next
    ' row's posters - not just its header - peek under the
    ' shadow strip at the bottom. Cells sit on a 188px
    ' horizontal pitch (12px gutters), SIX across; row
    ' headers get a 30px band; rows pitch at 264px. The
    ' same constants GridScreen uses, so every wall in the
    ' channel breathes alike. Build 00028 keeps the 176x220
    ' footprint and pitches exactly: the cell is now pure
    ' poster (no backing, no under-title), so nothing here
    ' had to move - the hero above names the focused title.
    m.COLS = 6
    ' One row under the hero billboard (Netflix layout): the
    ' focused row is the visible row; the next row peeks at
    ' the bottom as the scroll affordance.
    m.ROWS_VIS = 1
    m.PITCH_X = 188
    m.ROW_PITCH = 264
    m.HEADER_H = 30
    ' Trailer previews (build 00025): the hover clock, the
    ' per-title trailer URL cache (videoId -> URL, "" for a
    ' title known to have none), and the preview state
    ' machine (idle / fetching / armed / playing). The
    ' Video node is confined to the hero rectangle, muted,
    ' never focused - see the trailer section below.
    m.heroClock = CreateObject("roTimespan")
    m.heroSettledMs = 0
    m.trailerVideo = m.top.FindNode("heroVideo")
    m.heroText = m.top.FindNode("heroText")
    m.heroTextOut = m.top.FindNode("heroTextOut")
    m.trailerTimer = m.top.FindNode("trailerTimer")
    m.trailerTimer.ObserveField("fire", "onTrailerTick")
    m.trailerVideo.ObserveField("state", "onTrailerVideoState")
    m.trailerTimer.control = "start"
    m.trailerCache = {}
    m.trailerForId = 0
    m.trailerFetchId = 0
    m.trailerState = "idle"
    m.trailerTask = invalid
    ' Timer-driven held scrolling (lib/Scroll.brs, build
    ' 00021): the pure machine owns press/hold/release; this
    ' screen owns the Timer node that fires the steps while
    ' a direction is held, and stops it on release/cancel.
    m.scroll = ScrollNewState()
    m.scrollTimer = m.top.FindNode("scrollTimer")
    m.scrollTimer.ObserveField("fire", "onScrollTick")
    ' A hidden screen must never keep gliding: the scene
    ' hides the screen underneath on every navigation.
    m.top.ObserveField("visible", "onScrollVisibility")
    m.rowsData = []
    m.colWins = []
    m.focusRow = 0
    m.focusCol = 0
    m.rowWin = 0
    m.inner = invalid
    m.frame = invalid
    m.loadFailed = false
    loadHome()
end sub

function setParams(params as object) as void
end function

sub onFocusChanged()
    if m.top.HasFocus() then focusCurrent()
end sub

sub focusCurrent()
    m.top.SetFocus(true)
end sub

' --- data --------------------------------------------------------------

sub loadHome()
    m.status.text = "Loading..."
    runRequest(ApiHome(m.token), "onHomeResult")
end sub

' Per-screen request runner (task threads are isolated, so each
' screen starts its own ApiTask; see ApiTask.brs). The task is
' kept in a purpose-named field so overlapping requests can never
' cross their results. It MUST be a child of this screen before
' control="RUN": an unattached Task node's thread never starts
' (the V5 hardware failure - see V5_NOTES). Accumulation policy:
' at most one task per slot is ever in the graph - runRequest
' detaches the slot's previous task, and the handler detaches
' the task it processes (consume-once).
sub runRequest(req as object, handler as string)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", handler)
    if m.homeTask <> invalid then m.top.RemoveChild(m.homeTask)
    m.top.AppendChild(task)
    task.control = "RUN"
    m.homeTask = task
end sub

sub onHomeResult()
    ' Consume-once: slot cleared + task detached before
    ' processing; a superseded task's late event finds an empty
    ' or still-running slot and returns (see runRequest).
    task = m.homeTask
    if task = invalid or task.status = "running" then return
    m.homeTask = invalid
    m.top.RemoveChild(task)
    if task.status = "error" then
        if task.responseCode = 401 or task.responseCode = 403 then
            sessionExpired()
            return
        end if
        m.status.text = task.errorMessage + "  Press OK to retry."
        m.loadFailed = true
        return
    end if
    data = ParseJsonBody(task.responseBody)
    if data = invalid then
        m.status.text = "The service sent an unreadable reply. Press OK to retry."
        m.loadFailed = true
        return
    end if
    err = EnvelopeError(data)
    if err <> "" then
        ' An enveloped error is shown, never treated as a dead
        ' token: only an HTTP 401/403 proves the session is over.
        m.status.text = err + "  Press OK to retry."
        m.loadFailed = true
        return
    end if
    m.rowsData = ParseHomeRows(data)
    m.focusRow = 0
    m.focusCol = 0
    m.rowWin = 0
    m.colWins = []
    total = 0
    for each r in m.rowsData
        m.colWins.Push(0)
        total += r.items.Count()
    end for
    m.loadFailed = false
    if m.rowsData.Count() = 0 then
        m.status.text = "0 titles parsed from the reply."
    else
        m.status.text = m.rowsData.Count().ToStr() + " rows · " + total.ToStr() + " titles"
        ' First paint is immediate (no debounce): the hero
        ' opens on the first title of the first row.
        m.heroItem = m.rowsData[0].items[0]
        paintHero(m.heroItem)
        runHeroDetail(m.heroItem.videoId)
        noteHeroSettled(m.heroItem)
    end if
    renderRows()
end sub

sub sessionExpired()
    SessionClear()
    ' This runs in a task handler: if the screen was popped while
    ' the request was in flight, getScene() is invalid and a
    ' callFunc on it would crash the render thread.
    scene = m.top.getScene()
    if scene = invalid then return
    scene.callFunc("showError", "Your session has expired. Please sign in again.")
    scene.callFunc("resetTo", "login")
end sub

' --- poster wall ---------------------------------------------------------

' Rebuild the visible window (at most ROWS_VIS rows x COLS
' columns). Called on data load and when the window shifts -
' never on a plain focus move.
sub renderRows()
    if m.inner <> invalid then m.rowsGroup.RemoveChild(m.inner)
    inner = CreateObject("roSGNode", "Group")
    m.rowsGroup.AppendChild(inner)
    m.inner = inner
    m.frame = invalid
    if m.rowsData.Count() = 0 then return
    frame = buildFocusFrame()
    inner.AppendChild(frame)
    m.frame = frame
    lastRow = m.rowWin + m.ROWS_VIS - 1
    if lastRow > m.rowsData.Count() - 1 then lastRow = m.rowsData.Count() - 1
    for r = m.rowWin to lastRow
        row = m.rowsData[r]
        yBase = (r - m.rowWin) * m.ROW_PITCH
        header = CreateObject("roSGNode", "Label")
        header.translation = [0, yBase]
        header.width = 1184
        header.height = m.HEADER_H
        header.color = "0xFFFFFFFF"
        header.font = "font:MediumBoldSystemFont"
        header.text = row.header
        inner.AppendChild(header)
        colWin = m.colWins[r]
        lastCol = colWin + m.COLS - 1
        if lastCol > row.items.Count() - 1 then lastCol = row.items.Count() - 1
        for c = colWin to lastCol
            item = row.items[c]
            cell = CreateObject("roSGNode", "PosterCell")
            cell.translation = [(c - colWin) * m.PITCH_X, yBase + m.HEADER_H]
            inner.AppendChild(cell)
            cell.posterUrl = item.cover
            if item.DoesExist("resumePos") then cell.progress = ResumeFraction(item.resumePos, item.resumeDur)
        end for
    end for
    ' Next-row peek: the row below the window shows its
    ' header AND the tops of its posters, clipped to a 48px
    ' band at the bottom of the group (build 00025; up to
    ' 00024 only the dimmed header showed). The screen lays
    ' the baked peek-shadow strip (grad_peek.png) over this
    ' band, so the waiting row sits under a soft shadow -
    ' the affordance that there is more to browse. The
    ' clip rect is in the peek group's own coordinates
    ' (the group sits at the inner group's origin).
    if m.rowWin + m.ROWS_VIS < m.rowsData.Count() then
        peekRow = m.rowsData[m.rowWin + m.ROWS_VIS]
        pg = CreateObject("roSGNode", "Group")
        pg.clippingRect = [0, m.ROW_PITCH, 1184, 48]
        ph = CreateObject("roSGNode", "Label")
        ph.translation = [0, m.ROW_PITCH]
        ph.width = 1184
        ph.height = m.HEADER_H
        ph.color = "0x8FA3C8FF"
        ph.font = "font:MediumBoldSystemFont"
        ph.text = peekRow.header
        pg.AppendChild(ph)
        pcw = m.colWins[m.rowWin + m.ROWS_VIS]
        plast = pcw + m.COLS - 1
        if plast > peekRow.items.Count() - 1 then plast = peekRow.items.Count() - 1
        for c = pcw to plast
            pitem = peekRow.items[c]
            pcell = CreateObject("roSGNode", "PosterCell")
            pcell.translation = [(c - pcw) * m.PITCH_X, m.ROW_PITCH + m.HEADER_H]
            pg.AppendChild(pcell)
            pcell.posterUrl = pitem.cover
        end for
        inner.AppendChild(pg)
    end if
    ' H-3: re-append the focus frame AFTER the cells so a
    ' neighbouring cell can never paint over its side strips.
    inner.RemoveChild(frame)
    inner.AppendChild(frame)
    positionFrame()
end sub

' The focus indicator is a FRAME of thin edge rectangles
' (production build 00017), never a filled rectangle: builds
' through 00016 drew one solid 224x280 Rectangle over the
' focused cell, and once it was re-appended above the cells
' (00016 H-3) it hid the poster art entirely - Skye's "red box
' covering the selected film". Polish build 00018 gives the
' frame its premium finish: a soft outer glow outline (2px,
' 25% alpha, 3px outside the main edge) and a slight scale
' about the cell's centre, so the focused poster reads as
' lifted - the art itself is never painted over.
function buildFocusFrame() as object
    g = CreateObject("roSGNode", "Group")
    ' Sized for the 176x220 tile (build 00025): the frame
    ' hugs the cell at 186x230, glow 3px outside it, in the
    ' deep-red accent (lib/Config.brs AccentRed - the old
    ' the old bright red read orange on the owner's TV).
    glow = [
        [-3, -3, 192, 2],
        [-3, 231, 192, 2],
        [-3, -3, 2, 236],
        [189, -3, 2, 236]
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
        [0, 0, 186, 5],
        [0, 225, 186, 5],
        [0, 0, 5, 230],
        [181, 0, 5, 230]
    ]
    for each e in edges
        r = CreateObject("roSGNode", "Rectangle")
        r.translation = [e[0], e[1]]
        r.width = e[2]
        r.height = e[3]
        r.color = AccentRedARGB()
        g.AppendChild(r)
    end for
    g.scaleRotateCenter = [93, 115]
    g.scale = [1.03, 1.03]
    return g
end function

sub positionFrame()
    if m.frame = invalid or m.rowsData.Count() = 0 then return
    x = (m.focusCol - m.colWins[m.focusRow]) * m.PITCH_X - 5
    y = (m.focusRow - m.rowWin) * m.ROW_PITCH + m.HEADER_H - 5
    m.frame.translation = [x, y]
end sub

' Move the focus one cell; returns via renderRows() only when a
' window edge was crossed.
sub moveFocus(dRow as integer, dCol as integer)
    if m.rowsData.Count() = 0 then return
    winChanged = false
    if dCol <> 0 then
        nc = m.focusCol + dCol
        count = m.rowsData[m.focusRow].items.Count()
        if nc < 0 then nc = 0
        if nc > count - 1 then nc = count - 1
        m.focusCol = nc
        cw = m.colWins[m.focusRow]
        if nc < cw then
            m.colWins[m.focusRow] = nc
            winChanged = true
        else if nc > cw + m.COLS - 1 then
            m.colWins[m.focusRow] = nc - m.COLS + 1
            winChanged = true
        end if
    end if
    if dRow <> 0 then
        nr = m.focusRow + dRow
        if nr < 0 then nr = 0
        if nr > m.rowsData.Count() - 1 then nr = m.rowsData.Count() - 1
        if nr <> m.focusRow then
            m.focusRow = nr
            count = m.rowsData[nr].items.Count()
            if m.focusCol > count - 1 then m.focusCol = count - 1
            cw = m.colWins[nr]
            if m.focusCol < cw then
                m.colWins[nr] = m.focusCol
                winChanged = true
            else if m.focusCol > cw + m.COLS - 1 then
                m.colWins[nr] = m.focusCol - m.COLS + 1
                winChanged = true
            end if
            if nr < m.rowWin then
                m.rowWin = nr
                winChanged = true
            else if nr > m.rowWin + m.ROWS_VIS - 1 then
                m.rowWin = nr - m.ROWS_VIS + 1
                winChanged = true
            end if
        end if
    end if
    if winChanged then renderRows() else positionFrame()
    queueHero()
end sub

sub selectFocused()
    if m.rowsData.Count() = 0 then return
    item = m.rowsData[m.focusRow].items[m.focusCol]
    ' Immediate visible feedback first, before anything that
    ' can fail downstream: an OK press must always change
    ' something on screen, even if navigation then fails. The
    ' "(id N)" sender diagnostic is retired in build 00019
    ' (hand-off hardware-proven since 00015; owner asked for
    ' debug text off user screens).
    m.status.text = "Opening " + item.title + "..."
    ' Keys are QUOTED on purpose (an unquoted AA literal key is
    ' stored lowercase on device) - and, since V8, the AA is
    ' handed to the scene NATIVELY, never FormatJson'd: builds
    ' 00012/00013 lost this id inside the serialization round
    ' trip on hardware while every host test passed (V8_NOTES).
    params = {
        "videoId": item.videoId,
        "title": item.title,
        "isSeries": item.isSeries,
        "isLive": item.isLive,
        "liveUrl": item.liveUrl,
        "cover": item.cover,
        "background": item.background,
        "year": item.year
    }
    scene = m.top.getScene()
    if scene = invalid then
        m.status.text = "Could not open that title. Please try again."
        return
    end if
    scene.callFunc("navigate", "details", params)
end sub

' --- hero billboard ----------------------------------------------------------
' Netflix-style billboard for the focused title (polish
' build 00018). Focus moves only RECORD the candidate and
' restart the settle timer; the hero repaints when focus
' SETTLES (600ms, or immediately for the first paint), so a
' held-direction scroll never thrashes backdrop loads - the
' hero steps straight from the title you left to the title
' you land on. One hero node set is reused throughout; the
' backdrop loads at the size the service URL already carries
' for a 1280-wide display. The basic paint uses what the home
' item already knows (title, year, kind, backdrop); a detail
' fetch then enriches the meta line (runtime, IMDb, rating,
' quality) and the synopsis, and is discarded if focus has
' already moved on.

sub queueHero()
    ' Any focus move ends a trailer preview instantly
    ' (build 00025): the hero belongs to the title under
    ' focus, never to the one just left.
    stopTrailer()
    if m.rowsData.Count() = 0 then return
    m.heroItem = m.rowsData[m.focusRow].items[m.focusCol]
    m.heroTimer.control = "stop"
    m.heroTimer.control = "start"
end sub

sub onHeroSettle()
    if m.heroItem = invalid then return
    paintHero(m.heroItem)
    runHeroDetail(m.heroItem.videoId)
    noteHeroSettled(m.heroItem)
end sub

sub paintHero(item as object)
    m.heroForId = item.videoId
    uri = ""
    if item.background <> "" then
        uri = item.background
    else if item.cover <> "" then
        uri = item.cover
    end if
    swapHeroBackdrop(uri)
    ' Hero title fit (build 00027, lib/TextFit.brs): the
    ' title wraps to up to two lines; the plan decides the
    ' line count and any Large -> Medium step-down, and
    ' heroMeta/heroDesc shift down when a second line is
    ' taken so nothing overlaps. The XML default geometry
    ' is the one-line layout.
    plan = TextFitHeroTitlePlan(item.title)
    if plan.fontPx = TextFitMediumPx() then
        m.heroTitle.font = "font:MediumBoldSystemFont"
    else
        m.heroTitle.font = "font:LargeBoldSystemFont"
    end if
    if plan.twoLine then
        m.heroMeta.translation = [48, 204]
        m.heroDesc.translation = [48, 238]
    else
        m.heroMeta.translation = [48, 152]
        m.heroDesc.translation = [48, 188]
    end if
    m.heroTitle.text = item.title
    parts = []
    if item.year <> "" then parts.Push(item.year)
    if item.isLive then
        parts.Push("Live TV")
    else if item.isSeries then
        parts.Push("Series")
    else
        parts.Push("Movie")
    end if
    m.heroMeta.text = HeroJoin(parts)
    m.heroDesc.text = ""
end sub

function HeroJoin(parts as object) as string
    out = ""
    for i = 0 to parts.Count() - 1
        if i > 0 then out += "  " + Chr(8226) + "  "
        out += parts[i]
    end for
    return out
end function

' The enrichment fetch runs in its own task slot (the same
' attach-before-RUN, consume-once discipline as runRequest).
sub runHeroDetail(id as integer)
    m.heroDetailId = id
    req = ApiMovieDetail(id, m.token)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", "onHeroDetailResult")
    if m.heroTask <> invalid then m.top.RemoveChild(m.heroTask)
    m.top.AppendChild(task)
    task.control = "RUN"
    m.heroTask = task
end sub

sub onHeroDetailResult()
    task = m.heroTask
    if task = invalid or task.status = "running" then return
    m.heroTask = invalid
    m.top.RemoveChild(task)
    ' Stale guard: focus settled elsewhere while this was in
    ' flight - the newer hero owns the billboard now.
    if m.heroItem = invalid or m.heroDetailId <> m.heroForId then return
    if task.status <> "done" then return
    data = ParseJsonBody(task.responseBody)
    if data = invalid or EnvelopeError(data) <> "" then return
    f = DetailFields(data)
    if f.name = "" then return
    parts = []
    if f.year <> "" then
        parts.Push(f.year)
    else if m.heroItem.year <> "" then
        parts.Push(m.heroItem.year)
    end if
    if f.runtime <> "" then parts.Push(f.runtime)
    if f.vote <> "" then parts.Push("IMDb " + f.vote)
    ' "rating" is a SCORE (the app labels it "Rating:"),
    ' never a content classification: before build 00023
    ' this line called it "Rated", printing a second
    ' score beside the IMDb one. "Rated" now appears
    ' only when a real classification exists (f.cert).
    if f.rating <> "" then parts.Push("Rating " + f.rating)
    if f.cert <> "" then parts.Push("Rated " + f.cert)
    if f.watchUhd then
        parts.Push("UHD")
    else if f.watchHd then
        parts.Push("HD")
    else if f.watchSd then
        parts.Push("SD")
    end if
    if m.heroItem.isLive then
        parts.Push("Live TV")
    else if m.heroItem.isSeries then
        parts.Push("Series")
    else
        parts.Push("Movie")
    end if
    m.heroMeta.text = HeroJoin(parts)
    if f.description <> "" then m.heroDesc.text = f.description
    if f.backdrop <> "" then swapHeroBackdrop(f.backdrop)
end sub

' --- hero crossfade (build 00024) -------------------------------------------
' swapHeroBackdrop is the ONLY writer of backdrop URIs now:
' paintHero (basic paint) and the detail enrichment both
' route through it, so the crossfade can never be bypassed
' by a direct uri write.

sub swapHeroBackdrop(uri as string)
    if uri = "" then return
    if not m.heroPainted then
        ' First paint: straight onto the front poster, no
        ' fade - there is nothing to crossfade FROM.
        heroFront().uri = uri
        m.heroFrontUri = uri
        m.heroPainted = true
        return
    end if
    if m.heroFading then finalizeHeroFade()
    if uri = m.heroFrontUri then
        ' Settled back onto the title already showing:
        ' abandon any backdrop still loading for a title
        ' focus has already left.
        if m.heroPendingUri <> "" then
            heroBack().visible = false
            m.heroPendingUri = ""
        end if
        return
    end if
    back = heroBack()
    m.heroPendingUri = uri
    back.opacity = 0.0
    back.visible = true
    back.uri = uri
    ' The image may already be cached/ready, in which case
    ' no loadStatus event will fire - check directly too.
    if back.loadStatus = "ready" or back.loadStatus = "failed" then startHeroFade()
end sub

function heroFront() as object
    if m.heroFrontIsA then return m.heroBackdrop
    return m.heroBack
end function

function heroBack() as object
    if m.heroFrontIsA then return m.heroBack
    return m.heroBackdrop
end function

sub onHeroLoadStatus()
    if m.heroFading or m.heroPendingUri = "" then return
    back = heroBack()
    if back.loadStatus = "ready" or back.loadStatus = "failed" then startHeroFade()
end sub

sub startHeroFade()
    if m.heroPendingUri = "" then return
    m.heroFading = true
    if m.heroFrontIsA then
        m.heroFadeA.control = "start"
    else
        m.heroFadeB.control = "start"
    end if
end sub

sub onHeroFadeState()
    if m.heroFadeA.state = "stopped" or m.heroFadeB.state = "stopped" then
        if m.heroFading then finalizeHeroFade()
    end if
end sub

' Complete the swap NOW (animation end, or a newer settle
' interrupting mid-fade): the back poster becomes the
' front at full opacity; the old front hides and resets
' to opacity 1 so it can serve as the next back (its
' opacity is zeroed when its next load starts).
sub finalizeHeroFade()
    ' Clear the flag FIRST: stopping an animation fires
    ' its state observer synchronously, and the re-entrant
    ' call must find nothing left to finalize.
    m.heroFading = false
    back = heroBack()
    front = heroFront()
    m.heroFadeA.control = "stop"
    m.heroFadeB.control = "stop"
    back.opacity = 1.0
    back.visible = true
    front.visible = false
    front.opacity = 1.0
    m.heroFrontUri = m.heroPendingUri
    m.heroPendingUri = ""
    m.heroFrontIsA = not m.heroFrontIsA
end sub

' --- trailer previews (build 00025) -----------------------------------------
' After 5 seconds of SETTLED hover on a title, the hero
' text fades out and the title's trailer plays in the
' hero rectangle, muted. The source is the service's own
' trailer_url from the MOVIE links payload (see
' Parser.ExtractTrailerUrl and BUILD_00025_NOTES.md for
' the source research: TMDB's /videos are YouTube keys
' with no lawful Roku-playable stream, so they were
' rejected). Lifecycle is strict: the preview stops and
' the text snaps back on ANY key press, any focus move,
' the screen being hidden, or the trailer ending -
' and the node is never focused, so it can never eat a
' key or make a sound (mute is set before play).

sub noteHeroSettled(item as object)
    ' The hover clock starts at the settle; the trailer
    ' URL is resolved now (cache or one links fetch) so
    ' the due tick never waits on the network.
    m.heroSettledMs = m.heroClock.TotalMilliseconds()
    m.trailerForId = item.videoId
    if not TrailerPreviewsEnabled() then
        m.trailerState = "idle"
        return
    end if
    if item.isLive or item.isSeries then
        ' Honest scope: trailer_url rides the MOVIE links
        ' reply. Series links are per-episode and the wall
        ' holds no episode context; live rows are channels.
        ' Neither arms a preview.
        m.trailerState = "idle"
        return
    end if
    key = item.videoId.ToStr()
    if m.trailerCache.DoesExist(key) then
        if m.trailerCache[key] <> "" then
            m.trailerState = "armed"
        else
            m.trailerState = "idle"
        end if
        return
    end if
    m.trailerState = "fetching"
    runTrailerFetch(item.videoId)
end sub

sub runTrailerFetch(id as integer)
    m.trailerFetchId = id
    req = ApiMovieLinks(id, m.token)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", "onTrailerLinksResult")
    if m.trailerTask <> invalid then m.top.RemoveChild(m.trailerTask)
    m.top.AppendChild(task)
    task.control = "RUN"
    m.trailerTask = task
end sub

sub onTrailerLinksResult()
    task = m.trailerTask
    if task = invalid or task.status = "running" then return
    m.trailerTask = invalid
    m.top.RemoveChild(task)
    url = ""
    if task.status = "done" then
        data = ParseJsonBody(task.responseBody)
        if data <> invalid and EnvelopeError(data) = "" then
            url = ExtractTrailerUrl(UnwrapRecord(data))
        end if
    end if
    ' Cache the verdict either way: a title with no
    ' trailer (or a failed fetch) is not re-asked on
    ' every hover.
    m.trailerCache[m.trailerFetchId.ToStr()] = url
    if m.trailerForId = m.trailerFetchId and m.trailerState = "fetching" then
        if url <> "" then
            m.trailerState = "armed"
        else
            m.trailerState = "idle"
        end if
    end if
end sub

sub onTrailerTick()
    if m.trailerState <> "armed" then return
    if not TrailerPreviewsEnabled() then return
    ' Never start under the drawer or a dialog: those own
    ' the focus while they are up.
    if not m.top.HasFocus() then return
    if m.heroItem = invalid or m.heroItem.videoId <> m.trailerForId then return
    if TrailerDue(m.heroSettledMs, m.heroClock.TotalMilliseconds()) then startTrailer()
end sub

sub startTrailer()
    url = ""
    key = m.trailerForId.ToStr()
    if m.trailerCache.DoesExist(key) then url = m.trailerCache[key]
    if url = "" then
        m.trailerState = "idle"
        return
    end if
    content = CreateObject("roSGNode", "ContentNode")
    content.url = url
    content.StreamFormat = StreamFormat(url)
    content.title = m.heroItem.title
    content.HttpHeaders = { "User-Agent": ApiUserAgent() }
    ' No SubtitleTracks on purpose: the app skips
    ' subtitles for trailer playback, and a preview is
    ' ambiance, not the feature.
    m.trailerVideo.content = content
    m.trailerVideo.mute = true
    m.trailerVideo.visible = true
    m.trailerVideo.control = "play"
    m.heroTextOut.control = "start"
    m.trailerState = "playing"
end sub

sub stopTrailer()
    if m.trailerState = "playing" then
        m.trailerVideo.control = "stop"
        m.trailerVideo.visible = false
        ' The text comes back INSTANTLY (the owner's
        ' brief): stop any fade still running and snap
        ' the group back to full opacity.
        m.heroTextOut.control = "stop"
        m.heroText.opacity = 1.0
    end if
    m.trailerState = "idle"
end sub

sub onTrailerVideoState()
    st = m.trailerVideo.state
    if st = "finished" or st = "error" then stopTrailer()
end sub

' --- keys ------------------------------------------------------------------
' "options" (*) is deliberately NOT handled here: it bubbles
' to the scene, which opens quick search (production build
' 00017). Left at the wall's left edge opens the side menu.
'
' Held directions (TIMER-DRIVEN - see lib/Scroll.brs for
' why the 00018 repeat-event model was wrong on hardware;
' hold-delay model build 00022): press=true takes the
' first step and starts the glide Timer; ticks step only
' after the key has been held past the hold delay, then
' at the fixed step pace; press=false stops the Timer.
' A tap is exactly one step by construction. Repeat press
' events, if any arrive, are recognised by the machine
' and ignored - they can never double-step.

' Kill any running glide (release handled separately in
' onKeyEvent; this is for cancels: dialogs, navigation,
' the screen being hidden).
sub stopScroll()
    ScrollCancel(m.scroll)
    if m.scrollTimer <> invalid then m.scrollTimer.control = "stop"
end sub

sub onScrollVisibility()
    if not m.top.visible then
        stopScroll()
        stopTrailer()
    end if
end sub

sub onScrollTick()
    dir = ScrollTick(m.scroll, ScrollTimerMs())
    if dir = "" then return
    stepOnce(dir)
end sub

' Exactly one cell of movement in a direction - the unit
' the press takes immediately and the Timer repeats.
sub stepOnce(dir as string)
    if dir = "left" then
        if m.focusCol > 0 then moveFocus(0, -1)
    else if dir = "right" then
        moveFocus(0, 1)
    else if dir = "up" then
        moveFocus(-1, 0)
    else if dir = "down" then
        moveFocus(1, 0)
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then
        ' The release of the held direction stops the glide
        ' (within one tick - the Timer is stopped outright).
        if ScrollPressEnd(m.scroll, key) then m.scrollTimer.control = "stop"
        return false
    end if
    ' Any press ends a trailer preview (build 00025): the
    ' hero text snaps back before the key does its work.
    stopTrailer()
    if key = "left" or key = "right" or key = "up" or key = "down" then
        if ScrollPressStart(m.scroll, key) = "step" then
            ' A FRESH press (or a direction switch): the only
            ' place the left-edge menu may open - a hold that
            ' glides to the edge, and every Timer tick, stop
            ' at the edge instead of yanking the drawer open.
            if key = "left" and m.focusCol = 0 then
                stopScroll()
                scene = m.top.getScene()
                if scene <> invalid then scene.callFunc("openSideMenu")
                return true
            end if
            stepOnce(key)
            m.scrollTimer.control = "start"
        end if
        ' "none" = a repeat press event mid-hold: swallowed;
        ' the Timer is already stepping at the fixed cadence.
        return true
    end if
    if key = "OK" then
        stopScroll()
        if m.loadFailed then
            loadHome()
        else
            selectFocused()
        end if
        return true
    end if
    return false
end function
