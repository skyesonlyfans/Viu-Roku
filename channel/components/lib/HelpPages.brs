' HelpPages - the pure content + paging model behind the
' Tips and Help screen (build 00027).
'
' Why this exists: up to build 00026 the Tips screen was
' one static Label fed ~30 long lines hardcoded in
' TipsScreen.brs - a wall of text whose longest lines ran
' off the right edge of the owner's TV. The help copy now
' lives here as DATA (pages of typed blocks), written in
' short plain lines a first-time user understands at a
' glance, and TipsScreen.brs only RENDERS the current
' page. Keeping the copy and the pager in a pure library
' (no nodes) lets the host suite pin the two rules that
' matter:
'
' 1. Fit: every block's text must measure within the
'    1152px content column under lib/TextFit.brs at its
'    kind's stand-in size (title 44, head 32, line 24) -
'    nothing may ever reach the screen edge again.
' 2. Accuracy: the copy states the behaviour the channel
'    actually has - episodes paint on season HIGHLIGHT
'    (build 00026 hover), the seek bar drags with
'    OK-commit / Back-cancel, FF/RW skip directly, the
'    pause button only pauses and OK is the only key that
'    chooses a control (the owner's binding player rules),
'    subtitle picks persist, and there is NO
'    previous-episode control, so none is mentioned.
'
' Block shape: an AA {"kind": ..., "text": ...} with kind
' one of "title" (page heading), "head" (section
' heading), "line" (one body line), "gap" (vertical
' space; text is "").
'
' Pager state is a plain AA, mutated in place: {"page": int}

function HelpPages() as object
    return [
        [
            { kind: "title", text: "Tips and Help" },
            { kind: "head", text: "Getting around" },
            { kind: "line", text: "Press Left on any screen to open the menu." },
            { kind: "line", text: "Press * at any time to search." },
            { kind: "line", text: "OK opens the title you have highlighted." },
            { kind: "line", text: "Hold a direction to keep scrolling. Let go to stop." },
            { kind: "line", text: "The menu shows your Premium time left, under Tips and Help." },
            { kind: "line", text: "When it runs out, the menu says Needs Payment." },
            { kind: "head", text: "Watching" },
            { kind: "line", text: "Play picks up right where you left off." },
            { kind: "line", text: "On a show's page, highlight a season and its episodes appear." },
            { kind: "line", text: "Pick an episode to start watching." },
            { kind: "line", text: "While a title plays, press OK to pause and open the controls." }
        ],
        [
            { kind: "title", text: "Tips and Help" },
            { kind: "head", text: "The controls" },
            { kind: "line", text: "OK is the only key that chooses a control." },
            { kind: "line", text: "The pause button only pauses. It never chooses." },
            { kind: "line", text: "Left and Right move between the controls." },
            { kind: "line", text: "Up and Down move between the seek bar and the buttons." },
            { kind: "line", text: "The top row is the seek bar. It shows where you are in the title." },
            { kind: "line", text: "With the seek bar chosen, Left and Right drag it." },
            { kind: "line", text: "Press OK to jump to the new place, or Back to stay where you were." },
            { kind: "line", text: "The remote's rewind and fast-forward buttons skip 10 seconds." },
            { kind: "line", text: "For a series, Next Ep jumps to the next episode." },
            { kind: "line", text: "Choose Subtitles in the controls to turn captions on or pick a track." },
            { kind: "line", text: "The player remembers the captions you picked." },
            { kind: "line", text: "Leave the controls alone and they hide after 20 seconds." }
        ],
        [
            { kind: "title", text: "Tips and Help" },
            { kind: "head", text: "Your lists" },
            { kind: "line", text: "On any title page, Add to List saves that title to a list you name." },
            { kind: "line", text: "My Lists, in the menu, is where all your lists live." },
            { kind: "line", text: "Press * on an episode to favourite it or add it to a list." },
            { kind: "line", text: "A heart next to an episode marks it as a favourite." },
            { kind: "head", text: "Live TV" },
            { kind: "line", text: "Pick Live TV in the menu and the guide opens, like cable TV." },
            { kind: "line", text: "OK on a show that is on now plays the channel right away." },
            { kind: "line", text: "OK on a later show tells you when it starts." },
            { kind: "line", text: "Press * on a show in the guide to see its full summary and times." },
            { kind: "line", text: "Press Up at the top row of the guide for Categories and Search." },
            { kind: "line", text: "Hold Left or Right in the guide to move through the day faster." },
            { kind: "line", text: "On a live channel with no catch-up, the skip buttons are dimmed." },
            { kind: "line", text: "There is nothing to skip back into." }
        ]
    ]
end function

function HelpPageCount() as integer
    return HelpPages().Count()
end function

function HelpPagerNew() as object
    return { page: 0 }
end function

' One key press against the pager. Returns:
'   "page" - the page changed; the caller re-renders.
'   "menu" - Left on page 1: page 1 IS the left edge, so
'            the channel-wide "Left at the edge opens the
'            menu" rule applies and the caller opens the
'            side menu.
'   ""     - ignore (Right on the last page, or any key
'            that is not Left/Right).
function HelpPagerKey(state as object, key as string) as string
    if key = "right" then
        if state.page < HelpPageCount() - 1 then
            state.page = state.page + 1
            return "page"
        end if
        return ""
    end if
    if key = "left" then
        if state.page > 0 then
            state.page = state.page - 1
            return "page"
        end if
        return "menu"
    end if
    return ""
end function
