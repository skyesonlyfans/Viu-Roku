' LoginScreen - email + password sign-in with the remote.
' Rows open Roku's KeyboardDialog; the password row only ever shows
' bullets. On Sign In the credentials go to POST /authenticate in an
' ApiTask; the password is held in m.pass only until the request is
' built, then cleared. Only the returned token is persisted.
'
' "Save login info?" (polish build 00018): a fourth row toggles
' whether the email + password pair is saved on this device
' (registry - device-local, NOT encrypted; see Session.brs).
' Default OFF, the safest choice: nothing is stored and any
' pair saved earlier is cleared at the next successful
' sign-in. When a saved pair exists, the form pre-fills both
' fields, the toggle starts ON (it reflects the stored state),
' and the screen signs in automatically - unless the user
' signed out explicitly, which suppresses the auto sign-in.

sub init()
    m.emailBtn = m.top.FindNode("emailBtn")
    m.passBtn = m.top.FindNode("passBtn")
    m.signInBtn = m.top.FindNode("signInBtn")
    m.saveBtn = m.top.FindNode("saveBtn")
    m.errorLabel = m.top.FindNode("errorLabel")
    m.email = SessionLoad().email
    m.pass = ""
    m.saveLogin = false
    saved = SessionLoadSaved()
    if saved.email <> "" then
        m.email = saved.email
        m.pass = saved.pass
        m.saveLogin = saved.saveOn
    end if
    m.focusIdx = 0
    m.buttons = [m.emailBtn, m.passBtn, m.signInBtn, m.saveBtn]
    m.emailBtn.ObserveField("buttonSelected", "onEmailPressed")
    m.passBtn.ObserveField("buttonSelected", "onPassPressed")
    m.signInBtn.ObserveField("buttonSelected", "onSignInPressed")
    m.saveBtn.ObserveField("buttonSelected", "onSavePressed")
    refreshRows()
    m.top.ObserveField("focusedChild", "onFocusChanged")
    ' Auto sign-in from a saved pair (not after an explicit
    ' sign-out - SessionLoadSaved reports that as auto=false).
    if saved.auto then attemptSignIn()
end sub

function setParams(params as object) as void
end function

sub onFocusChanged()
    if m.top.HasFocus() then m.buttons[m.focusIdx].SetFocus(true)
end sub

sub refreshRows()
    if m.email = "" then
        m.emailBtn.text = "Enter your email"
    else
        m.emailBtn.text = m.email
    end if
    if m.pass = "" then
        m.passBtn.text = "Enter your password"
    else
        bullets = ""
        for i = 1 to Len(m.pass)
            bullets += "•"
        end for
        m.passBtn.text = bullets
    end if
    if m.saveLogin then
        m.saveBtn.text = "Save login info?  " + Chr(10003) + " On"
    else
        m.saveBtn.text = "Save login info?  Off"
    end if
end sub

sub onSavePressed()
    m.focusIdx = 3
    m.saveLogin = not m.saveLogin
    refreshRows()
end sub

' --- keyboard dialogs -------------------------------------------------

sub openKeyboard(field as string)
    m.kbField = field
    dlg = CreateObject("roSGNode", "KeyboardDialog")
    if field = "email" then
        dlg.title = "Email address"
        dlg.text = m.email
    else
        dlg.title = "Password"
        dlg.text = m.pass
    end if
    dlg.buttons = ["Done", "Cancel"]
    dlg.ObserveField("buttonSelected", "onKeyboardDone")
    dlg.ObserveField("wasClosed", "onKeyboardClosed")
    m.top.getScene().dialog = dlg
    m.keyboard = dlg
end sub

sub onKeyboardDone()
    idx = m.keyboard.buttonSelected
    if idx = 0 then ' Done
        if m.kbField = "email" then
            m.email = m.keyboard.text
        else
            m.pass = m.keyboard.text
        end if
        refreshRows()
        setError("")
    end if
    closeKeyboard()
end sub

sub onKeyboardClosed()
    closeKeyboard()
end sub

