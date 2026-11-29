#!/bin/sh
# Build 00027 (W1 Fit & Posters) structural pins: XML geometry
# == TextFit constants, safe-area bounds, and the poster
# loadDisplayMode sweep. Standalone - the coordinator wires
# this into run_tests.sh later. Style follows run_tests.sh's
# c3_check: every pin prints ok / STRUCTURAL FAIL and any
# failure exits non-zero.
set -u
cd "$(dirname "$0")/.."
FAIL=0
chk() {
    if [ "$2" -eq 0 ]; then
        echo "ok - fit27: $1"
    else
        echo "STRUCTURAL FAIL: fit27: $1"
        FAIL=1
    fi
}
absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}

# --- drawer geometry == TextFit constants (400 / 352) ----------
grep 'id="menuPanel"' channel/components/MainScene.xml | grep -q 'width="400"'; chk "drawer panel is 400 wide (DrawerW)" $?
for i in 0 1 2 3 4 5; do
    grep "id=\"menuHi$i\"" channel/components/MainScene.xml | grep -q 'width="400"'; chk "menuHi$i is 400 wide" $?
done
grep 'translation="\[28,540\]"' channel/components/MainScene.xml | grep -q 'width="336"'; chk "drawer divider is 336 wide" $?
grep 'id="menuPremium"' channel/components/MainScene.xml | grep -q 'width="352"'; chk "menuPremium label is 352 wide (PremiumLabelW)" $?
grep 'id="menuPremium"' channel/components/MainScene.xml | grep -q 'translation="\[32,620\]"'; chk "menuPremium stays at x32" $?
grep -qF 'keyValue="[[ -400.0, 0.0 ], [ 0.0, 0.0 ]]"' channel/components/MainScene.xml; chk "drawer slide-in starts at -400" $?
grep -qF 'keyValue="[[ 0.0, 0.0 ], [ -400.0, 0.0 ]]"' channel/components/MainScene.xml; chk "drawer slide-out ends at -400" $?
grep -q 'm.sideMenu.translation = \[-400, 0\]' channel/components/MainScene.brs; chk "MainScene.brs parks the drawer at -400" $?
grep -q 'function DrawerW' channel/components/lib/TextFit.brs; chk "TextFit provides DrawerW" $?
grep -q 'function PremiumLabelW' channel/components/lib/TextFit.brs; chk "TextFit provides PremiumLabelW" $?
absent x 'width="320"' channel/components/MainScene.xml; chk "no 320-wide drawer geometry remains in MainScene.xml" $?

# --- LiveGuide header actions end at or before x1216 -----------
grep 'id="hdrCatBg"' channel/components/LiveGuideScreen.xml | grep -q 'translation="\[832,20\]"'; chk "hdrCatBg moved to x832 (ends 1008)" $?
grep 'id="hdrSearchBg"' channel/components/LiveGuideScreen.xml | grep -q 'translation="\[1028,20\]"'; chk "hdrSearchBg moved to x1028" $?
grep 'id="hdrSearchBg"' channel/components/LiveGuideScreen.xml | grep -q 'width="188"'; chk "hdrSearchBg widened to 188 (ends 1216, fits Search Channels)" $?
grep 'id="hdrSearchTxt"' channel/components/LiveGuideScreen.xml | grep -q 'translation="\[1028,28\]"'; chk "hdrSearchTxt moves with its background" $?
grep 'id="guideStatus"' channel/components/LiveGuideScreen.xml | grep -q 'translation="\[64,692\]"'; chk "guideStatus starts at x64" $?
grep 'id="guideStatus"' channel/components/LiveGuideScreen.xml | grep -q 'width="1152"'; chk "guideStatus is 1152 wide (ends 1216)" $?
grep 'id="gridStatus"' channel/components/GridScreen.xml | grep -q 'translation="\[64,682\]"'; chk "gridStatus starts at x64" $?
grep 'id="gridStatus"' channel/components/GridScreen.xml | grep -q 'width="1152"'; chk "gridStatus is 1152 wide (ends 1216)" $?

# --- Categories dialog safe area (panel 360..920, inner 496) ---
grep -q 'translation="\[360,84\]" width="560" height="552"' channel/components/LiveGuideScreen.xml; chk "categories panel is [360,84] 560x552 (inside 64..1216 x 36..684)" $?
grep -q 'translation="\[392,108\]" width="496"' channel/components/LiveGuideScreen.xml; chk "categories title at x392 width 496" $?
grep -q 'translation="\[392,150\]" width="496"' channel/components/LiveGuideScreen.xml; chk "categories hint at x392 width 496" $?
grep 'id="catList"' channel/components/LiveGuideScreen.xml | grep -q 'translation="\[392,190\]"'; chk "catList at [392,190]" $?
grep 'id="catList"' channel/components/LiveGuideScreen.xml | grep -q 'itemSize="\[496,52\]"'; chk "catList rows are 496 wide" $?
# Program-info panel already complies - pin it unchanged.
grep -q 'translation="\[240,140\]" width="800" height="440"' channel/components/LiveGuideScreen.xml; chk "infoPanel stays [240,140] 800x440 (already inside the safe area)" $?

