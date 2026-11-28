' Epg - electronic program guide data library (build 00019).
'
' Source contract (apk/V6_FLOWS_2.md S5.3, API_SPEC.md):
'   GET https://api.viu.rs/epgjson.php?token=<redacted>&tag={tag}
' returns a BARE array of EPG channel records:
'   { name, stream_icon, epg_channel_id, custom_sid,
'     category_id, added, current_show, tags        (Strings)
'     stream_id, num, tv_archive, tv_archive_duration (ints)
'     schedule: [ { name, description, timestart, timeend,
'                   timezone } - all Strings ] }
' timestart/timeend use "yyyy-MM-dd HH:mm:ss" and the Android
' app parses them NAIVELY as local wall-clock (SimpleDateFormat)
' and displays "HH:mm". This library does the same: all times
' here are MINUTES since 1970-01-01 in naive wall-clock space,
' with no timezone conversion anywhere - the screen derives
' "now" from roDateTime's local components through
' EpgMinutesFromParts, so both sides live in the same space.
'
' Every function here is PURE (parsed values in, plain values
' out; no nodes, no registry, no network), like Lists.brs and
' EpFavs.brs, so the host suite can exercise all of it. Field
' reads go through Parser.brs' boxing-proof getters (GetStrCI /
' GetIntCI / LookupCI / UnwrapList): on device, numbers pulled
' out of a ParseJson AA are boxed roInt objects, and any direct
' type-name dispatch would silently read them as zero (the
' build-00014 id bug).
'
' Reading minute fields back: startMin/endMin values are
' ~3x10^7, ABOVE 2^24 - the range where the host brs
' interpreter's Int() (which Parser's UnboxInt relies on)
' routes through single-precision float and silently drops
' low bits (29930085 read back as 29930080 in testing).
' On device Int() is exact, but a library whose host tests
' lie about its values is useless, so minute-valued fields
' are read through EpgMinField below: LookupCI for the key,
' then Parser.UnboxLong's own documented technique -
' accumulate the FormatJson decimal rendering digit by
' digit into a native integer. Boxing-proof (FormatJson
' renders a boxed roInt exactly) and exact on host and
' device alike. All WIRE fields (names, ids, stamps) still
' go through the Parser getters directly.
'
' Payload-size caps (sanity bounds, not service limits): at
' most 150 channels per guide and at most 64 schedule entries
' per channel are kept, so a corrupt or hostile reply can
' never make the guide screen build unbounded cells.

' Exact integer read for minute-valued fields (see the
' header note): LookupCI finds the key, FormatJson renders
' the stored number exactly (boxed or not), and the digits
' are accumulated into a native integer. Returns 0 when the
' field is absent or not numeric.
function EpgMinField(aa as dynamic, key as string) as integer
    v = LookupCI(aa, key)
    if v = invalid then return 0
    if IsStrVal(v) then return Val(v)
    if not IsNumVal(v) then return 0
    txt = FormatJson(v)
    acc = 0
    neg = false
    for i = 0 to Len(txt) - 1
        ch = Mid(txt, i + 1, 1)
        if ch = "-" then
            neg = true
        else if Asc(ch) >= 48 and Asc(ch) <= 57 then
            acc = acc * 10 + (Asc(ch) - 48)
        else
            exit for
        end if
    end for
    if neg then acc = -acc
    return acc
end function

' --- stamp parsing -------------------------------------------

' Days from civil date (Howard Hinnant's days_from_civil):
' days since 1970-01-01 for a proleptic Gregorian y/m/d.
' Years in this library are >= 1969 after the Jan/Feb shift,
' so the era division is over non-negative values and plain
' integer division is exact; the era math is still written
' in its general form.
function EpgDaysFromCivil(y as integer, mo as integer, d as integer) as integer
    yy = y
    if mo <= 2 then yy = yy - 1
    era = yy \ 400
    yoe = yy - era * 400
    mp = mo - 3
    if mo <= 2 then mp = mo + 9
    doy = (153 * mp + 2) \ 5 + d - 1
    doe = yoe * 365 + yoe \ 4 - yoe \ 100 + doy
    return era * 146097 + doe - 719468
end function

' Minutes since 1970-01-01 (naive wall-clock) from parts.
' The guide screen uses this with roDateTime local components
' for "now"; the tests use it for fixed "now" values.
function EpgMinutesFromParts(y as integer, mo as integer, d as integer, h as integer, mi as integer) as integer
    return EpgDaysFromCivil(y, mo, d) * 1440 + h * 60 + mi
end function

function EpgIsDigitAt(s as string, atPos as integer) as boolean
    c = Asc(Mid(s, atPos, 1))
    return c >= 48 and c <= 57
end function

function EpgTwoDigits(s as string, atPos as integer) as integer
    return (Asc(Mid(s, atPos, 1)) - 48) * 10 + (Asc(Mid(s, atPos + 1, 1)) - 48)
end function

' Parse "yyyy-MM-dd HH:mm:ss" (fixed positions, digit-checked,
' range-validated) to minutes since 1970-01-01 in naive
' wall-clock space. Seconds are dropped (floor to the minute),
' matching the app's HH:mm display granularity. Returns -1
' for ANY malformed stamp: wrong length, wrong separators,
' non-digits, or out-of-range fields (month 1-12, day 1-31,
' hour 0-23, minute/second 0-59 - digit checks alone would
' happily accept "2026-13-40 99:99:99").
function EpgParseStamp(s as string) as integer
    if Len(s) <> 19 then return -1
    if Mid(s, 5, 1) <> "-" or Mid(s, 8, 1) <> "-" then return -1
    if Mid(s, 11, 1) <> " " then return -1
    if Mid(s, 14, 1) <> ":" or Mid(s, 17, 1) <> ":" then return -1
    for each digitPos in [1, 2, 3, 4, 6, 7, 9, 10, 12, 13, 15, 16, 18, 19]
        if not EpgIsDigitAt(s, digitPos) then return -1
    end for
    y = (Asc(Mid(s, 1, 1)) - 48) * 1000 + (Asc(Mid(s, 2, 1)) - 48) * 100 + EpgTwoDigits(s, 3)
    mo = EpgTwoDigits(s, 6)
    d = EpgTwoDigits(s, 9)
    h = EpgTwoDigits(s, 12)
    mi = EpgTwoDigits(s, 15)
    sec = EpgTwoDigits(s, 18)
    if mo < 1 or mo > 12 then return -1
    if d < 1 or d > 31 then return -1
    if h < 0 or h > 23 then return -1
    if mi < 0 or mi > 59 then return -1
    if sec < 0 or sec > 59 then return -1
    return EpgMinutesFromParts(y, mo, d, h, mi)
end function

' --- display --------------------------------------------------

function EpgPad2(n as integer) as string
    if n < 10 then return "0" + n.ToStr()
    return n.ToStr()
end function

' "HH:mm" from minutes-of-day (mins mod 1440, zero-padded) -
' the same rendering the app applies to its parsed stamps.
function EpgFormatTime(mins as integer) as string
    dayMin = mins mod 1440
    if dayMin < 0 then dayMin = dayMin + 1440
    return EpgPad2(dayMin \ 60) + ":" + EpgPad2(dayMin mod 60)
end function

' "h:mm AM/PM" from minutes-of-day (build 00020: the owner
' asked for 12-hour times everywhere in the guide - "6:30 PM",
' "12:30 AM"). The hour carries no leading zero; minutes are
' zero-padded; midnight is 12 AM and noon is 12 PM.
function EpgFormat12(mins as integer) as string
    dayMin = mins mod 1440
    if dayMin < 0 then dayMin = dayMin + 1440
    h24 = dayMin \ 60
    suffix = "AM"
    if h24 >= 12 then suffix = "PM"
    h12 = h24 mod 12
    if h12 = 0 then h12 = 12
    return h12.ToStr() + ":" + EpgPad2(dayMin mod 60) + " " + suffix
end function

' --- HTML entities ----------------------------------------------
' EPG text arrives with HTML entities in it (the owner's TV
' showed "can&apos;t" in a program description). Decode the
' common named entities and decimal numeric references in ONE
' left-to-right pass: an "&" starts a candidate entity only
' when a ";" follows within a few characters and the body is
' a known name or "#digits"; anything else is copied through
' literally. The single pass means "&amp;apos;" decodes to
' the literal text "&apos;" (the &amp; is consumed), never
' double-decoded to an apostrophe.

function EpgDecodeEntities(s as string) as string
    if s = "" then return ""
    out = ""
    i = 0
    n = Len(s)
    while i < n
        ch = Mid(s, i + 1, 1)
        if ch = "&" then
            semi = 0
            j = i + 1
            while j < n and j - i <= 10
                if Mid(s, j + 1, 1) = ";" then
                    semi = j
                    exit while
                end if
                j += 1
            end while
            if semi > i + 1 then
                body = Mid(s, i + 2, semi - i - 1)
                rep = EpgEntityValue(body)
                if rep <> invalid then
                    out = out + rep
                    i = semi + 1
                else
                    out = out + ch
                    i += 1
                end if
            else
                out = out + ch
                i += 1
            end if
        else
            out = out + ch
            i += 1
        end if
    end while
    return out
end function

' The replacement for one entity body (the text between "&"
' and ";"), or invalid when the body is not one we decode.
function EpgEntityValue(body as string) as dynamic
    if body = "amp" then return "&"
    if body = "apos" then return "'"
    if body = "quot" then return Chr(34)
    if body = "lt" then return "<"
    if body = "gt" then return ">"
    if body = "nbsp" then return " "
    if Left(body, 1) = "#" and Len(body) > 1 then
        code = 0
        ok = true
        for k = 2 to Len(body)
            c = Asc(Mid(body, k, 1))
            if c >= 48 and c <= 57 then
                code = code * 10 + (c - 48)
            else
                ok = false
                exit for
            end if
        end for
        if ok and code > 0 and code < 128 then return Chr(code)
    end if
    return invalid
end function

' --- channel parsing ------------------------------------------

' Parse one raw schedule array into display entries:
'   { "name", "desc", "startMin", "endMin",
'     "startTxt", "endTxt" }
' Entries with malformed stamps or endMin <= startMin are
' dropped; the rest are sorted by startMin and capped at 64.
function EpgParseSchedule(raw as dynamic) as object
    entries = []
    if type(raw) = "roArray" then
        for each prog in raw
            if type(prog) = "roAssociativeArray" then
                startMin = EpgParseStamp(GetStrCI(prog, "timestart"))
                endMin = EpgParseStamp(GetStrCI(prog, "timeend"))
                if startMin >= 0 and endMin > startMin then
                    entries.Push({
                        "name": EpgDecodeEntities(GetStrCI(prog, "name")),
                        "desc": EpgDecodeEntities(GetStrCI(prog, "description")),
                        "startMin": startMin,
                        "endMin": endMin,
                        "startTxt": EpgFormat12(startMin),
                        "endTxt": EpgFormat12(endMin)
                    })
                end if
            end if
        end for
    end if
    ' Bubble sort by startMin (schedules are small; the cap
    ' below bounds this at 64+ entries in practice).
    n = entries.Count()
    for i = 0 to n - 2
        for j = 0 to n - 2 - i
            if EpgMinField(entries[j + 1], "startMin") < EpgMinField(entries[j], "startMin") then
                tmp = entries[j]
                entries[j] = entries[j + 1]
                entries[j + 1] = tmp
            end if
        end for
    end for
    while entries.Count() > 64
        entries.Pop()
    end while
    return entries
end function

' Parse a parsed EPG reply body into channel AAs with QUOTED
' keys (on device an unquoted camelCase literal key is stored
' lowercase - the V7 lesson):
'   { "name", "icon", "streamId", "num", "currentShow",
'     "schedule": [ EpgParseSchedule entries ] }
' Input is the PARSED body; UnwrapList accepts the bare array
' the endpoint returns (plus the usual wrappers). At most
' 150 channels are kept (see the caps note at the top).
function EpgParseChannels(data as dynamic) as object
    out = []
    for each item in UnwrapList(data)
        if out.Count() >= 150 then exit for
        if type(item) = "roAssociativeArray" then
            schedRaw = LookupCI(item, "schedule")
            out.Push({
                "name": EpgDecodeEntities(GetStrCI(item, "name")),
                "icon": GetStrCI(item, "stream_icon"),
                "streamId": GetIntCI(item, "stream_id"),
                "num": GetIntCI(item, "num"),
                "currentShow": EpgDecodeEntities(GetStrCI(item, "current_show")),
                ' Archive (timeshift) capability, carried
                ' from the record's tv_archive fields
                ' (build 00023): the player's live-seek
                ' honesty gate reads these - a channel
                ' without an archive is a plain live
                ' stream and its panel says so.
                "archive": GetIntCI(item, "tv_archive"),
                "archiveDur": GetIntCI(item, "tv_archive_duration"),
                "schedule": EpgParseSchedule(schedRaw)
            })
        end if
    end for
    return out
end function

' --- guide geometry -------------------------------------------

' The guide window opens on the half hour at or before now.
function EpgWindowStart(nowMin as integer) as integer
    return (nowMin \ 30) * 30
end function

' Index of the program airing at tMin
' (startMin <= tMin < endMin), else -1.
function EpgProgramAt(channel as dynamic, tMin as integer) as integer
    if type(channel) <> "roAssociativeArray" then return -1
    sched = GetArr(channel, "schedule")
    for i = 0 to sched.Count() - 1
        if EpgMinField(sched[i], "startMin") <= tMin and tMin < EpgMinField(sched[i], "endMin") then return i
    end for
    return -1
end function

' The program to feature for tMin when the guide has a gap:
' the airing program if there is one, else the first program
' starting after tMin, else the last program's index.
' -1 only for an empty schedule.
function EpgProgramNear(channel as dynamic, tMin as integer) as integer
    if type(channel) <> "roAssociativeArray" then return -1
    sched = GetArr(channel, "schedule")
    if sched.Count() = 0 then return -1
    at = EpgProgramAt(channel, tMin)
    if at >= 0 then return at
    for i = 0 to sched.Count() - 1
        if EpgMinField(sched[i], "startMin") > tMin then return i
    end for
    return sched.Count() - 1
end function

function EpgIsAiring(prog as dynamic, nowMin as integer) as boolean
    if type(prog) <> "roAssociativeArray" then return false
    return EpgMinField(prog, "startMin") <= nowMin and nowMin < EpgMinField(prog, "endMin")
end function

' A program's span clamped to the visible window
' [winStart, winEnd): { "startMin", "endMin", "visible" }.
' visible is true exactly when the program overlaps the
' window; a non-overlapping program clamps to an empty span
' at the nearer window edge.
function EpgCellSpan(prog as dynamic, winStart as integer, winEnd as integer) as object
    if type(prog) <> "roAssociativeArray" then
        return { "startMin": winStart, "endMin": winStart, "visible": false }
    end if
    s = EpgMinField(prog, "startMin")
    e = EpgMinField(prog, "endMin")
    cs = s
    if cs < winStart then cs = winStart
    ce = e
    if ce > winEnd then ce = winEnd
    return { "startMin": cs, "endMin": ce, "visible": cs < ce }
end function

' --- default category -------------------------------------------
' The index of the tag the guide should open on (build 00020:
' the owner wants Live TV to land on the USA guide directly).
' Input is the screen's tag list: [{ "title", "tagValue" }]
' (display name / parameter_name from epg_tags.php). A tag is
' the USA category when its parameter_name is exactly "usa"
' (case-insensitive), or its display name is "USA" or starts
' with "USA" followed by a separator/space (e.g. "USA",
' "USA | East"). A name merely CONTAINING "usa" ("Aussie USA
' Fans") does not qualify. Returns -1 when no tag qualifies -
' the caller falls back to the unfiltered guide.
function EpgPickDefaultTag(tags as dynamic) as integer
    if type(tags) <> "roArray" then return -1
    for i = 0 to tags.Count() - 1
        t = tags[i]
        if type(t) = "roAssociativeArray" then
            param = LCase(StrTrim(GetStrCI(t, "tagValue")))
            if param = "usa" then return i
            disp = LCase(StrTrim(GetStrCI(t, "title")))
            if disp = "usa" then return i
            if Left(disp, 4) = "usa " or Left(disp, 4) = "usa|" or Left(disp, 4) = "usa-" or Left(disp, 4) = "usa:" then return i
        end if
    end for
    return -1
end function

' --- search -----------------------------------------------------

' Case-insensitive substring filter over channel names and
' program titles. Returns:
'   { "channels": [...], "programMatches": [...] }
' "channels" holds the channels whose NAME matches OR that
' contain a program-title match - original order preserved,
' the same channel AA objects (not copies). "programMatches"
' holds one { "streamId", "progIdx", "title" } per matching
' program, progIdx indexing that channel's schedule. An empty
' (or whitespace-only) query returns all channels and no
' program matches.
function EpgFilterChannels(channels as object, query as string) as object
    q = LCase(StrTrim(query))
    if q = "" then return { "channels": channels, "programMatches": [] }
    outCh = []
    matches = []
    for each ch in channels
        if type(ch) = "roAssociativeArray" then
            nameMatch = InStr(1, LCase(GetStrCI(ch, "name")), q) > 0
            progHit = false
            sched = GetArr(ch, "schedule")
            for i = 0 to sched.Count() - 1
                title = GetStrCI(sched[i], "name")
                if title <> "" and InStr(1, LCase(title), q) > 0 then
                    matches.Push({
                        "streamId": GetIntCI(ch, "streamId"),
                        "progIdx": i,
                        "title": title
                    })
                    progHit = true
                end if
            end for
            if nameMatch or progHit then outCh.Push(ch)
        end if
    end for
    return { "channels": outCh, "programMatches": matches }
end function
