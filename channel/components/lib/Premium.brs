' Premium - the side menu's Premium time counter (build
' 00021; D:H:M format since build 00022). Pure logic:
' given the account record's premium fields and "now"
' (minutes since 1970-01-01, naive wall-clock - the same
' frame lib/Epg.brs parses stamps in), produce the exact
' drawer line. No nodes, no network, so the host suite
' pins every case.
'
' DATA (API_SPEC.md, AccountInfo): GET accountinfo/{token}
' returns Your_Premium_Status and Premium_Expires_on, both
' Strings. AccountScreen already renders both verbatim.
' Premium_Expires_on carries no format guarantee in the
' spec; the service's other stamps (EPG schedule) are
' "yyyy-MM-dd HH:mm:ss", so that is the primary parse, with
' a date-only "yyyy-MM-dd" (expiry at end of that day)
' accepted as well. Anything else is UNPARSEABLE, never
' guessed at.
'
' THE LABEL RULES (the owner's ask: always show the time
' left; when it is over, say Needs Payment. Build 00022:
' premium is bought in months, so the countdown reads
' days, hours, minutes - D:H:M):
'   expiry parses and is in the future, a day or more
'       -> "Premium: D d H h M m left"
'   expiry parses and is in the future, under a day
'       -> "Premium: H h M m left"  (zero days omitted)
'   expiry parses and is now/past
'       -> "Premium: Needs Payment"
'   expiry absent/unparseable, status demonstrably
'   NOT premium (see PremiumStatusSaysNone)
'       -> "Premium: Needs Payment"
'   expiry absent/unparseable, status says premium but
'   carries no usable expiry
'       -> "Premium: -"  (premium is real; the remaining
'          time is genuinely unknown - never fabricated)
'   expiry absent/unparseable and status unknown/empty
'       -> "Premium: -"

' Parse Premium_Expires_on to absolute minutes, or -1.
function PremiumExpiryMinutes(expiresOn as string) as integer
    s = StrTrim(expiresOn)
    if s = "" then return -1
    full = EpgParseStamp(s)
    if full >= 0 then return full
    ' Date-only form: "yyyy-MM-dd" expires at the END of
    ' that day (23:59), the generous reading of a date the
    ' service chose to give without a time.
    if Len(s) = 10 then
        dayMin = EpgParseStamp(s + " 00:00:00")
        if dayMin >= 0 then return dayMin + 1439
    end if
    return -1
end function

' Does the status string DEMONSTRABLY say there is no
' premium? Only explicit negatives qualify - the service's
' exact vocabulary is not in the spec, so anything
' ambiguous must NOT be read as "not premium" (that would
' print Needs Payment for a paying account).
function PremiumStatusSaysNone(status as string) as boolean
    s = LCase(StrTrim(status))
    if s = "" then return false
    if s = "none" or s = "free" or s = "no" or s = "inactive" then return true
    if s = "not premium" or s = "no premium" or s = "expired" then return true
    if s = "not active" or s = "cancelled" or s = "canceled" then return true
    return false
end function

' Does the status string say the account HAS premium
' (without telling us until when)?
function PremiumStatusSaysActive(status as string) as boolean
    s = LCase(StrTrim(status))
    if s = "" then return false
    if PremiumStatusSaysNone(status) then return false
    if Instr(1, s, "premium") > 0 then return true
    if s = "active" or s = "yes" or s = "paid" then return true
    return false
end function

' The remaining time split for the label (build 00022):
' whole days, then the hours and minutes left over
' within the day. Negative clamps to zero - the caller
' checks expiry first anyway.
function PremiumRemainingParts(expiryMin as integer, nowMin as integer) as object
    left = expiryMin - nowMin
    if left < 0 then left = 0
    return { "days": left \ 1440, "hours": (left mod 1440) \ 60, "minutes": left mod 60 }
end function

' The drawer line itself. status/expiresOn are the raw
' AccountInfo strings ("" when the fetch has not landed or
' failed); nowMin is "now" in Epg.brs's stamp frame.
function PremiumLabel(status as string, expiresOn as string, nowMin as integer) as string
    expMin = PremiumExpiryMinutes(expiresOn)
    if expMin >= 0 then
        if expMin > nowMin then
            parts = PremiumRemainingParts(expMin, nowMin)
            if parts.days > 0 then
                return "Premium: " + parts.days.ToStr() + " d " + parts.hours.ToStr() + " h " + parts.minutes.ToStr() + " m left"
            end if
            return "Premium: " + parts.hours.ToStr() + " h " + parts.minutes.ToStr() + " m left"
        end if
        return "Premium: Needs Payment"
    end if
    if PremiumStatusSaysNone(status) then return "Premium: Needs Payment"
    ' Premium (per status) or unknown, with no usable
    ' expiry: the honest dash, never an invented countdown.
    return "Premium: " + Chr(8212)
end function
