' TmdbFallback - Public Release 1 TMDB/VixSrc fallback.
' Implements research/TMDB_FALLBACK_DESIGN.md: ONLY provider
' server 1 (Rakan / VixSrc) ships; servers 2-6 are excluded
' with documented reasons in that doc and are NOT implemented.
' All functions here are pure and host-testable except the two
' registry cache helpers at the bottom. Stream URLs are never
' cached (they are tokenised and expire); only the resolved
' TMDB id is cached, once per Viu code.


function TmdbJoinStrings(parts as object, sep as string) as string
    out = ""
    for i = 0 to parts.Count() - 1
        if i > 0 then out += sep
        out += parts[i]
    end for
    return out
end function

' --- TMDB search / matching ------------------------------------

function TmdbSearchUrl(query as string, year as integer, isSeries as boolean) as string
    q = UrlEscape(query).Replace("&", "%26")
    if isSeries then
        u = TmdbApiBase() + "search/tv?query=" + q + "&language=en-US"
        if year > 0 then u = u + "&first_air_date_year=" + year.ToStr()
    else
        u = TmdbApiBase() + "search/movie?query=" + q + "&language=en-US"
        if year > 0 then u = u + "&primary_release_year=" + year.ToStr()
    end if
    return u
end function

function TmdbDetailUrl(tmdbId as integer, isSeries as boolean) as string
    kind = "movie"
    if isSeries then kind = "tv"
    return TmdbApiBase() + kind + "/" + tmdbId.ToStr() + "?language=en-US&append_to_response=credits,release_dates,content_ratings"
end function

