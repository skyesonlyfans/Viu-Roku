' EpFavs - favorite EPISODES (polish build 00018).
'
' The service's favorites are title-level: FavoriteRequest is
' {title_id, title_type, stream_id} with no episode field
' anywhere in the app evidence (apk/API_CONFORMANCE.md S1.15),
' and the app's own series screen offers favorites for the
' series, never per episode. So episode favorites are stored
' LOCALLY, in the channel registry section ("viu") under the
' key "epfavs": FormatJson of an array of
'   { "seriesId", "season", "episode", "seriesTitle",
'     "episodeTitle", "cover", "background" }
' newest first, capped at 200. They show as a heart marker in
' the Details episode list and nowhere else - they do not
' touch the service account.
'
' The data functions are PURE (arrays and raw strings only),
' like Lists.brs, so the host suite can exercise them; only
' EpFavsLoad/EpFavsSave touch the registry, which returns
' invalid under the host interpreter (the Session.brs limit).

function EpFavsCap() as integer
    return 200
end function

' Identity of one episode favorite.
function EpFavKey(seriesId as integer, season as integer, episode as integer) as string
    return seriesId.ToStr() + ":" + season.ToStr() + ":" + episode.ToStr()
end function

function EpFavEntryKey(entry as object) as string
    return EpFavKey(GetIntCI(entry, "seriesId"), GetIntCI(entry, "season"), GetIntCI(entry, "episode"))
end function

' Validate/normalise one favorite entry. Returns invalid for
' an entry with no usable series id or episode number.
function EpFavEntry(item as object) as dynamic
    if type(item) <> "roAssociativeArray" then return invalid
    sid = GetIntCI(item, "seriesId")
    ep = GetIntCI(item, "episode")
    if sid = 0 or ep = 0 then return invalid
    return {
        "seriesId": sid,
        "season": GetIntCI(item, "season"),
        "episode": ep,
        "seriesTitle": GetStrCI(item, "seriesTitle"),
        "episodeTitle": GetStrCI(item, "episodeTitle"),
        "cover": GetStrCI(item, "cover"),
        "background": GetStrCI(item, "background")
    }
end function

function EpFavsClean(raw as dynamic) as object
    out = []
    if type(raw) = "roArray" then
        for each e in raw
            if out.Count() >= EpFavsCap() then exit for
            entry = EpFavEntry(e)
            if entry <> invalid then out.Push(entry)
        end for
    end if
    return out
end function

function EpFavsFromJson(raw as dynamic) as object
    if not IsStrVal(raw) or raw = "" then return []
    return EpFavsClean(ParseJsonBody(raw))
end function

function EpFavsToJson(favs as object) as string
    return FormatJson(favs)
end function

function EpFavsHas(favs as object, seriesId as integer, season as integer, episode as integer) as boolean
    want = EpFavKey(seriesId, season, episode)
    for each e in favs
        if EpFavEntryKey(e) = want then return true
    end for
    return false
end function

' Toggle one episode favorite. Result AA: {favs, added} -
' added=true when the episode is a favorite after the call.
' New favorites go first (newest first, like the lists).
function EpFavsToggle(favs as object, item as object) as object
    entry = EpFavEntry(item)
    if entry = invalid then return { "favs": favs, "added": false }
    want = EpFavEntryKey(entry)
    kept = []
    found = false
    for each e in favs
        if EpFavEntryKey(e) = want then
            found = true
        else
            kept.Push(e)
        end if
    end for
    if found then return { "favs": kept, "added": false }
    kept.Unshift(entry)
    while kept.Count() > EpFavsCap()
        kept.Pop()
    end while
    return { "favs": kept, "added": true }
end function

' --- registry wrappers (the only registry-touching code) ----

function EpFavsLoad() as object
    sec = CreateObject("roRegistrySection", SessionSection())
    if sec = invalid then return []
    return EpFavsFromJson(sec.Read("epfavs"))
end function

function EpFavsSave(favs as object) as void
    sec = CreateObject("roRegistrySection", SessionSection())
    if sec = invalid then return
    sec.Write("epfavs", EpFavsToJson(favs))
    sec.Flush()
end function
