' MainScene - owns the screen stack and global dialogs.
' Screens navigate by calling scene.callFunc("navigate", name, params)
' and scene.callFunc("playVideo", spec), where params/spec are
' plain roAssociativeArrays passed NATIVELY (V8). They are NOT
' serialized: builds 00012 and 00013 both lost the title id in
' the FormatJson -> ParseJson round trip on device (00012:
' detail/0; 00013: every title hit the fail-loud "missing id"
' screen even with quoted sender keys and a case-insensitive
' receiver parse), while every host test passed. An AA handed
' through callFunc on the render thread keeps its native values
' - an Integer id arrives as that Integer - so the whole
' serialization hop, and every case/typing question inside it,
' no longer exists. Back handling: each screen consumes Back
' while it can act on it; an unconsumed Back reaches the scene,
' which pops the stack, and exits the channel at root.

sub init()
    m.top.backgroundColor = "0x0B1020FF"
    m.host = m.top.FindNode("screenHost")
    m.stack = []
    ' Side menu state (production build 00017): the drawer is
    ' scene-owned so every content screen reaches the same menu
    ' the same way - Left at the content's left edge calls
    ' openSideMenu(), and while it is open this scene owns the
    ' keys (the drawer holds focus, screens see nothing).
    ' Polish build 00018 adds "Tips and Help" at the bottom of
    ' the menu and the collapsed icon rail (updateRail).
    m.sideMenu = m.top.FindNode("sideMenu")
    m.iconRail = m.top.FindNode("iconRail")
    ' Drawer slide (build 00024): cosmetic glide in/out;
    ' the logical state (m.menuOpen) and focus change
    ' immediately, never waiting on these nodes.
    m.menuSlideIn = m.top.FindNode("menuSlideIn")
    m.menuSlideOut = m.top.FindNode("menuSlideOut")
    m.menuHideTimer = m.top.FindNode("menuHideTimer")
    m.menuHideTimer.ObserveField("fire", "onMenuHideTimer")
    m.menuTargets = ["home", "search", "lists", "live", "account", "tips"]
    m.menuHi = []
    m.menuBar = []
    for i = 0 to m.menuTargets.Count() - 1
        m.menuHi.Push(m.top.FindNode("menuHi" + i.ToStr()))
        m.menuBar.Push(m.top.FindNode("menuBar" + i.ToStr()))
    end for
    m.menuIdx = 0
    m.menuOpen = false
    ' Premium counter state (build 00021): the raw AccountInfo
    ' premium fields, cached with the fetch time so opening
    ' the drawer refreshes the counter without a network
    ' storm (see refreshPremium). Empty = never fetched.
    m.menuPremium = m.top.FindNode("menuPremium")
    m.premiumStatus = ""
    m.premiumExpires = ""
    m.premiumFetchedMs = -1
    m.premiumClock = CreateObject("roTimespan")
    paintPremium()
    ' Boot: verify the service answers (any service notice it
    ' returns is shown once), then restore the session.
    runServiceCheck()
    if SessionHasToken() then
        navigate("home", invalid)
    else
        navigate("login", invalid)
    end if
    ' Performance beacon (build 00024, research-desk item):
    ' AppLaunchComplete is mandatory for Roku certification
    ' and free for a sideloaded channel - it tells the OS
    ' the first screen is up and interactive. Fired once,
    ' here, after the boot navigation lands.
    m.top.signalBeacon("AppLaunchComplete")
end sub

' --- navigation ----------------------------------------------------

