' Parser - defensive JSON handling for api.viu.rs responses.
' Rules: never crash on a missing or mistyped key; treat an envelope
' with error <> 0 as a failure carrying the server's message; accept
' the shapes the Android models describe plus the obvious wrappers.

' Parse a response body. Returns the parsed value or invalid.
' Every legitimate reply is a record or an array, so anything
' whose first non-whitespace character is not { or [ - an HTML
' error page retained from a non-2xx reply, a plain-text
' refusal, a bare scalar - is rejected here and never reaches
' ParseJson: its behaviour on malformed input is the one
' parser property no desk test can certify for the device,
' and a task thread that dies on it leaves its screen waiting
' on a status that will never change.
function ParseJsonBody(body as string) as dynamic
    if body = "" then return invalid
    i = 0
    n = Len(body)
    while i < n
        c = Mid(body, i + 1, 1)
        if c = " " or c = Chr(9) or c = Chr(10) or c = Chr(13) then
            i += 1
        else
            exit while
        end if
    end while
    if i >= n then return invalid
    c = Mid(body, i + 1, 1)
    if c <> "{" and c <> "[" then return invalid
    parsed = ParseJson(body)
    return parsed
end function

' If the value is an error envelope {error, message}, return the
' message; otherwise return "" (not an error). The error field
' is accepted as a number OR as a numeric string ("3"): a
' string-typed envelope must not fall through and be treated
' as a record - that is the stub path wearing a disguise.
function EnvelopeError(v as dynamic) as string
    if type(v) = "roAssociativeArray" and v.DoesExist("error") then
        e = v.error
        code = 0
        numeric = false
        if IsNumVal(e) then
            code = Int(e)
            numeric = true
        else if IsBoolVal(e) and e then
            code = 1
            numeric = true
        else if IsStrVal(e) and e <> "" then
            code = Val(e)
            numeric = (code <> 0) or (e = "0")
        end if
        if numeric and code <> 0 then
            if v.DoesExist("message") and IsStrVal(v.message) and v.message <> "" then
                return v.message
            end if
            return "The service returned an error."
        end if
    end if
    return ""
end function


' Boxing-proof scalar tests (Public Release 1, build 00015) -----
' THE ID BUG, TRUE ROOT CAUSE: on device, integers pulled out of
' an associative array (ParseJson output, AA literals) are BOXED
' roInt objects and type() returns "roInt" (likewise roFloat /
' roLongInteger / roString / roBoolean); the host brs interpreter
' reports "Integer" for plain values, so type-name dispatch
' passed every host check while on device EVERY numeric field
' silently read as 0. GetInterface is boxing-proof: a boxed
' roInt and a plain Integer both expose "ifInt". These helpers
' are the ONLY scalar tests the getters below may use.
function IsIntVal(v as dynamic) as boolean
    if v = invalid then return false
    if GetInterface(v, "ifInt") <> invalid then return true
    if GetInterface(v, "ifLongInt") <> invalid then return true
    return false
end function

function IsFloatVal(v as dynamic) as boolean
    if v = invalid then return false
    if GetInterface(v, "ifFloat") <> invalid then return true
    if GetInterface(v, "ifDouble") <> invalid then return true
    return false
end function

function IsNumVal(v as dynamic) as boolean
    return IsIntVal(v) or IsFloatVal(v)
end function

function IsStrVal(v as dynamic) as boolean
    if v = invalid then return false
    if GetInterface(v, "ifString") <> invalid then return true
    return false
end function

function IsBoolVal(v as dynamic) as boolean
    if v = invalid then return false
    if GetInterface(v, "ifBoolean") <> invalid then return true
    return false
end function

function IsAAVal(v as dynamic) as boolean
    return type(v) = "roAssociativeArray"
end function


' Canonical unboxes: a boxed roInt/roFloat/roBoolean pulled
' from an AA is an OBJECT, and returning it (or doing
' arithmetic on it) from a typed function is a type mismatch
' - the conversions below always yield a native value, on the
' host interpreter and on device alike. Int() unboxes every
' numeric flavour; FormatJson renders a boxed bool/float
' exactly, and Val() parses it back native.
function UnboxInt(v as dynamic) as integer
    if v = invalid then return 0
    return Int(v)
