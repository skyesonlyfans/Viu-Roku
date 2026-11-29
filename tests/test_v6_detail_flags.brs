' V6 contract tests: detail-record quality fields are FLAGS,
' never stream URLs.
'
' Corrected contract (apk/V6_DETAIL_FLOW.md, instruction-level;
' this supersedes V6_QUEUE.md item 1, which was based on a
' misread and has been struck): VideoDetail.sd / hd / uhd are
' "1"/"0" availability flags - the app parses them with
' Integer.valueOf() to gate its WATCH NOW buttons. Playable URLs
' come ONLY from the links reply's sd_link / hd_link / uhd_link.
' There is NO detail-record URL fallback.
'
' These assertions pin that contract against the stream picker:
'   - a detail record, on its own, yields ZERO stream candidates
'   - flag values "1"/"0" never appear as candidates, even if a
'     detail record were merged into a links-shaped AA
'   - the links reply alone produces the candidates, in
'     hd/sd/uhd order (app precedence), trailer excluded (positive control)
'
' Unlike the struck fallback contract, this stage is expected to
' PASS against the current tree (audit 2026-11-26: QualityOrder
' contains only *_link keys, no code reads detail "uhd"/"hd"/
' "sd", and every PickStreamUrl(s) call site passes a links
' record). run_tests.sh treats it as a normal enforced stage.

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

function Fixture(name as string) as dynamic
    return ParseJsonBody(ReadAsciiFile("pkg:/tests/fixtures/" + name))
end function

sub Main()
    m.failures = 0

    ' A detail record on its own: flags, poster/backdrop images
    ' and text - none of it is a playable stream.
    mDet = Fixture("movie_detail.json")
    AssertEq(GetStr(mDet, "uhd"), "1", "flags: fixture detail uhd is the flag value 1")
    AssertEq(PickStreamUrls(mDet).Count(), 0, "flags: detail record yields no stream candidates")
    AssertEq(PickStreamUrl(mDet), "", "flags: PickStreamUrl on a detail record is empty")

    sDet = Fixture("series_detail.json")
    AssertEq(PickStreamUrls(sDet).Count(), 0, "flags: series detail record yields no candidates")

    ' The flag values themselves, isolated: "1" and "0" must
    ' never be picked up as URLs by any sweep.
    flagRec = ParseJsonBody("{""uhd"":""1"",""hd"":""1"",""sd"":""0""}")
    AssertEq(PickStreamUrls(flagRec).Count(), 0, "flags: bare flag record gives no candidates")

    ' Worst case: a future change merges detail fields into the
    ' links AA before picking. Flags still must not leak into
    ' the chain, and the trailer stays excluded.
    merged = ParseJsonBody("{""sd_link"":"""",""hd_link"":"""",""uhd_link"":"""",""trailer_url"":""http://x/t.mp4"",""uhd"":""1"",""hd"":""1"",""sd"":""0""}")
    AssertEq(PickStreamUrls(merged).Count(), 0, "flags: merged detail flags do not leak into the chain")

    ' Positive control: streams come from the links reply only,
    ' in hd/sd/uhd order (app precedence).
    fLinks = Fixture("movie_links_full.json")
    urls = PickStreamUrls(fLinks)
    AssertEq(urls.Count(), 3, "flags: links reply still yields its 3 candidates")
    AssertEq(urls[0], "https://cdn.example.test/dune2/hd.m3u8", "flags: links hd first (app precedence)")
    AssertEq(PickStreamUrl(fLinks), "https://cdn.example.test/dune2/hd.m3u8", "flags: PickStreamUrl reads links only")

    if m.failures = 0 then
        print "ALL TESTS PASSED"
    else
        print "TESTS FAILED: " + m.failures.ToStr()
    end if
end sub