function navigate(name as string, params as dynamic) as void
    ' Any navigation closes the side menu first: a destination
    ' chosen from the drawer must not arrive with the drawer
    ' still painted (and holding focus) over it.
    if m.menuOpen then
        m.menuOpen = false
        hideDrawerNow()
    end if
    node = CreateObject("roSGNode", ScreenComponent(name))
    if node = invalid then
        ' NEVER fail silently: this return was the one place in
        ' the selection chain where an OK press could produce
        ' literally nothing on screen (screen component failed
        ' to instantiate on device for any reason). Surface it -
        ' a visible error is a diagnosis, a dead OK is not.
        showError("That screen could not be opened.")
        return
    end if
    ' Attach BEFORE setParams: screens may touch the scene (dialogs)
    ' inside setParams, and getScene() is invalid until attached.
    prev = m.stack.Peek()
    m.host.AppendChild(node)
    m.stack.Push({ name: name, node: node })
    ' R-1 (build 00016): hide the screen underneath - screens
    ' without an opaque background of their own used to show
    ' straight through the newly opened screen.
    if prev <> invalid then prev.node.visible = false
    ' Native AA pass (V8): no FormatJson/ParseJson anywhere in
    ' navigation - see the header comment. The receiver reads
    ' the id through case-insensitive-scan getters (Parser
    ' LookupCI), so the value survives regardless of the AA's
    ' case flavour.
    if type(params) = "roAssociativeArray" then node.callFunc("setParams", params)
    node.SetFocus(true)
    updateRail()
end function

function ScreenComponent(name as string) as string
    map = {
        login: "LoginScreen",
        home: "HomeScreen",
        details: "DetailsScreen",
        grid: "GridScreen",
        live: "LiveGuideScreen",
        account: "AccountScreen",
        player: "PlayerScreen",
        tips: "TipsScreen"
    }
    if map.DoesExist(name) then return map[name]
    return ""
end function

' The icon rail (polish build 00018) is visible exactly when
' the drawer is closed AND a content screen is on top - never
' over Login (nothing to navigate to yet) or the Player (the
' Video node owns the screen).
sub updateRail()
    show = not m.menuOpen
    top = m.stack.Peek()
    if top <> invalid and (top.name = "login" or top.name = "player") then show = false
    if top = invalid then show = false
    m.iconRail.visible = show
end sub

function goBack() as void
    if m.stack.Count() <= 1 then
        m.top.appExit = true
        return
    end if
    top = m.stack.Pop()
    m.host.RemoveChild(top.node)
    prev = m.stack.Peek()
    if prev <> invalid then
        prev.node.visible = true
        prev.node.SetFocus(true)
    end if
    updateRail()
end function

' Replace the whole stack (login/logout transitions).
function resetTo(name as string) as void
    while m.stack.Count() > 0
        entry = m.stack.Pop()
        m.host.RemoveChild(entry.node)
    end while
    navigate(name, invalid)
end function

' --- side menu (production build 00017) ------------------------------
' Netflix-style left drawer replacing the old top-row menus.
' Focus contract: Left at a content screen's left edge opens
' it (the screen calls openSideMenu); Up/Down move; OK picks;
' Right or Back closes it and returns focus to the screen
' underneath. While open, the scene consumes every key, so no
' key can leak through to the content below - the class of bug
' where OK meant for a poster fired a menu/search control
' (builds 00015/00016 hardware) is impossible here by shape:
' the drawer has no Button children at all.

function openSideMenu() as void
    if m.menuOpen then return
    top = m.stack.Peek()
    if top = invalid then return
    ' No menu over Login (nothing to navigate to yet), over the
    ' Player (the Video node owns the session), or while a
    ' dialog is up (the dialog owns the keys).
    if top.name = "login" or top.name = "player" then return
    if m.top.dialog <> invalid then return
    m.menuOpen = true
    m.menuIdx = 0
    paintMenu()
    ' Premium counter (build 00021): repaint from cache at
    ' once, and refresh the account fetch if the cache is
    ' stale - the drawer opening is the refresh trigger.
    paintPremium()
    refreshPremium()
    ' Slide in (build 00024): park the drawer off-edge,
    ' show it, and glide to rest. Focus is set NOW - the
    ' animation never gates input.
    m.menuHideTimer.control = "stop"
    m.menuSlideOut.control = "stop"
    m.sideMenu.translation = [-320, 0]
    m.sideMenu.visible = true
    m.menuSlideIn.control = "start"
    updateRail()
    m.sideMenu.SetFocus(true)
end function

