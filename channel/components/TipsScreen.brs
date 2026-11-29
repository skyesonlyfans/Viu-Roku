' TipsScreen - "Tips and Help" (build 00027 redesign;
' first built 00018), the bottom entry of the side menu.
'
' Up to build 00026 this was one static Label fed ~30 long
' lines hardcoded in init() - a wall of text whose longest
' lines ran off the right edge of the owner's TV. Build
' 00027 moves ALL copy and paging into the pure library
' lib/HelpPages.brs (pages of short plain lines, every one
' fit-asserted against the 1152px content column in the
' host suite) and this screen only RENDERS the current
' page: it builds one Label per block into pageHost, in
' the app's own type (page title LargeBold white, section
' heads MediumBold white, body lines Small in #C9D4E8 on
' a generous 34px pitch), inside the strict safe area
' (x=64, width 1152, ending at 1216; body ends above the
' footer). The footer carries the paging hint, one dot
' per page (accent for the current page) and a "1 of 3"
' counter.
'
' Keys: Right/Left turn the page through HelpPagerKey;
' Left on page 1 opens the side menu (page 1 is the left
' edge - the channel-wide rule). Back is scene-handled
' and never consumed here; * still bubbles to quick
' search. No network, no state beyond the pager.

sub init()
    m.pager = HelpPagerNew()
    m.pageHost = m.top.FindNode("pageHost")
    m.dotsHost = m.top.FindNode("dotsHost")
    m.pageNum = m.top.FindNode("pageNum")
    buildPage()
end sub

' Rebuild the whole page: clear pageHost, lay the current
' page's blocks down the column, then refresh the dots
' and the counter. Called on init and on every page turn.
sub buildPage()
    host = m.pageHost
    while host.GetChildCount() > 0
        host.RemoveChild(host.GetChild(0))
    end while
    pages = HelpPages()
    blocks = pages[m.pager.page]
    y = 40
    for each block in blocks
        kind = block.kind
        if kind = "gap" then
            y = y + 20
        else
            if kind = "head" then y = y + 14
            lab = CreateObject("roSGNode", "Label")
            lab.translation = [64, y]
            lab.width = 1152
            lab.text = block.text
            if kind = "title" then
                lab.height = 52
                lab.color = "0xFFFFFFFF"
                lab.font = "font:LargeBoldSystemFont"
                y = y + 70
            else if kind = "head" then
                lab.height = 40
                lab.color = "0xFFFFFFFF"
                lab.font = "font:MediumBoldSystemFont"
                y = y + 48
            else
                lab.height = 30
                lab.color = "0xC9D4E8FF"
                lab.font = "font:SmallSystemFont"
                y = y + 34
            end if
            host.AppendChild(lab)
        end if
    end for
    buildDots()
    m.pageNum.text = (m.pager.page + 1).ToStr() + " of " + HelpPageCount().ToStr()
end sub

' One small square per page under the hint: accent red
' for the page being read, slate for the rest.
sub buildDots()
    host = m.dotsHost
    while host.GetChildCount() > 0
        host.RemoveChild(host.GetChild(0))
    end while
    for i = 0 to HelpPageCount() - 1
        dot = CreateObject("roSGNode", "Rectangle")
        dot.translation = [i * 18, 0]
        dot.width = 10
        dot.height = 10
        if i = m.pager.page then
            dot.color = "0xC1121FFF"
        else
            dot.color = "0x33415EFF"
        end if
        host.AppendChild(dot)
    end for
end sub

function setParams(params as object) as void
end function

function onKeyEvent(key as string, press as boolean) as boolean
    if not press then return false
    result = HelpPagerKey(m.pager, key)
    if result = "page" then
        buildPage()
        return true
    end if
    if result = "menu" then
        scene = m.top.getScene()
        if scene <> invalid then scene.callFunc("openSideMenu")
        return true
    end if
    return false
end function
