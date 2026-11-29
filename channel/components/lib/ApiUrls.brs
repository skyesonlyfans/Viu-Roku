' ApiUrls - builds request AAs for ApiTask from the recovered API
' spec (see apk/API_SPEC.md). Every authenticated GET carries the
' session token as the final path segment, exactly as the Android
' app builds it. Each builder returns {url, method, body} where
' body is "" for GETs.

function ReqGet(path as string) as object
    return { url: ApiBase() + path, method: "GET", body: "" }
end function

function ReqPost(path as string, payload as object) as object
    return { url: ApiBase() + path, method: "POST", body: FormatJson(payload) }
end function

function ApiCheckService() as object
    return ReqGet("checkservice/")
end function

function ApiLogin(email as string, password as string) as object
    ' VERIFIED body shape: LoginApiCallRequest{user, password}.
    return ReqPost("authenticate", { user: email, password: password })
end function

function ApiAccountInfo(token as string) as object
    return ReqGet("accountinfo/" + token)
end function

function ApiLogout(token as string) as object
    return ReqGet("logout/" + token)
end function

function ApiHome(token as string) as object
    return ReqGet("home/" + token)
end function

function ApiSorting(token as string) as object
    return ReqGet("getMovieSorting/" + token)
end function

function ApiListByTag(tag as string, page as integer, token as string) as object
    return ReqGet("list/" + tag + "/" + page.ToStr() + "/" + token)
end function

function ApiSearch(query as string, token as string) as object
    ' Encoding decision (V6, see V6_NOTES.md): the app appends
    ' the query raw IN CODE, but OkHttp canonicalises the URL
    ' when building the request, so spaces and reserved
    ' characters go ON THE WIRE percent-encoded
    ' (apk/V6_SEARCH.md). The server therefore provably accepts
    ' encoded segments - it receives them from the app daily -
    ' while a literal space inside a roUrlTransfer URL is the
    ' one form no working client ever sends and the risky one
    ' for the transfer itself. Wire parity wins over code
    ' parity: the query is percent-encoded here.
    return ReqGet("search/" + UrlEscape(query) + "/" + token)
end function

function ApiMovieDetail(id as integer, token as string) as object
    return ReqGet("movie/detail/" + id.ToStr() + "/" + token)
end function

function ApiMovieLinks(id as integer, token as string) as object
    return ReqGet("movie/links/" + id.ToStr() + "/" + token)
end function

function ApiSeriesSeasons(id as integer, token as string) as object
    return ReqGet("seasons/v2/" + id.ToStr() + "/" + token)
end function

function ApiSeriesLinks(titleId as integer, season as integer, episode as integer, token as string) as object
    return ReqGet(SeriesLinksPath(titleId, season, episode, token))
end function

function ApiHistoryPosition(isSeries as integer, code as dynamic, episodeNumber as integer, token as string) as object
    return ReqGet(HistoryPositionPath(isSeries, code, episodeNumber, token))
end function

function ApiSaveHistory(payload as object, token as string) as object
    ' HistoryRequest{title_id, title_type, episode_id, cur_time, total_time}
    req = ReqPost("save/history/", payload)
    req.url = ApiBase() + "save/history/" + token
    return req
end function

function ApiFavorite(save as boolean, isLive as boolean, payload as object, token as string) as object
    ' FavoriteRequest{title_id, title_type, stream_id}; the app uses
    ' save/favorite/ + remove/favorite/, with stream/ variants for live.
    path = "save/favorite/"
    if not save then path = "remove/favorite/"
    if isLive then
        if save then path = "save/stream/favorite/" else path = "remove/stream/favorite/"
    end if
    req = ReqPost(path, payload)
    req.url = ApiBase() + path + token
    return req
end function

function ApiLiveLinks(streamId as integer, token as string) as object
    return ReqGet("live-tv/links/" + streamId.ToStr() + "/" + token)
end function

function ApiEpgTags(token as string) as object
    ' VERIFIED (apk/V6_FLOWS_2.md S5.2): the guide's categories
    ' come from epg_tags.php - a bare array of
    ' Tag{displayname, parameter_name}.
    return { url: EpgBase() + "epg_tags.php?token=" + token, method: "GET", body: "" }
end function

function ApiEpg(token as string, tag as string) as object
    ' VERIFIED (apk/V6_FLOWS_2.md S5.3): CallGetEPGV3 builds
    ' epgjson.php?token={token}&tag={tag} - the tag is the
    ' chosen Tag's parameter_name ("" for the unfiltered list).
    return { url: EpgBase() + "epgjson.php?token=" + token + "&tag=" + UrlEscape(tag), method: "GET", body: "" }
end function

' Percent-encoding for path segments (search queries),
' trimmed to OkHttp's canonical path-segment set - the app
' appends the query raw and OkHttp canonicalises on the
' wire (apk/V6_SEARCH.md), so the channel matches the WIRE
' bytes: controls, space, and  " # % / ? < > \ ^ ` { | } [ ]
' are encoded; everything else printable stays raw,
' including the apostrophe OkHttp leaves alone (an earlier
' superset encoding sent %27 where the app sends ').
' Non-ASCII characters are encoded as their UTF-8 bytes.
function UrlEscape(s as string) as string
    encodeSet = " " + Chr(34) + "#%/?<>" + Chr(92) + "^`{}|[]"
    out = ""
    for i = 0 to Len(s) - 1
        ch = Mid(s, i + 1, 1)
        code = Asc(ch)
        if code < 33 or code = 127 or Instr(1, encodeSet, ch) > 0 then
            out += "%" + Hex2(code)
        else if code > 127 then
            if code < 2048 then
                out += "%" + Hex2(192 + (code \ 64))
                out += "%" + Hex2(128 + (code mod 64))
            else
                out += "%" + Hex2(224 + (code \ 4096))
                out += "%" + Hex2(128 + ((code \ 64) mod 64))
                out += "%" + Hex2(128 + (code mod 64))
            end if
        else
            out += ch
        end if
    end for
    return out
end function

function Hex2(n as integer) as string
    digits = "0123456789ABCDEF"
    hi = (n \ 16) and 15
    lo = n and 15
    return Mid(digits, hi + 1, 1) + Mid(digits, lo + 1, 1)
end function