end function

function UnboxLong(v as dynamic) as longinteger
    if v = invalid then return 0&
    if GetInterface(v, "ifLongInt") <> invalid then
        ' Preserve full 64-bit range: accumulate the decimal
        ' rendering digit by digit into a native LongInteger
        ' (Int()/Val() would truncate or round past 2^31).
        txt = FormatJson(v)
        acc = 0&
        neg = false
        for i = 0 to Len(txt) - 1
            ch = Mid(txt, i + 1, 1)
            if ch = "-" then
                neg = true
            else if Asc(ch) >= 48 and Asc(ch) <= 57 then
                acc = acc * 10 + (Asc(ch) - 48)
            end if
        end for
        if neg then acc = -acc
        return acc
    end if
    return Int(v) * 1&
end function

function UnboxFloat(v as dynamic) as float
    if v = invalid then return 0.0
    return Val(FormatJson(v))
end function

function UnboxBool(v as dynamic) as boolean
    if v = invalid then return false
    return LCase(FormatJson(v)) = "true"
end function

' Safe typed getters -------------------------------------------------

function GetStr(aa as dynamic, key as string) as string
    if type(aa) = "roAssociativeArray" and aa.DoesExist(key) then
        v = aa[key]
        if IsStrVal(v) then return v
        if IsNumVal(v) then return v.ToStr()
    end if
    return ""
end function

function GetInt(aa as dynamic, key as string) as integer
    if type(aa) = "roAssociativeArray" and aa.DoesExist(key) then
        v = aa[key]
        if IsNumVal(v) then return UnboxInt(v)
        if IsStrVal(v) and v <> "" then return Val(v)
    end if
    return 0
end function

function GetLong(aa as dynamic, key as string) as longinteger
    ' Every path coerces through * 1& : returning a plain Integer
    ' or Double from a LongInteger-typed function is a runtime
    ' type mismatch (the test interpreter faults on it, and the
    ' device enforces return types too). This sits on the
    ' resume/playStart path, so it has to be exact.
    if type(aa) = "roAssociativeArray" and aa.DoesExist(key) then
        v = aa[key]
        if IsNumVal(v) then return UnboxLong(v)
        if IsStrVal(v) and v <> "" then return Val(v) * 1&
    end if
    return 0&
end function

' Case-insensitive-scan lookup (V8): exact key first, then a
' scan of the AA's actual stored keys compared case-insensitively.
' Why this exists: an AA's case behaviour depends on how it was
' CREATED - ParseJson returns case-SENSITIVE AAs by default
' (Roku docs, Global utility functions), literals are
' case-insensitive, and the two kinds flow through the same
' getters. A value stored under "videoid" (or any case variant)
' is invisible to an exact-case DoesExist on a case-sensitive AA
' but visible here. Used on the navigation-param receive path,
' where build 00013 proved an id can arrive unreadable even
' after the sender quoted its keys and the receiver parsed
' case-insensitively - defense that does not depend on either
' side's AA flavour.
function LookupCI(aa as dynamic, key as string) as dynamic
    if type(aa) <> "roAssociativeArray" then return invalid
    if aa.DoesExist(key) then return aa[key]
    lk = LCase(key)
    for each k in aa
        if LCase(k) = lk then return aa[k]
    end for
    return invalid
end function

function GetIntCI(aa as dynamic, key as string) as integer
    v = LookupCI(aa, key)
    if v = invalid then return 0
    if IsNumVal(v) then return UnboxInt(v)
    if IsStrVal(v) and v <> "" then return Val(v)
    return 0
end function

function GetStrCI(aa as dynamic, key as string) as string
    v = LookupCI(aa, key)
    if v = invalid then return ""
    if IsStrVal(v) then return v
    if IsNumVal(v) then return v.ToStr()
    return ""
end function

function GetBoolCI(aa as dynamic, key as string) as boolean
    v = LookupCI(aa, key)
    if v = invalid then return false
    if IsBoolVal(v) then return UnboxBool(v)
    if IsIntVal(v) then return UnboxInt(v) <> 0
    if IsStrVal(v) then return LCase(v) = "true" or v = "1"
    return false
end function

