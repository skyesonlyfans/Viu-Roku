' GridScreen - one hand-built poster/text grid, three jobs,
' chosen by params.mode:
'   "search"    - results for a query (the query arrives with
'                 the params or via runSearch(); this screen
'                 owns NO dialog and NO button - see below)
'   "lists"     - My Lists: the user's named lists as text
'                 cells, plus a "+ New List" cell
'   "listitems" - one list's titles (poster cells), headed by
'                 Rename/Delete action cells
' Video picks open Details. (Live TV moved to the dedicated
' cable-style guide screen, LiveGuideScreen, in build 00019.)
'
' Like HomeScreen, the grid is plain PosterCell/TextCell nodes
' created by this screen with a manual focus frame - no
' MarkupGrid and no item components (see HomeScreen.brs for
' the hardware history behind that choice). One page is
' 5 x 2 cells; focus crossing a page edge rebuilds the window.
'
' Production build 00017 - the focus-theft fix by SHAPE: the
' old top menus and the search screen's New Search Button were
' real focusable nodes living on the same screens as the
' posters, and on hardware OK presses meant for a poster kept
' landing on them (the Search keyboard popping over results).
' This screen now contains NO Button node at all: focus can
' only ever be the grid itself, OK can only ever reach
' selectFocused(), search is launched from the side menu or
' the * key (both scene-owned), and Categories is replaced by
' My Lists. The "tags"/"taglist" modes are gone.

sub init()
    m.token = SessionLoad().token
    m.title = m.top.FindNode("gridTitle")
    m.status = m.top.FindNode("gridStatus")
    m.gridGroup = m.top.FindNode("gridGroup")
    m.mode = ""
    ' Manual grid state. The same spacing rhythm as Home
    ' (build 00025 sizes: 188px horizontal pitch, 12px
    ' gutters, 176x220 tiles) so every wall breathes alike.
    ' Build 00028: poster cells are pure poster now (no
    ' backing, no under-title - the Details page names the
    ' title); the footprint and pitches are unchanged.
    m.COLS = 6
    m.PAGE = 12
    m.PITCH_X = 188
    m.PITCH_Y = 238
    m.items = []
    m.focusIdx = 0
    m.pageStart = 0
    m.inner = invalid
    m.frame = invalid
    ' Timer-driven held scrolling (lib/Scroll.brs, build
    ' 00021), as Home: machine owns press/hold/release,
    ' this screen owns the glide Timer.
    m.scroll = ScrollNewState()
    m.scrollTimer = m.top.FindNode("scrollTimer")
    m.scrollTimer.ObserveField("fire", "onScrollTick")
    m.top.ObserveField("visible", "onScrollVisibility")
    m.top.ObserveField("focusedChild", "onFocusChanged")
end sub

' Grid title fit (build 00027, lib/TextFit.brs): list
' names are capped at 60 chars by lib/Lists.brs, but a
' 60-char name (or a long "Results for: " heading) can
' still overflow the 900px Large title box under the
' estimator, so the title steps Large -> Medium when
' the estimate overflows. Every title write goes here.
sub setGridTitle(text as string)
    m.title.text = text
    if TextFitGridTitlePx(text) = TextFitMediumPx() then
        m.title.font = "font:MediumBoldSystemFont"
    else
        m.title.font = "font:LargeBoldSystemFont"
    end if
end sub

function setParams(params as object) as void
    ' CI-scan reads (V8): params arrive natively, and these
    ' getters find the keys in any case flavour (Parser
    ' LookupCI) - same receive-side defense as DetailsScreen.
    m.mode = GetStrCI(params, "mode")
    if m.mode = "search" then
        q = GetStrCI(params, "query")
        if q <> "" then
            runSearch(q)
        else
            setGridTitle("Search")
            m.status.text = "Press * to search."
            setItems([], "")
        end if
    else if m.mode = "lists" then
        setGridTitle("My Lists")
        loadListsView()
    else if m.mode = "listitems" then
        m.listName = GetStrCI(params, "listName")
        setGridTitle(m.listName)
        loadListItems()
    end if
end function

' Public: the scene's quick search (* key / side menu) runs a
' query into this grid when one is already on top, instead of
' stacking a second grid screen.
function runSearch(query as string) as void
    m.mode = "search"
    setGridTitle("Results for: " + query)
    m.status.text = "Searching..."
    runRequest(ApiSearch(query, m.token), "onVideosResult")
end function

sub onFocusChanged()
    if m.top.HasFocus() then
        ' Refresh-on-return for the list views: a toggle made
        ' on Details, or a rename/delete, must show when we
        ' come back here. Local data only - this is cheap.
        if m.mode = "lists" then
            loadListsView()
        else if m.mode = "listitems" then
            loadListItems()
        end if
        m.top.SetFocus(true)
    end if
