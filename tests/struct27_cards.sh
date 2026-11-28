#!/bin/sh
# Build 00027 structural pins: rounded TextCell list cards.
# Standalone grep-style guards in the run_tests.sh c3_check
# pattern - the coordinator wires this into run_tests.sh
# later. Screen-level rendering cannot execute under the brs
# interpreter, so these pins hold the shapes the UI Beauty
# Update ordered: a baked rounded card behind TextCell's
# label, and no square Rectangle tile left behind.
# Exits non-zero if any pin fails.
cd "$(dirname "$0")/.."

S27_FAIL=0
s27_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - struct27: $1"
    else
        echo "STRUCTURAL FAIL: struct27: $1"
        S27_FAIL=1
    fi
}

# The baked card exists and is exactly 2x the 176x220 cell.
[ -f channel/images/text_cell.png ]; s27_check "text_cell.png exists" $?
python3 -c "
from PIL import Image
import sys
sys.exit(0 if Image.open('channel/images/text_cell.png').size == (352, 440) else 1)
" 2>/dev/null; s27_check "text_cell.png is 352x440 (2x of 176x220)" $?

# TextCell shows the baked card via a Poster, sized as before.
grep -q '<Poster id="tile" width="176" height="220" uri="pkg:/images/text_cell.png"' channel/components/TextCell.xml; s27_check "TextCell tile is a Poster on text_cell.png at 176x220" $?

# The square Rectangle tile is gone from TextCell.
if grep -q '<Rectangle' channel/components/TextCell.xml; then S27_RECT=1; else S27_RECT=0; fi
s27_check "TextCell has no Rectangle tile (square block retired)" $S27_RECT

# The centred wrapped label survives untouched.
grep -qF '<Label id="cellTitle" translation="[10,66]" width="156" height="88"' channel/components/TextCell.xml; s27_check "TextCell label keeps its 00025 position and wrap box" $?

# The bake script exists and pins the old tile colour as fill.
[ -f assets-src/bake_text_cell.py ]; s27_check "bake_text_cell.py exists" $?
grep -q '1C2947' assets-src/bake_text_cell.py; s27_check "bake_text_cell.py references the 1C2947 fill" $?
grep -q '(28, 41, 71, 255)' assets-src/bake_text_cell.py; s27_check "bake fill is RGB (28, 41, 71) fully opaque" $?

if [ "$S27_FAIL" -ne 0 ]; then
    echo "STRUCT27 CHECK FAILED"
    exit 1
fi
echo "struct27: all pins pass"