function GetLongCI(aa as dynamic, key as string) as longinteger
    v = LookupCI(aa, key)
    if v = invalid then return 0&
    if IsNumVal(v) then return UnboxLong(v)
    if IsStrVal(v) and v <> "" then return Val(v) * 1&
    return 0&
end function

function GetBool(aa as dynamic, key as string) as boolean
    if type(aa) = "roAssociativeArray" and aa.DoesExist(key) then
        v = aa[key]
        if IsBoolVal(v) then return UnboxBool(v)
        if IsIntVal(v) then return UnboxInt(v) <> 0
        if IsStrVal(v) then return LCase(v) = "true" or v = "1"
    end if
    return false
end function

function GetArr(aa as dynamic, key as string) as object
    if type(aa) = "roAssociativeArray" and aa.DoesExist(key) then
        v = aa[key]
        if type(v) = "roArray" then return v
    end if
    return []
end function

' First non-empty string among several candidate keys - the live
' service does not always use the exact key names the Android
' models suggest, so record mapping accepts the plausible aliases.
function FirstStr(aa as dynamic, keys as object) as string
    for each k in keys
        v = GetStr(aa, k)
        if v <> "" then return v
    end for
    for each k in keys
        v = GetStrCI(aa, k)
        if v <> "" then return v
    end for
    return ""
end function

' Peel wrappers off a single-record response: a bare record, a
' record under data/result/video/detail/movie/item, or a
' single-element array of records. Hardware history: the detail
' reply parsed as an unexplained stub ("1969 / IMDb NA") under two
' different id strategies, which is exactly what reading fields
' off a wrapper looks like. Descends only while the outer level
' carries no name/title of its own.
function UnwrapRecord(v as dynamic) as dynamic
    cur = v
    for i = 0 to 2
        if type(cur) = "roArray" then
            if cur.Count() > 0 and type(cur[0]) = "roAssociativeArray" then
                cur = cur[0]
            else
                return cur
            end if
        else if type(cur) = "roAssociativeArray" then
            moved = false
            if GetStr(cur, "name") = "" and GetStr(cur, "title") = "" then
                for each k in ["data", "result", "video", "detail", "movie", "item"]
                    if cur.DoesExist(k) and type(cur[k]) = "roAssociativeArray" then
                        cur = cur[k]
                        moved = true
                        exit for
                    end if
                end for
            end if
            if not moved then return cur
        else
            return cur
        end if
    end for
    return cur
end function

' Catalog items ------------------------------------------------------

' The id every detail/links call keys off is the Video model's
' "code" field: the Android app passes Video.getCode() into
' CallMovieDetail, CallMovieLinks and CallSeriesLinks (verified in
' the APK bytecode, and confirmed on hardware - with any other key
' the channel fetched detail/links for id 0 and playback failed).
' title_id / id / stream_id stay as fallbacks for lists that omit it.
function VideoId(v as object) as integer
    ' "code" is read case-insensitively (LookupCI) as well as
    ' exactly: the item AA comes from ParseJson, whose AAs are
    ' case-sensitive by default, so any case drift in the wire
    ' key would otherwise zero the id while title/cover (read
    ' through alias lists) still render - the exact symptom
    ' pattern of builds 00012/00013. The alias fallbacks cover
    ' list shapes that name the id differently; the app's Video
    ' model itself carries only "code" (APP_INVENTORY S3).
    id = GetIntCI(v, "code")
    if id = 0 then id = GetInt(v, "title_id")
    if id = 0 then id = GetInt(v, "id")
    if id = 0 then id = GetInt(v, "stream_id")
    if id = 0 then id = GetIntCI(v, "video_id")
    if id = 0 then id = GetIntCI(v, "movie_id")
    if id = 0 then id = GetIntCI(v, "content_id")
    if id = 0 then id = GetIntCI(v, "item_id")
    if id = 0 then id = GetIntCI(v, "video_code")
    if id = 0 then id = VideoIdScan(v)
    return id
end function

' Normalized-key scan (build 00015 insurance): lowercase each
' stored key and strip "_" so "videoId", "VIDEO_ID" and
' "Video Id"-style drift all normalise onto the candidate set;
' then descend ONE level into nested AA values (some list
' shapes wrap the record). Existing preference order in
' VideoId runs first; this only fires when it found nothing.
function NormalizeKeyName(k as string) as string
    return LCase(k).Replace("_", "")
