' ApiTask - one HTTP request per run, executed in the task thread
' so the render thread never blocks on the network. Self-contained
' on purpose: task threads cannot call functions from source/, so
' URL building lives in ApiUrls.brs (render thread) and this file
' only performs the transfer the same way the Android app does:
' OkHttp there, roUrlTransfer here, same User-Agent, HTTPS only.
'
' HANDLER CONTRACT (every screen relies on this): the status field
' starts at "idle", becomes "running" when the task starts, and
' ends at exactly one terminal value, "done" or "error". Because
' the field changes value, a status observer ALWAYS fires once
' with "running" before the terminal event. Every handler must
' therefore return early while status = "running" and only act on
' terminal states — two separate bugs came from forgetting this.

sub init()
    m.top.functionName = "runRequest"
end sub

sub runRequest()
    url = m.top.url
    m.top.status = "running"
    if Left(url, 8) <> "https://" then
        m.top.errorMessage = "Refused a non-HTTPS request."
        m.top.status = "error"
        return
    end if

    xfer = CreateObject("roUrlTransfer")
    xfer.SetUrl(url)
    ' RetainBodyOnError defaults to FALSE: on any non-2xx reply
    ' the body is discarded and the caller sees an empty string,
    ' indistinguishable from a network failure. The service puts
    ' its refusal reason in that body (the error envelope), so
    ' retain it - the retained body lets handlers surface the
    ' server's own message in user-facing text, separating
    ' "server refused" from "network died".
    xfer.RetainBodyOnError(true)
    xfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
    xfer.InitClientCertificates()
    ' Per-request User-Agent override (build 00015): TMDB and
    ' VixSrc fetches carry a browser-like UA in m.top.userAgent;
    ' empty preserves the app UA every existing caller relies on.
    ua = m.top.userAgent
    if ua = "" then ua = ApiUserAgent()
    xfer.AddHeader("User-Agent", ua)
    ' Optional extra headers as a JSON object string (e.g.
    ' Authorization for TMDB, Referer for the VixSrc playlist
    ' validation). Header VALUES are never logged or displayed.
    if m.top.headerJson <> "" then
        hdrs = ParseJson(m.top.headerJson)
        if type(hdrs) = "roAssociativeArray" then
            for each hk in hdrs
                hv = hdrs[hk]
                if IsStrVal(hv) and hv <> "" then xfer.AddHeader(hk, hv)
            end for
        end if
    end if
    ' No Accept header: the app's GET helper adds ONLY the
    ' User-Agent (apk/API_CONFORMANCE.md S0), and this service
    ' demonstrably serves that client without one - the header
    ' was a channel-only addition with no app counterpart.
    xfer.SetRequest(m.top.method)
    if m.top.method = "POST" then
        xfer.AddHeader("Content-Type", "application/json")
    end if
    xfer.EnableHostVerification(true)
    xfer.EnablePeerVerification(true)

    port = CreateObject("roMessagePort")
    xfer.SetMessagePort(port)
    started = false
    if m.top.method = "POST" then
        started = xfer.AsyncPostFromString(m.top.body)
    else
        started = xfer.AsyncGetToString()
    end if
    if not started then
        m.top.errorMessage = "Could not start the request. Check your connection."
        m.top.status = "error"
        return
    end if

    ' 20s ceiling so a hung request surfaces as an error, not a hang.
    deadline = CreateObject("roTimespan")
    deadline.Mark()
    while deadline.TotalSeconds() < 20
        msg = wait(500, port)
        if type(msg) = "roUrlEvent" then
            m.top.responseCode = msg.GetResponseCode()
            ' The transfer's own account of itself (e.g. an HTTP
            ' status line or a TLS failure): captured on every
            ' event so handlers can stash it next to the body.
            m.top.failureReason = msg.GetFailureReason()
            if msg.GetInt() = 1 then ' transfer complete
                m.top.responseBody = msg.GetString()
                if m.top.responseCode >= 200 and m.top.responseCode < 300 then
                    m.top.status = "done"
                else
                    msgText = "The service answered with an error (HTTP " + m.top.responseCode.ToStr() + ")."
                    ' The retained body (RetainBodyOnError)
                    ' usually carries the server's own words:
                    ' surface them in the user-facing text -
                    ' a refusal the couch cannot read is a
                    ' dead end (apk/API_CONFORMANCE.md fix list).
                    data = ParseJsonBody(m.top.responseBody)
                    if data <> invalid then
                        em = EnvelopeError(data)
                        if em = "" then em = GetStrCI(data, "message")
                        if em <> "" then msgText = msgText + " " + em
                    end if
                    m.top.errorMessage = msgText
                    m.top.status = "error"
                end if
                return
            else if msg.GetInt() = 2 then ' transfer failed
                reason = msg.GetFailureReason()
                if reason <> "" then
                    m.top.errorMessage = "Connection problem: " + reason
                else
                    m.top.errorMessage = "Could not reach the service. Check your connection and try again."
                end if
                m.top.status = "error"
                return
            end if
        end if
    end while
    xfer.AsyncCancel()
    m.top.errorMessage = "The service took too long to answer. Check your connection and try again."
    m.top.status = "error"
end sub
