' Session - registry-backed session storage.
' SECURITY: the registry section "viu" holds the session token
' and the account email (so the login form can pre-fill it).
' The password is written ONLY when the user turns ON "Save
' login info?" on the login screen (polish build 00018) - see
' the saved-login block below for exactly what that means.
' With the option off (the default), the password lives in a
' local variable for the duration of the login request and is
' then dropped, exactly as before.

function SessionSection() as string
    return "viu"
end function

function SessionLoad() as object
    sec = CreateObject("roRegistrySection", SessionSection())
    token = sec.Read("token")
    email = sec.Read("email")
    if token = invalid then token = ""
    if email = invalid then email = ""
    return { token: token, email: email }
end function

function SessionSaveToken(token as string) as void
    sec = CreateObject("roRegistrySection", SessionSection())
    sec.Write("token", token)
    sec.Flush()
end function

function SessionSaveEmail(email as string) as void
    sec = CreateObject("roRegistrySection", SessionSection())
    sec.Write("email", email)
    sec.Flush()
end function

function SessionClear() as void
    sec = CreateObject("roRegistrySection", SessionSection())
    sec.Delete("token")
    ' Signing out (or an expired session) must not leave a
    ' saved password behind that could silently sign back in:
    ' the saved password is dropped with the token. The saved
    ' email stays, so the form still pre-fills (see below).
    sec.Delete("credPass")
    sec.Flush()
end function

function SessionHasToken() as boolean
    s = SessionLoad()
    return s.token <> ""
end function

' --- saved login (polish build 00018) -------------------------
' The login screen's "Save login info?" option. When ON and a
' sign-in succeeds, the email + password are stored in this
' same registry section ("credEmail" / "credPass") and the
' login screen pre-fills both - and signs in automatically -
' on the next launch. When OFF, any previously saved pair is
' cleared and nothing is stored.
'
' HONEST LIMIT: the Roku registry is device-local storage,
' not an encrypted vault. The pair never leaves the device
' and is readable only by this channel, but it is not
' encrypted at rest - which is why the option defaults OFF
' and why SessionClear drops the password on sign-out.

' The pure decision: given the raw stored credential strings,
' what should the login form start with? Returns
' {email, pass, saveOn, auto} - auto=true only when a complete
' saved pair exists and auto sign-in is not suppressed.
function SavedLoginResolve(credEmail as dynamic, credPass as dynamic, suppressed as boolean) as object
    e = ""
    p = ""
    if IsStrVal(credEmail) then e = credEmail
    if IsStrVal(credPass) then p = credPass
    return {
        "email": e,
        "pass": p,
        "saveOn": (e <> "" and p <> ""),
        "auto": (e <> "" and p <> "" and not suppressed)
    }
end function

' The pure write plan for a successful sign-in: with the
' option ON, store the pair; with it OFF, store nothing and
' clear any pair saved earlier. Returns {write, email, pass}
' where write=false means "clear the saved pair".
function SavedLoginPlan(saveOn as boolean, email as string, pass as string) as object
    if saveOn and email <> "" and pass <> "" then
        return { "write": true, "email": email, "pass": pass }
    end if
    return { "write": false, "email": "", "pass": "" }
end function

function SessionLoadSaved() as object
    sec = CreateObject("roRegistrySection", SessionSection())
    if sec = invalid then return SavedLoginResolve("", "", true)
    suppressed = (sec.Read("autoOff") = "1")
    return SavedLoginResolve(sec.Read("credEmail"), sec.Read("credPass"), suppressed)
end function

' Apply a SavedLoginPlan after a successful sign-in. A
' successful sign-in also clears the auto-sign-in suppression
' (the user just proved the credentials work).
function SessionApplySavedLogin(plan as object) as void
    sec = CreateObject("roRegistrySection", SessionSection())
    if sec = invalid then return
    if plan.write = true then
        sec.Write("credEmail", plan.email)
        sec.Write("credPass", plan.pass)
    else
        sec.Delete("credEmail")
        sec.Delete("credPass")
    end if
    sec.Delete("autoOff")
    sec.Flush()
end function

' Sign-out suppression: after an explicit sign out, the login
' screen must NOT auto sign back in with the saved pair (the
' user just chose to leave). The pair itself is already gone
' (SessionClear drops credPass); this flag additionally pins
' the behaviour if a pair is ever present again without an
' intervening successful sign-in.
function SessionSuppressAutoLogin() as void
    sec = CreateObject("roRegistrySection", SessionSection())
    if sec = invalid then return
    sec.Write("autoOff", "1")
    sec.Flush()
end function
