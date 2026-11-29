' DetailsScreen - one title: metadata, Play, Favorite, and for
' series the season/episode pickers. Movie links are fetched when
' the screen OPENS (the app's detail -> links flow), so Play is
' instant and a links failure is visible here immediately; an
' episode pick fetches that episode's resume position, then its
' series/links; live links resolve at Play. Playback is handed
' to the scene as a spec (see startPlayback).

sub init()
    m.token = SessionLoad().token
    m.cover = m.top.FindNode("cover")
    m.backdrop = m.top.FindNode("backdrop")
    m.titleLabel = m.top.FindNode("titleLabel")
    m.metaLabel = m.top.FindNode("metaLabel")
    m.descLabel = m.top.FindNode("descLabel")
    m.status = m.top.FindNode("detailStatus")
    m.playBtn = m.top.FindNode("playBtn")
    m.favBtn = m.top.FindNode("favBtn")
    m.listBtn = m.top.FindNode("listBtn")
    m.seasonList = m.top.FindNode("seasonList")
    m.episodeList = m.top.FindNode("episodeList")
    m.seasonHead = m.top.FindNode("seasonHead")
    m.episodeHead = m.top.FindNode("episodeHead")
    m.playBtn.ObserveField("buttonSelected", "onPlayPressed")
    m.favBtn.ObserveField("buttonSelected", "onFavPressed")
    m.listBtn.ObserveField("buttonSelected", "onListPressed")
    m.seasonList.ObserveField("itemSelected", "onSeasonSelected")
    m.seasonList.ObserveField("itemFocused", "onSeasonFocused")
    m.episodeList.ObserveField("itemSelected", "onEpisodeSelected")
    ' Season-hover state (build 00026, lib/SeasonHover.brs):
    ' the episode list follows the FOCUSED season; the
    ' machine owns the per-season cache and the request
    ' token that guards against stale completions.
    m.hover = SeasonHoverNew()
    ' Menu fit (build 00026, lib/TextFit.brs): the action
    ' buttons are sized from the TextFit width constants -
    ' the same values the XML declares statically - so
    ' every label variant fits with no ellipsis truncation
    ' (the 00025 build truncated "Remove from Favorites"
    ' at minWidth 220 on the owner's TV).
    m.playBtn.minWidth = DetailsPlayBtnW()
    m.favBtn.minWidth = DetailsFavBtnW()
    m.listBtn.minWidth = DetailsListBtnW()
    m.focusZone = "actions"
    m.actionIdx = 0
    m.isFavorite = false
    m.needResume = false
    m.resumeFetched = false
    m.resumeTime = 0&
    m.saveTitleId = invalid
    m.detailCode = ""
    m.pendingLinksCode = invalid
    m.seasons = []
    m.fbTriedPlay = false
    m.tmdbId = 0
    ' Episode-open target (polish build 00018): when this
    ' screen is opened from an EPISODE entry in a list, these
    ' say which episode to go straight to once seasons land.
    ' -1 = no target (a normal title open).
    m.openSeason = -1
    m.openEpisode = -1
    m.currentSeasonIdx = 0
    m.top.ObserveField("focusedChild", "onFocusChanged")
end sub

function setParams(params as object) as void
    ' Reads go through the CI-scan getters (Parser LookupCI):
    ' the id is found under its key in ANY case flavour, so the
    ' receive side no longer depends on how the sender's AA
    ' stored its keys (V8 - build 00013 arrived here with the
    ' id unreadable for every title despite quoted sender keys
    ' and a case-insensitive ParseJson at the scene).
    m.videoId = GetIntCI(params, "videoId")
    m.isSeries = GetBoolCI(params, "isSeries")
    m.isLive = GetBoolCI(params, "isLive")
    m.liveUrl = GetStrCI(params, "liveUrl")
    if params.DoesExist("openSeason") then m.openSeason = GetIntCI(params, "openSeason")
    if params.DoesExist("openEpisode") then m.openEpisode = GetIntCI(params, "openEpisode")
    m.titleLabel.text = GetStrCI(params, "title")
    fitDetailsTitle()
    m.navTitle = GetStrCI(params, "title")
    ' Production build 00017: the V8 received-params dump is
    ' retired - the hand-off has been proven on hardware since
    ' build 00015, and Skye asked for the debug-ish clutter gone.
    ' Render what the clicked item already knows immediately, so the
    ' screen is never blank while the detail request is in flight;
    ' onDetailResult refines it when the full record arrives.
    cover = GetStrCI(params, "cover")
    if cover <> "" then m.cover.uri = cover
    bg = GetStrCI(params, "background")
    if bg <> "" then m.backdrop.uri = bg
    yr = GetStrCI(params, "year")
    m.navYearStr = yr
    if yr <> "" then m.metaLabel.text = yr
    if m.videoId <= 0 and m.liveUrl = "" then
        ' Fail loud: a dropped id must never become a
        ' movie/detail/0 request behind an empty stub screen.
        ' User message only; the received-params diagnostic is
        ' retired in build 00019 with the rest of the debug
        ' surfaces (the hand-off has been hardware-proven
        ' since 00015). No load is issued; Play is gated on
        ' m.openFailed (see onPlayPressed).
        m.openFailed = true
        m.descLabel.text = "This title could not be opened (missing id)." + Chr(10) + "Press Back and try another title."
        m.status.text = "This title could not be opened (missing id)."
        return
    end if
    if m.isLive then
        m.status.text = ""
        m.playBtn.text = "Watch Live"
        m.seasonHead.text = ""
        m.episodeHead.text = ""
    else
        loadDetail()
    end if
end function

sub onFocusChanged()
    if m.top.HasFocus() then focusCurrent()
end sub

sub focusCurrent()
    if m.focusZone = "actions" then
        if m.actionIdx = 2 then
            m.listBtn.SetFocus(true)
        else if m.actionIdx = 1 then
            m.favBtn.SetFocus(true)
        else
            m.playBtn.SetFocus(true)
        end if
    else if m.focusZone = "seasons" then
        m.seasonList.SetFocus(true)
    else if m.focusZone = "episodes" then
        m.episodeList.SetFocus(true)
    end if
end sub

' --- data ----------------------------------------------------------------

sub loadDetail()
    runRequest(ApiMovieDetail(m.videoId, m.token), "onDetailResult", "detailTask")
end sub