function TmdbNormalizeTitle(s as string) as string
    t = LCase(s)
    out = ""
    for i = 0 to Len(t) - 1
        ch = Mid(t, i + 1, 1)
        code = Asc(ch)
        if (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or ch = " " then out += ch
    end for
    ' Collapse runs of spaces and trim.
    res = ""
    lastSpace = true
    for i = 0 to Len(out) - 1
        ch = Mid(out, i + 1, 1)
        if ch = " " then
            if not lastSpace then res += ch
            lastSpace = true
        else
            res += ch
            lastSpace = false
        end if
    end for
    res = StrTrim(res)
    ' Strip a leading article.
    for each art in ["the ", "a ", "an "]
        if Left(res, Len(art)) = art then
            res = Mid(res, Len(art) + 1)
            exit for
        end if
    end for
    return res
end function

function TmdbResultYear(item as object, isSeries as boolean) as integer
    d = ""
    if isSeries then d = GetStrCI(item, "first_air_date") else d = GetStrCI(item, "release_date")
    if Len(d) >= 4 then return Val(Left(d, 4))
    return 0
end function

' Exact-normalised-title + year (+/-1) match, popularity
' tiebreak. Retries once without the year filter when the
' year-filtered pass finds nothing (design doc S4.1). Returns
' the matched result AA, or invalid - never a guess.
function TmdbPickMatch(results as object, title as string, year as integer, isSeries as boolean) as dynamic
    if type(results) <> "roArray" then return invalid
    want = TmdbNormalizeTitle(title)
    if want = "" then return invalid
    for pass = 0 to 1
        best = invalid
        bestPop = -1.0
        for each item in results
            if type(item) = "roAssociativeArray" then
                names = []
                if isSeries then
                    names = [GetStrCI(item, "name"), GetStrCI(item, "original_name")]
                else
                    names = [GetStrCI(item, "title"), GetStrCI(item, "original_title")]
                end if
                matched = false
                for each nm in names
                    if nm <> "" and TmdbNormalizeTitle(nm) = want then matched = true
                end for
                skip = not matched
                if pass = 0 and year > 0 and not skip then
                    ry = TmdbResultYear(item, isSeries)
                    if ry > 0 and (ry < year - 1 or ry > year + 1) then skip = true
                end if
                if not skip then
                    pop = GetFloatCI(item, "popularity")
                    if pop > bestPop then
                        bestPop = pop
                        best = item
                    end if
                end if
            end if
        end for
        if best <> invalid then return best
    end for
    return invalid
end function

function TmdbIdOf(match as dynamic) as integer
    if type(match) <> "roAssociativeArray" then return 0
    return GetIntCI(match, "id")
end function

' First plausible release year (1900-2099) in a text window,
' 0 when none. Used to read the date printed beside a website
' search result href.
function TmdbNeighbourYear(win as string) as integer
    i = 1
    while i + 3 <= Len(win)
        code = Asc(Mid(win, i, 1))
        if code >= 48 and code <= 57 then
            digitsRun = ""
            j = i
            while j <= Len(win)
                c2 = Asc(Mid(win, j, 1))
                if c2 >= 48 and c2 <= 57 then
                    digitsRun += Mid(win, j, 1)
                    j += 1
                else
                    exit while
                end if
            end while
            if Len(digitsRun) = 4 then
                y = Val(digitsRun)
                if y >= 1900 and y <= 2099 then return y
            end if
            i = j
        else
            i += 1
        end if
    end while
    return 0
end function

' Credential-free resolver: scrape the themoviedb.org website
' search HTML for canonical /(movie|tv)/{id}-{slug} hrefs of
' the wanted kind (design doc S4.1, verified live). NEVER a
' guess: a candidate is accepted only when it is CONFIRMED
' against the wanted title/year - the href's slug must match
' the wanted title under TmdbNormalizeTitle (the same
' normalisation TmdbPickMatch uses) when a slug is present,
' and the year printed beside the href must be within +/-1
' of the wanted year when both years are known. At least one
' of the two checks must actually apply and pass. Returns 0
' (unresolved) when no candidate can be confirmed, so the
' caller lands on the honest failure path.
function TmdbWebSearchId(htmlBody as string, isSeries as boolean, title as string, year as integer) as integer
    needle = "/movie/"
    if isSeries then needle = "/tv/"
    want = TmdbNormalizeTitle(title)
    start = 1
    while true
        idx = InStr(start, htmlBody, needle)
        if idx = 0 then return 0
        p = idx + Len(needle)
        digits = ""
        while p <= Len(htmlBody)
            ch = Mid(htmlBody, p, 1)
            code = Asc(ch)
            if code >= 48 and code <= 57 then
                digits += ch
                p += 1
            else
                exit while
            end if
        end while
        if digits <> "" then
            ' Slug: "-{slug}" right after the id, [a-z0-9-]*.
            slug = ""
            slugEnd = p
            if p <= Len(htmlBody) and Mid(htmlBody, p, 1) = "-" then
                q = p + 1
                while q <= Len(htmlBody)
                    ch = Mid(htmlBody, q, 1)
                    code = Asc(ch)
                    if (code >= 97 and code <= 122) or (code >= 65 and code <= 90) or (code >= 48 and code <= 57) or ch = "-" then
                        slug += ch
                        q += 1
                    else
                        exit while
                    end if
                end while
                slugEnd = q
            end if
            ' Neighbouring year: the text after this href, up
            ' to the next same-kind href or a bounded window.
            winEnd = Len(htmlBody)
            nxt = InStr(idx + 1, htmlBody, needle)
            if nxt > 0 then winEnd = nxt - 1
            if winEnd - slugEnd + 1 > 2000 then winEnd = slugEnd + 1999
            neighbourYear = 0
            if winEnd >= slugEnd then neighbourYear = TmdbNeighbourYear(Mid(htmlBody, slugEnd, winEnd - slugEnd + 1))
            slugApplies = slug <> "" and want <> ""
            slugOk = true
            if slugApplies then slugOk = TmdbNormalizeTitle(slug.Replace("-", " ")) = want
            yearApplies = year > 0 and neighbourYear > 0
            yearOk = true
            if yearApplies then
                diff = neighbourYear - year
                if diff < 0 then diff = -diff
                yearOk = diff <= 1
            end if
            if slugOk and yearOk and (slugApplies or yearApplies) then return Val(digits)
        end if
        start = idx + 1
    end while
    return 0
end function

function TmdbWebSearchUrl(query as string) as string
    return "https://www.themoviedb.org/search?query=" + UrlEscape(query).Replace("&", "%26")
end function

' --- VixSrc (provider server 1, the only SHIP verdict) ---------

function VixSrcPageUrl(tmdbId as integer, isSeries as boolean, season as integer, episode as integer) as string
    if isSeries then
        return "https://vixsrc.to/tv/" + tmdbId.ToStr() + "/" + season.ToStr() + "/" + episode.ToStr()
    end if
    return "https://vixsrc.to/movie/" + tmdbId.ToStr()
end function

' Extract a quoted or bare field value near a key name inside
' a bounded window of page text: handles "url": "...",
' url: "...", url: '...' and expires: 1795810982 forms.
function ExtractPageField(win as string, fieldName as string) as string
    return ExtractPageFieldFrom(win, fieldName, 1)
end function

' Field search starting at a 1-based position in the window:
' masterPlaylist fields are extracted IN ORDER (url, then
' token, then expires after it), because a page contains many
' unrelated "token" strings and the first hit is not the
' playlist's.
function ExtractPageFieldFrom(win as string, fieldName as string, startPos as integer) as string
    idx = InStr(startPos, LCase(win), LCase(fieldName))
    if idx = 0 then return ""
    p = idx + Len(fieldName)
    ' Skip to the value: past ':' / '=' / quotes / spaces.
    while p <= Len(win)
        ch = Mid(win, p, 1)
        if ch = ":" or ch = "=" or ch = " " or ch = Chr(9) then
            p += 1
        else
            exit while
        end if
    end while
    if p > Len(win) then return ""
    q = Mid(win, p, 1)
    if q = Chr(34) or q = "'" then
        e = InStr(p + 1, win, q)
        if e = 0 then return ""
        return Mid(win, p + 1, e - p - 1)
    end if
    ' Bare value: read until a delimiter.
    out = ""
    while p <= Len(win)
        ch = Mid(win, p, 1)
        if ch = "," or ch = "}" or ch = " " or ch = Chr(34) or ch = "'" then exit while
        out += ch
        p += 1
    end while
    return out
end function

' window.masterPlaylist extraction (design doc S6 step 2).
' Returns {url, token, expires} (all strings) or invalid.
' Fallback: the first https://...m3u8 URL anywhere in the body.
function ExtractMasterPlaylist(pageBody as string) as dynamic
    if pageBody = "" then return invalid
    idx = InStr(1, pageBody, "masterPlaylist")
    if idx > 0 then
        winLen = 1200
        if idx + winLen - 1 > Len(pageBody) then winLen = Len(pageBody) - idx + 1
        win = Mid(pageBody, idx, winLen)
        u = ExtractPageField(win, "url")
        if u <> "" and Left(u, 4) = "http" then
            ' Anchor the token/expires search AFTER the url
            ' value itself: page prose (and this fixture's own
            ' header) contains earlier "token"/"expires" words
            ' that are not the playlist's fields.
            afterUrl = InStr(1, win, u) + Len(u)
            tok = ExtractPageFieldFrom(win, "token", afterUrl)
            tokPos = InStr(afterUrl, LCase(win), "token")
            exp = ""
            if tokPos > 0 then exp = ExtractPageFieldFrom(win, "expires", tokPos + 5)
            if exp = "" then exp = ExtractPageFieldFrom(win, "expires", afterUrl)
            return { "url": u, "token": tok, "expires": exp }
        end if
    end if
    mpos = InStr(1, LCase(pageBody), ".m3u8")
    if mpos > 0 then
        st = mpos
        while st > 1
            ch = Mid(pageBody, st - 1, 1)
            if ch = " " or ch = Chr(34) or ch = "'" or ch = "<" or ch = Chr(10) or ch = Chr(13) then exit while
            st -= 1
        end while
        cand = Mid(pageBody, st, mpos + 4 - st)
        if Left(cand, 4) = "http" then return { "url": cand, "token": "", "expires": "" }
    end if
    return invalid
end function

function BuildVixSrcStreamUrl(extracted as object) as string
    if type(extracted) <> "roAssociativeArray" then return ""
    u = GetStrCI(extracted, "url")
    if u = "" then return ""
    token = GetStrCI(extracted, "token")
    expires = GetStrCI(extracted, "expires")
    if token = "" or expires = "" then return u
    sep = "?"
    if InStr(1, u, "?") > 0 then sep = "&"
    return u + sep + "token=" + token + "&expires=" + expires + "&h=1&lang=en"
end function

function IsPlaylistBody(body as string) as boolean
    t = StrTrim(body)
    return Left(t, 7) = "#EXTM3U"
end function

' --- TMDB metadata -> DetailFields shape ------------------------

' The US content classification from a TMDB detail
' record (build 00023): movies carry release_dates
' ({results: [{iso_3166_1, release_dates: [{certification,
' ...}]}]}), series carry content_ratings ({results:
' [{iso_3166_1, rating}]}). Returns "" when the record
' carries neither - callers omit "Rated" rather than
' substituting anything else.
function TmdbCertification(d as object) as string
    rd = LookupCI(d, "release_dates")
    if type(rd) = "roAssociativeArray" then
        for each entry in GetArr(rd, "results")
            if type(entry) = "roAssociativeArray" and GetStrCI(entry, "iso_3166_1") = "US" then
                for each rel in GetArr(entry, "release_dates")
                    if type(rel) = "roAssociativeArray" then
                        cert = GetStrCI(rel, "certification")
                        if cert <> "" then return cert
                    end if
                end for
            end if
        end for
    end if
    cr = LookupCI(d, "content_ratings")
    if type(cr) = "roAssociativeArray" then
        for each entry in GetArr(cr, "results")
            if type(entry) = "roAssociativeArray" and GetStrCI(entry, "iso_3166_1") = "US" then
                r = GetStrCI(entry, "rating")
                if r <> "" then return r
            end if
        end for
    end if
    return ""
end function

function TmdbDetailToFields(detailJson as dynamic, creditsJson as dynamic) as object
    out = {
        name: "", description: "", cover: "", backdrop: "",
        year: "", release: "",
        "watchUhd": false, "watchHd": false, "watchSd": false, "watchTrailer": false,
        runtime: "", vote: "", rating: "", cert: "",
        "isFavorite": false, "continueWatching": false,
        "continueTime": 0&, "titleId": 0, code: "",
        casting: "", director: "", tagline: ""
    }
    if type(detailJson) <> "roAssociativeArray" then return out
    d = detailJson
    nm = GetStrCI(d, "title")
    if nm = "" then nm = GetStrCI(d, "name")
    out.name = nm
    out.description = GetStrCI(d, "overview")
    rel = GetStrCI(d, "release_date")
    if rel = "" then rel = GetStrCI(d, "first_air_date")
    out.release = rel
    if Len(rel) >= 4 then out.year = Left(rel, 4)
    rt = GetIntCI(d, "runtime")
    if rt > 0 then
        out.runtime = rt.ToStr()
    else
        ert = GetArr(d, "episode_run_time")
        if ert.Count() > 0 and IsNumVal(ert[0]) then out.runtime = Int(ert[0]).ToStr()
    end if
    va = GetFloatCI(d, "vote_average")
    if va > 0 then out.vote = (Int(va * 10) / 10).ToStr()
    ' Content classification (build 00023): TMDB is the
    ' one source in the chain that carries a real one -
    ' release_dates (movies) / content_ratings (TV),
    ' appended by TmdbDetailUrl. US entry preferred.
    out.cert = TmdbCertification(d)
    poster = GetStrCI(d, "poster_path")
    if poster <> "" then out.cover = "https://image.tmdb.org/t/p/w500" + poster
    bd = GetStrCI(d, "backdrop_path")
    if bd <> "" then out.backdrop = "https://image.tmdb.org/t/p/w1280" + bd
    out.tagline = GetStrCI(d, "tagline")
    ' Credits: appended into the detail reply
    ' (append_to_response=credits) or supplied separately.
    credits = invalid
    inner = LookupCI(d, "credits")
    if type(inner) = "roAssociativeArray" then credits = inner
    if credits = invalid and type(creditsJson) = "roAssociativeArray" then credits = creditsJson
    if credits <> invalid then
        castNames = []
        for each c in GetArr(credits, "cast")
            if type(c) = "roAssociativeArray" and castNames.Count() < 6 then
                cn = GetStrCI(c, "name")
                if cn <> "" then castNames.Push(cn)
            end if
        end for
        out.casting = TmdbJoinStrings(castNames, ", ")
        for each c in GetArr(credits, "crew")
            if type(c) = "roAssociativeArray" and GetStrCI(c, "job") = "Director" then
                out.director = GetStrCI(c, "name")
                exit for
            end if
        end for
    end if
    if out.director = "" then
        creators = []
        for each c in GetArr(d, "created_by")
            if type(c) = "roAssociativeArray" then
                cn = GetStrCI(c, "name")
                if cn <> "" then creators.Push(cn)
            end if
        end for
        out.director = TmdbJoinStrings(creators, ", ")
    end if
    return out
end function

' Fill ONLY empty Viu fields from TMDB fields (design doc S7:
' Viu stays the source of truth for its own catalog).
function MergeDetailFields(viuFields as object, tmdbFields as object) as object
    out = {}
    for each k in viuFields
        out[k] = viuFields[k]
    end for
    for each k in ["name", "description", "year", "release", "runtime", "cover", "backdrop", "vote", "cert"]
        cur = GetStrCI(out, k)
        if cur = "" then
            fill = GetStrCI(tmdbFields, k)
            if fill <> "" then out[k] = fill
        end if
    end for
    for each k in ["casting", "director", "tagline"]
        cur = GetStrCI(out, k)
        if cur = "" then
            fill = GetStrCI(tmdbFields, k)
            if fill <> "" then out[k] = fill
        end if
    end for
    return out
end function

' --- Playback chain ordering (pure) ------------------------------

' Viu URLs first (plain strings, unchanged), the fallback
' entry (an AA {url, format, headers}) LAST. Returns a new
' array; an empty/invalid fallback adds nothing.
function BuildFallbackChain(viuUrls as object, fallbackEntry as dynamic) as object
    out = []
    if type(viuUrls) = "roArray" then
        for each u in viuUrls
            out.Push(u)
        end for
    end if
    if type(fallbackEntry) = "roAssociativeArray" then
        if GetStrCI(fallbackEntry, "url") <> "" then out.Push(fallbackEntry)
    else if IsStrVal(fallbackEntry) and fallbackEntry <> "" then
        out.Push(fallbackEntry)
    end if
    return out
end function

function VixSrcFallbackEntry(streamUrl as string) as object
    return {
        "url": streamUrl,
        "format": "hls",
        "headers": { "Referer": "https://vixsrc.to/", "User-Agent": BrowserUserAgent() }
    }
end function

' --- Request builders (consumed by the screens' runRequest) -----