function closeSideMenu() as void
    if not m.menuOpen then return
    m.menuOpen = false
    ' Slide out (build 00024): the logical close is
    ' immediate (keys return to the screen at once); the
    ' group itself hides when the glide lands, via the
    ' hide timer - which re-checks m.menuOpen, so a
    ' reopen inside the window is never hidden under
    ' the viewer.
    m.menuSlideIn.control = "stop"
    m.menuSlideOut.control = "start"
    m.menuHideTimer.control = "stop"
    m.menuHideTimer.control = "start"
    top = m.stack.Peek()
    if top <> invalid then top.node.SetFocus(true)
    updateRail()
end function

' Drawer slide-out landing (build 00024): hide the group
' only if the drawer is still logically closed - a
' reopen inside the slide window sets m.menuOpen and
' stops this timer, and this re-check is the second lock.
sub onMenuHideTimer()
    if m.menuOpen then return
    m.sideMenu.visible = false
    m.sideMenu.translation = [0, 0]
end sub

' Instant drawer hide for the navigation paths (build
' 00024, Eden's hygiene note): symmetry with openSideMenu
' - stop the slide machinery and reset the translation,
' so no animation or timer is left running against a
' hidden group for firmware timing to surprise us with.
sub hideDrawerNow()
    m.menuSlideIn.control = "stop"
    m.menuSlideOut.control = "stop"
    m.menuHideTimer.control = "stop"
    m.sideMenu.visible = false
    m.sideMenu.translation = [0, 0]
end sub

sub paintMenu()
    for i = 0 to m.menuHi.Count() - 1
        m.menuHi[i].visible = (i = m.menuIdx)
        m.menuBar[i].visible = (i = m.menuIdx)
    end for
end sub

' --- Premium counter (build 00021) --------------------------------
' The drawer row under Tips and Help. lib/Premium.brs owns
' the label rules; this scene owns the data: the same
' accountinfo record AccountScreen renders, fetched on a
' scene-owned task (attach-before-RUN, consume-once slot -
' the standing discipline) when the drawer opens and the
' cache is stale. The row is a plain Label: it is NOT in
' menuTargets, the drawer's Up/Down can never land on it,
' and OK can never reach it - no focus theft by shape.

sub paintPremium()
    if m.menuPremium = invalid then return
    m.menuPremium.text = PremiumLabel(m.premiumStatus, m.premiumExpires, premiumNowMin())
end sub

function premiumNowMin() as integer
    dt = CreateObject("roDateTime")
    dt.ToLocalTime()
    return EpgMinutesFromParts(dt.GetYear(), dt.GetMonth(), dt.GetDayOfMonth(), dt.GetHours(), dt.GetMinutes())
end function

' Refresh when the cache is older than five minutes (or
' never fetched, or a fetch is not already in flight).
' Offline/failure keeps the last known values - the label
' degrades to the cached countdown or the honest dash.
sub refreshPremium()
    if m.premiumTask <> invalid then return
    if m.premiumFetchedMs >= 0 and (m.premiumClock.TotalMilliseconds() - m.premiumFetchedMs) < 300000 then return
    token = SessionLoad().token
    if token = "" then return
    req = ApiAccountInfo(token)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", "onPremiumResult")
    m.top.AppendChild(task)
    task.control = "RUN"
    m.premiumTask = task
end sub

sub onPremiumResult()
    task = m.premiumTask
    if task = invalid or task.status = "running" then return
    m.premiumTask = invalid
    m.top.RemoveChild(task)
    if task.status <> "done" then return
    data = ParseJsonBody(task.responseBody)
    if type(data) <> "roAssociativeArray" or EnvelopeError(data) <> "" then return
    ' AccountScreen reads these fields straight off the
    ' parsed body; mirror that, with the unwrapped record
    ' as a fallback if the envelope ever nests them.
    m.premiumStatus = GetStrCI(data, "Your_Premium_Status")
    m.premiumExpires = GetStrCI(data, "Premium_Expires_on")
    if m.premiumStatus = "" and m.premiumExpires = "" then
        rec = UnwrapRecord(data)
        if type(rec) = "roAssociativeArray" then
            m.premiumStatus = GetStrCI(rec, "Your_Premium_Status")
            m.premiumExpires = GetStrCI(rec, "Premium_Expires_on")
        end if
    end if
    m.premiumFetchedMs = m.premiumClock.TotalMilliseconds()
    paintPremium()