' One ApiTask per purpose, kept in a purpose-named field: pressing
' Play and Favorite in quick succession can never cross results.
' The task MUST be a child of this screen before control="RUN":
' an unattached Task node's thread never starts (the V5 hardware
' failure - see V5_NOTES). Accumulation policy: at most one task
' per slot is ever in the graph - runRequest detaches the slot's
' previous task, and each handler clears its slot and detaches
' the task BEFORE processing it (consume-once), so a superseded
' task's late event finds an empty or still-running slot and
' overlapping Play presses can never push the player twice.
sub runRequest(req as object, handler as string, slot as string)
    task = CreateObject("roSGNode", "ApiTask")
    task.url = req.url
    task.method = req.method
    task.body = req.body
    if req.DoesExist("userAgent") then task.userAgent = req.userAgent
    if req.DoesExist("headers") and type(req.headers) = "roAssociativeArray" then task.headerJson = FormatJson(req.headers)
    task.ObserveField("status", handler)
    old = m[slot]
    if old <> invalid then m.top.RemoveChild(old)
    m.top.AppendChild(task)
    task.control = "RUN"
    m[slot] = task
end sub

sub onDetailResult()
    task = m.detailTask
    if task = invalid or task.status = "running" then return
    m.detailTask = invalid
    m.top.RemoveChild(task)
    ' From here on the detail result HAS been processed -
    ' every path below is a terminal outcome (painted,
    ' refused, or session-expired). Play is gated on this
    ' flag (see onPlayPressed): before it, a press could
    ' start a Continue movie from 0 (the resume state does
    ' not exist yet) or be torn down by a late envelope
    ' 3/4 expiring the session behind a just-started
    ' player.
    m.detailDone = true
    if task.status = "error" then
        if task.responseCode = 401 or task.responseCode = 403 then
            expireSession("Your session has expired. Please sign in again.")
            return
        end if
        ' A refusal is shown PROMINENTLY - in the description
        ' area, not only in the small status line: a blank
        ' details screen with a whisper of status text is how
        ' four test rounds produced "nothing was returned".
        m.status.text = task.errorMessage
        m.descLabel.text = task.errorMessage
        return
    end if
    data = ParseJsonBody(task.responseBody)
    if data = invalid then
        m.status.text = "Could not load this title."
        m.descLabel.text = "The service sent an unreadable reply for this title."
        return
    end if
    err = EnvelopeError(data)
    if err <> "" then
        if IsSessionError(data) then
            expireSession(err)
        else
            m.status.text = err
            m.descLabel.text = err
        end if
        return
    end if
    m.detail = data
    ' Mapping lives in Parser.DetailFields: it unwraps enveloped
    ' records and accepts alias keys, so a wrapped reply can no
    ' longer masquerade as an empty stub.
    f = DetailFields(data)
    m.detailFields = f
    if f.name = "" then
        ' A nameless record is the server's stub for a code
        ' that does not resolve (the V6 hardware case). Public
        ' Release 1: before surfacing it as the failure it is,
        ' try the TMDB metadata fallback (design doc S7) - if
        ' TMDB fills the page, the title opens normally; if
        ' not, metaFallbackFailed() paints the stub failure.
        startTmdbResolve("meta")
        return
    end if
    paintDetailFields(f, false)
end sub

' Movie links, fetched at details load (see onDetailResult).
' m.linksState tracks the outcome for the Play button:
' "loading" -> "ready" (m.preUrls holds the chain) or
' "failed" (m.linksErrorMsg holds the server's message).
sub loadLinksAtOpen()
    m.linksState = "loading"
    runRequest(ApiMovieLinks(m.videoId, m.token), "onLinksResult", "linksTask")
end sub

' Keep the Play button honest about the load-time links fetch:
' failed links rename it and put the reason in the status
' line; ready links restore Play/Resume.
sub refreshPlayState()
    if m.isLive or m.isSeries then return
    if m.linksState = "failed" then
        m.playBtn.text = "Unavailable"
        if m.watchAny = false then
            m.status.text = "No watch options were returned for this title."
        else if m.linksErrorMsg <> invalid and m.linksErrorMsg <> "" then
            m.status.text = m.linksErrorMsg
        end if
    else if m.linksState = "ready" then
        if m.needResume then m.playBtn.text = "Resume" else m.playBtn.text = "Play"
        m.status.text = ""
    end if
end sub

' Details title fit (build 00027, lib/TextFit.brs): the
' title is LargeBold in a 920px box; very long titles
' (e.g. the Lord of the Rings films) overflow it under
' the estimator, so an overflowing title steps down to
' MediumBold rather than ellipsizing. Called after every
' title write (nav paint and detail paint).
sub fitDetailsTitle()
    if TextFitEstWidth(m.titleLabel.text, TextFitLargePx()) <= 920 then
        m.titleLabel.font = "font:LargeBoldSystemFont"
    else
        m.titleLabel.font = "font:MediumBoldSystemFont"
    end if
end sub

function JoinStrings(parts as object, sep as string) as string
    out = ""
    for i = 0 to parts.Count() - 1
        if i > 0 then out += sep
        out += parts[i]
    end for
    return out
end function

' In the app's details flow, envelope errors 3 and 4 force a
' session clear (the token is dead) - see apk/V6_DETAIL_FLOW.md.
' Match it: an error 3/4 on detail/links/seasons is treated as
' session expiry, not as a per-title failure.
function IsSessionError(data as dynamic) as boolean
    code = GetIntCI(data, "error")
    return code = 3 or code = 4
end function

sub expireSession(msg as string)
    SessionClear()
    ' Runs in a task handler: if the screen was popped while the
    ' request was in flight, getScene() is invalid and a callFunc
    ' on it would crash the render thread.
    scene = m.top.getScene()
    if scene = invalid then return
    scene.callFunc("showError", msg)
    scene.callFunc("resetTo", "login")
end sub

' --- seasons / episodes -----------------------------------------------------

sub loadSeasons()
    runRequest(ApiSeriesSeasons(m.videoId, m.token), "onSeasonsResult", "seasonsTask")
end sub

sub onSeasonsResult()
    task = m.seasonsTask
    if task = invalid or task.status = "running" then return
    m.seasonsTask = invalid
    m.top.RemoveChild(task)
    if task.status = "error" then
        if task.responseCode = 401 or task.responseCode = 403 then
            expireSession("Your session has expired. Please sign in again.")
            return
        end if
        m.seasonsFailed = true
        m.status.text = "Could not load seasons."
        return
    end if
    data = ParseJsonBody(task.responseBody)
    if data = invalid then
        m.seasonsFailed = true
        m.status.text = "Could not load seasons."
        return
    end if
    err = EnvelopeError(data)
    if err <> "" then
        if IsSessionError(data) then
            expireSession(err)
        else
            m.seasonsFailed = true
            m.status.text = err
        end if
        return
    end if
    ' A good reply: the failure state (and its status
    ' message) is cleared only NOW - while a retry was in
    ' flight the failure message stayed on screen, so the
    ' viewer always knew the state of the load.
    m.seasonsFailed = false
    m.status.text = ""
    rec = UnwrapRecord(data)
    ' The ListSeason object also carries the series' own
    ' overview and backdrop: fill any gaps the detail record
    ' left (the app's series screen is built from this data).
    if type(rec) = "roAssociativeArray" then
        if m.descLabel.text = "" then
            ov = GetStrCI(rec, "serie_overview")
            if ov <> "" then m.descLabel.text = ov
        end if
        if m.hasBackdrop <> true then
            bd = GetStrCI(rec, "serie_backdrop")
            if bd <> "" then m.backdrop.uri = bd
        end if
    end if
    seasons = []
    if type(rec) = "roArray" then
        seasons = rec
    else if type(rec) = "roAssociativeArray" then
        seasons = GetArr(rec, "seasons")
    end if
    m.seasons = seasons
    content = CreateObject("roSGNode", "ContentNode")
    for each s in seasons
        item = content.CreateChild("ContentNode")
        item.title = "Season " + GetIntCI(s, "season_number").ToStr()
    end for
    m.seasonList.content = content
    if seasons.Count() > 0 then
        m.seasonHead.text = "Seasons"
        ' A fresh seasons reply starts a new hover epoch:
        ' cached episodes and request tokens from any
        ' earlier reply are discarded with the state.
        m.hover = SeasonHoverNew()
        showEpisodes(0)
        openRequestedEpisode()
    end if
end sub

