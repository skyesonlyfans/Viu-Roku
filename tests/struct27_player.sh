#!/bin/sh
# Structural pins for build 00027 (Skye-ordered player fixes):
# (1) the previous-episode control is REMOVED entirely - no
# trace of its item id, jump action or label may remain in
# the player library or screen, comments included;
# (2) Play/Pause NEVER selects - the machine's "playtoggle"
# action exists and the screen handles it.
# Run from the repo root: sh tests/struct27_player.sh
set -e
cd "$(dirname "$0")/.."
FAIL=0
check_absent() {
    if grep -q "$1" "$2"; then
        echo "STRUCTURAL FAIL: build27: '$1' still present in $2"
        FAIL=1
    else
        echo "ok - build27: '$1' absent from $2"
    fi
}
check_present() {
    if grep -q "$1" "$2"; then
        echo "ok - build27: '$1' present in $2"
    else
        echo "STRUCTURAL FAIL: build27: '$1' missing from $2"
        FAIL=1
    fi
}
for f in channel/components/lib/PlayerPanel.brs channel/components/PlayerScreen.brs; do
    check_absent "prevep" "$f"
    check_absent "jumpprev" "$f"
    check_absent "Prev Ep" "$f"
    check_present "playtoggle" "$f"
done
check_present '"nextep"' channel/components/lib/PlayerPanel.brs
check_present 'sub handlePlayToggle' channel/components/PlayerScreen.brs
if [ "$FAIL" -ne 0 ]; then
    echo "BUILD-27 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build27: previous-episode removal and playtoggle shapes hold"