end sub

sub menuActivate()
    target = m.menuTargets[m.menuIdx]
    top = m.stack.Peek()
    topName = ""
    if top <> invalid then topName = top.name
    if target = "search" then
        ' Search starts from the quick-search dialog (the same
        ' flow the * key opens); its submit navigates to the
        ' results grid.
        m.menuOpen = false
        hideDrawerNow()
        updateRail()
        openQuickSearch()
        return
    end if
    if target = "home" then
        if topName = "home" then
            closeSideMenu()
        else
            resetTo("home")
        end if
        return
    end if
    if target = "tips" and topName = "tips" then
        closeSideMenu()
        return
    end if
    if target = "live" and topName = "live" then
        closeSideMenu()
        return
    end if
    ' Section destinations sit on top of Home, so Back from a
    ' section returns Home: if Home is not directly underneath,
    ' rebuild the stack as Home -> section.
    if target = "lists" then
        dest = "grid"
        params = { "mode": "lists" }
    else if target = "live" then
        dest = "live"
        params = invalid
    else if target = "tips" then
        dest = "tips"
        params = invalid
    else
        dest = "account"
        params = invalid
    end if
    if topName = "account" and dest = "account" then
        closeSideMenu()
        return
    end if
    if topName = "grid" and dest = "grid" then
        ' A grid screen is already on top (search results, the
        ' other section, a list): switch its mode in place
        ' rather than stacking a second grid over it.
        m.menuOpen = false
        hideDrawerNow()
        updateRail()
        top.node.callFunc("setParams", params)
        top.node.SetFocus(true)
        return
    end if
    if topName <> "home" then resetTo("home")
    navigate(dest, params)
end sub

' --- quick search (production build 00017) ---------------------------
' The * key (options) opens this dialog from anywhere except
' Login and the Player: screens deliberately do NOT consume
' "options" anymore, so the key bubbles up the focus chain to
' this scene. Submitting runs the search into the results
' grid - reusing the grid already on top when there is one.

function openQuickSearch() as void
    top = m.stack.Peek()
    if top = invalid then return
    if top.name = "login" or top.name = "player" then return
    if m.top.dialog <> invalid then return
    dlg = CreateObject("roSGNode", "KeyboardDialog")
    dlg.title = "Search Viu"
    dlg.text = ""
    dlg.buttons = ["Search", "Cancel"]
    dlg.ObserveField("buttonSelected", "onQuickSearchDone")
    dlg.ObserveField("wasClosed", "onQuickSearchClosed")
    m.top.dialog = dlg
    m.quickDlg = dlg
end function

sub onQuickSearchDone()
    dlg = m.quickDlg
    if dlg = invalid then return
    idx = dlg.buttonSelected
    query = StrTrim(dlg.text)
    ' Invalidate BEFORE Close (the established dialog pattern):
    ' wasClosed re-enters onQuickSearchClosed, and acting must
    ' happen exactly once, here.
    m.quickDlg = invalid
    dlg.Close = true
    ' The app treats the literal query "nil" as empty and makes
    ' no call (apk/V6_SEARCH.md) - match it here too.
    if query = "nil" then query = ""
    if idx = 0 and query <> "" then
        doQuickSearch(query)
    else
        top = m.stack.Peek()
        if top <> invalid then top.node.SetFocus(true)
    end if
end sub

sub onQuickSearchClosed()
    ' Back/Cancel out of the dialog: hand focus back to the
    ' current screen. After a submit, onQuickSearchDone has
    ' already invalidated m.quickDlg and this is a no-op.
    if m.quickDlg <> invalid then
        m.quickDlg = invalid
        top = m.stack.Peek()
        if top <> invalid then top.node.SetFocus(true)
    end if
