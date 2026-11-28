' Library logic tests for the Viu Roku channel, run under the
' `brs` interpreter by tests/run_tests.sh. Every check is an
' assertion: failures print FAIL lines and the run ends with
' "TESTS FAILED" (and no ALL TESTS PASSED marker), which the
' shell script treats as a failing run.

' Load a fixture file from tests/fixtures/ (field shapes taken
' from the app's verified models - see apk/V5_EVIDENCE.md) and
' parse it exactly as a response body would be parsed.
function Fixture(name as string) as dynamic
    return ParseJsonBody(ReadAsciiFile("pkg:/tests/fixtures/" + name))
end function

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

sub Main()
    m.failures = 0

    AssertEq(UrlEscape("star wars & more!"), "star%20wars%20&%20more!", "UrlEscape matches OkHttp's canonical segment set (& and ! stay raw)")
    AssertEq(UrlEscape("plain-Title_09.~"), "plain-Title_09.~", "UrlEscape keeps safe chars")
    AssertEq(StrTrim("  hello  "), "hello", "StrTrim both ends")
    AssertEq(StrTrim("   "), "", "StrTrim all-space")

    env = ParseJsonBody("{""error"":2,""message"":""bad token""}")
    AssertEq(EnvelopeError(env), "bad token", "envelope error surfaces message")
    okEnv = ParseJsonBody("{""error"":0,""token"":""abc""}")
    AssertEq(EnvelopeError(okEnv), "", "error 0 is not an error")
    AssertEq(GetStr(okEnv, "token"), "abc", "GetStr reads token")
    AssertEq(GetStr(okEnv, "missing"), "", "GetStr missing key is empty")
    AssertEq(ParseJsonBody(""), invalid, "empty body parses to invalid")
    AssertEq(ParseJsonBody("not json"), invalid, "garbage body parses to invalid")
    AssertEq(ParseJsonBody("<html><body>502 Bad Gateway</body></html>"), invalid, "HTML error page parses to invalid without reaching ParseJson")
    AssertEq(ParseJsonBody("42"), invalid, "bare scalar body parses to invalid")
    AssertEq(GetInt(ParseJsonBody("  {""error"":0,""n"":7}"), "n"), 7, "leading-whitespace record body still parses")
    AssertEq(DetailYear({ release: "99999999999999999999" }), "99999999999999999999", "absurd digit-string release is shown verbatim, never fed to FromSeconds")
    AssertEq(DetailYear({ release: "1577836800000" }), "1577836800000", "millisecond-shaped release is shown verbatim, not read as seconds")

    links = ParseJsonBody("{""sd_link"":""http://x/sd.mp4"",""hd_link"":""http://x/hd.m3u8""}")
    AssertEq(PickStreamUrl(links), "http://x/hd.m3u8", "hd preferred over sd")
    AssertEq(StreamFormat(PickStreamUrl(links)), "hls", "m3u8 is hls")
    uhd = ParseJsonBody("{""sd_link"":""s"",""uhd_link"":""u"",""hd_link"":""h""}")
    AssertEq(PickStreamUrl(uhd), "h", "hd beats sd and uhd (app precedence hd > sd > uhd)")
    AssertEq(PickStreamUrl(ParseJsonBody("{}")), "", "no links gives empty")
    AssertEq(StreamFormat("http://x/v.mp4"), "mp4", "mp4 format")

    lst = ParseJsonBody("{""items"":[{""title"":""A""},{""title"":""B""}]}")
    AssertEq(UnwrapList(lst).Count(), 2, "unwrap items wrapper")
    bare = ParseJsonBody("[{""title"":""A""}]")
    AssertEq(UnwrapList(bare).Count(), 1, "unwrap bare array")
    AssertEq(UnwrapList(ParseJsonBody("{}")).Count(), 0, "unwrap empty object")

    login = ApiLogin("a@b.com", "pw")
    AssertEq(login.method, "POST", "login is POST")
    AssertEq(login.url, "https://api.viu.rs/api/4/authenticate", "login URL")
    body = ParseJsonBody(login.body)
    AssertEq(GetStr(body, "user"), "a@b.com", "login body user field")
    AssertEq(GetStr(body, "password"), "pw", "login body password field")

    AssertEq(ApiMovieLinks(42, "TOK").url, "https://api.viu.rs/api/4/movie/links/42/TOK", "movie links URL")
    AssertEq(ApiSeriesLinks(7, 2, 5, "TOK").url, "https://api.viu.rs/api/4/series/links/7/2/5/TOK", "series links URL")
    AssertEq(ApiHome("TOK").url, "https://api.viu.rs/api/4/home/TOK", "home URL")
    ' The app appends the search query RAW (apk/V5_EVIDENCE.md,
    ' CallSearch) - this assertion replaces the earlier
    ' escaped-query one, which encoded a refuted assumption.
    AssertEq(ApiSearch("a b", "TOK").url, "https://api.viu.rs/api/4/search/a%20b/TOK", "search URL percent-encodes the query (wire parity with the app's OkHttp canonicalisation)")
    AssertEq(ApiEpg("TOK", "news").url, "https://api.viu.rs/epgjson.php?token=TOK&tag=news", "epg URL carries the tag (app CallGetEPGV3 shape)")
    AssertEq(InStr(1, ApiEpg("TOK", "news").url, "tag=news") > 0, true, "epg URL contains tag=news")
    AssertEq(ApiEpg("TOK", "").url, "https://api.viu.rs/epgjson.php?token=TOK&tag=", "epg URL with an empty tag is the unfiltered fallback")
    AssertEq(ApiEpgTags("TOK").url, "https://api.viu.rs/epg_tags.php?token=TOK", "epg tags URL (guide categories, V6_FLOWS_2 S5.2)")
    AssertEq(ApiMovieDetail(39617, "TOK").url, "https://api.viu.rs/api/4/movie/detail/39617/TOK", "movie detail URL for a fixture code")
    AssertEq(ApiLiveLinks(55, "TOK").url, "https://api.viu.rs/api/4/live-tv/links/55/TOK", "live links URL")

    hist = ApiSaveHistory({ title_id: 1, title_type: 1, episode_id: 0, cur_time: 30, total_time: 100 }, "TOK")
    AssertEq(hist.method, "POST", "history save is POST")
    AssertEq(hist.url, "https://api.viu.rs/api/4/save/history/TOK", "history save URL carries token")

    fav = ApiFavorite(true, false, { title_id: 9, title_type: 1, stream_id: 0 }, "TOK")
    AssertEq(fav.url, "https://api.viu.rs/api/4/save/favorite/TOK", "favorite save URL")
    favLive = ApiFavorite(false, true, { title_id: 0, title_type: 3, stream_id: 5 }, "TOK")
    AssertEq(favLive.url, "https://api.viu.rs/api/4/remove/stream/favorite/TOK", "live favorite remove URL")

    links1 = ParseJsonBody("{""sd_link"":""http://x/sd.m3u8"",""hd_link"":""http://x/hd.m3u8"",""trailer_url"":""http://x/trailer.mp4""}")
    urls1 = PickStreamUrls(links1)
    AssertEq(urls1.Count(), 2, "PickStreamUrls returns both qualities, trailer excluded")
    AssertEq(urls1[0], "http://x/hd.m3u8", "PickStreamUrls prefers HD over SD")
    links2 = ParseJsonBody("{""source_link"":""http://x/movie.mp4""}")
    AssertEq(PickStreamUrl(links2), "http://x/movie.mp4", "PickStreamUrl falls back to any _link key")
    links3 = ParseJsonBody("{""links"":{""hd_link"":""http://x/nested.m3u8""}}")
    AssertEq(PickStreamUrl(links3), "http://x/nested.m3u8", "PickStreamUrl unwraps a nested links object")
    links4 = ParseJsonBody("{""subtitles"":[{""URL"":""http://x/en.vtt"",""display_language"":""English"",""iso_lang"":""en""}]}")
    subs = ExtractSubtitles(links4)
    AssertEq(subs.Count(), 1, "ExtractSubtitles reads the subtitles array")
    AssertEq(subs[0].TrackName, "http://x/en.vtt", "ExtractSubtitles maps URL to TrackName (Roku SubtitleTracks key)")
    AssertEq(subs[0].Language, "eng", "ExtractSubtitles maps iso_lang to Language AS A ROKU CODE (build 00025: 639-1 en -> 639-2/B eng; the raw two-letter value never rendered)")
    AssertEq(subs[0].Description, "English", "ExtractSubtitles maps display_language to Description")
    AssertEq(PickStreamUrl(links4), "", "subtitle URLs are not stream candidates")

    wRec = ParseJsonBody("{""data"":{""name"":""Wrapped"",""release"":""2019-05-01""}}")
    AssertEq(GetStr(UnwrapRecord(wRec), "name"), "Wrapped", "UnwrapRecord descends into data wrapper")
    arrRec = ParseJsonBody("[{""name"":""InArray""}]")
    AssertEq(GetStr(UnwrapRecord(arrRec), "name"), "InArray", "UnwrapRecord unwraps single-element array")
    bareRec = ParseJsonBody("{""name"":""Bare""}")
    AssertEq(GetStr(UnwrapRecord(bareRec), "name"), "Bare", "UnwrapRecord leaves a bare record alone")
    resLinks = ParseJsonBody("{""result"":{""hd_link"":""http://x/r.m3u8""}}")
    AssertEq(PickStreamUrl(resLinks), "http://x/r.m3u8", "PickStreamUrl unwraps a result wrapper")

    df = DetailFields(ParseJsonBody("{""data"":{""name"":""Wrapped"",""release"":""2019-05-01"",""imdb"":""7.5"",""description"":""Desc""}}"))
    AssertEq(df.name, "Wrapped", "DetailFields reads a wrapped name")
    AssertEq(df.year, "2019", "DetailFields extracts the year from a date string")
    AssertEq(df.vote, "7.5", "DetailFields falls back to the imdb key")
    ' The "Rated" bug (build 00023, the owner's Grinch
    ' photo: "IMDb 6.4 - Rated 6.8"): the Viu record
    ' carries SCORES (imdb_vote, rating) and NO content
    ' classification - the verified field lists have no
    ' such field. DetailFields must therefore yield an
    ' EMPTY cert for a Grinch-shaped record (the screens
    ' then omit "Rated" entirely), keep the score in
    ' `rating` (shown honestly as "Rating"), and read a
    ' classification only from a field that carries one.
    grinch = DetailFields(ParseJsonBody("{""name"":""How the Grinch Stole Christmas"",""imdb_vote"":""6.4"",""rating"":""6.8""}"))
    AssertEq(grinch.vote, "6.4", "rated: the Grinch IMDb score reads as the vote")
    AssertEq(grinch.rating, "6.8", "rated: the Grinch third-party score stays a score")
    AssertEq(grinch.cert, "", "rated: a record with no classification field yields NO cert (Rated is omitted, never the score)")
    certRec = DetailFields(ParseJsonBody("{""name"":""Some Movie"",""certification"":""PG"",""rating"":""7.1""}"))
    AssertEq(certRec.cert, "PG", "rated: a real classification field is read as the cert")
    AssertEq(certRec.rating, "7.1", "rated: the score is still separate when a cert exists")
    AssertEq(DetailYear(ParseJsonBody("{""release"":1577836800}")), "2020", "DetailYear converts epoch seconds")
    AssertEq(DetailYear(ParseJsonBody("{""release"":""1969""}")), "1969", "DetailYear keeps a plain year")

    home = ParseJsonBody("[{""header"":""Row A"",""items"":[{""title"":""One"",""cover"":""http://x/1.jpg"",""code"":11},{""name"":""Two"",""poster"":""http://x/2.jpg"",""code"":12}]},{""header"":""Empty"",""items"":[]}]")
    rows = ParseHomeRows(home)
    AssertEq(rows.Count(), 1, "ParseHomeRows drops empty rows")
    AssertEq(rows[0].items.Count(), 2, "ParseHomeRows reads items")
    AssertEq(rows[0].items[0].videoId, 11, "ParseHomeRows: first item carries videoId = its code")
    AssertEq(rows[0].items[1].videoId, 12, "ParseHomeRows: second item carries videoId = its code")
    ' V8 regression (build 00013 hardware): EVERY title hit
    ' the fail-loud "missing id" screen even with quoted sender
    ' keys and a case-insensitive ParseJson at the scene, so
    ' navigation no longer serializes at all - the params AA is
    ' passed natively and the receiver reads the id through
    ' the CI-scan getters. These assertions pin the receive
    ' side of that contract, including the worst case the
    ' device presented: the id stored under a LOWERCASED key,
    ' which an exact-case read on a case-sensitive AA misses.
    homeItem = rows[0].items[0]
    homeParams = { "videoId": homeItem.videoId, "title": homeItem.title, "isSeries": homeItem.isSeries, "isLive": homeItem.isLive, "liveUrl": homeItem.liveUrl, "cover": homeItem.cover, "background": homeItem.background, "year": homeItem.year }
    AssertEq(GetIntCI(homeParams, "videoId"), 11, "V8 nav params passed natively: GetIntCI reads the home item id")
    lowParams = ParseJsonBody("{""videoid"":39617,""title"":""Grinch"",""isseries"":false,""islive"":false,""liveurl"":""""}")
    AssertEq(GetIntCI(lowParams, "videoId"), 39617, "V8 CI-scan read finds the id under the lowercased key")
    AssertEq(GetBoolCI(lowParams, "isSeries"), false, "V8 CI-scan read finds isseries")
    AssertEq(GetStrCI(lowParams, "liveUrl"), "", "V8 CI-scan read finds liveurl")
    AssertEq(GetStrCI(lowParams, "title"), "Grinch", "V8 CI-scan read finds title")
    AssertEq(LookupCI(lowParams, "missing"), invalid, "LookupCI returns invalid for an absent key")
    AssertEq(GetIntCI({ "videoId": "2357" }, "videoId"), 2357, "GetIntCI coerces a string id")
    AssertEq(GetIntCI({ "videoId": 2357.0 }, "videoId"), 2357, "GetIntCI coerces a float id")
    AssertEq(rows[0].items[1].title, "Two", "VideoToAA falls back to the name key")
    AssertEq(rows[0].items[1].cover, "http://x/2.jpg", "VideoToAA falls back to the poster key")
    homeW = ParseJsonBody("{""data"":[{""title"":""Row B"",""videos"":[{""title"":""Three"",""code"":13}]}]}")
    rowsW = ParseHomeRows(homeW)
    AssertEq(rowsW.Count(), 1, "ParseHomeRows unwraps a data wrapper")
    AssertEq(rowsW[0].header, "Row B", "ParseHomeRows header falls back to title")
    AssertEq(rowsW[0].items.Count(), 1, "ParseHomeRows reads the videos key")

    ' Resume data + fraction (build 00024): history records
    ' carry cur_time / total_time in ms; the poster walls
    ' paint the fraction as a progress bar.
    histW = ParseJsonBody("[{""title"":""Continue Watching"",""items"":[{""title"":""Halfway"",""code"":21,""cur_time"":1800000,""total_time"":3600000},{""title"":""Fresh"",""code"":22}]}]")
    hrows = ParseHomeRows(histW)
    AssertEq(hrows[0].items[0].resumePos, 1800000, "VideoToAA carries cur_time as resumePos (ms)")
    AssertEq(hrows[0].items[0].resumeDur, 3600000, "VideoToAA carries total_time as resumeDur (ms)")
    AssertEq(hrows[0].items[1].resumePos, 0, "VideoToAA resumePos defaults to 0 without history fields")
    AssertEq(ResumeFraction(1800000&, 3600000&), 0.5, "ResumeFraction halfway is 0.5")
    AssertEq(ResumeFraction(250&, 1000&), 0.25, "ResumeFraction quarter is 0.25")
    AssertEq(ResumeFraction(0&, 1000&), 0.0, "ResumeFraction no position is 0 (no bar)")
    AssertEq(ResumeFraction(500&, 0&), 0.0, "ResumeFraction no duration is 0 (no bar)")
    AssertEq(ResumeFraction(1000&, 1000&), 0.0, "ResumeFraction finished title is 0 (nothing to resume)")
    AssertEq(ResumeFraction(1500&, 1000&), 0.0, "ResumeFraction past-the-end is 0")
    cwW = ParseJsonBody("[{""title"":""CW"",""items"":[{""title"":""Str"",""code"":23,""continue_watching_time"":""900000"",""total_time"":""1800000""}]}]")
    cwrows = ParseHomeRows(cwW)
    AssertEq(cwrows[0].items[0].resumePos, 900000, "VideoToAA reads continue_watching_time (string) as resumePos")
    AssertEq(ResumeFraction(cwrows[0].items[0].resumePos, cwrows[0].items[0].resumeDur), 0.5, "ResumeFraction from string-shaped history fields")

    vid = ParseJsonBody("{""title"":""Dune"",""cover"":""http://x/c.jpg"",""is_series"":0,""title_id"":77}")
    AssertEq(VideoId(vid), 77, "VideoId reads title_id")
    vidCode = ParseJsonBody("{""title"":""Dune"",""code"":39617,""title_id"":77}")
    AssertEq(VideoId(vidCode), 39617, "VideoId prefers code (the app's detail/links key)")
    vidCodeStr = ParseJsonBody("{""title"":""Dune"",""code"":""28411""}")
    AssertEq(VideoId(vidCodeStr), 28411, "VideoId parses a string code")
    vidAlias = ParseJsonBody("{""title"":""Grinch"",""video_id"":2357}")
    AssertEq(VideoId(vidAlias), 2357, "V8 VideoId falls back to video_id when code is absent")
    vidCase = ParseJsonBody("{""title"":""Grinch"",""Code"":2357}")
    AssertEq(VideoId(vidCase), 2357, "V8 VideoId finds code under a case-variant key")
    AssertEq(IsSeriesVideo(vid), false, "movie is not series")
    AssertEq(GetInt(vid, "is_series"), 0, "GetInt numeric")

    ' Real-shape fixtures (tests/fixtures/, built field-for-field
    ' from the Android models in apk/V5_EVIDENCE.md). These pin
    ' the CORRECTED V6 contract: the only playable URLs are the
    ' links reply's *_link keys - the detail record's sd/hd/uhd
    ' are "1"/"0" availability FLAGS, not URLs (the earlier
    ' two-source reading was overturned by the instruction-level
    ' trace in apk/V6_DETAIL_FLOW.md).
    det = ParseJsonBody(ReadAsciiFile("pkg:/tests/fixtures/movie_detail.json"))
    dfx = DetailFields(det)
    AssertEq(dfx.name, "Dune: Part Two", "fixture detail: name")
    AssertEq(Left(dfx.description, 13), "Paul Atreides", "fixture detail: description")
    AssertEq(dfx.year, "2024", "fixture detail: year from the release date string")
    AssertEq(dfx.vote, "8.3", "fixture detail: imdb_vote")
    AssertEq(dfx.runtime, "166", "fixture detail: runtime")
    AssertEq(dfx.isFavorite, true, "fixture detail: is_favorite")
    fl = ParseJsonBody(ReadAsciiFile("pkg:/tests/fixtures/movie_links_full.json"))
    flu = PickStreamUrls(fl)
    AssertEq(flu.Count(), 3, "fixture links: 3 candidates from the links reply")
    AssertEq(flu[0], "https://cdn.example.test/dune2/hd.m3u8", "fixture links: hd_link first (app precedence)")
    AssertEq(flu[2], "https://cdn.example.test/dune2/uhd.m3u8", "fixture links: uhd_link last (app precedence), trailer excluded")
    el = ParseJsonBody(ReadAsciiFile("pkg:/tests/fixtures/movie_links_empty.json"))
    AssertEq(PickStreamUrls(el).Count(), 0, "fixture links: empty links reply gives no candidates (no detail fallback exists)")
    AssertEq(ExtractSubtitles(fl).Count(), 2, "fixture links: both subtitle tracks extracted")
    sr = ParseJsonBody(ReadAsciiFile("pkg:/tests/fixtures/search_results.json"))
    sra = VideosToAAs(UnwrapList(sr))
    AssertEq(sra.Count(), 3, "fixture search: bare array parses to 3 results")
    AssertEq(sra[0].videoId, 39617, "fixture search: code becomes videoId")
    AssertEq(sra[1].isSeries, true, "fixture search: is_series flag parses")

    ' Seasons: the ListSeason object shape (V6 series scope).
    sz = ParseJsonBody(ReadAsciiFile("pkg:/tests/fixtures/seasons_v2.json"))
    szr = UnwrapRecord(sz)
    AssertEq(GetArr(szr, "seasons").Count(), 2, "fixture seasons: ListSeason carries 2 seasons")
    AssertEq(GetStr(szr, "serie_name"), "Dark", "fixture seasons: serie_name")
    eps1 = GetArr(GetArr(szr, "seasons")[0], "episodes")
    AssertEq(eps1.Count(), 2, "fixture seasons: season 1 has 2 episodes")
    AssertEq(GetInt(eps1[1], "episode_number"), 2, "fixture seasons: episode_number from the episode record")
    AssertEq(GetInt(eps1[0], "episode_id"), 501, "fixture seasons: episode_id keys history saves")
    AssertEq(ApiSeriesLinks(90210, 1, 2, "TOK").url, "https://api.viu.rs/api/4/series/links/90210/1/2/TOK", "series links URL: home code + episode record season/episode")
    AssertEq(ApiHistoryPosition(1, 90210, 3, "TOK").url, "https://api.viu.rs/api/4/history/1/90210/3/TOK", "history position URL: {is_series=1}/{code}/{episode_number} (conformance S1.13)")
    AssertEq(ApiHistoryPosition(0, 39617, 0, "TOK").url, "https://api.viu.rs/api/4/history/0/39617/0/TOK", "history position URL: movie form is_series=0, episode 0")
    AssertEq(UrlEscape("l'amour"), "l'amour", "UrlEscape leaves the apostrophe raw, like OkHttp")
    AssertEq(UrlEscape("a/b"), "a%2Fb", "UrlEscape still encodes the segment-breaking slash")
    AssertEq(UrlEscape("caf" + Chr(233)), "caf%C3%A9", "UrlEscape encodes non-ASCII as UTF-8 bytes")
    AssertEq(EnvelopeError(ParseJsonBody("{""error"":""3"",""message"":""session dead""}")), "session dead", "string-typed envelope error is recognised, not treated as a record")
    AssertEq(EnvelopeError(ParseJsonBody("{""error"":true,""message"":""boom""}")), "boom", "boolean-typed envelope error is recognised")
    AssertEq(EnvelopeError(ParseJsonBody("{""error"":false,""name"":""Real Title""}")), "", "boolean false error field is not an error")
    ' History time units (apk/APP_INVENTORY.md): the wire is
    ' MILLISECONDS; the player works in seconds. Conversions
    ' happen only at the boundary functions.
    AssertEq(MsToSeconds(3720000), 3720, "MsToSeconds converts a wire position to seconds")
    AssertEq(MsToSeconds(3720500), 3720, "MsToSeconds truncates sub-second residue")
    AssertEq(MsToSeconds(0), 0, "MsToSeconds zero")
    AssertEq(SecondsToMs(3720.0), 3720000, "SecondsToMs converts a player position to wire ms")
    AssertEq(SecondsToMs(invalid), 0, "SecondsToMs invalid is zero")
    AssertEq(ToLong("11175"), 11175, "ToLong parses a numeric string id")
    AssertEq(ToLong(42), 42, "ToLong passes numbers through")
    f2 = DetailFields(ParseJsonBody(ReadAsciiFile("pkg:/tests/fixtures/movie_detail.json")))
    AssertEq(MsToSeconds(f2.continueTime), 3720, "fixture continue_watching_time is milliseconds on the wire (3720000 ms = 3720 s)")

    ' --- Fixtures: real record shapes from the app (apk/V5_EVIDENCE.md)

    ' Movie detail: a BARE VideoDetail object (no wrapper - the app
    ' parses it verbatim). This is the shape whose misreading showed
    ' up on hardware as an empty details screen.
    mDet = Fixture("movie_detail.json")
    mf = DetailFields(mDet)
    AssertEq(mf.name, "Dune: Part Two", "fixture detail: name from the name key")
    AssertEq(mf.description, "Paul Atreides unites with Chani and the Fremen while seeking revenge against the conspirators who destroyed his family.", "fixture detail: description populated")
    AssertEq(mf.cover, "https://img.example.test/dune2/cover.jpg", "fixture detail: cover")
    AssertEq(mf.backdrop, "https://img.example.test/dune2/backdrop.jpg", "fixture detail: backdrop")
    AssertEq(mf.year, "2024", "fixture detail: year from the release date string")
    AssertEq(mf.runtime, "166", "fixture detail: runtime")
    AssertEq(mf.vote, "8.3", "fixture detail: vote from imdb_vote")
    AssertEq(mf.rating, "PG-13", "fixture detail: rating")
    AssertEq(mf.isFavorite, true, "fixture detail: is_favorite true")
    AssertEq(mf.continueWatching, true, "fixture detail: continue_watching true")
    AssertEq(mf.continueTime, 3720000, "fixture detail: continue_watching_time as long (milliseconds on the wire)")
    AssertEq(mf.titleId, 8812, "fixture detail: title_id")

    ' Series detail: same model, is_series set, no direct stream
    ' URLs on the series record itself (episodes carry their own).
    sDet = Fixture("series_detail.json")
    sf = DetailFields(sDet)
    AssertEq(sf.name, "Dark", "fixture series detail: name")
    AssertEq(sf.description, "A missing child sets four families on a frantic hunt for answers as they unearth a mind-bending mystery that spans three generations.", "fixture series detail: description populated")
    AssertEq(sf.year, "2017", "fixture series detail: year")
    AssertEq(sf.vote, "8.7", "fixture series detail: vote")
    AssertEq(sf.isFavorite, false, "fixture series detail: is_favorite false")
    AssertEq(sf.continueWatching, false, "fixture series detail: continue_watching false")
    AssertEq(GetInt(sDet, "is_series"), 1, "fixture series detail: is_series flag")
    AssertEq(GetInt(sDet, "season"), 1, "fixture series detail: season number")

    ' Links, full: every quality key plus subtitles. Order is
    ' the APP's precedence hd, sd, uhd (V6_PLAYBACK_FLOW.md;
    ' re-pinned in V6 - earlier stages pinned uhd-first from a
    ' superseded reading) and the trailer must never be a
    ' playback candidate.
    fLinks = Fixture("movie_links_full.json")
    AssertEq(EnvelopeError(fLinks), "", "fixture links: error 0 is not an error")
    fUrls = PickStreamUrls(fLinks)
    AssertEq(fUrls.Count(), 3, "fixture links: three quality candidates")
    AssertEq(fUrls[0], "https://cdn.example.test/dune2/hd.m3u8", "fixture links: hd first")
    AssertEq(fUrls[1], "https://cdn.example.test/dune2/sd.mp4", "fixture links: sd second")
    AssertEq(fUrls[2], "https://cdn.example.test/dune2/uhd.m3u8", "fixture links: uhd third")
    AssertEq(PickStreamUrl(fLinks), "https://cdn.example.test/dune2/hd.m3u8", "fixture links: PickStreamUrl is hd")
    AssertEq(StreamFormat(fUrls[0]), "hls", "fixture links: hd m3u8 is hls")
    AssertEq(StreamFormat(fUrls[1]), "mp4", "fixture links: sd mp4 is mp4")
    fSubs = ExtractSubtitles(fLinks)
    AssertEq(fSubs.Count(), 2, "fixture links: two subtitle tracks")
    AssertEq(fSubs[0].TrackName, "https://cdn.example.test/dune2/subs/en.srt", "fixture subs: TrackName from the capitalised URL key")
    AssertEq(fSubs[0].Language, "eng", "fixture subs: Language is the Roku 639-2/B code for iso_lang en (build 00025)")
    AssertEq(fSubs[0].Description, "English", "fixture subs: Description from display_language")
    AssertEq(fSubs[1].TrackName, "https://cdn.example.test/dune2/subs/es.srt", "fixture subs: second track URL")
    AssertEq(fSubs[1].Language, "spa", "fixture subs: second track language mapped es -> spa (build 00025)")

    ' --- Subtitle language mapping + trailer extraction
    ' (build 00025) ---
    ' Roku's SubtitleTracks Language must be the ISO
    ' 639-2/B three-letter code; the service sends 639-1.
    AssertEq(Iso6391ToRoku("en"), "eng", "langmap: en -> eng")
    AssertEq(Iso6391ToRoku("es"), "spa", "langmap: es -> spa")
    AssertEq(Iso6391ToRoku("fr"), "fre", "langmap: fr -> fre (639-2/B bibliographic form)")
    AssertEq(Iso6391ToRoku("de"), "ger", "langmap: de -> ger (639-2/B bibliographic form)")
    AssertEq(Iso6391ToRoku("zh"), "chi", "langmap: zh -> chi (639-2/B bibliographic form)")
    AssertEq(Iso6391ToRoku("EN"), "eng", "langmap: case-insensitive")
    AssertEq(Iso6391ToRoku("eng"), "eng", "langmap: a three-letter code passes through")
    AssertEq(Iso6391ToRoku("xx"), "xx", "langmap: an unknown code passes through unchanged (the OS ignores what it cannot match)")
    AssertEq(Iso6391ToRoku(""), "", "langmap: empty stays empty")
    ' The trailer source: the links payload's own
    ' trailer_url field (fixture carries one).
    AssertEq(ExtractTrailerUrl(fLinks), "https://cdn.example.test/dune2/trailer.mp4", "trailer: ExtractTrailerUrl reads trailer_url from the links payload")
    AssertEq(ExtractTrailerUrl(eLinks), "", "trailer: no trailer_url -> no preview")
    AssertEq(ExtractTrailerUrl(ParseJsonBody("{""trailer_url"":""notaurl""}")), "", "trailer: a non-stream trailer_url is rejected")
    AssertEq(ExtractTrailerUrl(invalid), "", "trailer: invalid links -> no preview")
    ' The 5-second hover rule, pinned at the boundary.
    AssertEq(TrailerDue(1000, 5999), false, "trailer: 4.999s of hover is not due")
    AssertEq(TrailerDue(1000, 6000), true, "trailer: exactly 5s of hover is due")
    AssertEq(TrailerDue(0, 999999), false, "trailer: no settle timestamp -> never due")

    ' Links, empty qualities: the chain is EMPTY, full stop. The
    ' detail record's uhd/hd/sd are "1"/"0" availability flags,
    ' not URLs (apk/V6_DETAIL_FLOW.md), so nothing rescues an
    ' empty links reply - the flags contract is pinned in
    ' tests/test_v6_detail_flags.brs.
    eLinks = Fixture("movie_links_empty.json")
    AssertEq(PickStreamUrls(eLinks).Count(), 0, "fixture empty links: no candidates from links alone")
    AssertEq(PickStreamUrl(eLinks), "", "fixture empty links: PickStreamUrl empty")
    AssertEq(ExtractSubtitles(eLinks).Count(), 0, "fixture empty links: no subtitles")

    ' Search: CallSearch parses a BARE array of Video. Unwrapping
    ' must keep all rows and the wall mapping must carry the code
    ' (the only id) through to the details screen.
    sRes = Fixture("search_results.json")
    sList = UnwrapList(sRes)
    AssertEq(sList.Count(), 3, "fixture search: bare array unwraps to 3 results")
    sAAs = VideosToAAs(sList)
    AssertEq(sAAs.Count(), 3, "fixture search: 3 wall items")
    AssertEq(sAAs[0].title, "Dune: Part Two", "fixture search: first title")
    AssertEq(sAAs[0].cover, "https://img.example.test/dune2/cover.jpg", "fixture search: first cover")
    AssertEq(sAAs[0].videoId, 39617, "fixture search: movie id comes from code")
    AssertEq(sAAs[0].isSeries, false, "fixture search: movie is not series")
    AssertEq(sAAs[1].title, "Dark", "fixture search: series title")
    AssertEq(sAAs[1].videoId, 90210, "fixture search: series id comes from code")
    AssertEq(sAAs[1].isSeries, true, "fixture search: series flag carried through")
    AssertEq(sAAs[2].videoId, 90213, "fixture search: episode id comes from code")
    AssertEq(VideoId(sList[2]), 90213, "fixture search: VideoId reads code on the raw record")

    ' V8 regression (build 00013 hardware), end to end on the
    ' search path: a real parsed search item, carried through
    ' the nav params the screens build and handed over
    ' NATIVELY (no serialization - that hop is what hardware
    ' killed), yields a detail request for its own code via
    ' the receiver's CI-scan read - never movie/detail/0.
    navItem = sAAs[0]
    navParams = { "videoId": navItem.videoId, "title": navItem.title, "isSeries": navItem.isSeries, "isLive": navItem.isLive, "liveUrl": navItem.liveUrl, "cover": navItem.cover, "background": navItem.background, "year": navItem.year }
    AssertEq(GetIntCI(navParams, "videoId"), 39617, "V8 nav params passed natively: search item videoId read at the receiver")
    AssertEq(ApiMovieDetail(GetIntCI(navParams, "videoId"), "TOK").url, "https://api.viu.rs/api/4/movie/detail/39617/TOK", "V8 detail request from a parsed search item is movie/detail/39617 - never /0")

    ' --- Build 00015: THE ID BUG regression (boxed scalars) ---
    ' On device, values pulled out of an AA are BOXED objects:
    ' type() reports "roInt"/"roFloat"/"roString"/"roBoolean"
    ' and the pre-fix getters dispatched on the host names
    ' ("Integer"/"String"/...), so every numeric field read as
    ' 0 on hardware while all host tests passed. The host brs
    ' interpreter DOES reproduce the boxing with CreateObject,
    ' so these assertions fail against the pre-fix Parser.brs
    ' (verified by the coordinator run) and pass after it.
    boxedCode = CreateObject("roInt")
    boxedCode.SetInt(39617)
    boxedItem = { "code": boxedCode, "title": "Boxed Movie", "is_series": 0 }
    AssertEq(type(boxedItem["code"]), "roInt", "host reproduces device boxing: AA-stored int reports roInt")
    AssertEq(VideoId(boxedItem), 39617, "boxed code: VideoId reads a boxed roInt code")
    AssertEq(GetInt(boxedItem, "code"), 39617, "boxed code: GetInt reads a boxed roInt")
    AssertEq(GetStr(boxedItem, "code"), "39617", "boxed code: GetStr stringifies a boxed roInt")
    AssertEq(ToLong(boxedItem["code"]), 39617, "boxed code: ToLong reads a boxed roInt")
    boxedErr = CreateObject("roInt")
    boxedErr.SetInt(2)
    AssertEq(EnvelopeError({ "error": boxedErr, "message": "bad token" }), "bad token", "boxed error code: EnvelopeError recognises a boxed roInt error")
    boxedFloat = CreateObject("roFloat")
    boxedFloat.SetFloat(7.0)
    AssertEq(GetInt({ "n": boxedFloat }, "n"), 7, "boxed float: GetInt coerces a boxed roFloat")
    boxedBool = CreateObject("roBoolean")
    boxedBool.SetBoolean(true)
    AssertEq(GetBoolCI({ "is_series": boxedBool }, "is_series"), true, "boxed bool: GetBoolCI reads a boxed roBoolean")
    boxedLong = CreateObject("roLongInteger")
    boxedLong.SetLongInt(3720000&)
    AssertEq(GetLong({ "time": boxedLong }, "time"), 3720000, "boxed long: GetLong reads a boxed roLongInteger")
    boxedHomeItem = { "code": boxedCode, "title": "Boxed Movie", "cover": "http://x/b.jpg", "is_series": 0, "is_live": 0 }
    boxedHome = [{ "header": "Boxed Row", "highlight": 0, "items": [boxedHomeItem] }]
    boxedRows = ParseHomeRows(boxedHome)
    AssertEq(boxedRows.Count(), 1, "boxed home: row parses")
    AssertEq(boxedRows[0].items[0].videoId, 39617, "boxed home: ParseHomeRows yields a non-zero videoId from a boxed code")
    ' VideoId hardening: normalised-key scan + nested descent.
    AssertEq(VideoId({ "VIDEOID": 777 }), 777, "VideoId scan: upper-case VIDEOID key found by normalised scan")
    AssertEq(VideoId({ "data": { "code": 888 } }), 888, "VideoId scan: one level of nested descent finds code")

    ' True home shape fixture: bare array of
    ' {header, highlight, items:[full Video records]}.
    homeFx = Fixture("home_reply.json")
    homeFxRows = ParseHomeRows(homeFx)
    AssertEq(homeFxRows.Count(), 2, "home fixture: both non-empty rows parse")
    AssertEq(homeFxRows[0].items[0].videoId, 39617, "home fixture: first item id is its numeric code (non-zero)")
    AssertEq(homeFxRows[0].items[1].isSeries, true, "home fixture: series flag parses")
    AssertEq(homeFxRows[1].items[0].isLive, true, "home fixture: live flag parses")
    AssertEq(homeFxRows[1].items[0].videoId, 555, "home fixture: live item id parses")

    ' --- Build 00015: TMDB / VixSrc fallback (pure functions) ---
    AssertEq(TmdbSearchUrl("Dune Part Two", 2024, false), "https://api.themoviedb.org/3/search/movie?query=Dune%20Part%20Two&language=en-US&primary_release_year=2024", "tmdb search URL: movie shape with year")
    AssertEq(TmdbSearchUrl("Dark", 2017, true), "https://api.themoviedb.org/3/search/tv?query=Dark&language=en-US&first_air_date_year=2017", "tmdb search URL: tv shape with year")
    AssertEq(VixSrcPageUrl(693134, false, 0, 0), "https://vixsrc.to/movie/693134", "vixsrc page URL: movie")
    AssertEq(VixSrcPageUrl(1399, true, 1, 1), "https://vixsrc.to/tv/1399/1/1", "vixsrc page URL: episode")
    searchFx = Fixture("tmdb_search_dune2.json")
    matchFx = TmdbPickMatch(GetArr(searchFx, "results"), "Dune: Part Two", 2024, false)
    AssertEq(TmdbIdOf(matchFx), 693134, "tmdb pick: exact title + year beats decoys (wrong year, spoof title)")
    AssertEq(TmdbPickMatch(GetArr(searchFx, "results"), "Nonexistent Title", 2024, false), invalid, "tmdb pick: no exact title match is unresolved, never a guess")
    AssertEq(TmdbWebSearchId("<a href=" + Chr(34) + "/movie/693134-dune-part-two" + Chr(34) + ">x</a>", false, "Dune: Part Two", 2024), 693134, "tmdb web search: id scraped from canonical href (slug confirms)")
    AssertEq(TmdbWebSearchId("<a href=" + Chr(34) + "/tv/1399-breaking-bad" + Chr(34) + ">x</a>", true, "Breaking Bad", 2008), 1399, "tmdb web search: tv id scraped (slug confirms)")
    ' Scrape verification (Eden round-1 defect 1): a candidate
    ' is accepted only when confirmed against title/year -
    ' never the first href as a guess.
    webYearFx = ReadAsciiFile("pkg:/tests/fixtures/tmdb_websearch_yearcheck.html.txt")
    AssertEq(TmdbWebSearchId(webYearFx, false, "Dune", 2021), 438631, "tmdb web search year-check: first same-slug href with a non-matching neighbouring year is skipped, the later matching href is picked")
    AssertEq(TmdbWebSearchId(webYearFx, false, "Dune", 1984), 841, "tmdb web search year-check: the 1984 href is picked when 1984 is the wanted year")
    AssertEq(TmdbWebSearchId(webYearFx, false, "Dune", 2000), 0, "tmdb web search year-check: no candidate within +/-1 of the wanted year is unresolved, never a guess")
    AssertEq(TmdbWebSearchId("<a href=" + Chr(34) + "/movie/999999-some-other-title" + Chr(34) + ">x</a> March 1, 2024", false, "Dune: Part Two", 2024), 0, "tmdb web search slug-check: a year-matching href whose slug is a different title is unresolved, never a guess")
    pageFx = ReadAsciiFile("pkg:/tests/fixtures/tmdb_vixsrc_page_sample.html.txt")
    exFx = ExtractMasterPlaylist(pageFx)
    AssertEq(GetStrCI(exFx, "url"), "https://playlist.example.test/dune2/playlist.m3u8", "vixsrc extract: masterPlaylist url")
    AssertEq(GetStrCI(exFx, "token"), "DUMMYTOKEN123", "vixsrc extract: masterPlaylist token")
    AssertEq(GetStrCI(exFx, "expires"), "1899999999", "vixsrc extract: masterPlaylist expires")
    builtFx = BuildVixSrcStreamUrl(exFx)
    AssertEq(builtFx, "https://playlist.example.test/dune2/playlist.m3u8?token=DUMMYTOKEN123&expires=1899999999&h=1&lang=en", "vixsrc build: tokenised playlist URL composes token+expires+h+lang")
    AssertEq(Left(builtFx, 33), "https://playlist.example.test/dun", "vixsrc build: stream URL host/shape")
    shellFx = ReadAsciiFile("pkg:/tests/fixtures/tmdb_embed_rakan_vixsrc.html.txt")
    AssertEq(ExtractMasterPlaylist(shellFx), invalid, "vixsrc extract: recorded shell page yields no bogus stream")
    apiFx = ReadAsciiFile("pkg:/tests/fixtures/tmdb_embed_rakan_vixsrc_api.json.txt")
    AssertEq(ExtractMasterPlaylist(apiFx), invalid, "vixsrc extract: recorded API JSON is not a page playlist")
    AssertEq(IsPlaylistBody("#EXTM3U" + Chr(10) + "#EXT-X-VERSION:3"), true, "playlist body: #EXTM3U recognised")
    AssertEq(IsPlaylistBody("<html>nope</html>"), false, "playlist body: HTML rejected")
    chainFx = BuildFallbackChain(["https://viu/hd.m3u8", "https://viu/sd.m3u8"], VixSrcFallbackEntry(builtFx))
    AssertEq(chainFx.Count(), 3, "fallback chain: Viu URLs plus one fallback entry")
    AssertEq(chainFx[0], "https://viu/hd.m3u8", "fallback chain: Viu URL first")
    AssertEq(GetStrCI(chainFx[2], "url"), builtFx, "fallback chain: fallback entry last")
    AssertEq(GetStrCI(chainFx[2], "format"), "hls", "fallback chain: fallback entry forces hls")
    AssertEq(BuildFallbackChain(["https://viu/hd.m3u8"], invalid).Count(), 1, "fallback chain: no fallback entry adds nothing")
    ' Metadata fill: stub Viu detail + TMDB fixture.
    stubFx = DetailFields(ParseJsonBody("{""error"":0,""name"":""""}"))
    AssertEq(stubFx.name, "", "tmdb meta: stub detail starts nameless")
    tmdbFx = TmdbDetailToFields(Fixture("tmdb_detail_dune2.json"), invalid)
    AssertEq(tmdbFx.name, "Dune: Part Two", "tmdb meta: name from TMDB title")
    AssertEq(tmdbFx.runtime, "166", "tmdb meta: runtime from TMDB")
    AssertEq(tmdbFx.cover, "https://image.tmdb.org/t/p/w500/dune2poster.jpg", "tmdb meta: cover built from poster_path")
    AssertEq(tmdbFx.director, "Denis Villeneuve", "tmdb meta: director from credits crew")
    AssertEq(tmdbFx.casting, "Timothee Chalamet, Zendaya, Rebecca Ferguson", "tmdb meta: casting from credits cast")
    mergedFx = MergeDetailFields(stubFx, tmdbFx)
    AssertEq(mergedFx.name, "Dune: Part Two", "tmdb meta merge: stub name filled")
    AssertEq(mergedFx.year, "2024", "tmdb meta merge: stub year filled")
    viuFx = DetailFields(Fixture("movie_detail.json"))
    mergedFx2 = MergeDetailFields(viuFx, tmdbFx)
    AssertEq(mergedFx2.description, "Paul Atreides unites with Chani and the Fremen while seeking revenge against the conspirators who destroyed his family.", "tmdb meta merge: non-empty Viu description NOT overwritten")
    AssertEq(mergedFx2.vote, "8.3", "tmdb meta merge: non-empty Viu vote NOT overwritten")
    viuCastFx = MergeDetailFields({ "casting": "Viu Cast", "director": "", "tagline": "" }, tmdbFx)
    AssertEq(viuCastFx.casting, "Viu Cast", "tmdb meta merge: non-empty Viu casting NOT overwritten (fill-only-empty applies to casting/director/tagline too)")
    AssertEq(viuCastFx.director, "Denis Villeneuve", "tmdb meta merge: empty Viu director filled from TMDB")
    ' TMDB certification (build 00023): the one real
    ' content classification in the chain - movies via
    ' release_dates, series via content_ratings, US
    ' preferred, empty when absent - and it merges into
    ' a Viu record's empty cert like every other fill.
    certMovie = TmdbDetailToFields(ParseJsonBody("{""title"":""Toon"",""release_dates"":{""results"":[{""iso_3166_1"":""GB"",""release_dates"":[{""certification"":""U""}]},{""iso_3166_1"":""US"",""release_dates"":[{""certification"":""""},{""certification"":""PG""}]}]}}"), invalid)
    AssertEq(certMovie.cert, "PG", "rated: TMDB movie certification reads the US entry, skipping empties")
    certTv = TmdbDetailToFields(ParseJsonBody("{""name"":""Show"",""content_ratings"":{""results"":[{""iso_3166_1"":""US"",""rating"":""TV-MA""}]}}"), invalid)
    AssertEq(certTv.cert, "TV-MA", "rated: TMDB series rating reads content_ratings")
    certNone = TmdbDetailToFields(ParseJsonBody("{""title"":""Plain""}"), invalid)
    AssertEq(certNone.cert, "", "rated: a TMDB record without ratings data yields no cert")
    mergedCert = MergeDetailFields(grinch, certMovie)
    AssertEq(mergedCert.cert, "PG", "rated: the TMDB cert fills a Viu record's empty cert in the merge")
    AssertEq(mergedCert.rating, "6.8", "rated: the merge never touches the Viu score")

    ' --- My Lists store (build 00017, lib/Lists.brs) -------------------
    ' Pure data layer only: the registry wrappers cannot run
    ' under the host interpreter, so persistence shape is
    ' pinned here via the serialize/parse round trip and the
    ' migration resolver.
    e1 = ListsEntry({ "videoId": 101, "title": "One", "isSeries": false, "isLive": false, "liveUrl": "", "cover": "c1", "background": "b1", "year": "2001" })
    AssertEq(GetIntCI(e1, "videoId"), 101, "lists: entry keeps its id")
    AssertEq(GetStrCI(e1, "title"), "One", "lists: entry keeps its title")
    AssertEq(ListsEntry({ "videoId": 0, "title": "Zero" }), invalid, "lists: entry with id 0 is refused")
    AssertEq(ListsEntry({ "title": "NoId" }), invalid, "lists: entry without an id is refused")
    cleanFx = ListsCleanItems([e1, { "title": "junk" }, invalid, ListsEntry({ "videoId": 102, "title": "Two" })])
    AssertEq(cleanFx.Count(), 2, "lists: clean drops id-less and invalid entries")
    bigFx = []
    for i = 1 to 55
        bigFx.Push(ListsEntry({ "videoId": i, "title": "T" + i.ToStr() }))
    end for
    AssertEq(ListsCleanItems(bigFx).Count(), 50, "lists: clean caps a list at 50 entries")

    listsFx = []
    rFx = ListsCreate(listsFx, "  Favorites Plus  ")
    AssertEq(rFx.ok, true, "lists: create succeeds")
    AssertEq(listsFx[0].name, "Favorites Plus", "lists: create trims the name")
    AssertEq(ListsCreate(listsFx, "favorites plus").ok, false, "lists: duplicate name rejected case-insensitively")
    AssertEq(ListsCreate(listsFx, "   ").ok, false, "lists: blank name rejected")
    AssertEq(listsFx.Count(), 1, "lists: rejected creates change nothing")

    aFx = ListsAddItem(listsFx, "Favorites Plus", e1)
    AssertEq(aFx.ok, true, "lists: add succeeds")
    AssertEq(aFx.added, true, "lists: add reports added")
    dFx = ListsAddItem(listsFx, "Favorites Plus", ListsEntry({ "videoId": 101, "title": "One again" }))
    AssertEq(dFx.ok, true, "lists: duplicate add is a no-op success")
    AssertEq(dFx.added, false, "lists: duplicate add reports not-added")
    AssertEq(ListsItems(listsFx, "Favorites Plus").Count(), 1, "lists: dedupe keeps one copy")
    ListsAddItem(listsFx, "Favorites Plus", ListsEntry({ "videoId": 102, "title": "Two" }))
    AssertEq(GetIntCI(ListsItems(listsFx, "Favorites Plus")[0], "videoId"), 102, "lists: newest entry is first")
    AssertEq(ListsAddItem(listsFx, "No Such List", e1).ok, false, "lists: add to a missing list fails")
    AssertEq(ListsContains(listsFx, 102).Count(), 1, "lists: contains finds the list name")
    AssertEq(ListsContains(listsFx, 999).Count(), 0, "lists: contains misses cleanly")
    AssertEq(ListsItems(listsFx, "No Such List").Count(), 0, "lists: items of a missing list is empty")

    AssertEq(ListsRemoveItem(listsFx, "Favorites Plus", 102), true, "lists: remove works")
    AssertEq(ListsRemoveItem(listsFx, "Favorites Plus", 102), false, "lists: removing twice reports false")
    AssertEq(ListsItems(listsFx, "Favorites Plus").Count(), 1, "lists: remove shrinks the list")

    AssertEq(ListsRename(listsFx, "Favorites Plus", "Renamed").ok, true, "lists: rename succeeds")
    AssertEq(ListsFindIndex(listsFx, "renamed"), 0, "lists: renamed list is found case-insensitively")
    ListsCreate(listsFx, "Other")
    AssertEq(ListsRename(listsFx, "Renamed", "other").ok, false, "lists: rename onto another list is rejected")
    AssertEq(ListsRename(listsFx, "Renamed", "Renamed").ok, true, "lists: rename to its own name is fine")
    AssertEq(ListsDelete(listsFx, "Other"), true, "lists: delete works")
    AssertEq(ListsDelete(listsFx, "Other"), false, "lists: deleting twice reports false")

    ' Persistence shape: serialize -> parse returns the same data.
    rtFx = ListsFromJson(ListsToJson(listsFx))
    AssertEq(rtFx.Count(), listsFx.Count(), "lists: round trip keeps the list count")
    AssertEq(rtFx[0].name, "Renamed", "lists: round trip keeps names")
    AssertEq(GetIntCI(rtFx[0].items[0], "videoId"), 101, "lists: round trip keeps entries")
    AssertEq(ListsFromJson("not json"), invalid, "lists: garbage stored value reads as absent (invalid)")
    AssertEq(ListsFromJson("{}"), invalid, "lists: non-array stored value reads as absent (invalid)")
    AssertEq(ListsFromJson("[]").Count(), 0, "lists: an empty stored array is a valid empty store")

    ' Migration: a 00016 "watchlater" value becomes the
    ' default list; an existing "lists" value wins; a fresh
    ' install gets one empty default list.
    oldFx = FormatJson([e1])
    migFx = ListsResolve(invalid, oldFx)
    AssertEq(migFx.dirty, true, "lists: migration marks the store dirty (needs saving)")
    AssertEq(migFx.lists.Count(), 1, "lists: migration yields exactly one list")
    AssertEq(migFx.lists[0].name, "Watch Later", "lists: migrated list is named Watch Later")
    AssertEq(GetIntCI(migFx.lists[0].items[0], "videoId"), 101, "lists: migrated entries survive")
    keepFx = ListsResolve(ListsToJson(listsFx), oldFx)
    AssertEq(keepFx.dirty, false, "lists: an existing lists value is used as-is")
    AssertEq(keepFx.lists[0].name, "Renamed", "lists: existing lists value beats the old key")
    freshFx = ListsResolve(invalid, invalid)
    AssertEq(freshFx.lists.Count(), 1, "lists: fresh install gets the default list")
    AssertEq(freshFx.lists[0].items.Count(), 0, "lists: fresh default list is empty")

    ' Store bounds (Eden D-3): list count and name length are
    ' capped at write time and at parse time.
    longName = ""
    for i = 1 to 61
        longName = longName + "x"
    end for
    AssertEq(ListsCreate(listsFx, longName).ok, false, "lists: names over 60 chars are rejected at create")
    manyFx = []
    for i = 1 to 25
        manyFx.Push({ "name": "L" + i.ToStr(), "items": [] })
    end for
    AssertEq(ListsFromJson(FormatJson(manyFx)).Count(), 20, "lists: parsing caps the store at 20 lists")
    fullFx = []
    for i = 1 to 20
        ListsCreate(fullFx, "List " + i.ToStr())
    end for
    AssertEq(ListsCreate(fullFx, "One Too Many").ok, false, "lists: creating a 21st list is rejected")
    AssertEq(ListsRename(listsFx, "Renamed", longName).ok, false, "lists: renaming to over 60 chars is rejected")
    AssertEq(ListsFromJson(FormatJson([{ "name": longName, "items": [] }])).Count(), 0, "lists: parsing drops over-long list names")

    ' --- TIMER-DRIVEN held-direction scroll (lib/Scroll.brs) ---
    ' The press/hold/release machine: 00021 replaced gap
    ' inference with a Timer because a held key delivers no
    ' repeat press events to a custom handler on hardware;
    ' 00022 added the HOLD DELAY after the owner's bugtest
    ' ("single presses move two titles at a time") - ticks
    ' inside the delay window step nowhere, so a tap is
    ' exactly one step BY CONSTRUCTION, and the glide that
    ' follows runs at a calmer even pace. Every transition
    ' is pinned here, modelling ticks at ScrollTimerMs().
    AssertEq(ScrollTimerMs(), 50, "scroll: the glide timer ticks every 50 ms")
    AssertEq(ScrollHoldDelayMs() >= 350 and ScrollHoldDelayMs() <= 400, true, "scroll: the hold delay is ~350-400 ms (a tap lives inside it)")
    AssertEq(ScrollStepMs(), 150, "scroll: the glide pace is one step per 150 ms (~6-7 steps/second, pinned)")
    scFx = ScrollNewState()
    AssertEq(ScrollIsHeld(scFx), false, "scroll: a new state holds nothing")
    AssertEq(ScrollTick(scFx, ScrollTimerMs()), "", "scroll: a tick with no hold steps nowhere")
    AssertEq(ScrollPressStart(scFx, "right"), "step", "scroll: a fresh press starts the hold and takes the first step")
    AssertEq(ScrollIsHeld(scFx), true, "scroll: the hold is active after the press")
    ' THE TAP GUARANTEE: eight ticks span the whole 400 ms
    ' hold delay; none of them may step. Model the tap as
    ' press + all eight ticks + release (the release event
    ' processed as late as the firmware can make it) and
    ' count total movement: exactly one cell.
    scTap = ScrollNewState()
    scTapMoved = 0
    if ScrollPressStart(scTap, "right") = "step" then scTapMoved = scTapMoved + 1
    for i = 1 to 8
        if ScrollTick(scTap, ScrollTimerMs()) = "right" then scTapMoved = scTapMoved + 1
    end for
    AssertEq(ScrollPressEnd(scTap, "right"), true, "scroll: the tap's release ends the hold")
    AssertEq(scTapMoved, 1, "scroll: a tap is EXACTLY one step even when every delay-window tick fires before the release")
    ' The glide engages only past the delay, then steps on
    ' an even 150 ms beat: in 30 ticks (1.5 s) the steps
    ' land on ticks 11, 14, 17, 20, 23, 26, 29.
    scHold = ScrollNewState()
    scHoldMoved = 0
    if ScrollPressStart(scHold, "left") = "step" then scHoldMoved = scHoldMoved + 1
    scStepTicks = []
    for i = 1 to 30
        if ScrollTick(scHold, ScrollTimerMs()) = "left" then
            scHoldMoved = scHoldMoved + 1
            scStepTicks.Push(i)
        end if
    end for
    AssertEq(scHoldMoved, 8, "scroll: press + 30 ticks (1.5 s) moves exactly 8 cells (1 + 7 glide steps)")
    AssertEq(scStepTicks[0], 11, "scroll: the first glide step lands only after the hold delay (tick 11 = 550 ms)")
    AssertEq(scStepTicks[1] - scStepTicks[0], 3, "scroll: glide steps are evenly spaced (3 ticks = 150 ms)")
    AssertEq(scStepTicks[6] - scStepTicks[5], 3, "scroll: the even spacing holds to the last step (no ramp, no bursts)")
    ' A mid-hold REPEAT press event is deduped: ignored, and
    ' it must NOT restart the hold delay (a remote that does
    ' send repeats would otherwise never glide at all).
    scRep = ScrollNewState()
    ScrollPressStart(scRep, "right")
    for i = 1 to 6
        ScrollTick(scRep, ScrollTimerMs())
    end for
    AssertEq(ScrollPressStart(scRep, "right"), "none", "scroll: a mid-hold repeat press event is ignored (dedupe)")
    scRepStep = 0
    for i = 7 to 11
        if ScrollTick(scRep, ScrollTimerMs()) = "right" then scRepStep = i
    end for
    AssertEq(scRepStep, 11, "scroll: the ignored repeat did not restart the hold delay (first glide step still lands on tick 11)")
    ' Releases: an unrelated key's release stops nothing;
    ' the held key's release stops the glide dead.
    AssertEq(ScrollPressEnd(scRep, "left"), false, "scroll: releasing a different key does not stop the hold")
    AssertEq(ScrollIsHeld(scRep), true, "scroll: the hold survives an unrelated release")
    AssertEq(ScrollPressEnd(scRep, "right"), true, "scroll: releasing the held direction stops the hold")
    AssertEq(ScrollIsHeld(scRep), false, "scroll: nothing is held after the release")
    AssertEq(ScrollTick(scRep, ScrollTimerMs()), "", "scroll: a tick after release is a no-op")
    AssertEq(ScrollPressEnd(scRep, "right"), false, "scroll: a second release is a no-op")
    ' A direction switch mid-hold steps immediately in the
    ' new direction and re-arms the hold delay there.
    scSw = ScrollNewState()
    ScrollPressStart(scSw, "right")
    for i = 1 to 12
        ScrollTick(scSw, ScrollTimerMs())
    end for
    AssertEq(ScrollPressStart(scSw, "down"), "step", "scroll: pressing another direction mid-hold switches and steps immediately")
    scSwEarly = 0
    for i = 1 to 10
        if ScrollTick(scSw, ScrollTimerMs()) = "down" then scSwEarly = scSwEarly + 1
    end for
    AssertEq(scSwEarly, 0, "scroll: the switched direction re-arms the hold delay (no instant glide)")
    AssertEq(ScrollTick(scSw, ScrollTimerMs()), "down", "scroll: the switched direction glides on schedule (tick 11)")
    AssertEq(ScrollPressEnd(scSw, "right"), false, "scroll: releasing the OLD direction after a switch stops nothing")
    AssertEq(ScrollPressEnd(scSw, "down"), true, "scroll: releasing the new direction stops the hold")
    ' Cancel and reset.
    AssertEq(ScrollPressStart(scFx, "up"), "step", "scroll: a fresh tap after a hold starts cleanly (single-tap precision)")
    AssertEq(ScrollCancel(scFx), true, "scroll: cancel kills a running hold (dialog/focus/hidden)")
    AssertEq(ScrollTick(scFx, ScrollTimerMs()), "", "scroll: no ghost steps after a cancel")
    AssertEq(ScrollCancel(scFx), false, "scroll: cancelling an idle machine reports nothing was running")
    ScrollReset(scFx)
    AssertEq(ScrollPressStart(scFx, "left"), "step", "scroll: reset returns the machine to a fresh press")

    ' --- Episode entries in lists (build 00018, lib/Lists.brs) ---
    epFx = ListsEpisodeEntry(e1, 2, 5, "The One With the Thing")
    AssertEq(GetStrCI(epFx, "kind"), "episode", "lists: episode entry carries the episode kind")
    AssertEq(GetIntCI(epFx, "videoId"), 101, "lists: episode entry keys on the series id")
    AssertEq(GetIntCI(epFx, "season"), 2, "lists: episode entry keeps its season")
    AssertEq(GetIntCI(epFx, "episode"), 5, "lists: episode entry keeps its episode number")
    AssertEq(GetStrCI(epFx, "title"), "One  S2 E5: The One With the Thing", "lists: episode entry display title composes series, S/E and name")
    AssertEq(ListsEntryKey(epFx), "e:101:2:5", "lists: episode identity is series+season+episode")
    AssertEq(ListsEntryKey(e1), "t:101", "lists: title identity is the id alone")
    AssertEq(ListsEpisodeEntry(e1, 2, 0, "x"), invalid, "lists: an episode entry with episode 0 is refused")
    AssertEq(ListsEpisodeEntry(invalid, 1, 1, "x"), invalid, "lists: an episode entry without a series is refused")

    mixFx = []
    ListsCreate(mixFx, "Mixed")
    ListsAddItem(mixFx, "Mixed", e1)
    aEpFx = ListsAddItem(mixFx, "Mixed", epFx)
    AssertEq(aEpFx.added, true, "lists: an episode can join a list holding its own series")
    AssertEq(ListsItems(mixFx, "Mixed").Count(), 2, "lists: series title and its episode coexist (no false dedupe)")
    AssertEq(ListsAddItem(mixFx, "Mixed", epFx).added, false, "lists: the same episode twice dedupes")
    AssertEq(ListsContains(mixFx, 101).Count(), 1, "lists: title contains still finds the list")
    AssertEq(ListsContainsEntry(mixFx, epFx).Count(), 1, "lists: entry contains finds the episode")
    AssertEq(ListsContainsEntry(mixFx, ListsEpisodeEntry(e1, 2, 6, "Other")).Count(), 0, "lists: a different episode is not contained")
    AssertEq(ListsRemoveEntry(mixFx, "Mixed", epFx), true, "lists: removing the episode works")
    AssertEq(ListsItems(mixFx, "Mixed").Count(), 1, "lists: removing the episode leaves the series title")
    AssertEq(GetStrCI(ListsItems(mixFx, "Mixed")[0], "kind"), "", "lists: the survivor is the title entry")
    ListsAddItem(mixFx, "Mixed", epFx)
    rtEpFx = ListsFromJson(ListsToJson(mixFx))
    epRtFx = rtEpFx[0].items[0]
    AssertEq(GetStrCI(epRtFx, "kind"), "episode", "lists: round trip preserves the episode kind")
    AssertEq(GetIntCI(epRtFx, "season"), 2, "lists: round trip preserves the episode season")
    AssertEq(GetIntCI(epRtFx, "episode"), 5, "lists: round trip preserves the episode number")
    AssertEq(GetStrCI(epRtFx, "seriesTitle"), "One", "lists: round trip preserves the series title")

    ' --- Favorite episodes (build 00018, lib/EpFavs.brs) ---
    favFx = []
    favItemFx = { "seriesId": 101, "season": 2, "episode": 5, "seriesTitle": "One", "episodeTitle": "The One With the Thing", "cover": "c1", "background": "b1" }
    AssertEq(EpFavsHas(favFx, 101, 2, 5), false, "epfavs: not a favorite before toggling")
    t1Fx = EpFavsToggle(favFx, favItemFx)
    AssertEq(t1Fx.added, true, "epfavs: toggle adds")
    AssertEq(EpFavsHas(t1Fx.favs, 101, 2, 5), true, "epfavs: has after add")
    AssertEq(EpFavsHas(t1Fx.favs, 101, 2, 6), false, "epfavs: a neighbouring episode is not a favorite")
    AssertEq(EpFavsHas(t1Fx.favs, 101, 1, 5), false, "epfavs: the same episode number in another season is not a favorite")
    t2Fx = EpFavsToggle(t1Fx.favs, favItemFx)
    AssertEq(t2Fx.added, false, "epfavs: toggling again removes")
    AssertEq(t2Fx.favs.Count(), 0, "epfavs: removal empties the store")
    AssertEq(EpFavsToggle(favFx, { "seriesId": 0, "season": 1, "episode": 1 }).favs.Count(), 0, "epfavs: a series-less entry is refused")
    AssertEq(EpFavsToggle(favFx, { "seriesId": 9, "season": 1, "episode": 0 }).favs.Count(), 0, "epfavs: episode 0 is refused")
    rtFavFx = EpFavsFromJson(EpFavsToJson(t1Fx.favs))
    AssertEq(rtFavFx.Count(), 1, "epfavs: round trip keeps the entry")
    AssertEq(GetStrCI(rtFavFx[0], "episodeTitle"), "The One With the Thing", "epfavs: round trip keeps the episode title")
    AssertEq(EpFavsFromJson("garbage").Count(), 0, "epfavs: a garbage stored value reads as empty")
    AssertEq(EpFavsFromJson("").Count(), 0, "epfavs: an empty stored value reads as empty")

    ' --- Saved login decisions (build 00018, lib/Session.brs) ---
    svFx = SavedLoginResolve("a@b.com", "pw", false)
    AssertEq(svFx.saveOn, true, "savedlogin: a stored pair means the toggle starts ON")
    AssertEq(svFx.auto, true, "savedlogin: a stored pair auto signs in")
    AssertEq(SavedLoginResolve("a@b.com", "pw", true).auto, false, "savedlogin: suppression (explicit sign-out) blocks auto sign-in")
    AssertEq(SavedLoginResolve("a@b.com", "", false).saveOn, false, "savedlogin: an email alone is not a saved pair")
    AssertEq(SavedLoginResolve(invalid, invalid, false).email, "", "savedlogin: absent stored values resolve empty")
    planOnFx = SavedLoginPlan(true, "a@b.com", "pw")
    AssertEq(planOnFx.write, true, "savedlogin: ON writes the pair at sign-in")
    AssertEq(planOnFx.pass, "pw", "savedlogin: ON stores the password just used")
    AssertEq(SavedLoginPlan(false, "a@b.com", "pw").write, false, "savedlogin: OFF writes nothing (and clears any saved pair)")
    AssertEq(SavedLoginPlan(true, "a@b.com", "").write, false, "savedlogin: ON with no password stores nothing")

    ' --- Player control panel (build 00020, lib/PlayerPanel.brs) ---
    ' Build 00023 supersedes the 00020/00022 list shapes:
    ' VOD leads with "seek" (the seek bar is a panel
    ' item), and the live base list carries the -10s/+10s
    ' buttons as DISABLED items on a plain live stream
    ' (shown, dimmed, inert) instead of omitting them.
    ppVod = PlayerPanelControls(false)
    AssertEq(ppVod.Count(), 5, "panel: VOD bar has 5 controls (seek bar + 4 buttons)")
    AssertEq(ppVod[0], "seek", "panel: VOD first control is the seek bar itself")
    AssertEq(ppVod[1], "rew", "panel: VOD second control is rewind")
    AssertEq(ppVod[2], "playpause", "panel: VOD third control is play/pause")
    AssertEq(ppVod[3], "ff", "panel: VOD fourth control is fast-forward")
    AssertEq(ppVod[4], "subs", "panel: VOD last control is subtitles")
    ppLive = PlayerPanelControls(true)
    AssertEq(ppLive.Count(), 4, "panel: live bar has 4 controls (seek buttons present but disabled when plain live)")
    AssertEq(ppLive[0], "rew", "panel: live first control is rewind (disabled unless seekable)")
    AssertEq(ppLive[1], "playpause", "panel: live second control is play/pause")
    AssertEq(ppLive[3], "subs", "panel: live keeps the subtitles control")
    AssertEq(PlayerPanelLabel("playpause", "playing"), "Pause", "panel: play/pause reads Pause while playing")
    AssertEq(PlayerPanelLabel("playpause", "paused"), "Play", "panel: play/pause reads Play while paused")
    AssertEq(PlayerPanelLabel("playpause", "buffering"), "Play", "panel: play/pause reads Play when not playing")
    AssertEq(PlayerPanelLabel("rew", "playing"), "-10s", "panel: rewind label")
    AssertEq(PlayerPanelLabel("ff", "playing"), "+10s", "panel: fast-forward label")
    AssertEq(PlayerPanelLabel("seek", "paused"), "Seek", "panel: seek bar label")
    AssertEq(PlayerPanelLabel("subs", "playing"), "Subtitles", "panel: subtitles label")
    ' Enabled/disabled (build 00023): plain live disables
    ' ONLY the seek buttons; a seekable live stream and
    ' all of VOD enable everything.
    ppDis = PlayerPanelNew()
    AssertEq(PlayerPanelControlEnabled(ppDis, true, "rew"), false, "panel: plain live disables rewind")
    AssertEq(PlayerPanelControlEnabled(ppDis, true, "ff"), false, "panel: plain live disables fast-forward")
    AssertEq(PlayerPanelControlEnabled(ppDis, true, "playpause"), true, "panel: plain live keeps play/pause enabled")
    AssertEq(PlayerPanelControlEnabled(ppDis, true, "subs"), true, "panel: plain live keeps subtitles enabled")
    AssertEq(PlayerPanelControlEnabled(ppDis, false, "rew"), true, "panel: VOD enables rewind")
    ppDis["liveSeekable"] = true
    AssertEq(PlayerPanelControlEnabled(ppDis, true, "rew"), true, "panel: a seekable live stream enables rewind")

    ppState = PlayerPanelNew()
    AssertEq(GetBoolCI(ppState, "visible"), false, "panel: a new panel starts hidden")
    AssertEq(GetStrCI(ppState, "mode"), "bar", "panel: a new panel starts in bar mode")
    AssertEq(PlayerPanelExpired(ppState, 999999), false, "panel: a hidden panel never expires")
    PlayerPanelShow(ppState, 1000)
    AssertEq(GetBoolCI(ppState, "visible"), true, "panel: show makes it visible")
    AssertEq(PlayerPanelExpired(ppState, 1000 + PlayerPanelTimeoutMs() - 1), false, "panel: not expired one ms before the timeout")
    AssertEq(PlayerPanelExpired(ppState, 1000 + PlayerPanelTimeoutMs()), true, "panel: expired exactly at the timeout")
    PlayerPanelShow(ppState, 5000)
    AssertEq(PlayerPanelExpired(ppState, 5000 + PlayerPanelTimeoutMs() - 1), false, "panel: a key press restarts the idle clock")
    PlayerPanelHide(ppState)
    AssertEq(GetBoolCI(ppState, "visible"), false, "panel: hide hides it")
    AssertEq(GetStrCI(ppState, "mode"), "bar", "panel: hide resets to bar mode")

    ppMove = PlayerPanelNew()
    AssertEq(PlayerPanelMove(ppMove, 1, 4), 1, "panel: move right goes to 1")
    AssertEq(PlayerPanelMove(ppMove, 1, 4), 2, "panel: move right goes to 2")
    AssertEq(PlayerPanelMove(ppMove, 1, 4), 3, "panel: move right reaches the last control")
    AssertEq(PlayerPanelMove(ppMove, 1, 4), 3, "panel: move right clamps at the end (no wrap)")
    AssertEq(PlayerPanelMove(ppMove, -1, 4), 2, "panel: move left goes back")
    ppMove["focus"] = 0
    AssertEq(PlayerPanelMove(ppMove, -1, 4), 0, "panel: move left clamps at the start")
    AssertEq(PlayerPanelMove(ppMove, 1, 0), 0, "panel: an empty control set keeps focus 0")
    ppFocus = PlayerPanelNew()
    ppFocus["focus"] = 4
    AssertEq(PlayerPanelFocusedId(ppFocus, false), "subs", "panel: focused id resolves through the control list")
    ppFocus["focus"] = 9
    AssertEq(PlayerPanelFocusedId(ppFocus, false), "", "panel: a stale focus index resolves to no control")

    ' Subtitle options: Off first, sidecars and node tracks
    ' merged, deduped by TrackName, labelled by description.
    ppSide = [{ "TrackName": "https://x/en.vtt", "Language": "en", "Description": "English" }, { "TrackName": "https://x/es.vtt", "Language": "es", "Description": "Espanol" }]
    ppNode = [{ "TrackName": "https://x/en.vtt", "Language": "en", "Description": "English" }, { "TrackName": "eavtt_1", "Language": "fr", "Description": "" }]
    ppOpts = PlayerBuildSubOptions(ppSide, ppNode)
    AssertEq(ppOpts.Count(), 4, "subs: Off + 2 sidecars + 1 embedded track, deduped")
    AssertEq(GetStrCI(ppOpts[0], "label"), "Off", "subs: the first option is Off")
    AssertEq(GetStrCI(ppOpts[0], "trackName"), "", "subs: Off carries no track")
    AssertEq(GetStrCI(ppOpts[1], "label"), "English", "subs: a sidecar is labelled by its description")
    AssertEq(GetStrCI(ppOpts[3], "label"), "fr", "subs: a track without a description falls back to its language")
    AssertEq(PlayerHasSubTracks(ppOpts), true, "subs: options with real tracks report tracks present")
    ppEmpty = PlayerBuildSubOptions([], invalid)
    AssertEq(ppEmpty.Count(), 1, "subs: no sources still yields the Off option")
    AssertEq(PlayerHasSubTracks(ppEmpty), false, "subs: Off alone means no tracks (the honest empty state)")
    AssertEq(PlayerSubPrefIndex(ppOpts, "https://x/es.vtt"), 2, "subs: the stored preference finds its option")
    AssertEq(PlayerSubPrefIndex(ppOpts, "eavtt_1"), 3, "subs: the preference can name an embedded track")
    AssertEq(PlayerSubPrefIndex(ppOpts, "https://gone.vtt"), 0, "subs: a preference for an absent track falls back to Off")
    AssertEq(PlayerSubPrefIndex(ppOpts, ""), 0, "subs: no preference is Off")

    AssertEq(PlayerFormatClock(0), "0:00", "clock: zero renders 0:00")
    AssertEq(PlayerFormatClock(65), "1:05", "clock: 65s renders 1:05")
    AssertEq(PlayerFormatClock(599), "9:59", "clock: under an hour has no hour field")
    AssertEq(PlayerFormatClock(3600), "1:00:00", "clock: an hour renders h:mm:ss")
    AssertEq(PlayerFormatClock(3723), "1:02:03", "clock: h:mm:ss pads minutes and seconds")
    AssertEq(PlayerFormatClock(-5), "0:00", "clock: negative positions clamp to zero")

    ' --- Player key state machine (build 00021, PlayerKey) ---
    ' Every key x state combination of the owner's spec:
    ' OK alone pauses/resumes; directions never pause; the
    ' panel lives only while paused; Back dismisses; the
    ' subtitle menu has its own sub-state.
    AssertEq(PlayerPanelTimeoutMs(), 20000, "playerkey: the idle timeout is 20 seconds (00021 spec)")
    ' Hidden + playing.
    pkA = PlayerPanelNew()
    AssertEq(PlayerKey(pkA, "left", false, true, 1000), "none", "playerkey: Left while playing does nothing (it selects panel items; no panel is up)")
    AssertEq(PlayerKey(pkA, "right", false, true, 1000), "none", "playerkey: Right while playing does nothing")
    AssertEq(PlayerKey(pkA, "up", false, true, 1000), "none", "playerkey: Up while playing does nothing (the D-pad works the panel only, 00022) and does NOT pause")
    AssertEq(PlayerKey(pkA, "down", false, true, 1000), "none", "playerkey: Down while playing does nothing and does NOT pause")
    AssertEq(GetBoolCI(pkA, "visible"), false, "playerkey: no d-pad press summoned the panel while playing")
    AssertEq(PlayerKey(pkA, "back", false, true, 1000), "exit", "playerkey: Back with the panel hidden exits the player")
    AssertEq(PlayerKey(pkA, "OK", false, true, 1000), "pauseshow", "playerkey: OK while playing pauses AND raises the panel")
    AssertEq(GetBoolCI(pkA, "visible"), true, "playerkey: the panel is up after OK paused")
    ' Panel up (paused), VOD: focus starts on the seek
    ' bar (build 00023 - the panel's top row).
    AssertEq(PlayerPanelFocusedId(pkA, false), "seek", "playerkey: the panel opens focused on the seek bar")
    AssertEq(PlayerKey(pkA, "up", false, false, 2000), "none", "playerkey: Up on the seek bar does nothing (already the top row)")
    AssertEq(PlayerKey(pkA, "down", false, false, 2000), "move", "playerkey: Down steps from the seek bar to the button row")
    AssertEq(PlayerPanelFocusedId(pkA, false), "playpause", "playerkey: Down lands on Play/Pause")
    AssertEq(PlayerKey(pkA, "up", false, false, 2000), "move", "playerkey: Up returns to the seek bar")
    AssertEq(PlayerPanelFocusedId(pkA, false), "seek", "playerkey: selection is back on the seek bar")
    AssertEq(PlayerKey(pkA, "down", false, false, 2000), "move", "playerkey: Down to the button row again")
    AssertEq(PlayerKey(pkA, "left", false, false, 2000), "move", "playerkey: Left moves the button selection")
    AssertEq(PlayerPanelFocusedId(pkA, false), "rew", "playerkey: selection landed on -10s")
    AssertEq(PlayerKey(pkA, "OK", false, false, 2000), "seekback", "playerkey: OK on the focused -10s item seeks back, panel stays")
    AssertEq(GetBoolCI(pkA, "visible"), true, "playerkey: a seek keeps the panel up (still paused)")
    AssertEq(PlayerKey(pkA, "right", false, false, 2000), "move", "playerkey: Right moves the panel selection")
    AssertEq(PlayerPanelFocusedId(pkA, false), "playpause", "playerkey: selection landed on Play/Pause")
    AssertEq(PlayerKey(pkA, "right", false, false, 2000), "move", "playerkey: Right moves again")
    AssertEq(PlayerPanelFocusedId(pkA, false), "ff", "playerkey: selection landed on +10s")
    AssertEq(PlayerKey(pkA, "OK", false, false, 2000), "seekfwd", "playerkey: OK on +10s seeks forward")
    AssertEq(PlayerKey(pkA, "right", false, false, 2000), "move", "playerkey: Right moves to the last item")
    AssertEq(PlayerPanelFocusedId(pkA, false), "subs", "playerkey: selection landed on Subtitles")
    AssertEq(PlayerKey(pkA, "OK", false, false, 2000), "opensubs", "playerkey: OK on Subtitles opens the subtitle menu")
    AssertEq(GetStrCI(pkA, "mode"), "subs", "playerkey: the machine is in subs mode")
    ' Subtitle menu sub-state.
    AssertEq(PlayerKey(pkA, "left", false, false, 3000), "none", "playerkey: Left in the subtitle menu is swallowed (Up/Down choose there)")
    AssertEq(PlayerKey(pkA, "up", false, false, 3000), "none", "playerkey: Up in the subtitle menu belongs to the list (machine swallows its copy)")
    AssertEq(PlayerKey(pkA, "OK", false, false, 3000), "subselect", "playerkey: OK in the subtitle menu selects the track")
    AssertEq(PlayerKey(pkA, "back", false, false, 3000), "closemenu", "playerkey: Back in the subtitle menu returns to the panel")
    AssertEq(GetStrCI(pkA, "mode"), "bar", "playerkey: closing the menu returns to bar mode")
    AssertEq(GetBoolCI(pkA, "visible"), true, "playerkey: the panel is still up after the menu closes")
    ' Back dismisses the panel; then OK resumes alone.
    AssertEq(PlayerKey(pkA, "back", false, false, 4000), "hidepanel", "playerkey: Back in the panel drops it")
    AssertEq(GetBoolCI(pkA, "visible"), false, "playerkey: the panel is hidden after Back")
    AssertEq(PlayerKey(pkA, "OK", false, false, 5000), "resume", "playerkey: OK while paused with the panel hidden resumes (no panel)")
    AssertEq(GetBoolCI(pkA, "visible"), false, "playerkey: resuming does not raise the panel")
    ' Panel Play/Pause item while paused resumes and drops the panel.
    pkB = PlayerPanelNew()
    PlayerKey(pkB, "OK", true, true, 1000) ' live: pause + show; live focus 0 = rew (disabled, 00023)
    AssertEq(PlayerKey(pkB, "right", true, false, 2000), "move", "playerkey: Right steps off the disabled live rewind")
    AssertEq(PlayerPanelFocusedId(pkB, true), "playpause", "playerkey: selection landed on Play/Pause (live)")
    AssertEq(PlayerKey(pkB, "OK", true, false, 2000), "resumehide", "playerkey: OK on Play (live bar) resumes and drops the panel")
    AssertEq(GetBoolCI(pkB, "visible"), false, "playerkey: the panel dropped on resume")
    ' Panel Play/Pause item in the transient playing state pauses, panel stays.
    pkC = PlayerPanelNew()
    PlayerPanelShow(pkC, 1000)
    PlayerKey(pkC, "right", true, true, 1500) ' focus Play/Pause (live list: rew -> playpause)
    AssertEq(PlayerKey(pkC, "OK", true, true, 2000), "pause", "playerkey: OK on Pause while (transiently) playing pauses, panel stays")
    AssertEq(GetBoolCI(pkC, "visible"), true, "playerkey: pausing from the panel keeps it up")
    ' The Play remote key with the panel HIDDEN is a pure
    ' toggle (build 00027 keeps this branch: nothing is
    ' open, so there is no control Play could activate).
    ' With the panel UP, Play is "playtoggle" and never
    ' OK's twin - pinned exhaustively in test27_player.brs.
    pkD = PlayerPanelNew()
    AssertEq(PlayerKey(pkD, "play", false, true, 1000), "pauseshow", "playerkey: the Play key pauses and raises the panel while hidden (toggle only, 00027)")
    ' Idle clock: any key while open restarts the 20s timer.
    pkE = PlayerPanelNew()
    PlayerPanelShow(pkE, 1000)
    PlayerKey(pkE, "left", false, false, 15000)
    AssertEq(PlayerPanelExpired(pkE, 15000 + 19999), false, "playerkey: a key at 15s keeps the panel alive to 20s after IT")
    AssertEq(PlayerPanelExpired(pkE, 15000 + 20000), true, "playerkey: 20s after the last key the panel expires")
    ' FF/RW are the direct seek keys (build 00022): they
    ' seek with the panel hidden AND with it open, and the
    ' panel's own seek buttons are the only other source.
    pkF = PlayerPanelNew()
    AssertEq(PlayerKey(pkF, "fastforward", false, true, 1000), "seekfwd", "playerkey: FF seeks forward directly (panel hidden)")
    AssertEq(PlayerKey(pkF, "rewind", false, true, 1000), "seekback", "playerkey: RW seeks back directly (panel hidden)")
    AssertEq(PlayerKey(pkF, "fastforward", false, false, 1000), "seekfwd", "playerkey: FF seeks while paused with the panel hidden")
    pkG = PlayerPanelNew()
    PlayerPanelShow(pkG, 1000)
    AssertEq(PlayerKey(pkG, "fastforward", false, false, 2000), "seekfwd", "playerkey: FF seeks with the panel open (panel stays)")
    AssertEq(PlayerKey(pkG, "rewind", false, false, 2000), "seekback", "playerkey: RW seeks with the panel open")
    AssertEq(GetBoolCI(pkG, "visible"), true, "playerkey: the panel survives an FF/RW seek")

    ' --- Build 00025 regression replay: the owner's exact
    ' sequence from her 00024 report ("choosing subtitles
    ' breaks the player menu - it never appears again").
    ' Open panel -> CC -> pick a track -> menu closes ->
    ' resume -> pause again -> THE PANEL MUST APPEAR.
    ' The state machine passes this replay cleanly, which
    ' is what exonerated it during the 00025 investigation:
    ' the fault was the SCREEN's focus hand-off (the
    ' subtitle list's container was hidden before focus
    ' was released - fixed in PlayerScreen.closeSubMenu,
    ' pinned structurally in run_tests.sh build25). This
    ' replay pins the machine half so it can never
    ' regress silently either.
    pkR = PlayerPanelNew()
    AssertEq(PlayerKey(pkR, "OK", false, true, 1000), "pauseshow", "replay25: OK pauses and raises the panel")
    PlayerPanelFocusId(pkR, false, "subs")
    AssertEq(PlayerKey(pkR, "OK", false, false, 2000), "opensubs", "replay25: OK on Subtitles opens the menu")
    AssertEq(PlayerKey(pkR, "OK", false, false, 3000), "subselect", "replay25: OK in the menu picks the track")
    ' The screen's closeSubMenu now returns the machine
    ' to bar mode with the panel up (the list hands focus
    ' back to the screen first) - model exactly that:
    pkR["mode"] = "bar"
    PlayerPanelShow(pkR, 3000)
    AssertEq(GetBoolCI(pkR, "visible"), true, "replay25: the panel is still up after the pick")
    PlayerPanelFocusId(pkR, false, "playpause")
    AssertEq(PlayerKey(pkR, "OK", false, false, 4000), "resumehide", "replay25: OK on Play resumes and drops the panel")
    AssertEq(PlayerKey(pkR, "OK", false, true, 5000), "pauseshow", "replay25: pausing again raises the panel")
    AssertEq(GetBoolCI(pkR, "visible"), true, "replay25: THE PANEL APPEARS after a subtitle pick (the 00025 regression)")
    PlayerPanelFocusId(pkR, false, "subs")
    AssertEq(PlayerKey(pkR, "OK", false, false, 6000), "opensubs", "replay25: the menu reopens after a pick")
    AssertEq(PlayerKey(pkR, "back", false, false, 7000), "closemenu", "replay25: Back returns to the panel")
    AssertEq(GetBoolCI(pkR, "visible"), true, "replay25: the panel survives the full menu round trip")

    ' --- Panel visibility reconciles with the OBSERVED
    ' video state (build 00022, PlayerPanelReconcile) ---
    ' The headline case: a pause that happened inside the
    ' Video node (its transport handling consumed the key
    ' before the screen ever saw it) must STILL raise the
    ' panel - no PlayerKey call is involved at all.
    rcA = PlayerPanelNew()
    AssertEq(PlayerPanelReconcile(rcA, "paused", 42000), "show", "reconcile: an externally-observed pause raises the panel (no key pressed)")
    AssertEq(GetBoolCI(rcA, "visible"), true, "reconcile: the panel is visible after the observed pause")
    AssertEq(PlayerPanelExpired(rcA, 42000 + 19999), false, "reconcile: the raised panel's idle clock starts at the pause")
    AssertEq(PlayerPanelReconcile(rcA, "paused", 43000), "none", "reconcile: a second pause event changes nothing (already up)")
    AssertEq(PlayerPanelReconcile(rcA, "playing", 44000), "hide", "reconcile: an observed resume drops the panel")
    AssertEq(GetBoolCI(rcA, "visible"), false, "reconcile: the panel is hidden after the observed resume")
    AssertEq(PlayerPanelReconcile(rcA, "playing", 45000), "none", "reconcile: playing with the panel already down is a no-op")
    AssertEq(PlayerPanelReconcile(rcA, "buffering", 46000), "none", "reconcile: buffering with the panel down is a no-op")
    rcB = PlayerPanelNew()
    PlayerPanelShow(rcB, 1000)
    AssertEq(PlayerPanelReconcile(rcB, "buffering", 2000), "none", "reconcile: the panel rides through a buffering transient")
    AssertEq(GetBoolCI(rcB, "visible"), true, "reconcile: still visible after buffering")
    rcB["mode"] = "subs"
    AssertEq(PlayerPanelReconcile(rcB, "playing", 3000), "none", "reconcile: a resume does NOT drop the panel while the subtitle menu is open")
    AssertEq(GetBoolCI(rcB, "visible"), true, "reconcile: the subtitle menu survives the resume")
    AssertEq(GetStrCI(rcB, "mode"), "subs", "reconcile: still in subs mode after the resume")
    AssertEq(PlayerPanelReconcile(rcB, "paused", 4000), "none", "reconcile: a pause with the menu open changes nothing")

    ' --- Episode items live ONLY in the panel (build 00022) ---
    epNone = PlayerPanelControlsFor(PlayerPanelNew(), false)
    AssertEq(epNone.Count(), 5, "epitems: a plain VOD panel has the 5 base controls (seek bar + 4 buttons, 00023)")
    epState = PlayerPanelNew()
    epState["hasNext"] = true
    epNext = PlayerPanelControlsFor(epState, false)
    AssertEq(epNext.Count(), 6, "epitems: a next episode adds exactly one control")
    AssertEq(epNext[4], "nextep", "epitems: Next Ep sits just before Subtitles")
    AssertEq(epNext[5], "subs", "epitems: Subtitles stays last")
    ' Build 00027 (Skye-ordered): the previous-episode
    ' item is REMOVED - even a stray legacy flag on the
    ' state AA must not resurrect it.
    epState["hasPrev"] = true
    epBoth = PlayerPanelControlsFor(epState, false)
    AssertEq(epBoth.Count(), 6, "epitems: build 00027 - a legacy previous flag adds NO control (previous-episode item removed)")
    AssertEq(epBoth[0], "seek", "epitems: build 00027 - the seek bar leads the panel again")
    AssertEq(epBoth[4], "nextep", "epitems: Next Ep keeps its place just before Subtitles")
    epLive = PlayerPanelControlsFor(epState, true)
    AssertEq(epLive.Count(), 4, "epitems: live never carries episode items (flags ignored)")
    AssertEq(PlayerPanelLabel("nextep", "paused"), "Next Ep", "epitems: Next Ep label")
    ' OK on the item is the one and only jump path.
    pkEp = PlayerPanelNew()
    pkEp["hasNext"] = true
    PlayerPanelShow(pkEp, 1000)
    AssertEq(PlayerPanelFocusedId(pkEp, false), "seek", "epitems: focus starts on the seek bar (build 00027 - no previous-episode item leads)")
    AssertEq(PlayerKey(pkEp, "down", false, false, 2000), "move", "epitems: Down steps to the button row (Play/Pause)")
    AssertEq(PlayerKey(pkEp, "right", false, false, 2000), "move", "epitems: Right moves within the buttons")
    AssertEq(PlayerKey(pkEp, "right", false, false, 2000), "move", "epitems: Right moves again")
    AssertEq(PlayerPanelFocusedId(pkEp, false), "nextep", "epitems: the walk lands on Next Ep")
    AssertEq(PlayerKey(pkEp, "OK", false, false, 2000), "jumpnext", "epitems: OK on Next Ep jumps to the next episode")

    ' --- The 00022 remote rules, swept exhaustively ---
    ' For every key and every machine state: (1) Left/Right
    ' NEVER emit a seek or jump action - in the panel they
    ' only move, everywhere else they do nothing; (2) no
    ' key other than FF/RW emits a direct seek (the panel's
    ' OK-activated seek buttons are the sanctioned second
    ' source, exercised above); (3) no key other than
    ' OK emits a jump (the panel items are the only
    ' jump source, exercised above; since build 00027
    ' Play only ever toggles - see tests/test27_player.brs).
    sweepKeys = ["left", "right", "up", "down", "back", "options", "fastforward", "rewind"]
    for each sKey in sweepKeys
        swH = PlayerPanelNew()
        swActH = PlayerKey(swH, sKey, false, true, 1000)
        swP = PlayerPanelNew()
        swActP = PlayerKey(swP, sKey, false, false, 1000)
        swB = PlayerPanelNew()
        PlayerPanelShow(swB, 1000)
        PlayerKey(swB, "down", false, false, 1000) ' step off the seek bar onto the button row (00023): the sweep's panel case is about buttons
        swActB = PlayerKey(swB, sKey, false, false, 1000)
        swS = PlayerPanelNew()
        PlayerPanelShow(swS, 1000)
        swS["mode"] = "subs"
        swActS = PlayerKey(swS, sKey, false, false, 1000)
        if sKey = "left" or sKey = "right" then
            AssertEq(swActH, "none", "sweep: " + sKey + " with the panel hidden does nothing (never seeks, never skips)")
            AssertEq(swActP, "none", "sweep: " + sKey + " while paused with the panel hidden does nothing")
            AssertEq(swActB, "move", "sweep: " + sKey + " in the panel ONLY moves the selection")
            AssertEq(swActS, "none", "sweep: " + sKey + " in the subtitle menu is swallowed")
        end if
        if sKey <> "fastforward" and sKey <> "rewind" then
            AssertEq(swActH = "seekfwd" or swActH = "seekback", false, "sweep: " + sKey + " never seeks directly (hidden, playing)")
            AssertEq(swActP = "seekfwd" or swActP = "seekback", false, "sweep: " + sKey + " never seeks directly (hidden, paused)")
            AssertEq(swActB = "seekfwd" or swActB = "seekback", false, "sweep: " + sKey + " never seeks directly (panel open)")
            AssertEq(swActS = "seekfwd" or swActS = "seekback", false, "sweep: " + sKey + " never seeks directly (subtitle menu)")
        end if
        AssertEq(swActH = "jumpnext", false, "sweep: " + sKey + " never jumps episodes (hidden)")
        AssertEq(swActB = "jumpnext", false, "sweep: " + sKey + " never jumps episodes (panel open - only OK on an episode item jumps)")
        AssertEq(swActS = "jumpnext", false, "sweep: " + sKey + " never jumps episodes (subtitle menu)")
    end for

    ' --- Seek-bar scrubbing (build 00023) ---
    ' The seek bar is a panel item: Left/Right on it begin
    ' and move a PREVIEW target; playback seeks only on
    ' the OK commit; Back cancels; a panel drop cancels.
    scA = PlayerPanelNew()
    PlayerPanelShow(scA, 1000)
    AssertEq(PlayerPanelFocusedId(scA, false), "seek", "scrub: the panel opens on the seek bar")
    AssertEq(PlayerKey(scA, "right", false, false, 2000), "scrubbegin", "scrub: Right on the seek bar begins the scrub")
    PlayerPanelScrubBegin(scA, 600, 0, 3600) ' the screen snapshots position + range
    AssertEq(GetBoolCI(scA, "scrubbing"), true, "scrub: scrubbing after begin")
    AssertEq(GetIntCI(scA, "scrubSec"), 600, "scrub: the target starts at the current position")
    AssertEq(PlayerPanelScrubStep(scA, 1, 10), 610, "scrub: a step moves the target +10s")
    AssertEq(PlayerPanelScrubStep(scA, -1, 10), 600, "scrub: a step back returns the target")
    AssertEq(PlayerPanelScrubStep(scA, 1, 99999), 3600, "scrub: the target clamps at the end")
    AssertEq(PlayerPanelScrubStep(scA, -1, 99999), 0, "scrub: the target clamps at the start")
    AssertEq(PlayerKey(scA, "left", false, false, 3000), "scrubmove", "scrub: Left while scrubbing moves the preview")
    AssertEq(PlayerKey(scA, "up", false, false, 3000), "none", "scrub: Up while scrubbing is swallowed (the scrub is modal)")
    AssertEq(PlayerKey(scA, "OK", false, false, 3000), "scrubcommit", "scrub: OK commits the seek")
    AssertEq(GetBoolCI(scA, "scrubbing"), false, "scrub: commit ends the scrub")
    scB = PlayerPanelNew()
    PlayerPanelShow(scB, 1000)
    PlayerKey(scB, "right", false, false, 2000)
    PlayerPanelScrubBegin(scB, 600, 0, 3600)
    PlayerPanelScrubStep(scB, 1, 120)
    AssertEq(PlayerKey(scB, "back", false, false, 3000), "scrubcancel", "scrub: Back cancels the scrub")
    AssertEq(GetBoolCI(scB, "scrubbing"), false, "scrub: cancel ends the scrub")
    AssertEq(GetBoolCI(scB, "visible"), true, "scrub: cancel keeps the panel up (it does not drop it)")
    scC = PlayerPanelNew()
    PlayerPanelShow(scC, 1000)
    PlayerPanelScrubBegin(scC, 100, 0, 3600)
    PlayerPanelHide(scC)
    AssertEq(GetBoolCI(scC, "scrubbing"), false, "scrub: hiding the panel (the idle drop) cancels a scrub in progress")
    scD = PlayerPanelNew()
    PlayerPanelScrubBegin(scD, 9999, 0, 3600)
    AssertEq(GetIntCI(scD, "scrubSec"), 3600, "scrub: begin clamps the snapshot into the range")

    ' --- Live panel keys (build 00023) ---
    lvA = PlayerPanelNew()
    AssertEq(PlayerKey(lvA, "fastforward", true, true, 1000), "none", "live: FF on a plain live stream does nothing (no window to seek)")
    AssertEq(PlayerKey(lvA, "rewind", true, true, 1000), "none", "live: RW on a plain live stream does nothing")
    PlayerPanelShow(lvA, 1000)
    AssertEq(PlayerPanelFocusedId(lvA, true), "rew", "live: the machine default focus is the (disabled) rewind button (PlayerScreen re-lands live panels on Play/Pause)")
    AssertEq(PlayerKey(lvA, "OK", true, false, 2000), "none", "live: OK on a disabled seek button does nothing")
    AssertEq(PlayerKey(lvA, "right", true, false, 2000), "move", "live: Right moves to Play/Pause")
    AssertEq(PlayerKey(lvA, "OK", true, false, 2000), "resumehide", "live: OK on Play resumes and drops the panel")
    lvB = PlayerPanelNew()
    lvB["liveSeekable"] = true
    AssertEq(PlayerKey(lvB, "fastforward", true, true, 1000), "seekfwd", "live: FF on an archive channel seeks within the window")
    PlayerPanelShow(lvB, 1000)
    AssertEq(PlayerPanelFocusedId(lvB, true), "seek", "live: a seekable panel opens on its seek bar")
    AssertEq(PlayerKey(lvB, "right", true, false, 2000), "scrubbegin", "live: Right on the seek bar begins a window scrub")

    ' --- Focus re-anchoring (build 00023; Eden's carried
    ' 00022 defect: the focus index was left to slide when
    ' the control list changed shape after a jump) ---
    raA = PlayerPanelNew()
    PlayerPanelShow(raA, 1000)
    PlayerPanelFocusId(raA, false, "subs")
    AssertEq(PlayerPanelFocusedId(raA, false), "subs", "reanchor: focus starts on Subtitles")
    PlayerPanelSetEpisodes(raA, true)
    AssertEq(PlayerPanelFocusedId(raA, false), "subs", "reanchor: Subtitles stays focused when Next Ep appears before it")
    PlayerPanelSetEpisodes(raA, true)
    AssertEq(PlayerPanelFocusedId(raA, false), "subs", "reanchor: Subtitles stays focused when the neighbour set is re-applied (build 00027 single-flag setter)")
    PlayerPanelSetEpisodes(raA, false)
    AssertEq(PlayerPanelFocusedId(raA, false), "subs", "reanchor: Subtitles stays focused when the neighbour vanishes")
    raB = PlayerPanelNew()
    PlayerPanelFocusId(raB, true, "subs")
    PlayerPanelSetLiveSeekable(raB, true)
    AssertEq(PlayerPanelFocusedId(raB, true), "subs", "reanchor: Subtitles stays focused when the live seek item appears")
    raC = PlayerPanelNew()
    raC["hasNext"] = true
    PlayerPanelFocusId(raC, false, "nextep")
    PlayerPanelSetEpisodes(raC, false)
    AssertEq(PlayerPanelFocusedId(raC, false), "subs", "reanchor: a vanished focused control clamps to the nearest slot")

    ' --- Live time sync math (build 00023) ---
    ' Program boundaries are Epg-frame minutes; the frame
    ' is arbitrary for the math, so a 12:00-13:00 program
    ' is exercised as minutes 1000-1060.
    AssertEq(PlayerLiveSeekable(1, 3600), true, "livemath: archive flag + a real window is seekable")
    AssertEq(PlayerLiveSeekable(0, 3600), false, "livemath: no archive flag is NOT seekable however big the window")
    AssertEq(PlayerLiveSeekable(1, 0), false, "livemath: an archive flag with no reported window is NOT seekable")
    AssertEq(PlayerLiveBehindSec(3600, 3500), 100, "livemath: behind = window end minus position")
    AssertEq(PlayerLiveBehindSec(3600, 3600), 0, "livemath: at the edge, behind is zero")
    AssertEq(PlayerLiveBehindSec(3600, 3700), 0, "livemath: behind never goes negative")
    lpA = PlayerLiveProgress(1000, 1060, 1030)
    AssertEq(lpA.elapsedSec, 1800, "livemath: half an hour into the program at the edge")
    AssertEq(lpA.totalSec, 3600, "livemath: the program runs an hour")
    AssertEq(lpA.frac > 0.49 and lpA.frac < 0.51, true, "livemath: the bar is half full at the program midpoint")
    lpB = PlayerLiveProgress(1000, 1060, 900)
    AssertEq(lpB.elapsedSec, 0, "livemath: before the program, elapsed clamps to zero")
    lpC = PlayerLiveProgress(1000, 1060, 1200)
    AssertEq(lpC.elapsedSec, 3600, "livemath: after the program, elapsed clamps to the total")
    lpD = PlayerLiveViewedProgress(1000, 1060, 1030, 600)
    AssertEq(lpD.elapsedSec, 1200, "livemath: ten minutes behind the edge views the program at :20")
    AssertEq(lpD.atLive, false, "livemath: ten minutes behind is not live")
    lpE = PlayerLiveViewedProgress(1000, 1060, 1030, 3)
    AssertEq(lpE.atLive, true, "livemath: three seconds behind still reads as live")
    lpF = PlayerLiveProgress(1060, 1000, 1030)
    AssertEq(lpF.totalSec, 0, "livemath: inverted boundaries yield no progress (the bar hides)")

    ' --- Premium counter (build 00021, lib/Premium.brs;
    ' D:H:M format since build 00022 - premium is bought
    ' in months, so the countdown reads days first) ---
    ' now = 2026-11-28 12:00 local (Epg stamp frame).
    pmNow = EpgMinutesFromParts(2026, 11, 28, 12, 0)
    AssertEq(PremiumLabel("Premium", "2026-12-05 09:35:00", pmNow), "Premium: 6 d 21 h 35 m left", "premium: a future expiry renders days, hours and minutes (D:H:M)")
    AssertEq(PremiumLabel("Premium", "2026-11-29 12:00:00", pmNow), "Premium: 1 d 0 h 0 m left", "premium: exactly one day left keeps the day field")
    AssertEq(PremiumLabel("Premium", "2026-11-28 12:01:00", pmNow), "Premium: 0 h 1 m left", "premium: one minute left renders 0 h 1 m (zero days omitted)")
    AssertEq(PremiumLabel("Premium", "2026-11-28 12:00:00", pmNow), "Premium: Needs Payment", "premium: expiry at exactly now is over")
    AssertEq(PremiumLabel("Premium", "2026-11-27 09:00:00", pmNow), "Premium: Needs Payment", "premium: a past expiry says Needs Payment")
    AssertEq(PremiumLabel("", "2026-11-29", pmNow), "Premium: 1 d 11 h 59 m left", "premium: a date-only expiry runs to the end of that day")
    AssertEq(PremiumLabel("None", "", pmNow), "Premium: Needs Payment", "premium: no expiry + status None says Needs Payment")
    AssertEq(PremiumLabel("Expired", "garbage", pmNow), "Premium: Needs Payment", "premium: unparseable expiry + status Expired says Needs Payment")
    AssertEq(PremiumLabel("Premium", "", pmNow), "Premium: " + Chr(8212), "premium: premium status with NO expiry is the honest dash (never fabricated)")
    AssertEq(PremiumLabel("", "", pmNow), "Premium: " + Chr(8212), "premium: no data at all is the honest dash")
    AssertEq(PremiumLabel("Premium", "not a date", pmNow), "Premium: " + Chr(8212), "premium: an unparseable expiry with premium status is the dash, not a guess")
    AssertEq(PremiumExpiryMinutes("2026-13-40 99:99:99"), -1, "premium: an out-of-range stamp is unparseable, never guessed")
    AssertEq(PremiumStatusSaysNone("Free"), true, "premium: Free demonstrably means no premium")
    AssertEq(PremiumStatusSaysNone("Premium"), false, "premium: Premium does not read as none")
    AssertEq(PremiumStatusSaysActive("Premium"), true, "premium: Premium reads as active")
    AssertEq(PremiumStatusSaysActive("Expired"), false, "premium: Expired does not read as active")
    pmParts = PremiumRemainingParts(pmNow + 150, pmNow)
    AssertEq(pmParts.days, 0, "premium: 150 minutes left is 0 days")
    AssertEq(pmParts.hours, 2, "premium: 150 minutes left is 2 hours within the day")
    AssertEq(pmParts.minutes, 30, "premium: 150 minutes left is 30 leftover minutes")
    pmMonth = PremiumRemainingParts(pmNow + 43200 + 150, pmNow)
    AssertEq(pmMonth.days, 30, "premium: a month of minutes splits to 30 days")
    AssertEq(pmMonth.hours, 2, "premium: the month split keeps the leftover hours")
    pmClamp = PremiumRemainingParts(pmNow - 10, pmNow)
    AssertEq(pmClamp.days, 0, "premium: a negative remainder clamps to zero days")
    AssertEq(pmClamp.hours, 0, "premium: a negative remainder clamps to zero hours")

    ' --- Build 00026: Details menu fit (lib/TextFit.brs) ---
    ' Every label variant the Details action buttons can
    ' carry must fit its button width at the button font,
    ' with the estimator's padding included - the 00025
    ' build truncated "Remove from Favorites" on TV.
    btnPx = DetailsBtnFontPx()
    AssertEq(TextFitEstWidth("", btnPx), 1, "textfit26: empty text estimates ~zero width")
    AssertEq(TextFitEstWidth("iiii", btnPx) < TextFitEstWidth("WWWW", btnPx), true, "textfit26: narrow glyphs estimate narrower than wide glyphs")
    AssertEq(TextFitButtonWidth("Play", btnPx) <= DetailsPlayBtnW(), true, "textfit26: Play fits the play button")
    AssertEq(TextFitButtonWidth("Resume", btnPx) <= DetailsPlayBtnW(), true, "textfit26: Resume fits the play button (wider than the 00025 photo's cut)")
    AssertEq(TextFitButtonWidth("Watch Live", btnPx) <= DetailsPlayBtnW(), true, "textfit26: Watch Live fits the play button")
    AssertEq(TextFitButtonWidth("Unavailable", btnPx) <= DetailsPlayBtnW(), true, "textfit26: Unavailable (the widest play label) fits the play button")
    AssertEq(TextFitButtonWidth("Add to Favorites", btnPx) <= DetailsFavBtnW(), true, "textfit26: Add to Favorites fits the favorite button")
    AssertEq(TextFitButtonWidth("Remove from Favorites", btnPx) <= DetailsFavBtnW(), true, "textfit26: Remove from Favorites fits the favorite button in full (no ellipsis)")
    AssertEq(TextFitButtonWidth("Add to List", btnPx) <= DetailsListBtnW(), true, "textfit26: Add to List fits the list button")
    AssertEq(TextFitButtonWidth("In My List " + Chr(10003), btnPx) <= DetailsListBtnW(), true, "textfit26: In My List + check fits the list button")
    AssertEq(DetailsPlayBtnW() + DetailsFavBtnW() + DetailsListBtnW() + 24 <= DetailsActionsAvailW(), true, "textfit26: the whole action row (widths + 2x12 spacing) fits the 944px available from x300")
    listPx = DetailsListFontPx()
    AssertEq(TextFitEstWidth("Seasons", listPx) <= DetailsSeasonItemW(), true, "textfit26: the Seasons head fits its 300px column")
    AssertEq(TextFitEstWidth("Season 100", listPx) <= DetailsSeasonItemW(), true, "textfit26: a three-digit season row fits the season item width")
    AssertEq(TextFitEstWidth("Episodes", listPx) <= DetailsEpItemW(), true, "textfit26: the Episodes head fits its column")
    epRow = Chr(9829) + " 12.  " + "The One Where Everybody Finds Out Everything"
    AssertEq(TextFitEstWidth(epRow, listPx) <= DetailsEpItemW(), true, "textfit26: a heart-marked long episode row fits the widened 820px episode item")
    AssertEq(TextFitButtonWidth("Remove from Favorite Episodes", btnPx) <= 900, true, "textfit26: the longest episode-actions dialog label fits a dialog's usable width (dialogs auto-size, no fixed container)")

    ' --- Build 00026: season hover episodes
    ' (lib/SeasonHover.brs) - focus loads, cache serves,
    ' stale completions are discarded. The screen's load
    ' completion is modelled exactly as DetailsScreen
    ' runs it: Store the fetched episodes, then paint
    ' only when ShouldApply approves the token.
    hv = SeasonHoverNew()
    AssertEq(SeasonHoverKey(3), "s3", "hover26: cache key names the season index")
    plan1 = SeasonHoverFocus(hv, 0)
    AssertEq(plan1.action, "load", "hover26: focusing an unloaded season starts a load for it")
    AssertEq(plan1.token, 1, "hover26: the first focus issues token 1")
    AssertEq(hv.loads, 1, "hover26: one load has been started")
    SeasonHoverStore(hv, 0, [{ "episode_number": 1 }, { "episode_number": 2 }])
    AssertEq(SeasonHoverShouldApply(hv, plan1.token, 0), true, "hover26: the focused season's own completion applies")
    plan2 = SeasonHoverFocus(hv, 1)
    AssertEq(plan2.action, "load", "hover26: moving focus to a second season loads that season")
    AssertEq(SeasonHoverShouldApply(hv, plan1.token, 0), false, "hover26: a stale completion for the earlier season is discarded after focus moved")
    AssertEq(SeasonHoverShouldApply(hv, plan2.token, 0), false, "hover26: even the latest token cannot paint the wrong season")
    SeasonHoverStore(hv, 1, [{ "episode_number": 1 }])
    AssertEq(SeasonHoverShouldApply(hv, plan2.token, 1), true, "hover26: the newly focused season's completion applies")
    plan3 = SeasonHoverFocus(hv, 0)
    AssertEq(plan3.action, "cached", "hover26: re-hovering a loaded season is served from the cache")
    AssertEq(plan3.episodes.Count(), 2, "hover26: the cached entry carries season 0's episodes")
    AssertEq(hv.loads, 2, "hover26: the cached re-hover started NO new load (fetch count unchanged)")
    plan4 = SeasonHoverFocus(hv, 1)
    AssertEq(plan4.action, "cached", "hover26: the second season is cached too after its load")
    AssertEq(hv.loads, 2, "hover26: still no new load after both seasons are cached")

    if m.failures = 0 then
        print "ALL TESTS PASSED"
    else
        print "TESTS FAILED: " + m.failures.ToStr()
    end if
end sub
