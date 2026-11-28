' AccountScreen - shows the account the API reports for this
' session (accountinfo) and signs out: the service is told
' (logout/{token}), the local token is wiped, and the scene resets
' to Login. Email stays stored so re-login is one less typing job;
' the password is never stored anywhere.

sub init()
    m.token = SessionLoad().token
    m.body = m.top.FindNode("acctBody")
    m.signOutBtn = m.top.FindNode("signOutBtn")
    m.signOutBtn.ObserveField("buttonSelected", "onSignOut")
    m.top.ObserveField("focusedChild", "onFocusChanged")
    loadAccount()
end sub

function setParams(params as object) as void
end function

sub onFocusChanged()
    if m.top.HasFocus() then m.signOutBtn.SetFocus(true)
end sub

sub loadAccount()
    runRequest(ApiAccountInfo(m.token), "onAccountResult")
end sub

' The task MUST be a child of this screen before control="RUN":
' an unattached Task node's thread never starts (the V5 hardware
' failure - see V5_NOTES). Accumulation policy: at most one task
' per slot is ever in the graph - runRequest detaches the slot's
' previous task, and the handler detaches the task it processes
' (consume-once).
sub runRequest(req as object, handler as string)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", handler)
    if m.acctTask <> invalid then m.top.RemoveChild(m.acctTask)
    m.top.AppendChild(task)
    task.control = "RUN"
    m.acctTask = task
end sub

sub onAccountResult()
    ' Consume-once: slot cleared + task detached before
    ' processing; a superseded task's late event finds an empty
    ' or still-running slot and returns (see runRequest).
    task = m.acctTask
    if task = invalid or task.status = "running" then return
    m.acctTask = invalid
    m.top.RemoveChild(task)
    if task.status = "error" then
        if task.responseCode = 401 or task.responseCode = 403 then
            SessionClear()
            m.body.text = "Your session has expired. Please sign in again."
            scene = m.top.getScene()
            if scene <> invalid then scene.callFunc("resetTo", "login")
            return
        end if
        m.body.text = task.errorMessage
        return
    end if
    data = ParseJsonBody(task.responseBody)
    if data = invalid or EnvelopeError(data) <> "" then
        m.body.text = "Could not load account information."
        return
    end if
    lines = []
    user = GetStrCI(data, "Username")
    if user <> "" then lines.Push("Username:  " + user)
    name = StrTrim(GetStrCI(data, "First_Name") + " " + GetStrCI(data, "Last_Name"))
    if name <> "" then lines.Push("Name:  " + name)
    status = GetStrCI(data, "Your_Premium_Status")
    if status <> "" then lines.Push("Plan:  " + status)
    expires = GetStrCI(data, "Premium_Expires_on")
    if expires <> "" then lines.Push("Premium expires:  " + expires)
    created = GetStrCI(data, "Account_Created_on")
    if created <> "" then lines.Push("Member since:  " + created)
    lines.Push("Version:  Public Release V2 — Subtitles & Glass (build 00025)")
    if lines.Count() = 1 then lines.Push("Signed in.")
    text = ""
    for i = 0 to lines.Count() - 1
        if i > 0 then text += Chr(10)
        text += lines[i]
    end for
    m.body.text = text
end sub

' Left opens the scene's side menu (production build 00017);
' every other key falls through to the focused Sign Out button.
' "options" (*) is not handled - it bubbles to the scene's
' quick search.
function onKeyEvent(key as string, press as boolean) as boolean
    if press and key = "left" then
        scene = m.top.getScene()
        if scene <> invalid then scene.callFunc("openSideMenu")
        return true
    end if
    return false
end function

sub onSignOut()
    ' The scene owns the logout request, so the reset below (which
    ' destroys this screen) cannot kill it mid-flight. The local
    ' token is wiped immediately either way, so the user is never
    ' trapped here if the service call fails.
    m.top.getScene().callFunc("performLogout", m.token)
    SessionClear()
    ' An explicit sign-out must stick: suppress auto sign-in
    ' from any saved login pair (polish build 00018), so the
    ' login screen waits for the user instead of signing
    ' straight back in.
    SessionSuppressAutoLogin()
    m.top.getScene().callFunc("resetTo", "login")
end sub