end sub

sub doQuickSearch(query as string)
    top = m.stack.Peek()
    if top <> invalid and top.name = "grid" then
        ' A results/lists grid is already on top: run the
        ' search into it instead of stacking a second grid.
        top.node.callFunc("runSearch", query)
        top.node.SetFocus(true)
    else
        navigate("grid", { "mode": "search", "query": query })
    end if
end sub

' --- playback --------------------------------------------------------

function playVideo(spec as object) as void
    navigate("player", spec)
end function

' --- helpers ---------------------------------------------------------

function showError(message as string) as void
    dlg = CreateObject("roSGNode", "StandardMessageDialog")
    dlg.title = "Viu"
    dlg.message = [message]
    dlg.buttons = ["OK"]
    dlg.ObserveField("buttonSelected", "onErrorDialogButton")
    dlg.ObserveField("wasClosed", "onErrorDialogClosed")
    m.top.dialog = dlg
end function

sub onErrorDialogButton()
    ' A button press does not close a StandardMessageDialog by
    ' itself - close it here. wasClosed then fires and only
    ' restores focus (below).
    if m.top.dialog <> invalid then m.top.dialog.Close = true
end sub

sub onErrorDialogClosed()
    ' Focus restore ONLY. wasClosed fires for whichever dialog
    ' just closed - including one that was REPLACED when a
    ' second showError assigned a newer dialog: setting Close
    ' on m.top.dialog here would instantly dismiss that newer
    ' dialog before it was ever read.
    top = m.stack.Peek()
    if top <> invalid then top.node.SetFocus(true)
end sub

function handleDeepLink(args as dynamic) as void
    ' Launch args carry contentId / mediaType at the top level.
    if type(args) = "roAssociativeArray" and SessionHasToken() then
        cid = GetStrCI(args, "contentId")
        if cid <> "" and Val(cid) > 0 then
            navigate("details", { "videoId": Val(cid), "title": "" })
        end if
    end if
end function

' --- service check & logout (scene-owned tasks) ---------------------
' These tasks are children of the scene, not of any screen, so a
' screen transition (login/logout reset) can never kill them.

sub runServiceCheck()
    req = ApiCheckService()
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", "onServiceCheckResult")
    m.top.AppendChild(task)
    task.control = "RUN"
    m.serviceTask = task
end sub

sub onServiceCheckResult()
    task = m.serviceTask
    if task = invalid or task.status = "running" then return
    m.top.RemoveChild(task)
    m.serviceTask = invalid
    if task.status <> "done" then return
    data = ParseJsonBody(task.responseBody)
    if type(data) = "roAssociativeArray" then
        notice = GetStrCI(data, "message1")
        if notice <> "" then showError(notice)
    end if
end sub

function performLogout(token as string) as void
    req = ApiLogout(token)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", "onLogoutDone")
    m.top.AppendChild(task)
    task.control = "RUN"
    m.logoutTask = task
end function

sub onLogoutDone()
    task = m.logoutTask
    if task = invalid or task.status = "running" then return
    m.top.RemoveChild(task)
    m.logoutTask = invalid
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if m.menuOpen then
        ' The drawer owns the keys while open: nothing falls
        ' through to the screen underneath.
        if key = "up" then
            if m.menuIdx > 0 then m.menuIdx -= 1
            paintMenu()
        else if key = "down" then
            if m.menuIdx < m.menuTargets.Count() - 1 then m.menuIdx += 1
            paintMenu()
        else if key = "OK" then
            menuActivate()
        else if key = "right" or key = "back" or key = "left" then
            closeSideMenu()
        end if
        return true
    end if
    if key = "options" then
        ' * = quick search (production build 00017). Screens no
        ' longer consume "options", so it bubbles here; the
        ' guards inside openQuickSearch skip Login/Player and
        ' any moment a dialog already owns the keys.
        if m.top.dialog <> invalid then return false
        openQuickSearch()
        return true
    end if
    if key = "back" then
        if m.top.dialog <> invalid then return false
        goBack()
        return true
    end if
    return false
end function
