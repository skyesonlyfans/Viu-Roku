' TipsScreen - "Tips and Help" (polish build 00018), the
' bottom entry of the side menu. One static page of short,
' plain lines explaining what the channel does and which
' keys do it. No network, no state: Back (scene-handled)
' returns, Left opens the side menu like everywhere else,
' and * still bubbles to quick search. (Note: * on the Live
' TV screen is the one scoped exception - there it opens the
' focused program's full info instead; see the Live TV
' section below.)

sub init()
    body = m.top.FindNode("tipsBody")
    lines = [
        "Getting around",
        "Press Left at the edge of any screen to open the menu.",
        "Press * at any time to search - the * Search hint is on the home screen.",
        "OK opens the highlighted title. Hold a direction to keep scrolling at a steady pace; let go to stop.",
        "The menu shows your Premium time left under Tips and Help - when it runs out it says Needs Payment.",
        "",
        "Watching",
        "Play picks up right where you left off.",
        "On a show's page, pick a season, then an episode, to start watching.",
        "While a title plays, press OK to pause and open the control panel - OK is the only key that pauses.",
        "With the panel open, Left and Right choose a control and OK uses it: Play, skip back or forward 10 seconds, Subtitles.",
        "The panel's top row is the seek bar itself. When it is selected, Left and Right drag it - the time preview moves, but nothing jumps until you press OK to go there; Back cancels and stays where you were. Press Down to step from the seek bar to the buttons, and Up to go back to the bar.",
        "The remote's rewind and fast-forward buttons skip 10 seconds while you watch. Apart from dragging the selected seek bar, the arrow keys never skip or seek - they only work the panel.",
        "For a show, the panel also has Prev Ep and Next Ep when there is an episode either side - OK on one jumps to it.",
        "Back puts the panel away; left alone, it drops away by itself after 20 seconds.",
        "Subtitles: open the control panel, choose Subtitles, then use Up and Down to pick a caption (CC) track and OK to use it - the player remembers your choice.",
        "",
        "Your lists",
        "On any title page, Add to List saves that title to a list you name.",
        "My Lists, in the menu, is where all your lists live.",
        "Press * on a highlighted episode to favorite it or add it to a list.",
        "A heart next to an episode marks it as one of your favorites.",
        "",
        "Live TV",
        "Pick Live TV in the menu and the guide opens on the USA channels, showing what is on now and next - just like cable.",
        "OK on a program that is on now plays the channel right away. OK on a later program shows when it starts.",
        "Press * on a program in the guide to see its full summary and times.",
        "Press Up at the top row of the guide for Categories and Search. The Search Channels button searches channel names and program titles.",
        "Hold Left or Right in the guide to move through the day faster.",
        "On a live channel, the control panel's bar follows the current program's schedule. Channels with a catch-up archive can be dragged and skipped back like a recording; on a plain live channel the skip buttons are dimmed and the badge just says LIVE - there is nothing to skip back into."
    ]
    text = ""
    for i = 0 to lines.Count() - 1
        if i > 0 then text += Chr(10)
        text += lines[i]
    end for
    body.text = text
end sub

function setParams(params as object) as void
end function

function onKeyEvent(key as string, press as boolean) as boolean
    if press and key = "left" then
        scene = m.top.getScene()
        if scene <> invalid then scene.callFunc("openSideMenu")
        return true
    end if
    return false
end function