# --- step-down wiring -------------------------------------------
grep -q 'sub fitPvTitle' channel/components/LiveGuideScreen.brs; chk "LiveGuide steps pvTitle down on overflow" $?
grep -q 'lib/TextFit.brs' channel/components/LiveGuideScreen.xml; chk "LiveGuide loads TextFit" $?
grep -q 'sub setGridTitle' channel/components/GridScreen.brs; chk "GridScreen routes title writes through the step-down setter" $?
grep -q 'lib/TextFit.brs' channel/components/GridScreen.xml; chk "GridScreen loads TextFit" $?
grep -q 'sub fitDetailsTitle' channel/components/DetailsScreen.brs; chk "Details steps its title down on overflow" $?
grep -q 'TextFitHeroTitlePlan(item.title)' channel/components/HomeScreen.brs; chk "Home paints the hero title from the TextFit plan" $?
grep -q 'lib/TextFit.brs' channel/components/HomeScreen.xml; chk "HomeScreen loads TextFit" $?

# --- Home hero title wrap ---------------------------------------
grep -A2 'id="heroTitle"' channel/components/HomeScreen.xml | grep -q 'wrap="true"'; chk "heroTitle wraps" $?
grep 'id="heroTitle"' channel/components/HomeScreen.xml | grep -q 'height="112"'; chk "heroTitle has room for two lines (112)" $?
if grep 'id="heroTitle"' channel/components/HomeScreen.xml | grep -q 'ellipsizeMode'; then E=1; else E=0; fi
chk "heroTitle no longer ellipsizes" $E
grep 'id="heroMeta"' channel/components/HomeScreen.xml | grep -q 'width="1000"'; chk "heroMeta widened to 1000 (maximal meta corpus)" $?

# --- Poster loadDisplayMode sweep --------------------------------
grep -A1 'id="poster"' channel/components/PosterCell.xml | grep -q 'loadDisplayMode="scaleToFit"'; chk "PosterCell poster is scaleToFit (no crop)" $?
grep 'id="cover"' channel/components/DetailsScreen.xml | grep -q 'loadDisplayMode="scaleToFit"'; chk "Details cover is scaleToFit (no crop)" $?
grep 'id="backdrop"' channel/components/DetailsScreen.xml | grep -q 'loadDisplayMode="scaleToFit"'; chk "Details backdrop is scaleToFit (no crop)" $?
grep -A1 'id="pvIcon"' channel/components/LiveGuideScreen.xml | grep -q 'loadDisplayMode="scaleToFit"'; chk "LiveGuide preview icon was already scaleToFit" $?
grep -A1 'id="acctAvatar"' channel/components/AccountScreen.xml | grep -q 'loadDisplayMode="scaleToFit"'; chk "Account avatar was already scaleToFit" $?
grep -A1 'id="avatarPoster"' channel/components/LoginScreen.xml | grep -q 'loadDisplayMode="scaleToFit"'; chk "Login avatar was already scaleToFit" $?
ZOOM=$(grep -rho 'loadDisplayMode="scaleToZoom"' channel/components/*.xml | wc -l)
[ "$ZOOM" -eq 2 ]; chk "exactly two scaleToZoom posters remain in the channel (found $ZOOM)" $?
grep 'id="heroBackdrop"' channel/components/HomeScreen.xml | grep -q 'loadDisplayMode="scaleToZoom"'; chk "heroBackdrop is the justified scaleToZoom exception" $?
grep 'id="heroBackdropB"' channel/components/HomeScreen.xml | grep -q 'loadDisplayMode="scaleToZoom"'; chk "heroBackdropB is the justified scaleToZoom exception" $?

# --- PosterCell: SUPERSEDED in build 00028 -----------------------
# The 00027 tile rework pins (tile 176x220, poster 166x146,
# prog bars at y147, three-line cellTitle + step-down) are
# replaced by the 00028 shape: the poster IS the cell - no
# backing tile, no title label, no title field. The full
# build28 pin set lives in run_tests.sh's build28 stage;
# these pins keep this file honest about the current cell.
absent x 'id="tile"' channel/components/PosterCell.xml; chk "PosterCell has NO backing tile (removed 00028)" $?
absent x 'id="cellTitle"' channel/components/PosterCell.xml; chk "PosterCell has NO title label (removed 00028)" $?
absent x 'id="cellTitleSized"' channel/components/PosterCell.xml; chk "PosterCell has NO title step-down Font node (removed 00028)" $?
absent x 'titleText' channel/components/PosterCell.xml; chk "PosterCell exposes NO titleText field (removed 00028)" $?
grep 'id="poster"' channel/components/PosterCell.xml | grep -q 'width="176" height="220"'; chk "PosterCell poster fills the whole 176x220 cell (00028)" $?
grep 'id="progTrack"' channel/components/PosterCell.xml | grep -q 'translation="\[0,216\]"'; chk "progTrack rides the cell bottom edge at y216 (00028)" $?
grep 'id="progFill"' channel/components/PosterCell.xml | grep -q 'translation="\[0,216\]"'; chk "progFill rides the cell bottom edge at y216 (00028)" $?
grep 'id="credit"' channel/components/AccountScreen.xml | grep -q 'width="472"'; chk "account credit box widened to 472 (placement unchanged)" $?
grep -A2 'id="credit"' channel/components/AccountScreen.xml | grep -q 'horizAlign="right"'; chk "account credit right-aligned, ends at x1232" $?

if [ "$FAIL" -ne 0 ]; then
    echo "FIT27 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "fit27: all structural pins hold"
