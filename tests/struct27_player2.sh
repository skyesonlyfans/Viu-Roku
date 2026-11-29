#!/bin/sh
# Structural pins for build 00027 round 2 (Skye-ordered
# player fixes): (1) the seek bar is ONE line - the
# barFocus underline node is deleted everywhere, the
# track/buffer/fill share y586 at 4px, the knob alone is
# the focus cue centred on y588; (2) every genuine panel
# OPEN routes through PlayerPanelOpen while the subtitle
# menu's clock-refresh calls keep plain PlayerPanelShow;
# (3) the subtitle list is contained in its card -
# exactly 7 rows (292px, ends y440) hard-clipped, with
# the footer hint at y456..478 inside the card (..496).
# Run from the repo root: sh tests/struct27_player2.sh
set -e
cd "$(dirname "$0")/.."
FAIL=0
check_absent() {
    if grep -q "$1" "$2"; then
        echo "STRUCTURAL FAIL: build27r2: '$1' still present in $2"
        FAIL=1
    else
        echo "ok - build27r2: '$1' absent from $2"
    fi
}
check_present() {
    if grep -q "$1" "$2"; then
        echo "ok - build27r2: '$1' present in $2"
    else
        echo "STRUCTURAL FAIL: build27r2: '$1' missing from $2"
        FAIL=1
    fi
}
check_line() {
    # $1 label, $2 node id, $3 required fragment
    if grep "id=\"$2\"" channel/components/PlayerScreen.xml | grep -q "$3"; then
        echo "ok - build27r2: $1"
    else
        echo "STRUCTURAL FAIL: build27r2: $1"
        FAIL=1
    fi
}

# --- (1) seek bar: one single line, knob-only focus cue
check_absent "barFocus" channel/components/PlayerScreen.xml
check_absent "barFocus" channel/components/PlayerScreen.brs
check_absent "barFocus" channel/components/lib/PlayerPanel.brs
check_line "progTrack shares the single bar line [72,586] at 4px" "progTrack" 'translation="\[72,586\]" width="1136" height="4"'
check_line "progBuffer shares the single bar line [72,586] at 4px" "progBuffer" 'translation="\[72,586\]" width="0" height="4"'
check_line "progFill shares the single bar line [72,586] at 4px" "progFill" 'translation="\[72,586\]" width="0" height="4"'
check_line "the knob's static size is the focused size, 20px" "progThumb" 'width="20" height="20"'
check_present 'kSize = 22 else kSize = 20' channel/components/PlayerScreen.brs
check_present '588 - (kSize' channel/components/PlayerScreen.brs
check_present '72 + fillW - (kSize' channel/components/PlayerScreen.brs
# Scrub preview above the knob: 260 wide at y548, x set
# per paint from the fill edge, clamped to [72,948].
check_line "the scrub preview is 260 wide at y548" "panelScrub" 'translation="\[72,548\]" width="260" height="30"'
check_present 'scrubX = 72 + fillW - 130' channel/components/PlayerScreen.brs
check_present 'if scrubX > 948 then scrubX = 948' channel/components/PlayerScreen.brs
check_present 'm.panelScrub.translation = \[scrubX, 548\]' channel/components/PlayerScreen.brs

# --- (2) opens reset, refreshes do not
check_present 'sub PlayerPanelOpen' channel/components/lib/PlayerPanel.brs
OPEN_COUNT=$(grep -c 'PlayerPanelOpen(m.panel' channel/components/PlayerScreen.brs || true)
if [ "$OPEN_COUNT" -ge 3 ]; then
    echo "ok - build27r2: PlayerPanelOpen is called from the screen's open paths (found $OPEN_COUNT)"
else
    echo "STRUCTURAL FAIL: build27r2: PlayerPanelOpen called only $OPEN_COUNT times in PlayerScreen.brs (need >= 3 open paths)"
    FAIL=1
fi
for subname in openSubMenu closeSubMenu onSubFocused; do
    if awk "/sub $subname\\(/,/^end sub/" channel/components/PlayerScreen.brs | grep -q 'PlayerPanelShow(m.panel'; then
        echo "ok - build27r2: $subname keeps plain PlayerPanelShow (clock refresh, no selection yank)"
    else
        echo "STRUCTURAL FAIL: build27r2: $subname no longer calls plain PlayerPanelShow"
        FAIL=1
    fi
    if awk "/sub $subname\\(/,/^end sub/" channel/components/PlayerScreen.brs | grep -q 'PlayerPanelOpen'; then
        echo "STRUCTURAL FAIL: build27r2: $subname was converted to PlayerPanelOpen (refresh path must not reset)"
        FAIL=1
    fi
done

# --- (3) subtitle menu containment + footer geometry
# List: y148 + height 292 = bottom 440. Hint: y456 +
# height 22 = bottom 478. Card: y88 + height 408 =
# bottom 496. Pinned: 440 < 456 and 478 < 496.
check_line "the subtitle card is 320x408 at [888,88] (bottom 496)" "subCard" 'translation="\[888,88\]" width="320" height="408"'
check_line "the subtitle list is exactly 7 rows: height 292 (bottom 440)" "subList" 'height="292"'
if grep -A1 'id="subList"' channel/components/PlayerScreen.xml | grep -q 'clippingRect="\[0,0,272,292\]"'; then
    echo "ok - build27r2: the subtitle list is hard-clipped to its viewport"
else
    echo "STRUCTURAL FAIL: build27r2: the subtitle list is hard-clipped to its viewport"
    FAIL=1
fi
if grep -A1 'id="subList"' channel/components/PlayerScreen.xml | grep -q 'itemSize="\[272,40\]" itemSpacing="\[0,2\]"'; then
    echo "ok - build27r2: subtitle rows stay 272x40 with 2px spacing"
else
    echo "STRUCTURAL FAIL: build27r2: subtitle rows stay 272x40 with 2px spacing"
    FAIL=1
fi
if grep -A2 'translation="\[912,456\]" width="272" height="22"' channel/components/PlayerScreen.xml | grep -q 'OK selects - Back closes'; then
    echo "ok - build27r2: the hint is the card footer at [912,456] (bottom 478 < card bottom 496, list bottom 440 < 456)"
else
    echo "STRUCTURAL FAIL: build27r2: the footer hint geometry/text moved"
    FAIL=1
fi
check_present 'PlayerSubCleanBase' channel/components/lib/PlayerPanel.brs
check_present 'PlayerCollectSubOptions' channel/components/lib/PlayerPanel.brs

if [ "$FAIL" -ne 0 ]; then
    echo "BUILD-27 ROUND-2 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build27r2: single-line seek bar, open-reset routing and subtitle containment shapes hold"