end function

function VideoIdScan(v as dynamic) as integer
    if type(v) <> "roAssociativeArray" then return 0
    targets = { "code": true, "videoid": true, "titleid": true, "id": true, "streamid": true, "movieid": true, "contentid": true, "itemid": true, "videocode": true }
    for each k in v
        if targets.DoesExist(NormalizeKeyName(k)) then
            n = ToLong(v[k])
            if n <> 0 then return Int(n)
        end if
    end for
    for each k in v
        inner = v[k]
        if type(inner) = "roAssociativeArray" then
            for each k2 in inner
                if targets.DoesExist(NormalizeKeyName(k2)) then
                    n = ToLong(inner[k2])
                    if n <> 0 then return Int(n)
                end if
            end for
        end if
    end for
    return 0
end function

function IsSeriesVideo(v as object) as boolean
    return GetIntCI(v, "is_series") <> 0
end function

function IsLiveVideo(v as object) as boolean
    return GetIntCI(v, "is_live") <> 0
end function

' Unwrap list responses: bare array, {items:[...]}, or {data:[...]}.
function UnwrapList(v as dynamic) as object
    if type(v) = "roArray" then return v
    if type(v) = "roAssociativeArray" then
        for each k in ["items", "data", "results", "channels", "rows", "videos", "list"]
            items = GetArr(v, k)
            if items.Count() > 0 then return items
        end for
    end if
    return []
end function

' Plain-AA form of a catalog Video, with alias-tolerant field
' reads. The hand-built poster walls (Home / Grid screens) consume
' these instead of ContentNodes, so what renders is exactly what
' parsed - a screen can never be silently blank when data arrived.
function VideoToAA(v as object) as object
    ' CamelCase keys are quoted so the AA carries the exact
    ' spelling the screens' nav-param builders read (on device
    ' an unquoted literal key is stored lowercase - V7_NOTES).
    return {
        "title": FirstStr(v, ["title", "name"]),
        "cover": FirstStr(v, ["cover", "poster", "image", "thumbnail", "img"]),
        "background": FirstStr(v, ["background", "backdrop", "image_landscape"]),
        "year": FirstStr(v, ["year", "release_year"]),
        "videoId": VideoId(v),
        "isSeries": IsSeriesVideo(v),
        "isLive": IsLiveVideo(v),
        "liveUrl": GetStr(v, "live_url"),
        ' Resume data (build 00024): history / continue-
        ' watching records carry the viewer's place in
        ' MILLISECONDS (see the units note at MsToSeconds).
        ' The poster walls turn it into a Netflix-style
        ' progress bar via ResumeFraction; catalog rows
        ' simply read 0 and show no bar.
        "resumePos": ResumePosMs(v),
        "resumeDur": ResumeDurMs(v)
    }
end function

' The viewer's position inside a history record, in ms.
' Key spellings follow the verified wire shapes (the save
' payload's cur_time / total_time pair, the detail
' record's continue_watching_time) plus tolerant aliases.
function ResumePosMs(v as object) as longinteger
    for each k in ["cur_time", "current_time", "continue_watching_time", "watch_time", "position_ms"]
        n = GetLongCI(v, k)
        if n > 0 then return n
    end for
    return 0&
end function

function ResumeDurMs(v as object) as longinteger
    for each k in ["total_time", "duration_ms", "total_duration", "duration_time"]
        n = GetLongCI(v, k)
        if n > 0 then return n
    end for
    return 0&
end function

' Resume progress as a 0..1 fraction for the poster bar.
' Honest edges: no duration or no position means NO bar
' (0), and a finished title (position at/past the end)
' also reads 0 - there is nothing left to resume.
function ResumeFraction(posMs as longinteger, durMs as longinteger) as float
    if durMs <= 0 or posMs <= 0 then return 0.0
    if posMs >= durMs then return 0.0
    f = (posMs * 1.0) / durMs
    if f < 0.0 then return 0.0
    if f > 1.0 then return 1.0
    return f
end function

function VideosToAAs(items as object) as object
    out = []
    if type(items) = "roArray" then
        for each v in items
            if type(v) = "roAssociativeArray" then out.Push(VideoToAA(v))
        end for
    end if
    return out