' An EPISODE entry in a list opens this screen with a target
' (setParams): once the seasons are in, go straight to that
' episode - show its season, then run the exact play chain a
' manual pick runs. Consumed once; a target that no longer
' exists in the seasons reply simply opens the series page.
sub openRequestedEpisode()
    if m.openSeason < 0 or m.openEpisode < 0 then return
    sNum = m.openSeason
    epNum = m.openEpisode
    m.openSeason = -1
    m.openEpisode = -1
    for i = 0 to m.seasons.Count() - 1
        if GetIntCI(m.seasons[i], "season_number") = sNum then
            showEpisodes(i)
            for j = 0 to m.episodes.Count() - 1
                if GetIntCI(m.episodes[j], "episode_number") = epNum then
                    m.focusZone = "episodes"
                    playEpisode(j)
                    return
                end if
            end for
            return
        end if
    end for
end sub

' The display name of one episode record (no number prefix).
function EpisodeName(ep as object) as string
    nm = GetStrCI(ep, "name")
    if nm = "" then nm = GetStrCI(ep, "title")
    if nm = "" then nm = "Episode " + GetIntCI(ep, "episode_number").ToStr()
    return nm
end function

' The selection path (click / episode-open target /
' repaint): a season's episodes ride inside its seasons
' reply record - there is no per-season episodes
' endpoint - so "fetching" a season's episodes is
' extracting them from the held record, here. The result
' is banked in the hover cache, so a later hover of this
' season is served instantly with no second extraction.
sub showEpisodes(seasonIdx as integer)
    if seasonIdx < 0 or seasonIdx >= m.seasons.Count() then return
    episodes = GetArr(m.seasons[seasonIdx], "episodes")
    SeasonHoverStore(m.hover, seasonIdx, episodes)
    paintEpisodes(seasonIdx, episodes)
end sub

' Season hover (build 00026): the episode list follows
' the FOCUSED season immediately, not only a clicked
' one. The SeasonHover machine decides cached vs load
' and issues the request token; a cached season paints
' instantly from the banked episodes, a fresh one goes
' through loadHoverEpisodes - the same extraction the
' selection path uses (showEpisodes above).
sub onSeasonFocused()
    idx = m.seasonList.itemFocused
    if idx < 0 or m.seasons = invalid or idx >= m.seasons.Count() then return
    plan = SeasonHoverFocus(m.hover, idx)
    if plan.action = "cached" then
        paintEpisodes(idx, plan.episodes)
    else
        loadHoverEpisodes(idx, plan.token)
    end if
end sub

' Complete one hover load: extract the season's episodes
' (the existing fetch path), bank them in the cache, and
' paint ONLY if this completion is still the latest
' request for the currently focused season - a stale
' completion for a season the viewer has already moved
' past is discarded by SeasonHoverShouldApply and never
' overwrites the focused season's list.
sub loadHoverEpisodes(seasonIdx as integer, token as integer)
    if seasonIdx < 0 or seasonIdx >= m.seasons.Count() then return
    episodes = GetArr(m.seasons[seasonIdx], "episodes")
    SeasonHoverStore(m.hover, seasonIdx, episodes)
    if not SeasonHoverShouldApply(m.hover, token, seasonIdx) then return
    paintEpisodes(seasonIdx, episodes)
end sub

' Paint one season's episodes (shared by the selection
' path, the hover path and the favorite-marker repaint).
sub paintEpisodes(seasonIdx as integer, episodes as object)
    if seasonIdx < 0 or seasonIdx >= m.seasons.Count() then return
    m.currentSeasonIdx = seasonIdx
    m.currentSeason = m.seasons[seasonIdx]
    m.episodes = episodes
    seasonNum = GetIntCI(m.currentSeason, "season_number")
    ' Favorite episodes (polish build 00018, local store -
    ' lib/EpFavs.brs) carry a heart marker in the list.
    favs = EpFavsLoad()
    content = CreateObject("roSGNode", "ContentNode")
    for each ep in episodes
        item = content.CreateChild("ContentNode")
        num = GetIntCI(ep, "episode_number")
        marker = ""
        if EpFavsHas(favs, m.videoId, seasonNum, num) then marker = Chr(9829) + " "
        item.title = marker + num.ToStr() + ".  " + EpisodeName(ep)
    end for
    m.episodeList.content = content
    if episodes.Count() > 0 then m.episodeHead.text = "Episodes"
end sub

sub onSeasonSelected()
    idx = m.seasonList.itemSelected
    showEpisodes(idx)
    ' Only move focus into the episode list when it HAS episodes:
    ' focusing an empty LabelList leaves the viewer on an
    ' invisible focus target with nothing to select. A season
    ' with no episodes keeps focus on the season list instead.
    if m.episodes <> invalid and m.episodes.Count() > 0 then
        m.focusZone = "episodes"
        focusCurrent()
    end if
end sub

sub onEpisodeSelected()
    playEpisode(m.episodeList.itemSelected)
end sub

' Play one episode by list index - the single play chain for
' a manual pick AND for an episode entry opened from a list
' (openRequestedEpisode).
sub playEpisode(idx as integer)
    if idx < 0 or m.episodes = invalid or idx >= m.episodes.Count() then return
    ep = m.episodes[idx]
    seasonNum = GetIntCI(m.currentSeason, "season_number")
    epNum = GetIntCI(ep, "episode_number")
    epId = GetIntCI(ep, "episode_id")
    m.pendingPlay = {
        "kind": "series",
        "season": seasonNum,
        "episode": epNum,
        "episodeId": epId,
        "playStart": 0,
        "title": m.titleLabel.text + "  S" + seasonNum.ToStr() + " E" + epNum.ToStr()
    }
    ' Resume belongs to THIS episode: ask the service for its saved
    ' position first (history/{is_series}/{code}/{episode_number},
    ' the app's shape); the links request chains off the answer.
    ' The code segment is the episode record's own code when it
    ' carries one (the app keys the read off the held record),
    ' else the series' home code.
    codeArg = GetStrCI(ep, "code")
    if codeArg = "" then codeArg = m.videoId
    runRequest(ApiHistoryPosition(1, codeArg, epNum, m.token), "onHistoryPosResult", "histTask")
    m.status.text = "Loading stream..."
end sub

sub onHistoryPosResult()
    task = m.histTask
    ' The status observer fires on "running" first: without this
    ' guard the links request would fire twice (see ApiTask.brs).
    ' An empty slot means this event belongs to a task that was
    ' already consumed or superseded - it must NOT chain a links
    ' request for a stale episode.
    if task = invalid or task.status = "running" then return
    ' Consume-once: clear + detach before chaining.
    m.histTask = invalid
    m.top.RemoveChild(task)
    p = m.pendingPlay
    if p = invalid then return
    if task <> invalid and task.status = "done" then
        data = ParseJsonBody(task.responseBody)
        if data <> invalid and EnvelopeError(data) = "" then
            ' Wire time is milliseconds; playStart is seconds.
            t = MsToSeconds(GetLongCI(data, "time"))
            if t > 0 then p.playStart = t
        end if
    end if
    ' Any failure just means "start from the beginning".
    runRequest(ApiSeriesLinks(m.videoId, p.season, p.episode, m.token), "onLinksResult", "linksTask")
end sub

