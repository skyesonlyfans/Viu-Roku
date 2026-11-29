' TextFit - conservative text-width estimation for the
' Details screen's fixed containers (build 00026).
'
' Why this exists: build 00025 shipped on the owner's TV
' with the Details action buttons truncating - the Favorite
' button's minWidth 220 could not hold "Remove from
' Favorites" at the Button font, so it rendered
' "Remove from Fav...". Roku gives no host-side text
' measurement, so the fit rule is an ESTIMATE, deliberately
' conservative: per-character widths are modelled as a
' percentage of the font size (wide glyphs 88%, capitals
' 68%, digits 56%, ordinary lowercase 52%, narrow glyphs
' and spaces 32%, non-ASCII glyphs like the check mark
' 70%), and a button must hold its estimate plus 48px of
' internal padding (the Button's text inset + focus
' footprint). The screen sizes its buttons FROM the width
' constants below (DetailsScreen init), the XML carries
' the same values as its static minWidth, the build26
' structural stage pins XML == constants, and the host
' suite asserts every label variant fits its constant.
' If a label ever grows, the tests fail before a TV does.

' The Roku Button's default text font is the medium system
' font; 30px is a conservative stand-in for it at the
' channel's 720p coordinate space.
function DetailsBtnFontPx() as integer
    return 30
end function

' LabelList rows and the season/episode heads render in
' the small system font; 24px is its conservative stand-in.
function DetailsListFontPx() as integer
    return 24
end function

' Estimated rendered width of text at fontPx, in pixels.
function TextFitEstWidth(text as string, fontPx as integer) as integer
    total = 0
    for i = 0 to Len(text) - 1
        ch = Mid(text, i + 1, 1)
        code = Asc(ch)
        f = 52
        if ch = " " or ch = "i" or ch = "l" or ch = "j" or ch = "t" or ch = "f" or ch = "." or ch = "," or ch = ":" or ch = ";" or ch = "'" or ch = "!" or ch = "|" or ch = "(" or ch = ")" then
            f = 32
        else if ch = "M" or ch = "W" or ch = "m" or ch = "w" or ch = "@" or ch = "%" then
            f = 88
        else if code >= 65 and code <= 90 then
            f = 68
        else if code >= 48 and code <= 57 then
            f = 56
        else if code > 127 then
            f = 70
        end if
        total = total + f
    end for
    return (total * fontPx) \ 100 + 1
end function

' Width a Button needs for text: estimate + padding.
function TextFitButtonWidth(text as string, fontPx as integer) as integer
    return TextFitEstWidth(text, fontPx) + 48
end function

' The Details action-row geometry (build 00026). The row
' starts at x300; the screen is 1280 wide and the content
' keeps a 36px right margin, so the row may use 944px.
' 220 + 384 + 240 + 2*12 spacing = 868 <= 944.
function DetailsPlayBtnW() as integer
    return 220
end function

function DetailsFavBtnW() as integer
    return 384
end function

function DetailsListBtnW() as integer
    return 240
end function

function DetailsActionsAvailW() as integer
    return 944
end function

' Season/episode picker geometry (build 00026): the
' season column keeps its proven 300px; the episode
' column widens from 560 to 820 (x380..1200, inside the
' 36px right margin) so long episode titles fit.
function DetailsSeasonItemW() as integer
    return 300
end function

function DetailsEpItemW() as integer
    return 820
end function

' --- Build 00027: channel-wide fit (UI Beauty Update) --------
' Skye's orders for 00027: NO truncated text, and ALL poster
' art fits its box without cropping. The constants and helpers
' below extend the 00026 pattern channel-wide: screens size
' from these constants, the XML carries the same values, the
' struct27 stage pins XML == constants, and test27_fit.brs
' asserts every audited label fits its box under the estimator.

' Conservative stand-ins for the system fonts at 720p, in the
' same spirit as DetailsBtnFontPx (30) / DetailsListFontPx
' (24) above: Small* -> 24, Medium* -> 32, Large* -> 44. They
' deliberately over-estimate, so a label that fits here has
' headroom at the TV's real metrics.
function TextFitSmallPx() as integer
    return 24
end function

function TextFitMediumPx() as integer
    return 32
end function

function TextFitLargePx() as integer
    return 44
end function

' Drawer geometry (build 00027): the drawer widened
' 320 -> 400 after the owner's TV truncated the Premium
' countdown ("Premium: 57 d 7 h 23 m l...") at the old
' 272px label width. The Premium label is SmallBold, so
' PremiumFontPx is the small stand-in (24, consistent with
' DetailsListFontPx).
function DrawerW() as integer
    return 400
end function

function PremiumLabelW() as integer
    return 352
end function

function PremiumFontPx() as integer
    return 24
end function

' Greedy word-wrap line count under the estimator: words are
' packed onto a line while the line's estimated width fits
' `width`; a single word wider than the box still occupies
' one line (it overflows that line - callers that need a
' strict fit also check TextFitEstWidth per line via
' TextFitFitsLines). Empty text is one (empty) line.
function TextFitLines(text as string, fontPx as integer, width as integer) as integer
    if text = "" then return 1
    words = text.Split(" ")
    lines = 1
    cur = ""
    for each w in words
        if w = "" then
            ' Collapse runs of spaces: they add no word.
        else if cur = "" then
            cur = w
        else if TextFitEstWidth(cur + " " + w, fontPx) <= width then
            cur = cur + " " + w
        else
            lines = lines + 1
            cur = w
        end if
    end for
    return lines
end function

' Strict wrapped fit: the text wraps into at most maxLines
' lines AND no single word overflows the box on its own.
function TextFitFitsLines(text as string, fontPx as integer, width as integer, maxLines as integer) as boolean
    if TextFitLines(text, fontPx, width) > maxLines then return false
    for each w in text.Split(" ")
        if w <> "" and TextFitEstWidth(w, fontPx) > width then return false
    end for
    return true
end function

' Hero title plan (build 00027): the Home hero title may wrap
' to two lines at Large; a title that still needs more than
' two lines at Large steps down to Medium. Returns
' { "fontPx": ..., "lines": ..., "twoLine": ... } - HomeScreen
' paints from this (font choice + whether heroMeta/heroDesc
' shift down for a second line), and the host test pins the
' decision on a corpus of very long real titles.
function TextFitHeroTitlePlan(text as string) as object
    largeLines = TextFitLines(text, TextFitLargePx(), 760)
    if largeLines <= 2 then
        return { "fontPx": TextFitLargePx(), "lines": largeLines, "twoLine": largeLines = 2 }
    end if
    medLines = TextFitLines(text, TextFitMediumPx(), 760)
    return { "fontPx": TextFitMediumPx(), "lines": medLines, "twoLine": medLines >= 2 }
end function

' Grid title font (build 00027): list names are user-typed
' but capped at 60 chars by lib/Lists.brs (create and rename
' both reject longer names), and search headings prepend
' "Results for: ". A 60-char name can still overflow the
' 900px Large title box under the estimator, so the grid
' steps its title down Large -> Medium when the estimate
' overflows. Returns the font size to use.
function TextFitGridTitlePx(text as string) as integer
    if TextFitEstWidth(text, TextFitLargePx()) <= 900 then return TextFitLargePx()
    return TextFitMediumPx()
end function

' Build 00028: the poster-cell title helpers that lived
' here in build 00027 are DELETED with the cell's title
' label itself - poster cells no longer carry any text,
' so there is no title box left to fit.