sub closeKeyboard()
    if m.keyboard <> invalid then
        m.keyboard.Close = true
        m.keyboard = invalid
        ' Focus restore lives INSIDE the guard: wasClosed can fire
        ' after this screen is gone, and focusing a detached
        ' screen's button is a crash risk (see GridScreen).
        m.buttons[m.focusIdx].SetFocus(true)
    end if
end sub

sub onEmailPressed()
    m.focusIdx = 0
    openKeyboard("email")
end sub

sub onPassPressed()
    m.focusIdx = 1
    openKeyboard("password")
end sub

' --- sign in ----------------------------------------------------------

sub setError(msg as string)
    m.errorLabel.text = msg
end sub

sub onSignInPressed()
    m.focusIdx = 2
    attemptSignIn()
end sub

' The one sign-in path, used by the Sign In button AND by
' the auto sign-in from a saved login pair (init). The
' password is captured into m.pendingPass (for the save
' decision on success) and dropped from the form field the
' moment the request is built.
sub attemptSignIn()
    email = LCase(StrTrim(m.email))
    if InStr(1, email, "@") = 0 or InStr(1, email, ".") = 0 then
        setError("Enter a valid email address.")
        return
    end if
    if m.pass = "" then
        setError("Enter your password.")
        return
    end if
    setError("")
    m.signInBtn.enabled = false
    m.pendingPass = m.pass
    req = ApiLogin(email, m.pass)
    m.pass = "" ' password's job is done; drop it immediately
    refreshRows()
    runRequest(req, "onLoginResult")
    SessionSaveEmail(email)
    m.loginEmail = email
end sub

' Shared request runner: builds an ApiTask and routes its result.
' The task MUST be a child of this screen before control="RUN":
' an unattached Task node's thread never starts, so the request
' silently never runs (the V5 hardware failure - see V5_NOTES).
' Accumulation policy: at most one task per slot is ever in the
' graph - runRequest detaches the slot's previous task, and the
' handler detaches the task it processes (consume-once).
sub runRequest(req as object, handler as string)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", handler)
    if m.loginTask <> invalid then m.top.RemoveChild(m.loginTask)
    m.top.AppendChild(task)
    task.control = "RUN"
    m.loginTask = task
end sub

sub onLoginResult()
    ' Consume-once: the slot is cleared and the task detached
    ' BEFORE processing, so a superseded task's late terminal
    ' event finds an empty slot (or a newer task still running)
    ' and returns - results are handled exactly once, always
    ' from the current task.
    task = m.loginTask
    if task = invalid or task.status = "running" then return
    m.loginTask = invalid
    m.top.RemoveChild(task)
    m.signInBtn.enabled = true
    if task.status = "error" then
        m.pendingPass = ""
        setError(task.errorMessage)
        return
    end if
    data = ParseJsonBody(task.responseBody)
    if data = invalid then
        m.pendingPass = ""
        setError("The service sent an unreadable reply. Try again.")
        return
    end if
    err = EnvelopeError(data)
    if err <> "" then
        m.pendingPass = ""
        setError(err)
        return
    end if
    token = GetStrCI(data, "token")
    if token = "" then
        m.pendingPass = ""
        setError("Sign-in failed. Check your email and password.")
        return
    end if
    SessionSaveToken(token)
    ' Save-login decision (polish build 00018): with the
    ' option ON, store the pair for prefill + auto sign-in;
    ' with it OFF, clear any pair saved earlier. The pure
    ' plan lives in Session.brs (SavedLoginPlan).
    plan = SavedLoginPlan(m.saveLogin, m.loginEmail, m.pendingPass)
    SessionApplySavedLogin(plan)
    m.pendingPass = ""
    scene = m.top.getScene()
    if scene <> invalid then scene.callFunc("resetTo", "home")
end sub

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    if key = "down" then
        if m.focusIdx < 3 then m.focusIdx += 1
        m.buttons[m.focusIdx].SetFocus(true)
        return true
    else if key = "up" then
        if m.focusIdx > 0 then m.focusIdx -= 1
        m.buttons[m.focusIdx].SetFocus(true)
        return true
    end if
    return false
end function