' Movie resume, the app's route: GET history/{0}/{detail
' code}/{episode 0} - never the detail record's
' continue_watching_time, which the app does not read.
sub fetchMovieResume()
    code = m.detailCode
    if code = "" then code = m.videoId.ToStr()
    runRequest(ApiHistoryPosition(0, code, 0, m.token), "onMovieResumeResult", "histTask")
end sub

sub onMovieResumeResult()
    task = m.histTask
    if task = invalid or task.status = "running" then return
    ' Consume-once: clear + detach before acting.
    m.histTask = invalid
    m.top.RemoveChild(task)
    m.resumeFetched = true
    if task.status = "done" then
        data = ParseJsonBody(task.responseBody)
        if data <> invalid and EnvelopeError(data) = "" then
            ' Wire time is milliseconds; playStart is seconds.
            m.resumeTime = MsToSeconds(GetLongCI(data, "time"))
        end if
    end if
    ' Any failure just means "start from the beginning".
    p = m.pendingPlay
    if p = invalid or p.kind <> "movie" then return
    if m.linksState = "ready" and m.preUrls <> invalid and m.preUrls.Count() > 0 then
        m.pendingPlay = invalid
        m.pendingSubtitles = m.preSubtitles
        startPlayback(m.preUrls[0], p.title, m.resumeTime, 0, 0, 0, m.preUrls)
    else if m.linksState <> "loading" then
        ' Links failed earlier: retry them behind the
        ' pending Play; onLinksResult starts playback.
        m.linksState = "loading"
        runRequest(ApiMovieLinks(m.videoId, m.token), "onLinksResult", "linksTask")
    end if
    ' linksState = "loading": pendingPlay stays set and
    ' onLinksResult starts playback when the chain lands.
end sub

' --- play ---------------------------------------------------------------------

sub onPlayPressed()
    if m.openFailed = true then
        ' No id, no request: Play on a title that failed to
        ' open just re-states why (see setParams).
        m.status.text = "This title could not be opened (missing id)."
        return
    end if
    if m.isLive then
        if m.liveUrl <> "" then
            startPlayback(m.liveUrl, m.titleLabel.text, 0, 0, 0, 0, [])
        else
            m.pendingPlay = { kind: "live", title: m.titleLabel.text }
            runRequest(ApiLiveLinks(m.videoId, m.token), "onLiveLinksResult", "linksTask")
            m.status.text = "Loading stream..."
        end if
        return
    end if
    if m.detailDone <> true then
        ' The detail reply has not been processed yet: the
        ' resume state (m.needResume / m.resumeFetched) does
        ' not exist, and a late 3/4 would expire the session
        ' from behind a just-started player. Show the
        ' loading state instead; once onDetailResult has
        ' run, Play behaves exactly as before.
        m.status.text = "Loading..."
        return
    end if
    if m.isSeries then
        ' Series play starts from the episode pickers.
        if m.seasons.Count() > 0 then
            m.focusZone = "seasons"
            focusCurrent()
        else if m.seasonsTask <> invalid then
            ' Seasons still in flight: a Play press must not
            ' be a dead key. During a RETRY the failure
            ' message stays on screen until the retry lands
            ' (onSeasonsResult clears it only on success);
            ' during the first load there is no failure to
            ' preserve, so show the loading state.
            if m.seasonsFailed <> true then m.status.text = "Loading seasons..."
        else if m.seasonsFailed = true then
            ' The seasons fetch failed and its slot is
            ' consumed: Play re-issues it instead of being
            ' a dead key whose only recovery was Back +
            ' re-enter. The failure message is NOT touched
            ' here - it stays visible until the retry
            ' succeeds.
            loadSeasons()
        end if
        return
    end if
    ' Links were fetched when this screen opened (the app's
    ' flow): Play is instant when they are ready, queues
    ' behind the in-flight fetch when they are not, and
    ' retries the fetch when it previously failed.
    if m.linksState = "ready" and m.preUrls <> invalid and m.preUrls.Count() > 0 then
        if m.needResume and not m.resumeFetched then
            m.pendingPlay = { kind: "movie", title: m.titleLabel.text }
            fetchMovieResume()
            m.status.text = "Loading stream..."
            return
        end if
        m.pendingSubtitles = m.preSubtitles
        startPlayback(m.preUrls[0], m.titleLabel.text, m.resumeTime, 0, 0, 0, m.preUrls)
        return
    end if
    m.pendingPlay = { kind: "movie", title: m.titleLabel.text }
    if m.linksState <> "loading" then
        m.linksState = "loading"
        runRequest(ApiMovieLinks(m.videoId, m.token), "onLinksResult", "linksTask")
    end if
    m.status.text = "Loading stream..."
end sub

sub onLiveLinksResult()
    task = m.linksTask
    if task = invalid or task.status = "running" then return
    m.linksTask = invalid
    m.top.RemoveChild(task)
    m.status.text = ""
    ' Scene calls are guarded: this handler can fire after the
    ' screen was popped, when getScene() is invalid and callFunc
    ' on it would crash the render thread.
    scene = m.top.getScene()
    if task.status = "error" then
        if task.responseCode = 401 or task.responseCode = 403 then
            expireSession("Your session has expired. Please sign in again.")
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
        if IsSessionError(data) then
            expireSession(err)
            return
        end if
        ' The server's own message, not a generic substitute.
        if scene <> invalid then scene.callFunc("showError", err)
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
    m.isFavorite = GetBoolCI(rec, "is_favorite")
    refreshFavButton()
    refreshListButton()
    startPlayback(url, m.titleLabel.text, 0, 0, m.videoId, 0, PickStreamUrls(rec))
end sub

sub onLinksResult()
    task = m.linksTask
    if task = invalid or task.status = "running" then return
    m.linksTask = invalid
    m.top.RemoveChild(task)
    m.status.text = ""
    ' Scene calls are guarded: this handler can fire after the
    ' screen was popped, when getScene() is invalid and callFunc
    ' on it would crash the render thread.
    scene = m.top.getScene()
    ' Who is waiting on this reply? A Play press or an episode
    ' pick (m.pendingPlay set) gets a dialog on failure and
    ' playback on success. Nobody waiting means this was the
    ' load-time fetch: the outcome is stored for Play and a
    ' failure lands in the screen's state, not a dialog.
    p = m.pendingPlay
    m.pendingPlay = invalid
    if task.status = "error" then
        if task.responseCode = 401 or task.responseCode = 403 then
            expireSession("Your session has expired. Please sign in again.")
            return
        end if
        linksFailedOrFallback(task.errorMessage, p, scene)
        return
    end if
    data = ParseJsonBody(task.responseBody)
    if data = invalid then
        linksFailedOrFallback("The service sent an unreadable reply for this title.", p, scene)
        return
    end if
    err = EnvelopeError(data)
    if err <> "" then
        ' The server's own message, not a generic substitute:
        ' an envelope refusal IS the diagnosis (bad code, dead
        ' token, geo block), and hiding it cost four test rounds.
        if IsSessionError(data) then
            expireSession(err)
        else
            linksFailedOrFallback(err, p, scene)
        end if
        return
    end if
    rec = UnwrapRecord(data)
    if type(rec) <> "roAssociativeArray" then rec = {}
    urls = PickStreamUrls(rec)
    if urls.Count() = 0 then
        linksFailedOrFallback("No playable stream was returned for this title.", p, scene)
        return
    end if
    m.pendingSubtitles = ExtractSubtitles(rec)
    if p <> invalid and p.kind = "series" then
        m.fbEpisodeNum = p.episode
        ' The links reply carries the episode neighbourhood:
        ' stash it for the player's next/previous support.
        ' Its own `code` keys the player's jump fetches (the
        ' app keys them off the reply, not the request).
        m.pendingLinksCode = GetStrCI(rec, "code")
        m.pendingNextPrev = {
            nextS: GetIntCI(rec, "next_episode_season"),
            nextE: GetIntCI(rec, "next_episode_number"),
            prevS: GetIntCI(rec, "previous_episode_season"),
            prevE: GetIntCI(rec, "previous_episode_number")
        }
        hd = GetStrCI(rec, "hd_link")
        sd = GetStrCI(rec, "sd_link")
        if hd <> "" and sd <> "" then
            ' App parity: when BOTH hd and sd exist for an
            ' episode, the user chooses (uhd is not offered
            ' for episodes); otherwise playback starts
            ' directly (apk/V6_DETAIL_FLOW.md S3).
            m.qualityPick = { p: p, rec: rec, urls: urls }
            dlg = CreateObject("roSGNode", "StandardMessageDialog")
            dlg.title = "Choose Quality"
            dlg.message = [p.title]
            dlg.buttons = ["HD", "SD"]
            dlg.ObserveField("buttonSelected", "onQualityChosen")
            dlg.ObserveField("wasClosed", "onQualityClosed")
            m.qualityDlg = dlg
            if scene <> invalid then scene.dialog = dlg
            return
        end if
        ' playStart came from this episode's own history lookup,
        ' never from another episode's continue-watching position.
        startPlayback(urls[0], p.title, p.playStart, p.episodeId, 0, p.season, urls)
    else if p <> invalid and p.kind = "movie" then
        if m.needResume and not m.resumeFetched then
            ' Links landed before the resume position was
            ' ever fetched: bank the chain and fetch the
            ' position; onMovieResumeResult starts playback.
            m.preUrls = urls
            m.preSubtitles = m.pendingSubtitles
            m.linksState = "ready"
            m.pendingPlay = p
            fetchMovieResume()
            return
        end if
        startPlayback(urls[0], p.title, m.resumeTime, 0, 0, 0, urls)
    else
        ' Load-time fetch: bank the chain for an instant Play.
        m.preUrls = urls
        m.preSubtitles = m.pendingSubtitles
        m.linksState = "ready"
        refreshPlayState()
    end if
end sub

' The episode quality chooser's pick: the chosen quality
' heads the chain, the remaining candidates stay behind it
' as fall-through (the app plays the single pick; the chain
' is our robustness, as with movies).
sub onQualityChosen()
    dlg = m.qualityDlg
    if dlg = invalid then return
    idx = dlg.buttonSelected
    qp = m.qualityPick
    m.qualityDlg = invalid
    m.qualityPick = invalid
    dlg.Close = true
    if qp = invalid then return
    chosen = GetStrCI(qp.rec, "hd_link")
    if idx = 1 then chosen = GetStrCI(qp.rec, "sd_link")
    chain = [chosen]
    for each u in qp.urls
        if u <> chosen then chain.Push(u)
    end for
    p = qp.p
    m.fbEpisodeNum = p.episode
    startPlayback(chosen, p.title, p.playStart, p.episodeId, 0, p.season, chain)
end sub

sub onQualityClosed()
    ' Backed out of the chooser: tidy up and take focus back.
    ' After a successful pick, onQualityChosen already cleared
    ' the dialog (and the player is opening) - this handler
    ' then has nothing to do and must NOT steal focus back.
    if m.qualityDlg <> invalid then
        m.qualityDlg.Close = true
        m.qualityDlg = invalid
        m.qualityPick = invalid
        m.pendingNextPrev = invalid
        focusCurrent()
    end if
end sub

' One failure path for every links outcome. A waiting Play
' press (or episode pick) gets the message as a dialog; the
' load-time fetch records it as screen state instead, where
' refreshPlayState puts it in the status line and renames
' the Play button - visible on the details screen itself,
' immediately, with no press required.
sub linksFailed(msg as string, p as dynamic, scene as dynamic)
    if p <> invalid then
        if scene <> invalid then scene.callFunc("showError", msg)
    else
        m.linksState = "failed"
        m.linksErrorMsg = msg
        refreshPlayState()
    end if
end sub

sub startPlayback(url as string, title as string, startAt as longinteger, episodeId as integer, streamId as integer, season as integer, fallbacks as object)
    titleType = 1
    if m.isSeries then titleType = 2
    if m.isLive then titleType = 3
    subs = []
    if m.pendingSubtitles <> invalid then subs = m.pendingSubtitles
    ' titleId is the HISTORY-SAVE key (app semantics, see
    ' onDetailResult); videoId stays the home code that
    ' every fetch in this flow keys off.
    tid = m.saveTitleId
    if tid = invalid then tid = ToLong(m.videoId)
    ' Keys QUOTED, and the conditional keys added by bracket
    ' assignment with quoted names. Since V8 the spec is handed
    ' to the scene NATIVELY (no FormatJson round trip - the
    ' navigation id was lost inside that hop on hardware,
    ' V8_NOTES), and PlayerScreen reads it back from the same
    ' AA; the quoted keys keep every spelling exact regardless.
    spec = {
        "url": url,
        "urls": fallbacks,
        "subtitles": subs,
        "title": title,
        "titleId": tid,
        "videoId": m.videoId,
        "titleType": titleType,
        "episodeId": episodeId,
        "streamId": streamId,
        "season": season,
        "playStart": startAt
    }
    ' Episode neighbourhood for the player's next/previous
    ' support, when the links reply provided one.
    if m.pendingNextPrev <> invalid then
        spec["nextSeason"] = m.pendingNextPrev.nextS
        spec["nextEpisode"] = m.pendingNextPrev.nextE
        spec["prevSeason"] = m.pendingNextPrev.prevS
        spec["prevEpisode"] = m.pendingNextPrev.prevE
        m.pendingNextPrev = invalid
    end if
    if m.pendingLinksCode <> invalid and m.pendingLinksCode <> "" then
        spec["seriesCode"] = m.pendingLinksCode
        m.pendingLinksCode = invalid
    end if
    ' Player-side fallback context (build 00015): if the Viu
    ' chain errors out inside the player, PlayerScreen engages
    ' the same TMDB/VixSrc fallback from these fields.
    spec["viuCode"] = m.videoId
    spec["tmdbTitle"] = fbSearchTitle()
    spec["tmdbYear"] = fbSearchYear()
    spec["episodeNumber"] = 0
    if m.fbEpisodeNum <> invalid then spec["episodeNumber"] = m.fbEpisodeNum
    ' Reached from task handlers: if the screen was popped while
    ' links were loading, there is no scene to play into.
    scene = m.top.getScene()
    if scene = invalid then return
    scene.callFunc("playVideo", spec)
end sub

' --- favorites -------------------------------------------------------------------

sub refreshFavButton()
    if m.isFavorite then
        m.favBtn.text = "Remove from Favorites"
    else
        m.favBtn.text = "Add to Favorites"
    end if
end sub

sub onFavPressed()
    ' The body files by is_series (0/1) in the app - the
    ' channel's internal 1/2/3 enum misfiles or refuses
    ' the write, silently (apk/API_CONFORMANCE.md S1.15).
    ' Live is not a series: 0; stream_id carries its id.
    titleType = 0
    if m.isSeries then titleType = 1
    payload = { title_id: m.videoId, title_type: titleType, stream_id: 0 }
    if m.isLive then payload.stream_id = m.videoId
    save = not m.isFavorite
    runRequest(ApiFavorite(save, m.isLive, payload, m.token), "onFavResult", "favTask")
    m.pendingFavSave = save
end sub

sub onFavResult()
    task = m.favTask
    if task = invalid or task.status = "running" then return
    m.favTask = invalid
    m.top.RemoveChild(task)
    ' Scene calls are guarded: this handler can fire after the
    ' screen was popped, when getScene() is invalid.
    scene = m.top.getScene()
    if task.status = "error" then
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
        if scene <> invalid then scene.callFunc("showError", err)
        return
    end if
    m.isFavorite = m.pendingFavSave
    refreshFavButton()
end sub

' --- episode actions (polish build 00018) -----------------------------------------
' Pressing * while an EPISODE is focused opens this episode's
' actions instead of quick search (see onKeyEvent for the
' scoping): favorite the episode, or add it to a list.
' A long OK press was the first choice, but SceneGraph gives
' no reliable press-duration signal - and OK on a list item
' already means "play it" - so * is the mechanism, and the
' Tips screen says so.
'
' Episode favorites are LOCAL (lib/EpFavs.brs): the service's
' favorites are title-level only - FavoriteRequest carries
' {title_id, title_type, stream_id} and no episode field
' (apk/API_CONFORMANCE.md S1.15) - so there is no API call
' that favorites one episode. The heart marker in the
' episode list is painted from the local store.

' The EpFavs entry for one episode record.
function currentEpFavEntry(ep as object) as object
    return {
        "seriesId": m.videoId,
        "season": GetIntCI(m.currentSeason, "season_number"),
        "episode": GetIntCI(ep, "episode_number"),
        "seriesTitle": fbSearchTitle(),
        "episodeTitle": EpisodeName(ep),
        "cover": m.cover.uri,
        "background": m.backdrop.uri
    }
end function

sub openEpisodeActions()
    idx = m.episodeList.itemFocused
    if idx < 0 or m.episodes = invalid or idx >= m.episodes.Count() then return
    ep = m.episodes[idx]
    m.epActionEp = ep
    seasonNum = GetIntCI(m.currentSeason, "season_number")
    epNum = GetIntCI(ep, "episode_number")
    favLabel = Chr(9829) + " Add to Favorite Episodes"
    if EpFavsHas(EpFavsLoad(), m.videoId, seasonNum, epNum) then favLabel = "Remove from Favorite Episodes"
    dlg = CreateObject("roSGNode", "StandardMessageDialog")
    dlg.title = "Episode " + epNum.ToStr()
    dlg.message = [EpisodeName(ep)]
    dlg.buttons = [favLabel, "Add to List", "Close"]
    dlg.ObserveField("buttonSelected", "onEpActionChosen")
    dlg.ObserveField("wasClosed", "onEpActionClosed")
    scene = m.top.getScene()
    if scene <> invalid then scene.dialog = dlg
    m.epDlg = dlg
end sub

sub onEpActionChosen()
    dlg = m.epDlg
    if dlg = invalid then return
    idx = dlg.buttonSelected
    ' Invalidate BEFORE Close (the established dialog pattern).
    m.epDlg = invalid
    dlg.Close = true
    ep = m.epActionEp
    if idx = 0 and ep <> invalid then
        favs = EpFavsLoad()
        r = EpFavsToggle(favs, currentEpFavEntry(ep))
        EpFavsSave(r.favs)
        if r.added then
            m.status.text = "Added to favorite episodes."
        else
            m.status.text = "Removed from favorite episodes."
        end if
        ' Repaint the list so the heart marker matches.
        showEpisodes(m.currentSeasonIdx)
        focusCurrent()
    else if idx = 1 and ep <> invalid then
        entry = ListsEpisodeEntry(currentListEntry(), GetIntCI(m.currentSeason, "season_number"), GetIntCI(ep, "episode_number"), EpisodeName(ep))
        if entry = invalid then
            m.status.text = "This episode cannot be saved to a list."
            focusCurrent()
        else
            openListPicker(entry, true)
        end if
    else
        focusCurrent()
    end if
end sub

sub onEpActionClosed()
    if m.epDlg <> invalid then
        m.epDlg = invalid
        focusCurrent()
    end if
end sub

' --- my lists (production build 00017) --------------------------------------------
' The Add to List button replaces the old * Watch Later
' toggle: it opens a picker of the user's lists (plus
' "New List..."), where each pick toggles this title's
' membership in that list. The button label reflects state:
' "In My List" with a check mark when the title is in at
' least one list.

sub refreshListButton()
    if m.videoId <= 0 then
        m.listBtn.text = "Add to List"
        return
    end if
    lists = ListsLoad()
    if ListsContains(lists, m.videoId).Count() > 0 then
        m.listBtn.text = "In My List " + Chr(10003)
    else
        m.listBtn.text = "Add to List"
    end if
end sub

' The entry shape stored for this title - the same shape the
' 00016 Watch Later store used (Lists.brs ListsEntry), so a
' saved title browses and opens exactly like a catalog title.
function currentListEntry() as object
    t = m.navTitle
    if m.detailName <> invalid and m.detailName <> "" then t = m.detailName
    return ListsEntry({
        "videoId": m.videoId,
        "title": t,
        "isSeries": m.isSeries,
        "isLive": m.isLive,
        "liveUrl": m.liveUrl,
        "cover": m.cover.uri,
        "background": m.backdrop.uri,
        "year": m.navYearStr
    })
end function

sub onListPressed()
    ' Lists key entries on videoId (Lists.brs ListsEntry
    ' refuses id-less entries), so a title with no id - an
    ' unresolvable live entry - is refused HERE with an honest
    ' message instead of failing inside the picker (Eden
    ' D-2). Normal live channels carry their stream_id as
    ' videoId and save fine.
    if m.openFailed = true or m.videoId <= 0 then
        m.status.text = "This title cannot be saved to a list."
        return
    end if
    openListPicker(currentListEntry(), false)
end sub

' The one list picker (production build 00017, generalised
' in polish build 00018): it serves the TITLE (Add to List
' button) and one EPISODE (* on a focused episode) alike.
' entry is the exact Lists entry to toggle; membership is
' decided by ListsEntryKey, so an episode and its series can
' sit in the same list without colliding.
sub openListPicker(entry as object, isEpisode as boolean)
    m.pickEntry = entry
    m.pickIsEpisode = isEpisode
    key = ListsEntryKey(entry)
    lists = ListsLoad()
    m.pickNames = []
    buttons = []
    for each l in lists
        m.pickNames.Push(l.name)
        if ListsContainsKey([l], key).Count() > 0 then
            buttons.Push(Chr(10003) + " " + l.name)
        else
            buttons.Push(l.name)
        end if
    end for
    buttons.Push("New List...")
    buttons.Push("Close")
    dlg = CreateObject("roSGNode", "StandardMessageDialog")
    if isEpisode then
        dlg.title = "Add Episode to List"
        dlg.message = ["Pick a list to add or remove this episode."]
    else
        dlg.title = "Add to List"
        dlg.message = ["Pick a list to add or remove this title."]
    end if
    dlg.buttons = buttons
    dlg.ObserveField("buttonSelected", "onListPickChosen")
    dlg.ObserveField("wasClosed", "onListPickClosed")
    scene = m.top.getScene()
    if scene <> invalid then scene.dialog = dlg
    m.pickDlg = dlg
end sub

sub onListPickChosen()
    dlg = m.pickDlg
    if dlg = invalid then return
    idx = dlg.buttonSelected
    ' Invalidate BEFORE Close (the established dialog pattern):
    ' wasClosed re-enters onListPickClosed and acting must
    ' happen exactly once, here.
    m.pickDlg = invalid
    dlg.Close = true
    n = m.pickNames.Count()
    if idx >= 0 and idx < n then
        name = m.pickNames[idx]
        lists = ListsLoad()
        if listHasEntry(lists, name, m.pickEntry) then
            ListsRemoveEntry(lists, name, m.pickEntry)
            ListsSave(lists)
            m.status.text = "Removed from '" + name + "'."
        else
            r = ListsAddItem(lists, name, m.pickEntry)
            if r.ok then ListsSave(lists)
            m.status.text = r.msg
        end if
        if not m.pickIsEpisode then refreshListButton()
        focusCurrent()
    else if idx = n then
        ' "New List..." - name it, create it, add the entry.
        openNewListDialog()
    else
        focusCurrent()
    end if
end sub

function listHasEntry(lists as object, name as string, entry as object) as boolean
    idx = ListsFindIndex(lists, name)
    if idx < 0 then return false
    key = ListsEntryKey(entry)
    for each e in lists[idx].items
        if ListsEntryKey(e) = key then return true
    end for
    return false
end function

sub onListPickClosed()
    if m.pickDlg <> invalid then
        m.pickDlg = invalid
        focusCurrent()
    end if
end sub

sub openNewListDialog()
    dlg = CreateObject("roSGNode", "KeyboardDialog")
    dlg.title = "Name your list"
    dlg.text = ""
    dlg.buttons = ["Create", "Cancel"]
    dlg.ObserveField("buttonSelected", "onNewListNameDone")
    dlg.ObserveField("wasClosed", "onNewListNameClosed")
    scene = m.top.getScene()
    if scene <> invalid then scene.dialog = dlg
    m.newListDlg = dlg
end sub

sub onNewListNameDone()
    dlg = m.newListDlg
    if dlg = invalid then return
    idx = dlg.buttonSelected
    name = StrTrim(dlg.text)
    m.newListDlg = invalid
    dlg.Close = true
    if idx = 0 then
        lists = ListsLoad()
        r = ListsCreate(lists, name)
        if r.ok then
            r2 = ListsAddItem(lists, name, m.pickEntry)
            ListsSave(lists)
            if r2.ok then
                m.status.text = "Added to new list '" + name + "'."
            else
                m.status.text = r2.msg
            end if
        else
            m.status.text = r.msg
        end if
        if not m.pickIsEpisode then refreshListButton()
    end if
    focusCurrent()
end sub

sub onNewListNameClosed()
    if m.newListDlg <> invalid then
        m.newListDlg = invalid
        focusCurrent()
    end if
end sub

' --- keys ---------------------------------------------------------------------------

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    ' "options" (*) scoping (polish build 00018): with focus
    ' in the EPISODE list, * opens that episode's actions
    ' (favorite / add to list) and is consumed HERE. In every
    ' other zone - and on every other screen - * is NOT
    ' handled and bubbles to the scene's quick search, as
    ' since production build 00017.
    if key = "options" and m.focusZone = "episodes" then
        openEpisodeActions()
        return true
    end if
    if key = "down" and m.focusZone = "actions" and m.isSeries and m.seasons.Count() > 0 then
        m.focusZone = "seasons"
        focusCurrent()
        return true
    else if key = "up" and m.focusZone <> "actions" then
        m.focusZone = "actions"
        focusCurrent()
        return true
    else if key = "right" and m.focusZone = "actions" then
        if m.actionIdx < 2 then m.actionIdx += 1
        focusCurrent()
        return true
    else if key = "left" and m.focusZone = "actions" then
        if m.actionIdx > 0 then
            m.actionIdx -= 1
            focusCurrent()
        else
            ' Left edge of the actions row opens the side menu.
            scene = m.top.getScene()
            if scene <> invalid then scene.callFunc("openSideMenu")
        end if
        return true
    else if key = "right" and m.focusZone = "seasons" then
        ' Same empty-list guard as onSeasonSelected: Right into
        ' a season with no episodes must not strand focus on an
        ' empty list - the key is simply not consumed here.
        if m.episodes <> invalid and m.episodes.Count() > 0 then
            m.focusZone = "episodes"
            focusCurrent()
            return true
        end if
        return false
    else if key = "left" and m.focusZone = "episodes" then
        m.focusZone = "seasons"
        focusCurrent()
        return true
    end if
    return false
end function

' Paint a DetailFields AA (from Viu, or Viu merged with the
' TMDB metadata fallback). Extracted from onDetailResult so
' the fallback paints through exactly the same code.
sub paintDetailFields(f as object, fromTmdb as boolean)
    m.detailFields = f
    m.detailName = f.name
    if f.release <> "" then
        m.titleLabel.text = f.name + " - " + f.release
    else
        m.titleLabel.text = f.name
    end if
    fitDetailsTitle()
    if f.cover <> "" then m.cover.uri = f.cover
    if f.backdrop <> "" then m.backdrop.uri = f.backdrop
    m.hasBackdrop = f.backdrop <> ""
    m.watchAny = f.watchUhd or f.watchHd or f.watchSd
    metaParts = []
    if f.runtime <> "" then metaParts.Push(f.runtime)
    if f.vote <> "" then metaParts.Push("IMDb " + f.vote)
    ' Same honesty fix as the Home hero (build 00023):
    ' the score is labelled "Rating" (the app's own
    ' label); "Rated" is reserved for a real content
    ' classification and omitted when none exists.
    if f.rating <> "" then metaParts.Push("Rating " + f.rating)
    if f.cert <> "" then metaParts.Push("Rated " + f.cert)
    if metaParts.Count() = 0 then
        m.metaLabel.text = "No metadata available for this title."
    else
        m.metaLabel.text = JoinStrings(metaParts, " • ")
    end if
    m.descLabel.text = f.description
    m.isFavorite = f.isFavorite
    refreshFavButton()
    refreshListButton()
    ' Resume: the app never reads continue_watching_time
    ' (zero call sites - apk/API_CONFORMANCE.md S1.13); the
    ' flag only marks this as a Continue title, and the
    ' position itself is fetched from the history endpoint
    ' when Play is pressed - the app's own route.
    m.needResume = f.continueWatching
    if m.needResume then m.playBtn.text = "Resume"
    m.detailCode = f.code
    ' History-save key (S1.14): series saves key title_id
    ' off the DETAIL record's title_id; movie saves off
    ' the detail record's own code.
    if m.isSeries then
        if f.titleId > 0 then m.saveTitleId = f.titleId else m.saveTitleId = ToLong(m.videoId)
    else
        c = ToLong(f.code)
        if c > 0 then m.saveTitleId = c else m.saveTitleId = ToLong(m.videoId)
    end if
    ' m.videoId is NOT overwritten from the detail record: the
    ' APK-verified contract keys detail/links off the Video
    ' model's `code` - the id this screen was opened with. A
    ' record's title_id is a different key and must not replace it.
    m.status.text = ""
    if m.isSeries then
        loadSeasons()
    else
        ' The app fetches links as part of opening the details
        ' screen (detail -> links in one flow), NOT on Play:
        ' Play is then instant, and a links failure is visible
        ' HERE, immediately, instead of hiding behind a button
        ' press (apk/V6_DETAIL_FLOW.md).
        loadLinksAtOpen()
    end if
    if fromTmdb then m.metaLabel.text = m.metaLabel.text + " • Details from TMDB"
end sub

' --- TMDB / VixSrc fallback (Public Release 1) --------------------
' Design: research/TMDB_FALLBACK_DESIGN.md. Viu stays first in
' every chain; the fallback engages only when the Viu detail is
' a stub (metadata) or the Viu links yield zero playable URLs
' (playback). The trail is narrated in the status line only.
' No credential is ever written to that surface - only step
' names, the TMDB id and hosts.

sub fbTrail(msg as string)
    if m.fbTrailText = invalid then m.fbTrailText = ""
    if m.fbTrailText <> "" then m.fbTrailText = m.fbTrailText + " -> "
    m.fbTrailText = m.fbTrailText + msg
    m.status.text = msg
end sub

function fbSearchTitle() as string
    if m.detailName <> invalid and m.detailName <> "" then return m.detailName
    if m.navTitle <> invalid then return m.navTitle
    return ""
end function

function fbSearchYear() as integer
    if m.detailFields <> invalid then
        y = GetStrCI(m.detailFields, "year")
        if y <> "" then return Val(y)
    end if
    if m.navYearStr <> invalid and m.navYearStr <> "" then return Val(m.navYearStr)
    return 0
end function

sub startTmdbResolve(mode as string)
    m.fbMode = mode
    if mode = "play" then
        fbTrail("Viu links failed - resolving TMDB...")
    else
        fbTrail("Viu detail empty - resolving TMDB...")
    end if
    cached = TmdbCacheGet(m.videoId)
    if cached > 0 then
        m.tmdbId = cached
        fbTrail("TMDB id " + cached.ToStr() + " (cached)")
        fbResolved()
        return
    end if
    title = fbSearchTitle()
    if title = "" then
        fbUnresolved()
        return
    end if
    runRequest(TmdbSearchRequest(title, fbSearchYear(), m.isSeries), "onTmdbSearchResult", "tmdbTask")
end sub

sub fbResolved()
    TmdbCacheSet(m.videoId, m.tmdbId)
    if m.fbMode = "meta" then
        fbTrail("TMDB id " + m.tmdbId.ToStr() + " - fetching TMDB details...")
        runRequest(TmdbDetailRequest(m.tmdbId, m.isSeries), "onTmdbDetailResult", "tmdbTask")
    else
        fbTrail("TMDB id " + m.tmdbId.ToStr() + " - trying VixSrc...")
        s = 0
        e = 0
        if m.fbPendingPlay <> invalid and m.fbPendingPlay.kind = "series" then
            s = m.fbPendingPlay.season
            e = m.fbPendingPlay.episode
        end if
        runRequest(VixSrcPageRequest(m.tmdbId, m.isSeries, s, e), "onVixSrcPageResult", "tmdbTask")
    end if
end sub

sub fbUnresolved()
    fbTrail("TMDB id unresolved for this title")
    if m.fbMode = "meta" then
        metaFallbackFailed()
    else
        p = m.fbPendingPlay
        m.fbPendingPlay = invalid
        scene = m.top.getScene()
        linksFailed(m.fbViuError, p, scene)
    end if
end sub

sub onTmdbSearchResult()
    task = m.tmdbTask
    if task = invalid or task.status = "running" then return
    m.tmdbTask = invalid
    m.top.RemoveChild(task)
    matched = invalid
    if task.status = "done" then
        data = ParseJsonBody(task.responseBody)
        if type(data) = "roAssociativeArray" then
            matched = TmdbPickMatch(GetArr(data, "results"), fbSearchTitle(), fbSearchYear(), m.isSeries)
        end if
    end if
    if matched <> invalid and TmdbIdOf(matched) > 0 then
        m.tmdbId = TmdbIdOf(matched)
        fbTrail("TMDB id " + m.tmdbId.ToStr())
        fbResolved()
        return
    end if
    fbTrail("TMDB API search failed - trying website search...")
    runRequest(TmdbWebSearchRequest(fbSearchTitle()), "onTmdbWebResult", "tmdbTask")
end sub

sub onTmdbWebResult()
    task = m.tmdbTask
    if task = invalid or task.status = "running" then return
    m.tmdbTask = invalid
    m.top.RemoveChild(task)
    id = 0
    if task.status = "done" then id = TmdbWebSearchId(task.responseBody, m.isSeries, fbSearchTitle(), fbSearchYear())
    if id > 0 then
        m.tmdbId = id
        fbTrail("TMDB id " + id.ToStr() + " (website search)")
        fbResolved()
        return
    end if
    fbUnresolved()
end sub

sub onTmdbDetailResult()
    task = m.tmdbTask
    if task = invalid or task.status = "running" then return
    m.tmdbTask = invalid
    m.top.RemoveChild(task)
    if task.status = "done" then
        data = ParseJsonBody(task.responseBody)
        if type(data) = "roAssociativeArray" then
            tf = TmdbDetailToFields(data, invalid)
            if tf.name <> "" then
                merged = MergeDetailFields(m.detailFields, tf)
                fbTrail("Details from TMDB")
                paintDetailFields(merged, true)
                return
            end if
        end if
    end if
    fbTrail("TMDB details unavailable")
    metaFallbackFailed()
end sub

sub metaFallbackFailed()
    m.status.text = "This title is unavailable right now."
    m.descLabel.text = "This title is unavailable right now."
end sub

sub onVixSrcPageResult()
    task = m.tmdbTask
    if task = invalid or task.status = "running" then return
    m.tmdbTask = invalid
    m.top.RemoveChild(task)
    if task.status <> "done" then
        fbTrail("VixSrc page fetch failed")
        fbUnresolvedPlay()
        return
    end if
    ex = ExtractMasterPlaylist(task.responseBody)
    streamUrl = BuildVixSrcStreamUrl(ex)
    if streamUrl = "" then
        fbTrail("VixSrc page had no playlist")
        fbUnresolvedPlay()
        return
    end if
    m.fbStreamUrl = streamUrl
    fbTrail("VixSrc playlist found - validating...")
    runRequest(VixSrcPlaylistRequest(streamUrl), "onVixSrcPlaylistResult", "tmdbTask")
end sub

sub onVixSrcPlaylistResult()
    task = m.tmdbTask
    if task = invalid or task.status = "running" then return
    m.tmdbTask = invalid
    m.top.RemoveChild(task)
    if task.status = "done" and IsPlaylistBody(task.responseBody) then
        fbTrail("VixSrc playlist OK")
        entry = VixSrcFallbackEntry(m.fbStreamUrl)
        p = m.fbPendingPlay
        m.fbPendingPlay = invalid
        if p <> invalid and p.kind = "series" then
            m.fbEpisodeNum = p.episode
            startPlayback(entry.url, p.title, p.playStart, p.episodeId, 0, p.season, [entry])
        else if p <> invalid and p.kind = "movie" then
            startPlayback(entry.url, p.title, m.resumeTime, 0, 0, 0, [entry])
        else
            ' Load-time fallback: bank the entry for Play.
            m.preUrls = [entry]
            m.preSubtitles = []
            m.pendingSubtitles = []
            m.linksState = "ready"
            refreshPlayState()
        end if
        return
    end if
    fbTrail("VixSrc playlist invalid")
    fbUnresolvedPlay()
end sub

sub fbUnresolvedPlay()
    p = m.fbPendingPlay
    m.fbPendingPlay = invalid
    scene = m.top.getScene()
    msg = m.fbViuError
    if msg = invalid or msg = "" then msg = "No playable stream was returned for this title."
    linksFailed(msg, p, scene)
end sub

' Links failure interception: the first Viu links failure of
' any kind (transport, unreadable, envelope, zero URLs) tries
' the TMDB/VixSrc fallback once; a second failure goes to the
' original linksFailed path unchanged.
sub linksFailedOrFallback(msg as string, p as dynamic, scene as dynamic)
    if m.fbTriedPlay <> true and m.isLive <> true then
        m.fbTriedPlay = true
        m.fbViuError = msg
        m.fbPendingPlay = p
        startTmdbResolve("play")
        return
    end if
    linksFailed(msg, p, scene)
end sub