end function

' Parse the home response into [{header, items: [VideoToAA]}].
' Row items are accepted under items/videos/list/data/movies/
' titles/results; rows with no readable items are dropped, so the
' caller can report an honest "0 titles" instead of blank rows.
function ParseHomeRows(data as dynamic) as object
    rows = []
    for each rowAA in UnwrapList(data)
        if type(rowAA) = "roAssociativeArray" then
            items = []
            for each k in ["items", "videos", "list", "data", "movies", "titles", "results"]
                items = GetArr(rowAA, k)
                if items.Count() > 0 then exit for
            end for
            videos = VideosToAAs(items)
            if videos.Count() > 0 then
                rows.Push({
                    header: FirstStr(rowAA, ["header", "title", "name"]),
                    items: videos
                })
            end if
        end if
    end for
    return rows
end function

' The display year for a detail record: "release" may be a plain
' year, a date string ("2019-05-01"), or a Unix timestamp in
' seconds (epoch 0 renders as 1969 in US timezones - one candidate
' explanation for the stub metadata seen on hardware).
function DetailYear(d as object) as string
    rel = GetStrCI(d, "release")
    if rel = "" then rel = GetStrCI(d, "year")
    if rel = "" then return ""
    if InStr(1, rel, "-") = 5 then
        y = Left(rel, 4)
        if Val(y) > 0 then return y
    end if
    if Len(rel) = 4 then return rel
    secs = Val(rel)
    ' Only a plausible release timestamp (1973..2100) earns the
    ' conversion: a longer digit string (a millisecond value, a
    ' corrupt field) would hand FromSeconds a number no
    ' calendar answer can justify, so it falls through and is
    ' shown verbatim instead.
    if secs > 100000000 and secs < 4102444800 then
        dt = CreateObject("roDateTime")
        dt.FromSeconds(secs)
        return dt.GetYear().ToStr()
    end if
    return rel
end function

' Map a detail response (any known wrapper) to display fields.
function DetailFields(data as dynamic) as object
    rec = UnwrapRecord(data)
    if type(rec) <> "roAssociativeArray" then rec = {}
    return {
        name: FirstStr(rec, ["name", "title"]),
        description: FirstStr(rec, ["description", "synopsis", "plot", "overview", "desc"]),
        cover: FirstStr(rec, ["cover", "poster", "image"]),
        backdrop: FirstStr(rec, ["backdrop", "background"]),
        year: DetailYear(rec),
        release: GetStr(rec, "release"),
        "watchUhd": GetStrCI(rec, "uhd") = "1",
        "watchHd": GetStrCI(rec, "hd") = "1",
        "watchSd": GetStrCI(rec, "sd") = "1",
        "watchTrailer": GetStrCI(rec, "trailer") = "1",
        runtime: GetStrCI(rec, "runtime"),
        vote: FirstStr(rec, ["imdb_vote", "imdb"]),
        rating: GetStrCI(rec, "rating"),
        ' Content classification (build 00023): the field
        ' lists verified against the app (apk/V6_DETAIL_
        ' FLOW.md S1, API_SPEC "Key models") carry NO
        ' classification on the Viu record - `rating` is a
        ' third-party SCORE the app renders as "Rating:",
        ' and builds before 00023 mislabelled that score
        ' as "Rated X" in the meta line (the owner's photo:
        ' "IMDb 6.4 - Rated 6.8" for the Grinch, two scores
        ' and no classification at all). The mapping below
        ' reads a classification ONLY from a field that
        ' actually carries one (the TMDB merge supplies it
        ' via TmdbDetailToFields, from TMDB's release_dates
        ' / content_ratings); when it is empty the screens
        ' OMIT "Rated" rather than substituting a score.
        cert: FirstStr(rec, ["certification", "content_rating", "mpaa_rating", "age_rating", "rated", "classification"]),
        "isFavorite": GetBoolCI(rec, "is_favorite"),
        "continueWatching": GetBoolCI(rec, "continue_watching"),
        "continueTime": GetLongCI(rec, "continue_watching_time"),
        "titleId": GetIntCI(rec, "title_id"),
        code: GetStrCI(rec, "code")
    }