end sub

' The task MUST be a child of this screen before control="RUN":
' an unattached Task node's thread never starts (the V5 hardware
' failure - see V5_NOTES). Accumulation policy: at most one task
' per slot is ever in the graph - runRequest detaches the slot's
' previous task, and handlers detach the task they process
' (consume-once), so overlapping searches never pile up.
sub runRequest(req as object, handler as string)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", handler)
    if m.gridTask <> invalid then m.top.RemoveChild(m.gridTask)
    m.top.AppendChild(task)
    task.control = "RUN"
    m.gridTask = task
end sub

sub sessionExpired(msg as string)
    SessionClear()
    scene = m.top.getScene()
    if scene <> invalid then
        scene.callFunc("showError", msg)
        scene.callFunc("resetTo", "login")
    end if
end sub

' --- manual grid -----------------------------------------------------------

sub setItems(items as object, emptyMsg as string)
    m.items = items
    m.focusIdx = 0
    m.pageStart = 0
    if items.Count() = 0 then
        m.status.text = emptyMsg
    else if m.mode <> "lists" and m.mode <> "listitems" then
        m.status.text = ""
    end if
    renderGrid()
end sub

' Rebuild the visible page of cells. Called on data load and on
' page changes - never on a plain focus move.
sub renderGrid()
    if m.inner <> invalid then m.gridGroup.RemoveChild(m.inner)
    inner = CreateObject("roSGNode", "Group")
    m.gridGroup.AppendChild(inner)
    m.inner = inner
    m.frame = invalid
    if m.items.Count() = 0 then return
    frame = buildFocusFrame()
    inner.AppendChild(frame)
    m.frame = frame
    last = m.pageStart + m.PAGE - 1
    if last > m.items.Count() - 1 then last = m.items.Count() - 1
    for i = m.pageStart to last
        item = m.items[i]
        local = i - m.pageStart
        x = (local mod m.COLS) * m.PITCH_X
        y = (local \ m.COLS) * m.PITCH_Y
        if isTextCell(item) then
            cell = CreateObject("roSGNode", "TextCell")
            cell.translation = [x, y]
            inner.AppendChild(cell)
            cell.titleText = item.title
        else
            cell = CreateObject("roSGNode", "PosterCell")
            cell.translation = [x, y]
            inner.AppendChild(cell)
            cell.posterUrl = item.cover
            if item.DoesExist("resumePos") then cell.progress = ResumeFraction(item.resumePos, item.resumeDur)
        end if
    end for
    ' Focus frame last (z-order): re-append after the cells.
    ' The frame is four thin EDGE rectangles (buildFocusFrame),
    ' so painting it on top can never cover a poster - the
    ' build-00016 solid-fill frame did exactly that.
    inner.RemoveChild(frame)
    inner.AppendChild(frame)
    positionFrame()
end sub

function isTextCell(item as object) as boolean
    if m.mode = "lists" then return true
    if m.mode = "listitems" and GetStrCI(item, "kind") = "action" then return true
    return false
end function

' The focus indicator is a FRAME of thin edge rectangles
' (production build 00017), never a filled rectangle - see
' HomeScreen.buildFocusFrame for the hardware history and
' the polish-00018 glow/scale finish (identical here).
function buildFocusFrame() as object
    g = CreateObject("roSGNode", "Group")
    ' Identical geometry to HomeScreen's frame (176x220
    ' tile, 186x230 frame, deep-red accent - build 00025).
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
    if m.frame = invalid or m.items.Count() = 0 then return
    local = m.focusIdx - m.pageStart
    x = (local mod m.COLS) * m.PITCH_X - 5
    y = (local \ m.COLS) * m.PITCH_Y - 5
    m.frame.translation = [x, y]
end sub

sub moveFocus(delta as integer)
    if m.items.Count() = 0 then return
    ni = m.focusIdx + delta
    if ni < 0 then ni = 0
    if ni > m.items.Count() - 1 then ni = m.items.Count() - 1
    m.focusIdx = ni
    newStart = (ni \ m.PAGE) * m.PAGE
    if newStart <> m.pageStart then
        m.pageStart = newStart
        renderGrid()
    else
        positionFrame()
    end if
end sub

sub selectFocused()
    if m.focusIdx < 0 or m.focusIdx >= m.items.Count() then return
    item = m.items[m.focusIdx]
    if m.mode = "lists" then
        kind = GetStrCI(item, "kind")
        if kind = "list" then
            params = { "mode": "listitems", "listName": GetStrCI(item, "listName") }
            m.top.getScene().callFunc("navigate", "grid", params)
        else if kind = "newlist" then
            openNameDialog("create", "")
        end if
        return
    end if
    if m.mode = "listitems" then
        kind = GetStrCI(item, "kind")
        if kind = "action" then
            act = GetStrCI(item, "action")
            if act = "rename" then
                openNameDialog("rename", m.listName)
            else if act = "delete" then
                openDeleteConfirm()
            end if
            return
        end if
        ' kind = "title" falls through to the Details open below.
    end if
    ' Same rule as Home: visible feedback before navigation,
    ' so an OK press always changes something on screen. (The
    ' V8 "(id N)" suffix in this status was retired in 00019 -
    ' the native hand-off has been proven since 00015.)
    m.status.text = "Opening " + item.title + "..."
    ' Every key in the params literal below is QUOTED, and
    ' the AA is handed to the scene NATIVELY, never FormatJson'd
    ' (V8: builds 00012/00013 lost the id inside the
    ' serialization round trip on hardware - V8_NOTES).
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
    ' An EPISODE entry (from a list, polish build 00018)
    ' carries its series title for the Details header and
    ' the open-target: Details loads the series, then
    ' goes straight to that episode.
    if GetStrCI(item, "kind") = "episode" then
        params["title"] = GetStrCI(item, "seriesTitle")
        params["openSeason"] = GetIntCI(item, "season")
        params["openEpisode"] = GetIntCI(item, "episode")
    end if
    m.top.getScene().callFunc("navigate", "details", params)
end sub

' --- My Lists -----------------------------------------------------------------

sub loadListsView()
    lists = ListsLoad()
    items = []
    for each l in lists
        items.Push({
            "kind": "list",
            "listName": l.name,
            "title": l.name + " (" + l.items.Count().ToStr() + ")"
        })
    end for
    items.Push({ "kind": "newlist", "title": "+ New List" })
    m.status.text = "Pick a list to browse it, or create a new one."
    setItems(items, "")
end sub

sub loadListItems()
    lists = ListsLoad()
    idx = ListsFindIndex(lists, m.listName)
    if idx < 0 then
        m.status.text = "That list no longer exists."
        setItems([], "")
        return
    end if
    stored = lists[idx].items
    items = []
    items.Push({ "kind": "action", "action": "rename", "title": "Rename List" })
    items.Push({ "kind": "action", "action": "delete", "title": "Delete List" })
    for each e in stored
        items.Push(copyEntry(e))
    end for
    if stored.Count() = 0 then
        m.status.text = "This list is empty - add titles from a title's Details page (Add to List)."
    else
        m.status.text = stored.Count().ToStr() + " titles"
    end if
    setItems(items, "")
end sub

' A display copy of a stored entry, tagged as a title cell.
' (Copied so the "kind" marker can never leak into storage.)
' Episode entries (polish build 00018) keep their "episode"
' kind - selectFocused routes them to the episode open.
function copyEntry(e as object) as object
    c = {}
    for each k in e
        c[k] = e[k]
    end for
    if GetStrCI(c, "kind") <> "episode" then c["kind"] = "title"
    return c
end function

' --- list naming dialog (create / rename) -------------------------------------

sub openNameDialog(action as string, current as string)
    dlg = CreateObject("roSGNode", "KeyboardDialog")
    if action = "rename" then
        dlg.title = "Rename list"
    else
        dlg.title = "Name your list"
    end if
    dlg.text = current
    dlg.buttons = ["Save", "Cancel"]
    dlg.ObserveField("buttonSelected", "onListNameDone")
    dlg.ObserveField("wasClosed", "onListNameClosed")
    m.nameDlgAction = action
    scene = m.top.getScene()
    if scene <> invalid then scene.dialog = dlg
    m.nameDlg = dlg
end sub

sub onListNameDone()
    dlg = m.nameDlg
    if dlg = invalid then return
    idx = dlg.buttonSelected
    name = StrTrim(dlg.text)
    ' Invalidate BEFORE Close (the established dialog pattern):
    ' wasClosed re-enters onListNameClosed and acting must
    ' happen exactly once, here.
    m.nameDlg = invalid
    dlg.Close = true
    if idx = 0 then
        lists = ListsLoad()
        if m.nameDlgAction = "rename" then
            r = ListsRename(lists, m.listName, name)
            if r.ok then
                ListsSave(lists)
                m.listName = name
                setGridTitle(name)
                loadListItems()
            end if
            m.status.text = r.msg
        else
            r = ListsCreate(lists, name)
            if r.ok then
                ListsSave(lists)
                loadListsView()
            end if
            m.status.text = r.msg
        end if
    end if
    m.top.SetFocus(true)
end sub

sub onListNameClosed()
    if m.nameDlg <> invalid then
        m.nameDlg = invalid
        m.top.SetFocus(true)
    end if
end sub

' --- delete list confirmation ---------------------------------------------------

sub openDeleteConfirm()
    lists = ListsLoad()
    idx = ListsFindIndex(lists, m.listName)
    count = 0
    if idx >= 0 then count = lists[idx].items.Count()
    dlg = CreateObject("roSGNode", "StandardMessageDialog")
    dlg.title = "Delete list"
    dlg.message = ["Delete '" + m.listName + "' and its " + count.ToStr() + " saved titles?"]
    dlg.buttons = ["Delete", "Cancel"]
    dlg.ObserveField("buttonSelected", "onDeleteChosen")
    dlg.ObserveField("wasClosed", "onDeleteClosed")
    scene = m.top.getScene()
    if scene <> invalid then scene.dialog = dlg
    m.deleteDlg = dlg
end sub

sub onDeleteChosen()
    dlg = m.deleteDlg
    if dlg = invalid then return
    idx = dlg.buttonSelected
    m.deleteDlg = invalid
    dlg.Close = true
    if idx = 0 then
        lists = ListsLoad()
        if ListsDelete(lists, m.listName) then ListsSave(lists)
        ' Back to the My Lists view underneath (it refreshes
        ' itself on focus). This screen is popped by the scene.
        scene = m.top.getScene()
        if scene <> invalid then scene.callFunc("goBack")
        return
    end if
    m.top.SetFocus(true)
end sub

sub onDeleteClosed()
    if m.deleteDlg <> invalid then
        m.deleteDlg = invalid
        m.top.SetFocus(true)
    end if
end sub

' --- search results -------------------------------------------------------------

sub onVideosResult()
    ' Consume-once: slot cleared + task detached before
    ' processing (see runRequest). This handler now serves the
    ' search flow only - the old taglist paging consumer is
    ' gone with the Categories modes.
    task = m.gridTask
    if task = invalid or task.status = "running" then return
    m.gridTask = invalid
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
        m.status.text = "The service sent an unreadable reply."
        return
    end if
    err = EnvelopeError(data)
    if err <> "" then
        ' Envelope 3/4 means the token is dead - the app
        ' force-clears the session on those codes in every
        ' flow, search included (apk/V6_SEARCH.md). Any other
        ' envelope message is shown as-is, not hidden behind
        ' a generic "nothing found".
        code = GetIntCI(data, "error")
        if code = 3 or code = 4 then
            sessionExpired(err)
        else
            m.status.text = err
        end if
        return
    end if
    setItems(VideosToAAs(UnwrapList(data)), "Nothing matched that search. Press * to try another.")
end sub

' --- keys -----------------------------------------------------------------------
' "options" (*) is deliberately NOT handled here: it bubbles
' to the scene, which opens quick search (production build
' 00017). Left at the grid's left edge opens the side menu.
' Held directions are TIMER-DRIVEN via lib/Scroll.brs,
' exactly as on Home: the press steps once and starts the
' glide Timer, ticks step only once the hold delay has
' passed (build 00022 - a tap is exactly one step), then
' at the fixed pace; the release stops it. (The 00018
' gap-inference model never saw repeat events on the
' owner's hardware.)

' Kill any running glide (cancels: dialogs, mode switches,
' the screen being hidden).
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

' Exactly one cell of movement in a direction.
sub stepOnce(dir as string)
    if dir = "left" then
        if m.items.Count() > 0 and (m.focusIdx mod m.COLS) <> 0 then moveFocus(-1)
    else if dir = "right" then
        moveFocus(1)
    else if dir = "up" then
        moveFocus(-m.COLS)
    else if dir = "down" then
        moveFocus(m.COLS)
    end if
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then
        if ScrollPressEnd(m.scroll, key) then m.scrollTimer.control = "stop"
        return false
    end if
    if key = "left" or key = "right" or key = "up" or key = "down" then
        if ScrollPressStart(m.scroll, key) = "step" then
            ' Fresh press only: the left-edge menu. A hold
            ' that glides to the edge (and every tick) stops
            ' there instead of opening the drawer.
            if key = "left" and (m.items.Count() = 0 or (m.focusIdx mod m.COLS) = 0) then
                stopScroll()
                scene = m.top.getScene()
                if scene <> invalid then scene.callFunc("openSideMenu")
                return true
            end if
            stepOnce(key)
            m.scrollTimer.control = "start"
        end if
        return true
    end if
    if key = "OK" then
        stopScroll()
        selectFocused()
        return true
    end if
    return false
end function
