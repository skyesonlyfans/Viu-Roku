' EPG library tests (build 00019): stamp parsing, guide
' geometry and search filtering for channel/components/lib/
' Epg.brs, against the contract in apk/V6_FLOWS_2.md S5.3.
'
' FIXTURE PROVENANCE: tests/fixtures/epg_guide.json is
' CONTRACT-DERIVED, not a live capture. It was written by hand
' from the EPG record contract proven from the Android APK's
' dex field tables (every contract field present, values
' modelled on the real guide in the owner's 2026-11-27 photo
' of the app). An authenticated live capture is impossible
' from the build VM, and this fixture must never be described
' as one.
'
' Standalone, in the test_v6_detail_flags.brs pattern: run as
'   npx brs tests/test_epg.brs tests/Config.brs \
'     tests/ApiUrls.brs tests/Parser.brs tests/Epg.brs

function AssertEq(actual as dynamic, expected as dynamic, label as string) as void
    a = ""
    e = ""
    if type(actual) = "String" then a = actual else if actual = invalid then a = "<invalid>" else a = actual.ToStr()
    if type(expected) = "String" then e = expected else if expected = invalid then e = "<invalid>" else e = expected.ToStr()
    if a = e then
        print "ok - " + label
    else
        print "FAIL: " + label + " expected [" + e + "] got [" + a + "]"
        m.failures = m.failures + 1
    end if
end function

function AssertTrue(cond as boolean, label as string) as void
    if cond then
        print "ok - " + label
    else
        print "FAIL: " + label + " expected true"
        m.failures = m.failures + 1
    end if
end function