end function

' Collect every playable URL from a VideoLinks AA, best first.
' Order: the documented quality keys in the app's precedence (hd, sd, uhd), then any other
' key ending in "_link", then any string value that simply looks
' like a stream URL. The trailer is never a playback candidate,
' and a nested {links:...} / {data:...} wrapper is searched too.
' The player walks this list as a fallback chain, so one dead or
' malformed rendition no longer ends playback.
function PickStreamUrls(links as object) as object
    out = []
    if type(links) <> "roAssociativeArray" then return out
    seen = {}
    for each key in QualityOrder()
        u = GetStr(links, key)
        if u <> "" and not seen.DoesExist(u) then
            out.Push(u)
            seen[u] = true
        end if
    end for
    for each key in links
        if LCase(key) <> "trailer_url" and Right(LCase(key), 5) = "_link" then
            u = GetStr(links, key)
            if LooksLikeStreamUrl(u) and not seen.DoesExist(u) then
                out.Push(u)
                seen[u] = true
            end if
        end if
    end for
    for each key in links
        if LCase(key) <> "trailer_url" then
            u = GetStr(links, key)
            if LooksLikeStreamUrl(u) and not seen.DoesExist(u) then
                out.Push(u)
                seen[u] = true
            end if
        end if
    end for
    if out.Count() = 0 then
        for each wrapKey in ["links", "data", "result"]
            inner = links[wrapKey]
            if type(inner) = "roAssociativeArray" then
                for each u in PickStreamUrls(inner)
                    out.Push(u)
                end for
                if out.Count() > 0 then exit for
            end if
        end for
    end if
    return out
end function

function PickStreamUrl(links as object) as string
    urls = PickStreamUrls(links)
    if urls.Count() > 0 then return urls[0]
    return ""
end function

function LooksLikeStreamUrl(u as string) as boolean
    if Left(u, 4) <> "http" then return false
    l = LCase(u)
    return InStr(1, l, ".m3u8") > 0 or InStr(1, l, ".mp4") > 0 or InStr(1, l, ".mpd") > 0
end function

' Subtitle sidecars from a VideoLinks AA, shaped for the Video
' node's content: [{url, language, description}].
function Iso6391ToRoku(code as string) as string
    ' Build 00025 subtitle fix, part 1. The service reports
    ' subtitle languages as ISO 639-1 TWO-letter codes
    ' (iso_lang: "en", "es"). Roku's SubtitleTracks contract
    ' requires the ISO 639-2/B THREE-letter code ("eng") -
    ' the OS matches the caption track to the audio/system
    ' language by that code, and a two-letter value simply
    ' never matches, so the track can sit in the picker,
    ' be "selected", and still never render (the owner's
    ' 00024 report: subtitles chosen, nothing on screen).
    ' Map the common 639-1 codes to their 639-2/B forms;
    ' a value that already has three letters passes through
    ' lowercased, and an unknown short code passes through
    ' unchanged (honest: the OS ignores what it cannot
    ' match, and the picker still labels it by Description).
    c = LCase(code.Trim())
    if Len(c) = 3 then return c
    ' (The table is NOT named m: m is the component global
    ' in BrightScript, and a local named m silently breaks
    ' the lookups - the host suite caught exactly that.)
    langMap = {
        "en": "eng", "es": "spa", "fr": "fre", "de": "ger",
        "it": "ita", "pt": "por", "ru": "rus", "ja": "jpn",
        "ko": "kor", "zh": "chi", "ar": "ara", "hi": "hin",
        "nl": "dut", "sv": "swe", "no": "nor", "da": "dan",
        "fi": "fin", "pl": "pol", "tr": "tur", "th": "tha",
        "id": "ind", "ms": "may", "vi": "vie", "uk": "ukr",
        "cs": "cze", "el": "gre", "he": "heb", "fa": "per",
        "ur": "urd", "bn": "ben", "ta": "tam", "te": "tel",
        "tl": "tgl", "fil": "tgl", "ro": "rum", "hu": "hun",
        "bg": "bul", "hr": "hrv", "sr": "srp", "sk": "slo",
        "sl": "slv", "et": "est", "lv": "lav", "lt": "lit"
    }
    if langMap.DoesExist(c) then return langMap[c]
    return c