function TmdbAuthHeaders() as object
    return { "Authorization": "Bearer " + TmdbReadToken(), "accept": "application/json" }
end function

function TmdbSearchRequest(query as string, year as integer, isSeries as boolean) as object
    return { url: TmdbSearchUrl(query, year, isSeries), method: "GET", body: "", userAgent: BrowserUserAgent(), headers: TmdbAuthHeaders() }
end function

function TmdbDetailRequest(tmdbId as integer, isSeries as boolean) as object
    return { url: TmdbDetailUrl(tmdbId, isSeries), method: "GET", body: "", userAgent: BrowserUserAgent(), headers: TmdbAuthHeaders() }
end function

function TmdbWebSearchRequest(query as string) as object
    return { url: TmdbWebSearchUrl(query), method: "GET", body: "", userAgent: BrowserUserAgent(), headers: {} }
end function

function VixSrcPageRequest(tmdbId as integer, isSeries as boolean, season as integer, episode as integer) as object
    return { url: VixSrcPageUrl(tmdbId, isSeries, season, episode), method: "GET", body: "", userAgent: BrowserUserAgent(), headers: {} }
end function

function VixSrcPlaylistRequest(streamUrl as string) as object
    return { url: streamUrl, method: "GET", body: "", userAgent: BrowserUserAgent(), headers: { "Referer": "https://vixsrc.to/" } }
end function

' --- Resolved-id registry cache (device only) ---------------------

function TmdbCacheKey(viuCode as integer) as string
    return "tmdb_" + viuCode.ToStr()
end function

function TmdbCacheGet(viuCode as integer) as integer
    sec = CreateObject("roRegistrySection", SessionSection())
    if sec = invalid then return 0
    v = sec.Read(TmdbCacheKey(viuCode))
    if v = invalid or v = "" then return 0
    return Val(v)
end function

sub TmdbCacheSet(viuCode as integer, tmdbId as integer)
    if tmdbId <= 0 then return
    sec = CreateObject("roRegistrySection", SessionSection())
    if sec = invalid then return
    sec.Write(TmdbCacheKey(viuCode), tmdbId.ToStr())
    sec.Flush()
end sub