sub Main()
    m.failures = 0

    ' --- stamp parsing ---------------------------------------
    AssertEq(EpgParseStamp("1970-01-01 00:00:00"), 0, "stamp: epoch midnight is 0")
    AssertEq(EpgParseStamp("1970-01-02 00:00:00"), 1440, "stamp: absolute anchor, day 2 is 1440")
    AssertEq(EpgMinutesFromParts(1970, 1, 2, 0, 0), 1440, "parts: absolute anchor, day 2 is 1440")
    AssertEq(EpgMinutesFromParts(2000, 1, 1, 0, 0), 15778080, "parts: 2000-01-01 is day 10957 (known Unix day)")
    AssertEq(EpgParseStamp("2026-11-27 20:45:00"), EpgMinutesFromParts(2026, 11, 27, 20, 45), "stamp: 2026-11-27 20:45 matches parts conversion")
    AssertEq(EpgParseStamp("2026-11-27 20:45:59"), EpgMinutesFromParts(2026, 11, 27, 20, 45), "stamp: seconds are dropped (floor to the minute)")
    AssertEq(EpgMinutesFromParts(2024, 3, 1, 0, 0) - EpgMinutesFromParts(2024, 2, 28, 0, 0), 2880, "parts: leap year 2024 has a Feb 29")
    AssertEq(EpgMinutesFromParts(2026, 3, 1, 0, 0) - EpgMinutesFromParts(2026, 2, 28, 0, 0), 1440, "parts: non-leap 2026 goes Feb 28 to Mar 1 directly")

    ' Malformed stamps all read as -1.
    AssertEq(EpgParseStamp(""), -1, "stamp: empty string is malformed")
    AssertEq(EpgParseStamp("2026-13-40 99:99:99"), -1, "stamp: out-of-range fields are malformed")
    AssertEq(EpgParseStamp("2026-11-27 24:00:00"), -1, "stamp: hour 24 is malformed")
    AssertEq(EpgParseStamp("2026-02-00 10:00:00"), -1, "stamp: day 0 is malformed")
    AssertEq(EpgParseStamp("2026-00-10 10:00:00"), -1, "stamp: month 0 is malformed")
    AssertEq(EpgParseStamp("2026-11-27"), -1, "stamp: truncated stamp is malformed")
    AssertEq(EpgParseStamp("2026/11/27 20:45:00"), -1, "stamp: wrong separators are malformed")
    AssertEq(EpgParseStamp("abcd-11-27 20:45:00"), -1, "stamp: non-digit year is malformed")

    ' --- time formatting --------------------------------------
    AssertEq(EpgFormatTime(0), "00:00", "format: 0 is 00:00")
    AssertEq(EpgFormatTime(EpgMinutesFromParts(2026, 11, 27, 20, 45)), "20:45", "format: evening time renders HH:mm")
    AssertEq(EpgFormatTime(EpgMinutesFromParts(2026, 11, 27, 9, 5)), "09:05", "format: single digits are zero-padded")
    AssertEq(EpgFormatTime(1440 + 65), "01:05", "format: minutes wrap mod 1440")

    ' --- window floor ------------------------------------------
    AssertEq(EpgWindowStart(EpgMinutesFromParts(2026, 11, 27, 20, 47)), EpgMinutesFromParts(2026, 11, 27, 20, 30), "window: 20:47 floors to 20:30")
    AssertEq(EpgWindowStart(EpgMinutesFromParts(2026, 11, 27, 20, 30)), EpgMinutesFromParts(2026, 11, 27, 20, 30), "window: 20:30 stays 20:30")
    AssertEq(EpgWindowStart(EpgMinutesFromParts(2026, 11, 27, 20, 29)), EpgMinutesFromParts(2026, 11, 27, 20, 0), "window: 20:29 floors to 20:00")

    ' --- fixture parse ------------------------------------------
    data = ParseJsonBody(ReadAsciiFile("pkg:/tests/fixtures/epg_guide.json"))
    channels = EpgParseChannels(data)
    AssertEq(channels.Count(), 3, "parse: fixture yields 3 channels")

    abc = channels[0]
    AssertEq(GetStrCI(abc, "name"), "ABC Cleveland, OH", "parse: ABC name")
    AssertEq(GetIntCI(abc, "streamId"), 101, "parse: ABC streamId")
    AssertEq(GetIntCI(abc, "num"), 1, "parse: ABC num")
    AssertEq(GetStrCI(abc, "currentShow"), "Live: College Football", "parse: ABC currentShow")
    AssertEq(GetStrCI(abc, "icon"), "https://img.example.test/epg/abc-cleveland.png", "parse: ABC icon from stream_icon")

    abcSched = GetArr(abc, "schedule")
    AssertEq(abcSched.Count(), 3, "parse: ABC keeps 3 of 4 entries (malformed one dropped)")
    AssertEq(GetStrCI(abcSched[0], "name"), "College Football Pregame", "parse: schedule sorted by startMin (pregame first)")
    AssertEq(GetStrCI(abcSched[1], "name"), "Live: College Football", "parse: football is second after the sort")
    AssertEq(GetStrCI(abcSched[2], "name"), "ABC 7 News at 11", "parse: late news is last after the sort")
    ' Build 00020: startTxt/endTxt render 12-hour now (the
    ' 00019 assertions below pinned the 24-hour rendering).
    AssertEq(GetStrCI(abcSched[0], "startTxt"), "6:45 PM", "parse: mid-slot pregame start renders 6:45 PM (12h since 00020)")
    AssertEq(GetStrCI(abcSched[1], "startTxt"), "7:30 PM", "parse: football startTxt (12h)")
    AssertEq(GetStrCI(abcSched[1], "endTxt"), "11:00 PM", "parse: football endTxt (12h)")
    AssertEq(EpgMinField(abcSched[1], "startMin"), EpgMinutesFromParts(2026, 11, 27, 19, 30), "parse: football startMin")
    AssertEq(EpgMinField(abcSched[1], "endMin"), EpgMinutesFromParts(2026, 11, 27, 23, 0), "parse: football endMin")

    bravo = channels[1]
    AssertEq(GetStrCI(bravo, "name"), "Bravo | USA", "parse: Bravo name")
    AssertEq(GetIntCI(bravo, "streamId"), 102, "parse: Bravo streamId")
    AssertEq(GetArr(bravo, "schedule").Count(), 2, "parse: Bravo has its 2 Below Deck episodes")

    cbs = channels[2]
    AssertEq(GetStrCI(cbs, "name"), "CBS Cincinnati, OH", "parse: CBS name")
    AssertEq(GetIntCI(cbs, "streamId"), 103, "parse: CBS streamId")
    cbsSched = GetArr(cbs, "schedule")
    AssertEq(GetStrCI(cbsSched[0], "name"), "Soul Train Awards", "parse: CBS first program")
    AssertEq(GetStrCI(cbsSched[0], "endTxt"), "10:30 PM", "parse: Soul Train Awards endTxt (12h)")

    AssertEq(EpgParseChannels(invalid).Count(), 0, "parse: invalid body yields no channels")
    AssertEq(EpgParseChannels({}).Count(), 0, "parse: empty record yields no channels")
    ' Archive flags (build 00023): the channel record's
    ' tv_archive fields ride through the parse - the
    ' player's live-seek honesty gate reads them.
    archChans = EpgParseChannels(ParseJsonBody("[{""name"":""Arch TV"",""stream_id"":201,""tv_archive"":1,""tv_archive_duration"":24,""schedule"":[]},{""name"":""Plain TV"",""stream_id"":202,""schedule"":[]}]"))
    AssertEq(archChans.Count(), 2, "archive: both channels parse")
    AssertEq(GetIntCI(archChans[0], "archive"), 1, "archive: tv_archive is carried through")
    AssertEq(GetIntCI(archChans[0], "archiveDur"), 24, "archive: tv_archive_duration is carried through")
    AssertEq(GetIntCI(archChans[1], "archive"), 0, "archive: a channel without the field is plain live (0)")

    ' --- program-at / near ---------------------------------------
    t2045 = EpgMinutesFromParts(2026, 11, 27, 20, 45)
    AssertEq(EpgProgramAt(abc, t2045), 1, "at: 20:45 on ABC is College Football")
    AssertEq(EpgProgramAt(abc, EpgMinutesFromParts(2026, 11, 27, 19, 0)), 0, "at: 19:00 on ABC is the pregame")
    AssertEq(EpgProgramAt(abc, EpgMinutesFromParts(2026, 11, 27, 23, 0)), 2, "at: 23:00 boundary starts the news (start inclusive, end exclusive)")

    ' A synthetic channel with a real gap: 10:00-11:00, 12:00-13:00.
    gapCh = {
        "name": "Gap TV",
        "streamId": 999,
        "schedule": [
            { "name": "Morning", "desc": "", "startMin": EpgMinutesFromParts(2026, 11, 27, 10, 0), "endMin": EpgMinutesFromParts(2026, 11, 27, 11, 0), "startTxt": "10:00", "endTxt": "11:00" },
            { "name": "Midday", "desc": "", "startMin": EpgMinutesFromParts(2026, 11, 27, 12, 0), "endMin": EpgMinutesFromParts(2026, 11, 27, 13, 0), "startTxt": "12:00", "endTxt": "13:00" }
        ]
    }
    t1130 = EpgMinutesFromParts(2026, 11, 27, 11, 30)
    AssertEq(EpgProgramAt(gapCh, t1130), -1, "at: a gap time finds no program")
    AssertEq(EpgProgramNear(gapCh, t1130), 1, "near: a gap resolves to the next program")
    AssertEq(EpgProgramNear(gapCh, EpgMinutesFromParts(2026, 11, 27, 9, 0)), 0, "near: before the schedule resolves to the first program")
    AssertEq(EpgProgramNear(gapCh, EpgMinutesFromParts(2026, 11, 27, 13, 30)), 1, "near: after the schedule resolves to the last program")
    AssertEq(EpgProgramNear(gapCh, EpgMinutesFromParts(2026, 11, 27, 10, 30)), 0, "near: an airing program resolves to itself")
    AssertEq(EpgProgramNear({ "name": "Empty", "schedule": [] }, t1130), -1, "near: an empty schedule is -1")

    ' --- airing ---------------------------------------------------
    football = abcSched[1]
    AssertTrue(EpgIsAiring(football, t2045), "airing: football is airing at 20:45")
    AssertTrue(EpgIsAiring(football, EpgMinutesFromParts(2026, 11, 27, 19, 30)), "airing: football is airing at its start minute")
    AssertTrue(not EpgIsAiring(football, EpgMinutesFromParts(2026, 11, 27, 23, 0)), "airing: football is not airing at its end minute")
    AssertTrue(not EpgIsAiring(football, EpgMinutesFromParts(2026, 11, 27, 18, 0)), "airing: football is not airing before it starts")

    ' --- cell span / clamping --------------------------------------
    winStart = EpgMinutesFromParts(2026, 11, 27, 20, 30)
    winEnd = EpgMinutesFromParts(2026, 11, 27, 23, 30)
    span = EpgCellSpan(football, winStart, winEnd)
    AssertEq(EpgMinField(span, "startMin"), winStart, "span: spanning program clamps its start to the window start")
    AssertEq(EpgMinField(span, "endMin"), EpgMinutesFromParts(2026, 11, 27, 23, 0), "span: spanning program keeps its real end inside the window")
    AssertTrue(GetBoolCI(span, "visible"), "span: spanning program is visible")

    newsSpan = EpgCellSpan(abcSched[2], winStart, winEnd)
    AssertEq(EpgMinField(newsSpan, "startMin"), EpgMinutesFromParts(2026, 11, 27, 23, 0), "span: late news keeps its real start")
    AssertEq(EpgMinField(newsSpan, "endMin"), winEnd, "span: late news clamps its end to the window end")
    AssertTrue(GetBoolCI(newsSpan, "visible"), "span: late news is visible")

    preSpan = EpgCellSpan(abcSched[0], winStart, winEnd)
    AssertTrue(not GetBoolCI(preSpan, "visible"), "span: pregame is not visible in the 20:30 window")

    deckSpan = EpgCellSpan(GetArr(bravo, "schedule")[0], winStart, winEnd)
    AssertEq(EpgMinField(deckSpan, "startMin"), winStart, "span: Below Deck ep1 clamps its start to the window start")
    AssertEq(EpgMinField(deckSpan, "endMin"), EpgMinutesFromParts(2026, 11, 27, 21, 0), "span: Below Deck ep1 keeps its real end")

    midSpan = EpgCellSpan(abcSched[0], EpgMinutesFromParts(2026, 11, 27, 18, 30), EpgMinutesFromParts(2026, 11, 27, 21, 30))
    AssertEq(EpgMinField(midSpan, "startMin"), EpgMinutesFromParts(2026, 11, 27, 18, 45), "span: mid-slot start (18:45) is preserved, not snapped")
    AssertTrue(GetBoolCI(midSpan, "visible"), "span: mid-slot pregame is visible in its window")

    ' --- filter ------------------------------------------------------
    fName = EpgFilterChannels(channels, "bravo")
    AssertEq(GetArr(fName, "channels").Count(), 1, "filter: 'bravo' matches 1 channel")
    AssertEq(GetStrCI(GetArr(fName, "channels")[0], "name"), "Bravo | USA", "filter: 'bravo' matches Bravo")
    AssertEq(GetArr(fName, "programMatches").Count(), 0, "filter: 'bravo' has no program matches")

    fProg = EpgFilterChannels(channels, "below deck")
    AssertEq(GetArr(fProg, "channels").Count(), 1, "filter: 'below deck' pulls in 1 channel")
    AssertEq(GetStrCI(GetArr(fProg, "channels")[0], "name"), "Bravo | USA", "filter: 'below deck' pulls in Bravo")
    pm = GetArr(fProg, "programMatches")
    AssertEq(pm.Count(), 2, "filter: 'below deck' matches both episodes")
    AssertEq(GetIntCI(pm[0], "streamId"), 102, "filter: first Below Deck match carries Bravo's streamId")
    AssertEq(GetIntCI(pm[0], "progIdx"), 0, "filter: first Below Deck match progIdx is 0")
    AssertEq(GetIntCI(pm[1], "progIdx"), 1, "filter: second Below Deck match progIdx is 1")
    AssertEq(GetStrCI(pm[0], "title"), "Below Deck", "filter: match carries the program title")

    fCase = EpgFilterChannels(channels, "BELOW DECK")
    AssertEq(GetArr(fCase, "programMatches").Count(), 2, "filter: matching is case-insensitive (upper query)")
    fCase2 = EpgFilterChannels(channels, "BrAvO")
    AssertEq(GetArr(fCase2, "channels").Count(), 1, "filter: matching is case-insensitive (mixed-case name)")

    fFoot = EpgFilterChannels(channels, "football")
    AssertEq(GetArr(fFoot, "channels").Count(), 1, "filter: 'football' pulls in ABC only")
    AssertEq(GetArr(fFoot, "programMatches").Count(), 2, "filter: 'football' matches pregame and the game itself")

    fNameOnly = EpgFilterChannels(channels, "cleveland")
    AssertEq(GetArr(fNameOnly, "channels").Count(), 1, "filter: 'cleveland' matches ABC by name")
    AssertEq(GetArr(fNameOnly, "programMatches").Count(), 0, "filter: 'cleveland' has no program matches")

    fEmpty = EpgFilterChannels(channels, "")
    AssertEq(GetArr(fEmpty, "channels").Count(), 3, "filter: empty query returns all channels")
    AssertEq(GetArr(fEmpty, "programMatches").Count(), 0, "filter: empty query has no program matches")

    fNone = EpgFilterChannels(channels, "zzz-no-match")
    AssertEq(GetArr(fNone, "channels").Count(), 0, "filter: a non-matching query returns no channels")
    AssertEq(GetArr(fNone, "programMatches").Count(), 0, "filter: a non-matching query returns no program matches")

    ' --- 12-hour formatting (build 00020) ----------------------
    AssertEq(EpgFormat12(0), "12:00 AM", "12h: midnight is 12:00 AM")
    AssertEq(EpgFormat12(30), "12:30 AM", "12h: 00:30 is 12:30 AM")
    AssertEq(EpgFormat12(60), "1:00 AM", "12h: 01:00 is 1:00 AM (no leading zero)")
    AssertEq(EpgFormat12(EpgMinutesFromParts(2026, 11, 27, 9, 5)), "9:05 AM", "12h: morning renders h:mm AM with padded minutes")
    AssertEq(EpgFormat12(720), "12:00 PM", "12h: noon is 12:00 PM")
    AssertEq(EpgFormat12(750), "12:30 PM", "12h: 12:30 is 12:30 PM")
    AssertEq(EpgFormat12(EpgMinutesFromParts(2026, 11, 27, 18, 30)), "6:30 PM", "12h: 18:30 is 6:30 PM")
    AssertEq(EpgFormat12(1439), "11:59 PM", "12h: 23:59 is 11:59 PM")
    AssertEq(EpgFormat12(1440 + 1110), "6:30 PM", "12h: minutes wrap mod 1440")
    AssertEq(EpgFormat12(-30), "11:30 PM", "12h: negative minutes wrap into the previous day")

    ' --- HTML entity decoding (build 00020) --------------------
    AssertEq(EpgDecodeEntities("can&apos;t"), "can't", "entities: &apos; decodes (the owner's TV bug)")
    AssertEq(EpgDecodeEntities("Tom &amp; Jerry"), "Tom & Jerry", "entities: &amp; decodes")
    AssertEq(EpgDecodeEntities("&quot;Hi&quot;"), Chr(34) + "Hi" + Chr(34), "entities: &quot; decodes")
    AssertEq(EpgDecodeEntities("it&#39;s"), "it's", "entities: &#39; decodes")
    AssertEq(EpgDecodeEntities("5 &lt; 6 &gt; 4"), "5 < 6 > 4", "entities: &lt; and &gt; decode")
    AssertEq(EpgDecodeEntities("a&nbsp;b"), "a b", "entities: &nbsp; becomes a space")
    AssertEq(EpgDecodeEntities("&#65;BC"), "ABC", "entities: decimal numeric reference decodes")
    AssertEq(EpgDecodeEntities("&amp;apos;"), "&apos;", "entities: single pass - &amp;apos; stays literal &apos;")
    AssertEq(EpgDecodeEntities("&unknown; stays"), "&unknown; stays", "entities: unknown entities pass through")
    AssertEq(EpgDecodeEntities("fish & chips"), "fish & chips", "entities: a bare ampersand passes through")
    AssertEq(EpgDecodeEntities("trailing &"), "trailing &", "entities: a trailing ampersand passes through")
    AssertEq(EpgDecodeEntities(""), "", "entities: empty string stays empty")
    AssertEq(EpgDecodeEntities("plain text"), "plain text", "entities: plain text is untouched")

    ' Decoding is applied at parse time, to channel names,
    ' current shows, program names and descriptions alike.
    entBody = ParseJsonBody("{""name"":""Tom &amp; Jerry TV"",""stream_icon"":"""",""stream_id"":7,""current_show"":""It&#39;s On"",""schedule"":[{""name"":""Can&apos;t Stop"",""description"":""He said &quot;no&quot; &amp; left"",""timestart"":""2026-11-27 20:00:00"",""timeend"":""2026-11-27 21:00:00""}]}")
    entChans = EpgParseChannels([entBody])
    AssertEq(entChans.Count(), 1, "entities: parse keeps the channel")
    AssertEq(GetStrCI(entChans[0], "name"), "Tom & Jerry TV", "entities: channel name decoded at parse")
    AssertEq(GetStrCI(entChans[0], "currentShow"), "It's On", "entities: current_show decoded at parse")
    entSched = GetArr(entChans[0], "schedule")
    AssertEq(GetStrCI(entSched[0], "name"), "Can't Stop", "entities: program name decoded at parse")
    AssertEq(GetStrCI(entSched[0], "desc"), "He said " + Chr(34) + "no" + Chr(34) + " & left", "entities: description decoded at parse")

    ' --- default category pick (build 00020) -------------------
    tagList1 = [{ "title": "Favorites", "tagValue": "favorites" }, { "title": "USA", "tagValue": "usa" }, { "title": "Sports", "tagValue": "sports" }]
    AssertEq(EpgPickDefaultTag(tagList1), 1, "default tag: parameter_name 'usa' wins")
    tagList2 = [{ "title": "News", "tagValue": "news" }, { "title": "USA", "tagValue": "us" }]
    AssertEq(EpgPickDefaultTag(tagList2), 1, "default tag: display name 'USA' wins when the param differs")
    tagList3 = [{ "title": "USA | East", "tagValue": "us-east" }]
    AssertEq(EpgPickDefaultTag(tagList3), 0, "default tag: 'USA | East' display qualifies")
    tagList4 = [{ "title": "Aussie USA Fans", "tagValue": "aussie" }, { "title": "Canada", "tagValue": "canada" }]
    AssertEq(EpgPickDefaultTag(tagList4), -1, "default tag: a name merely containing 'usa' does not qualify")
    tagList5 = [{ "title": "Sports", "tagValue": "USA" }]
    AssertEq(EpgPickDefaultTag(tagList5), 0, "default tag: parameter match is case-insensitive")
    AssertEq(EpgPickDefaultTag([]), -1, "default tag: an empty list has no default")
    AssertEq(EpgPickDefaultTag(invalid), -1, "default tag: invalid input has no default")

    if m.failures = 0 then
        print "ALL TESTS PASSED"
    else
        print "TESTS FAILED: " + m.failures.ToStr()
    end if
end sub