end function

function ExtractSubtitles(links as object) as object
    out = []
    if type(links) <> "roAssociativeArray" then return out
    subs = GetArr(links, "subtitles")
    for each s in subs
        u = GetStrCI(s, "URL")
        if u = "" then u = GetStrCI(s, "url")
        if u <> "" then
            ' Emitted in Roku's SubtitleTracks shape directly:
            ' {Language, Description, TrackName}, TrackName being
            ' the caption file URL - PlayerScreen assigns these
            ' to content.SubtitleTracks unchanged. Language goes
            ' through Iso6391ToRoku (build 00025): the service's
            ' two-letter iso_lang violated Roku's three-letter
            ' contract and the tracks never rendered.
            out.Push({
                "TrackName": u,
                "Language": Iso6391ToRoku(GetStrCI(s, "iso_lang")),
                "Description": GetStrCI(s, "display_language")
            })
        end if
    end for
    return out
end function

function ExtractTrailerUrl(links as object) as string
    ' Build 00025 hero trailer previews. The service's links
    ' payload carries a first-class trailer_url field next to
    ' the quality links (API_SPEC.md; the app registers it as
    ' a playable source of its own - "trailer" in its source
    ' precedence, never mixed into the feature chain). It is
    ' a direct file on the service CDN, so the hero preview
    ' needs no third-party resolver. Returns "" when the
    ' title has no trailer or the value is not stream-shaped
    ' (the caller then simply never arms a preview).
    if type(links) <> "roAssociativeArray" then return ""
    u = GetStrCI(links, "trailer_url")
    if u <> "" and LooksLikeStreamUrl(u) then return u
    return ""
end function

function TrailerDue(settleMs as integer, nowMs as integer) as boolean
    ' Pure hover-timing rule for the hero trailer preview:
    ' the preview may start once the focus has been settled
    ' on one title for a full 5 seconds. Kept pure so the
    ' host suite can pin the boundary exactly.
    if settleMs <= 0 then return false
    return (nowMs - settleMs) >= 5000
end function

' History time units (VERIFIED, apk/APP_INVENTORY.md): the
' service's history and continue-watching times are
' MILLISECONDS - the app sends and consumes them in ms.
' The Roku Video node works in SECONDS (position, duration,
' PlayStart). Convert at exactly these boundaries and
' nowhere else: every history value on the wire is ms,
' every value inside the player is seconds. (The channel
' originally used seconds on the wire - a 1000x divergence:
' our saves resumed at ~0 and app-side positions read as
' ~41 days.)
function MsToSeconds(ms as longinteger) as longinteger
    if ms <= 0 then return 0&
    return ms \ 1000
end function

function SecondsToMs(sec as dynamic) as longinteger
    if sec = invalid then return 0&
    return Int(sec * 1000) * 1&
end function

' Tolerant numeric coercion for ids that arrive as numbers
' on some paths and numeric strings on others.
function ToLong(v as dynamic) as longinteger
    if v = invalid then return 0&
    if IsStrVal(v) then return Int(Val(v)) * 1&
    if IsNumVal(v) then return UnboxLong(v)
    return 0&
end function

' Roku Video wants "hls" for .m3u8, "mp4" for progressive files.
function StreamFormat(url as string) as string
    if InStr(1, LCase(url), ".m3u8") > 0 then return "hls"
    if InStr(1, LCase(url), ".mpd") > 0 then return "dash"
    return "mp4"
end function

' Trim whitespace from both ends.
function StrTrim(s as string) as string
    start = 0
    while start < Len(s) and (Mid(s, start + 1, 1) = " " or Mid(s, start + 1, 1) = Chr(9))
        start += 1
    end while
    finish = Len(s)
    while finish > start and (Mid(s, finish, 1) = " " or Mid(s, finish, 1) = Chr(9))
        finish -= 1
    end while
    if finish <= start then return ""
    return Mid(s, start + 1, finish - start)
end function

function GetFloatCI(aa as dynamic, key as string) as float
    v = LookupCI(aa, key)
    if v = invalid then return 0.0
    if IsNumVal(v) then return UnboxFloat(v)
    if IsStrVal(v) and v <> "" then return Val(v)
    return 0.0
end function
