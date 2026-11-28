' Build 00027 - Tips and Help redesign tests.
'
' The old Tips screen was one static Label fed ~30 long
' lines; its longest lines ran off the right edge of the
' owner's TV. The copy and the pager now live in the pure
' library lib/HelpPages.brs, and this suite pins the
' redesign's rules without a screen:
'
' - exactly 3 pages;
' - the pager walks right to the last page and stops,
'   walks left back, and answers "menu" for Left on
'   page 1 (page 1 is the left edge - the channel-wide
'   "Left at the edge opens the menu" rule);
' - EVERY block of every page fits the 1152px content
'   column under lib/TextFit.brs at its kind's stand-in
'   size (title 44, head 32, line 24) - the fit rule that
'   keeps text off the screen edge for good;
' - no block mentions a previous-episode control (there
'   is none - the removal is pinned, not just the copy);
' - page 2 carries Skye's binding player rule verbatim:
'   the pause button only pauses.
'
' Run (from the repo root):
'   cp channel/components/lib/HelpPages.brs channel/components/lib/TextFit.brs tests/
'   npx -y brs tests/test27_tips.brs tests/HelpPages.brs tests/TextFit.brs
'   rm tests/HelpPages.brs tests/TextFit.brs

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

' The TextFit stand-in size for a block kind (the same
' stand-ins TipsScreen's fonts map to: Small 24, Medium
' 32, Large 44).
function StandinPx(kind as string) as integer
    if kind = "title" then return 44
    if kind = "head" then return 32
    return 24
end function

sub Main()
    m.failures = 0

    AssertEq(HelpPageCount(), 3, "tips27: HelpPageCount is 3")
    pages = HelpPages()
    AssertEq(pages.Count(), 3, "tips27: HelpPages returns 3 pages")

    ' --- the pager walk ---
    pager = HelpPagerNew()
    AssertEq(pager.page, 0, "tips27: a new pager starts on page 0")
    AssertEq(HelpPagerKey(pager, "right"), "page", "tips27: right from page 0 turns the page")
    AssertEq(pager.page, 1, "tips27: now on page 1")
    AssertEq(HelpPagerKey(pager, "right"), "page", "tips27: right from page 1 turns the page")
    AssertEq(pager.page, 2, "tips27: now on page 2")
    AssertEq(HelpPagerKey(pager, "right"), "", "tips27: right on the last page is ignored")
    AssertEq(pager.page, 2, "tips27: still on page 2 after the ignored right")
    AssertEq(HelpPagerKey(pager, "left"), "page", "tips27: left from page 2 turns the page")
    AssertEq(pager.page, 1, "tips27: back on page 1")
    AssertEq(HelpPagerKey(pager, "left"), "page", "tips27: left from page 1 turns the page")
    AssertEq(pager.page, 0, "tips27: back on page 0")
    AssertEq(HelpPagerKey(pager, "left"), "menu", "tips27: left on page 1 (index 0) asks for the side menu")
    AssertEq(pager.page, 0, "tips27: the menu answer does not move the page")
    AssertEq(HelpPagerKey(pager, "up"), "", "tips27: an unrelated key is ignored")
    AssertEq(HelpPagerKey(pager, "OK"), "", "tips27: OK is ignored by the pager")
    AssertEq(HelpPagerKey(pager, "back"), "", "tips27: back is ignored by the pager (scene-handled)")
    AssertEq(pager.page, 0, "tips27: ignored keys never move the page")

    ' --- every block fits the 1152px column ---
    for p = 0 to pages.Count() - 1
        maxW = 0
        for each block in pages[p]
            w = TextFitEstWidth(block.text, StandinPx(block.kind))
            if w > maxW then maxW = w
            AssertEq(w <= 1152, true, "tips27: page " + (p + 1).ToStr() + " " + block.kind + " fits 1152: " + block.text)
        end for
        print "tips27: page " + (p + 1).ToStr() + " max estimated width = " + maxW.ToStr() + "px"
    end for

    ' The footer hint (TipsScreen.xml) must fit the same
    ' column at the Small stand-in.
    AssertEq(TextFitEstWidth("Left and Right turn the page · Press Back to return.", 24) <= 1152, true, "tips27: the footer hint fits 1152 at Small")

    ' --- the pinned removals and rules ---
    for p = 0 to pages.Count() - 1
        for each block in pages[p]
            low = LCase(block.text)
            AssertEq(InStr(1, low, "prev ep") = 0, true, "tips27: page " + (p + 1).ToStr() + " never mentions Prev Ep: " + block.text)
            AssertEq(InStr(1, low, "previous episode") = 0, true, "tips27: page " + (p + 1).ToStr() + " never mentions a previous episode: " + block.text)
        end for
    end for
    pauseLineFound = false
    for each block in pages[1]
        if block.text = "The pause button only pauses. It never chooses." then pauseLineFound = true
    end for
    AssertEq(pauseLineFound, true, "tips27: page 2 pins the rule - the pause button only pauses")

    if m.failures = 0 then
        print "ALL TESTS PASSED"
    else
        print "TESTS FAILED"
    end if
end sub
