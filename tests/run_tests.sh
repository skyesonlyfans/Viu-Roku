#!/bin/sh
# Host-side verification for the Viu Roku channel.
# 1) BrighterScript validates every .brs/.xml in the package.
# 2) The brs interpreter runs assertion-based library tests.
# Exits non-zero if either stage fails.
set -e
cd "$(dirname "$0")/.."

echo "== bsc validation"
if (cd channel && npx -y brighterscript@latest 2>&1 | grep -q "error BS"); then
    echo "bsc: ERRORS FOUND"
    exit 1
fi
echo "bsc: 0 errors"

echo "== library logic tests"
cp channel/components/lib/*.brs tests/
OUT=$(npx -y brs tests/test_lib.brs tests/Config.brs tests/ApiUrls.brs tests/Parser.brs tests/Session.brs tests/TmdbFallback.brs tests/Lists.brs tests/Scroll.brs tests/EpFavs.brs tests/PlayerPanel.brs tests/Epg.brs tests/Premium.brs tests/TextFit.brs tests/SeasonHover.brs 2>/dev/null | grep -v "^npm" || true)
rm -f tests/Config.brs tests/ApiUrls.brs tests/Parser.brs tests/Session.brs tests/TmdbFallback.brs tests/Lists.brs tests/Scroll.brs tests/EpFavs.brs tests/PlayerPanel.brs tests/Epg.brs tests/Premium.brs tests/TextFit.brs tests/SeasonHover.brs
echo "$OUT"
if echo "$OUT" | grep -q "^FAIL:"; then
    echo "TEST RUN FAILED"
    exit 1
fi
if ! echo "$OUT" | grep -q "ALL TESTS PASSED"; then
    echo "TEST RUN DID NOT COMPLETE"
    exit 1
fi
echo "== structural: every ApiTask is attached before RUN"
# Regression guard for the V5 hardware failure: a Task node that
# is never added to the scene graph never runs its thread, and no
# compile or library test can see that. Any file that sets
# control = "RUN" on a task must AppendChild(task) before it.
STRUCT_FAIL=0
for f in channel/components/*.brs channel/source/*.brs; do
    RUN_LINE=$(grep -n 'control = "RUN"' "$f" | head -1 | cut -d: -f1 || true)
    [ -z "$RUN_LINE" ] && continue
    APP_LINE=$(grep -n 'AppendChild(task)' "$f" | head -1 | cut -d: -f1 || true)
    if [ -z "$APP_LINE" ] || [ "$APP_LINE" -gt "$RUN_LINE" ]; then
        echo "STRUCTURAL FAIL: $f sets control=RUN (line $RUN_LINE) without AppendChild(task) first"
        STRUCT_FAIL=1
    fi
done
if [ "$STRUCT_FAIL" -ne 0 ]; then
    echo "STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "structural: all tasks attached before RUN"

echo "== structural: cycle-3 polish guards (V6_HARDWARE_WALK defects 1-5)"
# Screen-level behavior cannot execute under the brs
# interpreter, so these grep guards pin the shapes the
# hardware walk demanded - the same enforcement pattern as
# the attach-before-RUN stage above. A missing shape fails
# the run.
C3_FAIL=0
c3_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - cycle3: $1"
    else
        echo "STRUCTURAL FAIL: cycle3: $1"
        C3_FAIL=1
    fi
}
grep -q "sub retryChain()" channel/components/PlayerScreen.brs; c3_check "player retryChain exists (walk 1)" $?
grep -q "m.chainFailed = true" channel/components/PlayerScreen.brs; c3_check "player arms retry when the chain is exhausted (walk 1)" $?
grep -q "m.seasonsFailed = true" channel/components/DetailsScreen.brs; c3_check "details records a seasons failure (walk 2)" $?
grep -q "else if m.seasonsFailed = true then" channel/components/DetailsScreen.brs; c3_check "details Play retries a failed seasons fetch (walk 2)" $?
grep -q "m.detailDone = true" channel/components/DetailsScreen.brs; c3_check "details marks the detail result processed (walk 3)" $?
grep -q "if m.detailDone <> true then" channel/components/DetailsScreen.brs; c3_check "details Play is gated until the detail result lands (walk 3)" $?
# Superseded in build 00019: walk 4 sized the diagnostic raw
# strip; the owner ordered the strip DELETED outright after it
# rendered on a successful load on her TV. The guard now pins
# its absence (the build19 stage sweeps the whole channel).
if grep -q 'id="rawLabel"' channel/components/DetailsScreen.xml; then C3_RAW=1; else C3_RAW=0; fi
c3_check "no raw strip node exists in DetailsScreen (walk 4 superseded, 00019)" $C3_RAW
# Walk 5's defect was the SEARCH dialog's Cancel popping the
# screen. Build 00017 moves the search dialog to the scene, so
# GridScreen owns no search dialog at all; its ONE sanctioned
# goBack is the delete-list confirmation returning to the My
# Lists view. Pin exactly that shape.
GB_COUNT=$(grep -c 'callFunc("goBack")' channel/components/GridScreen.brs || true)
GB_OK=1
if [ "$GB_COUNT" -eq 1 ] && awk '/sub onDeleteChosen/,/^end sub/' channel/components/GridScreen.brs | grep -q 'callFunc("goBack")'; then GB_OK=0; fi
c3_check "GridScreen's only goBack is the delete-list confirm, never a dialog cancel (walk 5, shape updated 00017)" $GB_OK
if [ "$C3_FAIL" -ne 0 ]; then
    echo "CYCLE-3 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "cycle3: all polish guards hold"

echo "== V6 contract: detail quality fields are flags, never URLs (tests/test_v6_detail_flags.brs)"
# Corrected contract (apk/V6_DETAIL_FLOW.md): VideoDetail's
# sd/hd/uhd are "1"/"0" availability flags, not stream URLs -
# playable URLs come only from the links reply's *_link keys.
# (This replaces the earlier detail-fallback stage, which rested
# on a misread of the app and has been struck.) Enforced like
# the stages above: a failure here fails the run.
cp channel/components/lib/*.brs tests/
V6OUT=$(npx -y brs tests/test_v6_detail_flags.brs tests/Config.brs tests/ApiUrls.brs tests/Parser.brs tests/Session.brs 2>/dev/null | grep -v "^npm" || true)
rm -f tests/Config.brs tests/ApiUrls.brs tests/Parser.brs tests/Session.brs tests/TmdbFallback.brs tests/Lists.brs tests/PlayerPanel.brs tests/TextFit.brs tests/SeasonHover.brs
echo "$V6OUT"
if echo "$V6OUT" | grep -q "^FAIL:"; then
    echo "V6 FLAGS CONTRACT FAILED"
    exit 1
fi
if ! echo "$V6OUT" | grep -q "ALL TESTS PASSED"; then
    echo "V6 FLAGS RUN DID NOT COMPLETE"
    exit 1
fi
echo "v6 contract: detail flags are never treated as URLs"

echo "== EPG library: guide parsing and time math (tests/test_epg.brs, build 00019)"
# The Live TV guide's parsing/time math is pure library code
# (lib/Epg.brs); its fixture follows the APK-proven wire
# contract exactly (apk/V6_FLOWS_2.md S5.3 - field tables from
# the dex; an authenticated live capture is impossible from
# the build VM, and the fixture says so in the test header).
cp channel/components/lib/*.brs tests/
EPGOUT=$(npx -y brs tests/test_epg.brs tests/Config.brs tests/ApiUrls.brs tests/Parser.brs tests/Epg.brs 2>/dev/null | grep -v "^npm" || true)
rm -f tests/Config.brs tests/ApiUrls.brs tests/Parser.brs tests/Session.brs tests/TmdbFallback.brs tests/Lists.brs tests/Epg.brs tests/PlayerPanel.brs tests/TextFit.brs tests/SeasonHover.brs
echo "$EPGOUT"
if echo "$EPGOUT" | grep -q "^FAIL:"; then
    echo "EPG LIBRARY TESTS FAILED"
    exit 1
fi
if ! echo "$EPGOUT" | grep -q "ALL TESTS PASSED"; then
    echo "EPG LIBRARY RUN DID NOT COMPLETE"
    exit 1
fi
echo "epg: guide parsing and time math verified"

echo "== structural: quoted camelCase keys in AA literals (V7 detail/0 guard)"
# Root cause of the build-00012 hardware failure: on device,
# an UNQUOTED camelCase key in an AA literal is stored
# lowercase, FormatJson emits it lowercase, and the receiver's
# case-sensitive ParseJson reads (GetInt(params,"videoId")
# etc.) all miss - every click converged on movie/detail/0.
# The host brs interpreter preserves case, so no library test
# can see this; pin the SOURCE shape instead. Any audited key
# appearing as an unquoted AA-literal key in a screen file
# fails the run. (Verified against a synthetic old-style
# snippet: the pattern fires on it and passes on this tree.)
CAMEL_FAIL=0
for key in videoId isSeries isLive liveUrl tagTitle titleId titleType episodeId streamId playStart seriesCode nextSeason nextEpisode prevSeason prevEpisode TrackName Language Description tagValue; do
    if grep -qE "(^|[[:space:]{,])${key}[[:space:]]*:" channel/components/*.brs channel/components/lib/*.brs; then
        echo "STRUCTURAL FAIL: unquoted AA literal key '$key':"
        grep -nE "(^|[[:space:]{,])${key}[[:space:]]*:" channel/components/*.brs channel/components/lib/*.brs
        CAMEL_FAIL=1
    fi
done
if [ "$CAMEL_FAIL" -ne 0 ]; then
    echo "CAMELCASE KEY GUARD FAILED"
    exit 1
fi
echo "camelcase: all audited AA literal keys are quoted"

echo "== structural: navigation passes params NATIVELY (V8 build-00013 guard)"
# Build 00013 hardware verdict: quoted sender keys + a
# case-insensitive ParseJson at the scene STILL delivered
# videoId<=0 to DetailsScreen.setParams for every title - the
# id dies somewhere inside the FormatJson -> ParseJson round
# trip on device, in a way no host tool reproduces. V8 removes
# the hop: navigate()/playVideo() hand the AA itself through
# callFunc, and receivers read ids via the CI-scan getters.
# These guards fail the run if serialization ever re-enters
# the navigation path, or if the receive-side defenses go away.
NAV_FAIL=0
nav_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - v8nav: $1"
    else
        echo "STRUCTURAL FAIL: v8nav: $1"
        NAV_FAIL=1
    fi
}
if grep -q 'ParseJson(paramJson' channel/components/MainScene.brs; then NAV_PJ=1; else NAV_PJ=0; fi
nav_check "MainScene navigate() does not ParseJson navigation params" $NAV_PJ
if grep -h 'callFunc("navigate"' channel/components/*.brs | grep -q 'FormatJson'; then NAV_FN=1; else NAV_FN=0; fi
nav_check "no navigate call site serializes its params" $NAV_FN
if grep -q 'callFunc("playVideo", FormatJson' channel/components/*.brs; then NAV_PV=1; else NAV_PV=0; fi
nav_check "playVideo is never handed a serialized spec" $NAV_PV
grep -q 'node.callFunc("setParams", params)' channel/components/MainScene.brs; nav_check "navigate() passes the params AA to setParams natively" $?
grep -q 'GetIntCI(params, "videoId")' channel/components/DetailsScreen.brs; nav_check "DetailsScreen reads videoId via the CI-scan getter" $?
grep -q 'GetIntCI' channel/components/lib/Parser.brs; nav_check "Parser still provides the CI-scan getters" $?
# Superseded in build 00019: the "(id N)" sender-side id in the
# Opening status was a bisection diagnostic from the dead-id
# era; the hand-off has been hardware-proven since 00015 and
# the owner ordered debug text off user screens. Absence pinned.
if grep -q '(id " +' channel/components/HomeScreen.brs; then NAV_HID=1; else NAV_HID=0; fi
nav_check "HomeScreen Opening status carries no debug id (retired 00019)" $NAV_HID
if grep -q '(id " +' channel/components/GridScreen.brs; then NAV_GID=1; else NAV_GID=0; fi
nav_check "GridScreen Opening status carries no debug id (retired 00019)" $NAV_GID
# Superseded in build 00017: the every-open params dump was
# retired at the owner's request (debug clutter; the hand-off
# has been hardware-proven since 00015). The fail-loud step
# diagnostic is what remains pinned.
# Superseded in build 00019: the "Failed step:" diagnostic that
# replaced the params dump is itself retired with the rest of
# the debug surfaces; the fail-loud USER message is the pinned
# shape now.
grep -q 'This title could not be opened (missing id)' channel/components/DetailsScreen.brs; nav_check "DetailsScreen fail-loud is the user message only (00019: step diagnostic retired)" $?
if grep -q 'Failed step:' channel/components/DetailsScreen.brs; then NAV_FS=1; else NAV_FS=0; fi
nav_check "no Failed-step diagnostic text remains in DetailsScreen" $NAV_FS
if [ "$NAV_FAIL" -ne 0 ]; then
    echo "V8 NATIVE-NAV GUARD FAILED"
    exit 1
fi
echo "v8nav: navigation is serialization-free and receivers read ids case-insensitively"

echo "== structural: boxing-proof scalar dispatch (build 00015 id-bug guard)"
# THE ID BUG (build 00014 hardware): device AAs hold BOXED
# scalars - type() returns "roInt"/"roFloat"/"roString"/
# "roBoolean" - while the host interpreter reports "Integer"
# etc. for plain values. Any scalar type-name dispatch in
# Parser.brs therefore passes every host test and zeroes
# every numeric field on device. This stage fails the run if
# the old dispatch patterns return, if the boxing-proof
# GetInterface mechanism disappears, or if the one screen-side
# dispatch (PlayerScreen queue build) regresses.
BOX_FAIL=0
box_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - boxing: $1"
    else
        echo "STRUCTURAL FAIL: boxing: $1"
        BOX_FAIL=1
    fi
}
grep -q "GetInterface(" channel/components/lib/Parser.brs; box_check "Parser getters dispatch via GetInterface (boxing-proof)" $?
for pat in 'type(v) = "Integer"' 'type(v) = "Float"' 'type(v) = "Double"' 'type(v) = "String"' 'type(v) = "Boolean"' 'type(e) = "Integer"' 'type(e) = "String"' 't = "Integer"' 't = "Float"' 't = "Double"' 't = "String"' 't = "Boolean"'; do
    if grep -qF "$pat" channel/components/lib/Parser.brs; then
        echo "STRUCTURAL FAIL: boxing: old scalar dispatch pattern present in Parser.brs: $pat"
        BOX_FAIL=1
    fi
done
box_check "no old scalar type-dispatch patterns in Parser.brs" $BOX_FAIL
if grep -qF 'type(u) = "String"' channel/components/PlayerScreen.brs; then BOX_PS=1; else BOX_PS=0; fi
box_check "PlayerScreen queue build uses the boxing-proof string test" $BOX_PS
grep -q "TmdbPickMatch" channel/components/lib/TmdbFallback.brs; box_check "TMDB fallback library present" $?
grep -q "onTmdbSearchResult" channel/components/DetailsScreen.brs; box_check "DetailsScreen wires the TMDB resolver" $?
grep -q "NormalizeQueue" channel/components/PlayerScreen.brs; box_check "PlayerScreen accepts AA queue entries (format/headers)" $?
grep -q "userAgent" channel/components/ApiTask.xml; box_check "ApiTask carries the per-request User-Agent override" $?
if [ "$BOX_FAIL" -ne 0 ]; then
    echo "BOXING GUARD FAILED"
    exit 1
fi
echo "boxing: scalar dispatch is boxing-proof and the fallback is wired"

echo "== structural: build 00016 polish guards still in force (overlap fix)"
# The R-1 screen-hiding fix and the no-debug-screen removal
# from build 00016 remain in force and stay pinned here. The
# Watch Later / New Search focus guards from 00016 are
# SUPERSEDED by build 00017 (the * toggle and the New Search
# button no longer exist; Watch Later became a migrated list
# inside the general Lists store) - the prod17 stage below
# pins the new shapes.
P16_FAIL=0
p16_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - polish16: $1"
    else
        echo "STRUCTURAL FAIL: polish16: $1"
        P16_FAIL=1
    fi
}
grep -q 'prev.node.visible = false' channel/components/MainScene.brs; p16_check "navigate() hides the previous screen (R-1)" $?
grep -q 'prev.node.visible = true' channel/components/MainScene.brs; p16_check "goBack() reveals the previous screen (R-1)" $?
for f in HomeScreen GridScreen AccountScreen LoginScreen; do
    grep -q 'id="screenBg"' channel/components/$f.xml; p16_check "$f has the opaque screenBg rectangle (R-1)" $?
done
if grep -rq 'showDebug\|DebugScreen' channel/components channel/source; then P16_DB=1; else P16_DB=0; fi
p16_check "no showDebug/DebugScreen references remain in channel/" $P16_DB
# SUPERSEDED in build 00023: the D-3 pin asserted the
# "Rated " + score label, which was the bug in the
# owner's photo (a score is not a classification). The
# honest shapes are pinned instead, here and in the
# build23 stage: the score is labelled "Rating", and
# "Rated" appears only with a real cert.
grep -q '"Rating " + f.rating' channel/components/DetailsScreen.brs; p16_check "Details meta labels the score as a rating (D-3, relabelled 00023)" $?
if grep -q '"Rated " + f.rating' channel/components/DetailsScreen.brs; then P16_R=1; else P16_R=0; fi
p16_check "Details meta never labels the score as Rated (00023)" $P16_R
SCRIM_LINE=$(grep -n 'id="lowerScrim"' channel/components/DetailsScreen.xml | cut -d: -f1)
ACTIONS_LINE=$(grep -n 'id="actions"' channel/components/DetailsScreen.xml | cut -d: -f1)
[ "$SCRIM_LINE" -lt "$ACTIONS_LINE" ]; p16_check "Details lowerScrim is declared before the actions group (Eden D-2)" $?
if [ "$P16_FAIL" -ne 0 ]; then
    echo "POLISH-16 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "polish16: surviving build-00016 guards hold"

echo "== structural: production build 00017 (side menu / quick search / My Lists / focus frame)"
# Pins the production order's shapes: no focusable control on
# the poster screens that could steal OK (the 00015/00016
# hardware failure), the scene-owned side menu and * quick
# search, the Lists store + migration, the Add to List button,
# the edge-only focus frame (never an opaque fill), and the
# de-overlapped episode picker geometry.
P17_FAIL=0
p17_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - prod17: $1"
    else
        echo "STRUCTURAL FAIL: prod17: $1"
        P17_FAIL=1
    fi
}
p17_absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}
# Superseded in build 00026: the manifest pin names the
# CURRENT build; it read 00025 in the build-00025 round.
grep -q 'build_version=00028' channel/manifest; p17_check "manifest is build 00028 (00017 shape, current build)" $?
# --- focus can only be content on the poster screens
p17_absent x '<Button' channel/components/HomeScreen.xml; p17_check "HomeScreen.xml has no Button nodes (no top menu)" $?
p17_absent x '<Button' channel/components/GridScreen.xml; p17_check "GridScreen.xml has no Button nodes (New Search button deleted)" $?
p17_absent x 'newSearchBtn' channel/components/GridScreen.brs; p17_check "GridScreen.brs has no newSearchBtn logic" $?
p17_absent x 'sub askQuery' channel/components/GridScreen.brs; p17_check "GridScreen owns no search dialog (scene-owned now)" $?
p17_absent x 'm.onMenu' channel/components/HomeScreen.brs; p17_check "HomeScreen top-menu state is gone" $?
p17_absent x 'catsBtn' channel/components/HomeScreen.brs; p17_check "HomeScreen Categories button is gone" $?
for f in HomeScreen GridScreen AccountScreen; do
    p17_absent x 'key = "options"' channel/components/$f.brs; p17_check "$f does not consume * (it bubbles to quick search)" $?
done
# DetailsScreen is exempt from the blanket ban since polish
# build 00018: it consumes * ONLY in the episode zone (episode
# actions); the polish18 stage pins that exact scoping.
if grep -rq 'WatchLaterToggle\|lib/WatchLater.brs' channel/components; then P17_WL=1; else P17_WL=0; fi
p17_check "no WatchLater toggle or library references remain" $P17_WL
WL_OTHER=$(grep -rl '"watchlater"' channel/components --include='*.brs' | grep -v 'lib/Lists.brs' | wc -l)
[ "$WL_OTHER" -eq 0 ]; p17_check "the old watchlater registry key is read only by the Lists migration" $?
# --- side menu + quick search (scene-owned)
grep -q 'id="sideMenu"' channel/components/MainScene.xml; p17_check "MainScene.xml declares the side menu drawer" $?
grep -q '"home", "search", "lists", "live", "account", "tips"' channel/components/MainScene.brs; p17_check "side menu destinations in order (tips added at the bottom in 00018)" $?
grep -q 'function openSideMenu' channel/components/MainScene.brs; p17_check "MainScene implements openSideMenu" $?
grep -q 'function openQuickSearch' channel/components/MainScene.brs; p17_check "MainScene implements quick search" $?
grep -q 'key = "options"' channel/components/MainScene.brs; p17_check "MainScene handles * as quick search" $?
grep -q 'KeyboardDialog' channel/components/MainScene.brs; p17_check "quick search uses a scene KeyboardDialog" $?
for f in HomeScreen GridScreen DetailsScreen AccountScreen; do
    grep -q 'openSideMenu' channel/components/$f.brs; p17_check "$f opens the side menu from its left edge" $?
done
grep -q 'function runSearch' channel/components/GridScreen.brs; p17_check "GridScreen exposes runSearch for quick search into an open grid" $?
# --- My Lists replaces Categories
p17_absent x 'm.mode = "tags"' channel/components/GridScreen.brs; p17_check "GridScreen tags mode is gone" $?
p17_absent x 'm.mode = "taglist"' channel/components/GridScreen.brs; p17_check "GridScreen taglist mode is gone" $?
grep -q 'm.mode = "lists"' channel/components/GridScreen.brs; p17_check "GridScreen has the My Lists mode" $?
grep -q '"listitems"' channel/components/GridScreen.brs; p17_check "GridScreen has the list-items mode" $?
grep -q 'sub loadListsView' channel/components/GridScreen.brs; p17_check "GridScreen renders the lists view" $?
grep -q 'sub openNameDialog' channel/components/GridScreen.brs; p17_check "GridScreen names lists via a keyboard dialog" $?
for fn in ListsEntry ListsCleanItems ListsFromJson ListsToJson ListsMigrate ListsResolve ListsFindIndex ListsContains ListsCreate ListsRename ListsDelete ListsAddItem ListsRemoveItem ListsLoad ListsSave ListsDefaultName; do
    grep -qE "^(function|sub) $fn" channel/components/lib/Lists.brs; p17_check "Lists.brs provides $fn" $?
done
grep -q '"lists"' channel/components/lib/Lists.brs; p17_check "Lists store uses the lists registry key" $?
grep -q 'ListsDefaultName()' channel/components/lib/Lists.brs; p17_check "migration names the default list via ListsDefaultName" $?
grep -q 'lib/Lists.brs' channel/components/GridScreen.xml; p17_check "GridScreen.xml loads Lists.brs" $?
grep -q 'lib/Lists.brs' channel/components/DetailsScreen.xml; p17_check "DetailsScreen.xml loads Lists.brs" $?
# --- Add to List on Details
grep -q 'id="listBtn"' channel/components/DetailsScreen.xml; p17_check "Details has the Add to List button" $?
grep -q 'sub onListPressed' channel/components/DetailsScreen.brs; p17_check "Details implements the list picker" $?
grep -q 'sub refreshListButton' channel/components/DetailsScreen.brs; p17_check "Details list button reflects membership state" $?
grep -q 'ListsAddItem' channel/components/DetailsScreen.brs; p17_check "Details picker adds via the Lists store" $?
grep -q 'ListsRemoveEntry' channel/components/DetailsScreen.brs; p17_check "Details picker removes via the Lists store (entry-exact since 00018)" $?
grep -q 'In My List' channel/components/DetailsScreen.brs; p17_check "Details button shows the in-list state label" $?
# --- focus frame is edges only, never an opaque fill
for f in HomeScreen GridScreen; do
    grep -q 'function buildFocusFrame' channel/components/$f.brs; p17_check "$f builds an edge focus frame" $?
    # Superseded in build 00025: tiles shrank to 176x220,
    # so the frame's top edge is the 186-wide strip.
    grep -qF '[0, 0, 186, 5]' channel/components/$f.brs; p17_check "$f frame top edge is a 5px strip (186 wide, 00025 tiles)" $?
    p17_absent x 'frame.width = 224' channel/components/$f.brs; p17_check "$f has no solid 224-wide focus rectangle" $?
    p17_absent x 'frame.height = 280' channel/components/$f.brs; p17_check "$f has no solid 280-tall focus rectangle" $?
done
# --- episode picker geometry (no overlap, trimmed fields)
grep 'id="seasonHead"' channel/components/DetailsScreen.xml | grep -q 'translation="\[48,372\]"'; p17_check "season head sits below the actions row (y372)" $?
grep 'id="episodeHead"' channel/components/DetailsScreen.xml | grep -q 'translation="\[380,372\]"'; p17_check "episode head sits below the actions row (y372)" $?
grep 'id="seasonList"' channel/components/DetailsScreen.xml | grep -q 'height="100"'; p17_check "seasonList height is 100 (two rows, no clip)" $?
grep 'id="episodeList"' channel/components/DetailsScreen.xml | grep -q 'height="100"'; p17_check "episodeList height is 100 (two rows, no clip)" $?
# Superseded in build 00019: the raw strip these two checks
# measured/scoped is deleted entirely; the build19 stage pins
# the absence channel-wide.
p17_absent x 'showRaw' channel/components/DetailsScreen.brs; p17_check "no showRaw remains in DetailsScreen (strip deleted, 00019)" $?
# Superseded in build 00027: the release is now the
# UI Beauty Update; the version line names it exactly.
grep -q 'Public Release V3 — UI Beauty (build 00028)' channel/components/AccountScreen.brs; p17_check "Account shows the release version line (Public Release V3 - UI Beauty, build 00028)" $?
if [ "$P17_FAIL" -ne 0 ]; then
    echo "PROD-17 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "prod17: all production guards hold"

echo "== structural: polish build 00018 (beautify / hero / rail / scroll / episodes / tips / saved login)"
# Pins the second polish round: the hero billboard + settle
# timer, the icon rail and its shipped glyph assets, the *
# search hint, the spacing-rhythm constants, the glow focus
# frame, held-direction acceleration wiring, the episode
# actions scoping of *, episode list entries, Tips and Help,
# and the saved-login surface (toggle, avatar greeting,
# Session store). Screen behaviour cannot execute under the
# host interpreter, so the shapes are pinned here.
P18_FAIL=0
p18_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - polish18: $1"
    else
        echo "STRUCTURAL FAIL: polish18: $1"
        P18_FAIL=1
    fi
}
p18_absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}
# --- hero billboard on Home
for id in heroBackdrop heroTitle heroMeta heroDesc; do
    grep -q "id=\"$id\"" channel/components/HomeScreen.xml; p18_check "Home declares the hero node $id" $?
done
grep -q 'id="heroTimer"' channel/components/HomeScreen.xml; p18_check "Home declares the hero settle timer" $?
grep -q 'duration="0.6"' channel/components/HomeScreen.xml; p18_check "hero settle debounce is 0.6s" $?
grep -q 'sub onHeroSettle' channel/components/HomeScreen.brs; p18_check "Home implements the settle-driven hero update" $?
grep -q 'm.heroTimer.control = "start"' channel/components/HomeScreen.brs; p18_check "focus moves only queue the hero (no per-step repaint)" $?
grep -q 'sub runHeroDetail' channel/components/HomeScreen.brs; p18_check "Home enriches the hero from the detail reply" $?
grep -q 'm.ROWS_VIS = 1' channel/components/HomeScreen.brs; p18_check "one row under the hero (Netflix layout)" $?
grep -q 'id="searchHint"' channel/components/HomeScreen.xml; p18_check "Home shows the * Search hint" $?
grep -q 'text="\* Search"' channel/components/HomeScreen.xml; p18_check "the hint names the * key and Search" $?
# --- spacing rhythm + premium focus frame
# Superseded in build 00025: tiles shrank (176x220), so
# the pitch is 188, headers 30px, and the glow carries the
# deep-red accent's alpha form.
grep -q 'm.PITCH_X = 188' channel/components/HomeScreen.brs; p18_check "Home poster pitch is 188 (12px gutters, 00025 tiles)" $?
grep -q 'm.PITCH_X = 188' channel/components/GridScreen.brs; p18_check "Grid poster pitch matches Home (188)" $?
grep -q 'm.HEADER_H = 30' channel/components/HomeScreen.brs; p18_check "Home row headers get the 30px band (00025)" $?
for f in HomeScreen GridScreen; do
    grep -q '0xC1121F40' channel/components/$f.brs; p18_check "$f focus frame has the soft glow outline (deep red, 00025)" $?
    grep -q 'scaleRotateCenter' channel/components/$f.brs; p18_check "$f focus frame scales about the cell centre" $?
done
# --- held-direction scrolling wiring
# Superseded in build 00021: the 00018 pins grepped the
# gap-inference machine (ScrollSteps / m.scroll.repeats).
# On the owner's hardware that model received no repeat
# events at all; the machine is now press/hold/release +
# Timer (lib/Scroll.brs). The build21 stage below pins the
# new wiring in full; these two pins keep the load check.
for f in HomeScreen GridScreen; do
    grep -q 'lib/Scroll.brs' channel/components/$f.xml; p18_check "$f loads the Scroll library" $?
done
# --- icon rail + drawer finish (scene)
grep -q 'id="iconRail"' channel/components/MainScene.xml; p18_check "MainScene declares the icon rail" $?
grep -q 'sub updateRail' channel/components/MainScene.brs; p18_check "MainScene owns rail visibility" $?
grep -q 'top.name = "login" or top.name = "player"' channel/components/MainScene.brs; p18_check "the rail stays off Login and the Player" $?
for icon in rail_home rail_search rail_lists rail_live rail_account rail_tips; do
    [ -f "channel/images/$icon.png" ]; p18_check "rail glyph asset ships: $icon.png" $?
    grep -q "images/$icon.png" channel/components/MainScene.xml; p18_check "the rail uses $icon.png" $?
done
grep -q 'id="menuBar0"' channel/components/MainScene.xml; p18_check "drawer rows carry the red accent bar" $?
grep -q 'id="menuHi5"' channel/components/MainScene.xml; p18_check "the drawer has a sixth row (Tips and Help)" $?
grep -q 'text="Tips and Help"' channel/components/MainScene.xml; p18_check "the bottom drawer row is Tips and Help" $?
grep -q 'tips: "TipsScreen"' channel/components/MainScene.brs; p18_check "the scene routes tips to TipsScreen" $?
# --- Tips and Help screen
[ -f channel/components/TipsScreen.brs ]; p18_check "TipsScreen exists" $?
grep -q 'Press \* at any time to search' channel/components/lib/HelpPages.brs; p18_check "Tips teaches the * quick search" $?
grep -q 'Press \* on an episode' channel/components/lib/HelpPages.brs; p18_check "Tips teaches the episode * actions (copy in HelpPages since 00027)" $?
grep -q 'Add to List' channel/components/lib/HelpPages.brs; p18_check "Tips explains Add to List / My Lists" $?
grep -q 'turn captions on' channel/components/lib/HelpPages.brs; p18_check "Tips explains subtitles via the player controls (was 'caption (CC)' pre-00027)" $?
# --- episode actions + episode list entries
grep -q 'key = "options" and m.focusZone = "episodes"' channel/components/DetailsScreen.brs; p18_check "Details consumes * only in the episode zone" $?
grep -q 'sub openEpisodeActions' channel/components/DetailsScreen.brs; p18_check "Details implements the episode actions dialog" $?
grep -q 'lib/EpFavs.brs' channel/components/DetailsScreen.xml; p18_check "Details loads the episode-favorites store" $?
grep -q 'Chr(9829)' channel/components/DetailsScreen.brs; p18_check "favorite episodes get the heart marker" $?
grep -q 'function ListsEpisodeEntry' channel/components/lib/Lists.brs; p18_check "Lists builds episode entries" $?
grep -q 'function ListsEntryKey' channel/components/lib/Lists.brs; p18_check "Lists keys entries (episodes cannot collide with titles)" $?
grep -q 'function ListsRemoveEntry' channel/components/lib/Lists.brs; p18_check "Lists removes exact entries" $?
grep -q '"openSeason"' channel/components/GridScreen.brs; p18_check "Grid passes the episode open-target from list entries" $?
grep -q '"openSeason"' channel/components/DetailsScreen.brs; p18_check "Details reads the episode open-target" $?
grep -q 'sub playEpisode' channel/components/DetailsScreen.brs; p18_check "one play chain serves manual picks and list opens" $?
# Superseded in build 00019: 00018 tied strip visibility to the
# real task outcome, but the strip still rendered on a
# successful load on the owner's TV, so the strip itself is
# deleted. These three pins now assert the deletion shapes.
p18_absent x 'id="rawLabel"' channel/components/DetailsScreen.xml; p18_check "DetailsScreen.xml has no raw strip node (deleted, 00019)" $?
p18_absent x 'm.raw' channel/components/DetailsScreen.brs; p18_check "DetailsScreen never touches a raw node (deleted, 00019)" $?
p18_absent x 'function TaskFailed' channel/components/DetailsScreen.brs; p18_check "the strip's outcome helper is deleted with it (00019)" $?
p18_absent x 'RawShowsFailure' channel/components/DetailsScreen.brs; p18_check "the reply-text failure sniffing is retired" $?
# --- saved login + greeting avatar
grep -q 'id="saveBtn"' channel/components/LoginScreen.xml; p18_check "Login has the Save login info row" $?
grep -q 'Save login info?' channel/components/LoginScreen.brs; p18_check "the row is labelled Save login info?" $?
grep -q 'SavedLoginPlan(m.saveLogin' channel/components/LoginScreen.brs; p18_check "Login applies the save decision on success" $?
grep -q 'if saved.auto then attemptSignIn()' channel/components/LoginScreen.brs; p18_check "a saved pair auto signs in on open" $?
grep -q '"credPass"' channel/components/lib/Session.brs; p18_check "Session stores the saved password under its own key" $?
grep -q 'function SavedLoginResolve' channel/components/lib/Session.brs; p18_check "Session resolves the saved pair purely (host-testable)" $?
grep -q 'SessionSuppressAutoLogin' channel/components/AccountScreen.brs; p18_check "explicit sign-out suppresses auto sign-in" $?
[ -f channel/images/avatar_greeting_glass.png ]; p18_check "the liquid-glass greeting avatar ships in the package" $?
grep -q 'pkg:/images/avatar_greeting_glass.png' channel/components/LoginScreen.xml; p18_check "Login shows the greeting avatar in its frosted frame" $?
p18_absent x 'avatar_greeting.jpg' channel/components/LoginScreen.xml; p18_check "the old hard-rectangle avatar is gone from Login" $?
grep -q 'text="Welcome back!"' channel/components/LoginScreen.xml; p18_check "Login greets with Welcome back!" $?
p18_absent x 'media-generation' channel/components/LoginScreen.xml; p18_check "no source-asset filenames leak into the package UI" $?
if [ "$P18_FAIL" -ne 0 ]; then
    echo "POLISH-18 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "polish18: all second-polish guards hold"

echo "== structural: build 00019 (RAW removal / Live TV EPG guide / live search)"
# Pins the 00019 order: no raw/debug reply text on any user
# screen, and the cable-style Live TV guide as its own screen
# (preview pane, contain-fit logos, 30-minute slots, NOW line,
# * channel search) replacing GridScreen's live tile mode.
B19_FAIL=0
b19_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - build19: $1"
    else
        echo "STRUCTURAL FAIL: build19: $1"
        B19_FAIL=1
    fi
}
b19_absent() {
    if grep -q "$2" $3; then return 1; else return 0; fi
}
# --- no raw/debug surfaces anywhere in the channel
b19_absent x 'id="rawLabel"' channel/components/DetailsScreen.xml; b19_check "DetailsScreen.xml has no raw strip node" $?
b19_absent x 'showRaw' channel/components/*.brs; b19_check "no showRaw anywhere in the channel" $?
b19_absent x '"RAW ' channel/components/*.brs channel/components/lib/*.brs; b19_check "no RAW reply text is built anywhere" $?
b19_absent x 'see the raw reply below' channel/components/DetailsScreen.brs; b19_check "Details no longer points viewers at a raw reply" $?
b19_absent x 'raw strip' channel/components/*.brs channel/components/*.xml; b19_check "no raw-strip references remain in screen code" $?
# --- the guide screen exists and is routed
[ -f channel/components/LiveGuideScreen.brs ]; b19_check "LiveGuideScreen.brs exists" $?
[ -f channel/components/LiveGuideScreen.xml ]; b19_check "LiveGuideScreen.xml exists" $?
grep -q 'live: "LiveGuideScreen"' channel/components/MainScene.brs; b19_check "MainScene routes live to LiveGuideScreen" $?
grep -q 'lib/Epg.brs' channel/components/LiveGuideScreen.xml; b19_check "the guide loads the EPG library" $?
grep -q 'lib/Scroll.brs' channel/components/LiveGuideScreen.xml; b19_check "the guide loads the Scroll library" $?
grep -q 'id="pvIcon"' channel/components/LiveGuideScreen.xml; b19_check "the guide declares the preview channel icon" $?
grep -A2 'id="pvIcon"' channel/components/LiveGuideScreen.xml | grep -q 'loadDisplayMode="scaleToFit"'; b19_check "channel logos are contain-fit, never cropped" $?
grep -q 'sub positionNowLine' channel/components/LiveGuideScreen.brs; b19_check "the guide draws and positions the NOW line" $?
grep -q 'id="clockTimer"' channel/components/LiveGuideScreen.xml; b19_check "the guide declares its 60s clock timer" $?
grep -q 'm.SLOT_MIN = 30' channel/components/LiveGuideScreen.brs; b19_check "guide slots are 30 minutes" $?
grep -q 'm.SLOT_W = 162' channel/components/LiveGuideScreen.brs; b19_check "guide slot width is 162 (3h window)" $?
grep -q 'm.WIN_MIN = 180' channel/components/LiveGuideScreen.brs; b19_check "guide window spans 3 hours" $?
grep -q 'm.ROWS_VIS = 6' channel/components/LiveGuideScreen.brs; b19_check "guide renders 6 channel rows" $?
grep -q 'EpgParseChannels(data)' channel/components/LiveGuideScreen.brs; b19_check "the guide parses the EPG payload via the library" $?
grep -q 'ApiEpgTags(m.token)' channel/components/LiveGuideScreen.brs; b19_check "the guide keeps the tags-first flow" $?
grep -q 'ApiEpg(m.token' channel/components/LiveGuideScreen.brs; b19_check "the guide fetches the tag EPG via the existing builder" $?
grep -q 'EpgWindowStart' channel/components/LiveGuideScreen.brs; b19_check "the guide window starts on the half hour" $?
# --- searchable live TV (* scoped to this screen, documented)
grep -q 'dlg.title = "Search Channels"' channel/components/LiveGuideScreen.brs; b19_check "live search opens the Search Channels dialog" $?
grep -q 'EpgFilterChannels(m.channels' channel/components/LiveGuideScreen.brs; b19_check "live search filters channels and program titles" $?
grep -q 'if key = "options"' channel/components/LiveGuideScreen.brs; b19_check "the guide consumes * itself (scoped exception; search in 00019, program info since 00020)" $?
# --- GridScreen's live mode is gone
b19_absent x 'loadLive' channel/components/GridScreen.brs; b19_check "GridScreen has no live loader left" $?
b19_absent x 'liveStage' channel/components/GridScreen.brs; b19_check "GridScreen has no live stage state left" $?
b19_absent x 'ApiEpg' channel/components/GridScreen.brs; b19_check "GridScreen no longer calls the EPG endpoints" $?
b19_absent x 'm.mode = "live"' channel/components/GridScreen.brs; b19_check "GridScreen live mode is deleted" $?
# --- Tips teach the guide
grep -q 'like cable TV' channel/components/lib/HelpPages.brs; b19_check "Tips describes the cable-style guide" $?
grep -q 'for Categories and Search' channel/components/lib/HelpPages.brs; b19_check "Tips documents the guide's Categories and Search row (live-search scope line dropped in the 00027 plain-copy rewrite)" $?
if [ "$B19_FAIL" -ne 0 ]; then
    echo "BUILD-19 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build19: RAW is gone and the EPG guide shapes hold"

echo "== structural: build 00020 (guide fixes / direct play / player control panel)"
# Pins the 00020 order from the owner's bugtest of 00019:
# the guide opens directly on the USA category (no
# categories stage), categories live in a restyled overlay
# panel reachable only from the header action, OK on an
# airing program plays directly (never via Details), * on a
# program opens the enlarged info overlay, guide times are
# 12-hour, EPG text is entity-decoded at parse, and playback
# has ONE custom control panel (native Video UI disabled)
# with a real subtitle menu.
B20_FAIL=0
b20_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - build20: $1"
    else
        echo "STRUCTURAL FAIL: build20: $1"
        B20_FAIL=1
    fi
}
b20_absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}
# --- default USA, no categories stage
grep -q 'EpgPickDefaultTag(aas)' channel/components/LiveGuideScreen.brs; b20_check "the guide picks its default category via the library (USA)" $?
grep -q 'loadGuide("", "All Channels")' channel/components/LiveGuideScreen.brs; b20_check "no USA tag falls back to the unfiltered guide" $?
b20_absent x 'backToTags' channel/components/LiveGuideScreen.brs; b20_check "the categories stage is gone (no backToTags)" $?
b20_absent x 'showTagsStage' channel/components/LiveGuideScreen.brs; b20_check "no tags stage rendering remains" $?
b20_absent x 'id="tagList"' channel/components/LiveGuideScreen.xml; b20_check "the old full-screen tag list node is gone" $?
# --- categories panel: dedicated action, separated geometry
grep -q 'id="hdrCatBg"' channel/components/LiveGuideScreen.xml; b20_check "the guide header declares the Categories action" $?
grep -q 'id="hdrSearchBg"' channel/components/LiveGuideScreen.xml; b20_check "the guide header declares the Search Channels action" $?
grep -q 'sub openCategories' channel/components/LiveGuideScreen.brs; b20_check "the guide implements openCategories" $?
grep -q 'sub activateHeader' channel/components/LiveGuideScreen.brs; b20_check "header actions activate from the header focus zone" $?
grep -q 'id="catPanel"' channel/components/LiveGuideScreen.xml; b20_check "the categories overlay panel exists" $?
grep 'id="catList"' channel/components/LiveGuideScreen.xml | grep -q 'translation="\[392,190\]"'; b20_check "the categories list starts at y190 (below title 108..144 and hint 150..174 - no overlap; x392 since build 00027 safe-area tightening)" $?
grep 'id="catList"' channel/components/LiveGuideScreen.xml | grep -q 'itemSize="\[496,52\]"'; b20_check "category rows are 52px tall and 496 wide (generous, no crowding; width since build 00027)" $?
grep -q 'm.catOpen then' channel/components/LiveGuideScreen.brs; b20_check "the key handler routes the open panel first (guide inert behind it)" $?
# --- no Details page from the guide; direct play
b20_absent x 'navigate", "details"' channel/components/LiveGuideScreen.brs; b20_check "the guide never navigates to Details" $?
grep -q 'ApiLiveLinks(streamId, m.token)' channel/components/LiveGuideScreen.brs; b20_check "the guide resolves live links itself" $?
grep -q 'scene.callFunc("playVideo", spec)' channel/components/LiveGuideScreen.brs; b20_check "the guide hands the spec straight to the player" $?
grep -q '"titleType": 3' channel/components/LiveGuideScreen.brs; b20_check "the guide's player spec is typed live (no history writes)" $?
grep -q '"liveChannel"' channel/components/LiveGuideScreen.brs; b20_check "the spec carries the channel name for the player panel" $?
grep -q '"liveProgram"' channel/components/LiveGuideScreen.brs; b20_check "the spec carries the current program for the player panel" $?
# --- * is the enlarged program info now
grep -q 'id="infoPanel"' channel/components/LiveGuideScreen.xml; b20_check "the program info overlay exists" $?
grep -q 'sub openProgramInfo' channel/components/LiveGuideScreen.brs; b20_check "the guide implements the enlarged program info" $?
awk '/if key = "options" then/,/return true/' channel/components/LiveGuideScreen.brs | grep -q 'openProgramInfo()'; b20_check "* opens the program info overlay" $?
grep -q 'No description available for this program.' channel/components/LiveGuideScreen.brs; b20_check "the info overlay is honest when a program has no description" $?
# --- 12-hour times + entity decoding (library shapes)
grep -q 'function EpgFormat12' channel/components/lib/Epg.brs; b20_check "the EPG library formats 12-hour times" $?
grep -q 'EpgFormat12(m.winStart' channel/components/LiveGuideScreen.brs; b20_check "guide slot headers render 12-hour" $?
grep -q '"startTxt": EpgFormat12' channel/components/lib/Epg.brs; b20_check "program start/end text renders 12-hour at parse" $?
grep -q 'function EpgDecodeEntities' channel/components/lib/Epg.brs; b20_check "the EPG library decodes HTML entities" $?
grep -q 'EpgDecodeEntities(GetStrCI(prog, "description"))' channel/components/lib/Epg.brs; b20_check "descriptions are entity-decoded at parse" $?
grep -q 'EpgDecodeEntities(GetStrCI(item, "name"))' channel/components/lib/Epg.brs; b20_check "channel names are entity-decoded at parse" $?
# --- player control panel
[ -f channel/components/lib/PlayerPanel.brs ]; b20_check "the PlayerPanel library exists" $?
grep -q 'lib/PlayerPanel.brs' channel/components/PlayerScreen.xml; b20_check "the player loads the PlayerPanel library" $?
grep -q 'enableUI="false"' channel/components/PlayerScreen.xml; b20_check "the native Video UI is disabled (the panel is the one playback UI)" $?
grep -q 'id="panelGroup"' channel/components/PlayerScreen.xml; b20_check "the control panel nodes exist" $?
grep -q 'id="panelTimer"' channel/components/PlayerScreen.xml; b20_check "the panel has its 1s tick (auto-hide + progress)" $?
grep -q 'PlayerPanelExpired' channel/components/PlayerScreen.brs; b20_check "the panel auto-hides on the library timeout" $?
grep -q 'sub activateControl' channel/components/PlayerScreen.brs; b20_check "panel controls activate (play/pause, seek, subtitles)" $?
grep -q 'id="subList"' channel/components/PlayerScreen.xml; b20_check "the subtitle menu list exists" $?
grep -q 'PlayerBuildSubOptions(m.subtitles' channel/components/PlayerScreen.brs; b20_check "subtitle options build from the real track sources" $?
grep -q 'availableSubtitleTracks' channel/components/PlayerScreen.brs; b20_check "embedded tracks from the Video node join the menu" $?
grep -q 'm.video.subtitleTrack = trackName' channel/components/PlayerScreen.brs; b20_check "picking a subtitle applies it to the Video node" $?
grep -q 'No subtitles available for this stream.' channel/components/PlayerScreen.xml; b20_check "the subtitle menu's empty state is honest" $?
grep -q '"subtitlePref"' channel/components/PlayerScreen.brs; b20_check "the subtitle choice persists in the registry" $?
grep -q 'liveProgram' channel/components/PlayerScreen.brs; b20_check "the live panel shows the current program info" $?
# --- Tips teach the new shapes
grep -q 'Pick Live TV in the menu' channel/components/lib/HelpPages.brs; b20_check "Tips says Live TV is picked in the menu (USA-open line dropped in the 00027 plain-copy rewrite)" $?
grep -q 'full summary and times' channel/components/lib/HelpPages.brs; b20_check "Tips teaches * for program info in the guide" $?
grep -q 'open the controls' channel/components/lib/HelpPages.brs; b20_check "Tips teaches the player controls (was 'control panel' pre-00027)" $?
if [ "$B20_FAIL" -ne 0 ]; then
    echo "BUILD-20 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build20: guide fixes and the player panel shapes hold"

echo "== structural: build 00021 (timer-driven held scrolling / player input model / premium counter)"
# Pins the 00021 order from the owner's hardware reports:
# (1) held scrolling is TIMER-DRIVEN on Home/Grid/Guide -
# the 00018/00020 gap-inference model (ScrollSteps) is
# GONE, because her remote delivers no repeat press events
# to a custom handler; (2) the player obeys the PlayerKey
# state machine (OK alone pauses, panel only while paused,
# 20s idle drop); (3) the drawer's Premium counter row
# exists, is fed by lib/Premium.brs, and is not focusable.
B21_FAIL=0
b21_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - build21: $1"
    else
        echo "STRUCTURAL FAIL: build21: $1"
        B21_FAIL=1
    fi
}
b21_absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}
# --- timer-driven held scrolling, all three walls
for f in HomeScreen GridScreen LiveGuideScreen; do
    grep -q 'id="scrollTimer"' channel/components/$f.xml; b21_check "$f declares the glide Timer node" $?
    grep -q 'duration="0.05"' channel/components/$f.xml; b21_check "$f glide Timer ticks at 50 ms (00022 hold-delay model; was 100 ms in 00021)" $?
    grep -q 'ScrollPressStart(m.scroll' channel/components/$f.brs; b21_check "$f starts holds through the press machine" $?
    grep -q 'ScrollPressEnd(m.scroll' channel/components/$f.brs; b21_check "$f stops holds on release through the machine" $?
    grep -q 'ScrollTick(m.scroll, ScrollTimerMs())' channel/components/$f.brs; b21_check "$f steps from Timer ticks through the machine (tick length passed in, 00022)" $?
    grep -q 'sub stopScroll()' channel/components/$f.brs; b21_check "$f has the glide cancel path" $?
    grep -q 'onScrollVisibility' channel/components/$f.brs; b21_check "$f cancels the glide when hidden (no ghost scrolling)" $?
    b21_absent x 'ScrollSteps' channel/components/$f.brs; b21_check "$f no longer uses the dead repeat-event model (ScrollSteps)" $?
    b21_absent x 'scrollGap' channel/components/$f.brs; b21_check "$f no longer measures key gaps" $?
done
grep -q 'function ScrollPressStart' channel/components/lib/Scroll.brs; b21_check "the Scroll library is the press/hold/release machine" $?
grep -q 'function ScrollTick' channel/components/lib/Scroll.brs; b21_check "the Scroll library serves Timer ticks" $?
b21_absent x 'function ScrollSteps' channel/components/lib/Scroll.brs; b21_check "the gap-inference step function is deleted from the library" $?
# --- player input model
grep -q 'function PlayerKey' channel/components/lib/PlayerPanel.brs; b21_check "the PlayerKey state machine exists" $?
grep -q 'return 20000' channel/components/lib/PlayerPanel.brs; b21_check "the panel idle timeout is 20 seconds" $?
grep -q 'PlayerKey(m.panel' channel/components/PlayerScreen.brs; b21_check "the player routes keys through PlayerKey" $?
grep -q 'availableSubtitleTracks' channel/components/PlayerScreen.brs; b21_check "subtitle preference application reads the Video node's embedded tracks (D-1)" $?
grep -q 'm.subPrefDone' channel/components/PlayerScreen.brs; b21_check "the deferred subtitle-pref application is tracked (D-1)" $?
grep -q 'wasSubs' channel/components/PlayerScreen.brs; b21_check "the 20s drop applies to the subtitle menu too, restoring Video focus as it falls (00021)" $?
grep -q 'm.subPicked = true' channel/components/PlayerScreen.brs; b21_check "a hand-picked subtitle is marked final for the title (Eden defect 1, fixed in-build)" $?
grep -q 'ObserveField("itemFocused", "onSubFocused")' channel/components/PlayerScreen.brs; b21_check "subtitle-list browsing refreshes the 20s idle clock (Eden defect 2, fixed in-build)" $?
# --- premium counter
[ -f channel/components/lib/Premium.brs ]; b21_check "the Premium library exists" $?
grep -q 'lib/Premium.brs' channel/components/MainScene.xml; b21_check "the scene loads the Premium library" $?
grep -q 'id="menuPremium"' channel/components/MainScene.xml; b21_check "the drawer declares the Premium counter row" $?
grep -q 'PremiumLabel(m.premiumStatus' channel/components/MainScene.brs; b21_check "the counter paints through the Premium library" $?
grep -q 'ApiAccountInfo(token)' channel/components/MainScene.brs; b21_check "the counter is fed by the accountinfo record" $?
grep -q 'refreshPremium()' channel/components/MainScene.brs; b21_check "the drawer refreshes the counter on open (cached)" $?
b21_absent x '"premium"' channel/components/MainScene.brs; b21_check "the Premium row is NOT a menu target (never focusable)" $?
grep -q 'Premium time left' channel/components/lib/HelpPages.brs; b21_check "Tips explains the Premium counter" $?
grep -q 'pause button only pauses' channel/components/lib/HelpPages.brs; b21_check "Tips teaches the pause-button rule (the pre-00027 'only key that pauses' line was wrong: the pause button pauses too)" $?
# Superseded in build 00026 (was 00022, 00023, 00024, 00025).
grep -q 'build 00028' channel/components/AccountScreen.brs; b21_check "the account screen reports the current build (00028 now)" $?
if [ "$B21_FAIL" -ne 0 ]; then
    echo "BUILD-21 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build21: timer glide, player input model and premium counter shapes hold"

echo "== structural: build 00022 - Public Release V2 (observed-state panel / hold delay / D:H:M premium / credits)"
# Pins the 00022 order from the owner's 00021 bugtest:
# (A) the player panel's visibility reconciles with the
# Video node's OBSERVED state (a pause the node handled
# internally still raises the panel); (B) held scrolling
# has a hold delay inside the machine, so a tap is one
# step by construction, at a calmer even pace; (C) the
# Premium counter reads D:H:M; (D) the release is titled
# Public Release V2 and the @SkyeProbably credit appears
# in EXACTLY two places - the Home footer and beside the
# portrait on the Account page.
B22_FAIL=0
b22_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - build22: $1"
    else
        echo "STRUCTURAL FAIL: build22: $1"
        B22_FAIL=1
    fi
}
b22_absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}
# --- (A) observed-state panel reconciliation
grep -q 'function PlayerPanelReconcile' channel/components/lib/PlayerPanel.brs; b22_check "the library reconciles panel visibility with the observed video state" $?
grep -q 'PlayerPanelReconcile(m.panel, state' channel/components/PlayerScreen.brs; b22_check "onVideoState reconciles the panel on every non-terminal state change" $?
grep -q 'if rec = "show" then' channel/components/PlayerScreen.brs; b22_check "an observed pause shows the panel group" $?
# --- the 00022 remote refinement: D-pad menu-only, FF/RW seek, episodes as panel items
grep -q 'function PlayerPanelControlsFor' channel/components/lib/PlayerPanel.brs; b22_check "the panel control list is episode-aware (state-driven)" $?
grep -q '"nextep"' channel/components/lib/PlayerPanel.brs; b22_check "Next Ep exists as a panel item id" $?
b22_absent x '"prevep"' channel/components/lib/PlayerPanel.brs; b22_check "build 00027 (Skye-ordered): the previous-episode panel item id is REMOVED" $?
# 00023 supersedes the direct flag pokes: the screen
# feeds the neighbours through the library setter so
# the focus re-anchors by control ID (Eden's defect).
grep -q 'PlayerPanelSetEpisodes(m.panel' channel/components/PlayerScreen.brs; b22_check "the screen feeds the episode neighbours into the panel state (via the re-anchoring setter since 00023)" $?
# Superseded in build 00026: the six slots are FLAT now -
# the glass button background (ctrlBg5) is deleted; the
# sixth slot's focus underline is the slot's node.
grep -q 'id="ctrlFocus5"' channel/components/PlayerScreen.xml; b22_check "the panel paints six control slots (episode items fit; flat slots since 00026)" $?
grep -q 'sub jumpEpisode' channel/components/PlayerScreen.brs; b22_check "the episode jump fetch chain exists (panel-triggered only)" $?
if grep -q 'if key = "up" or key = "fastforward" then return "jumpnext"' channel/components/lib/PlayerPanel.brs; then B22_UJ=1; else B22_UJ=0; fi
b22_check "no key combination in the machine jumps episodes directly (00021 shape retired)" $B22_UJ
# --- (B) hold delay + calmer pace
grep -q 'function ScrollHoldDelayMs' channel/components/lib/Scroll.brs; b22_check "the Scroll machine models the hold delay" $?
grep -q 'function ScrollStepMs' channel/components/lib/Scroll.brs; b22_check "the Scroll machine models the glide step interval" $?
grep -q 'return 400' channel/components/lib/Scroll.brs; b22_check "the hold delay is 400 ms" $?
grep -q 'return 150' channel/components/lib/Scroll.brs; b22_check "the glide step interval is 150 ms (~6.7 steps/second)" $?
# --- (C) premium D:H:M
grep -qF '"days": left \ 1440' channel/components/lib/Premium.brs; b22_check "the Premium split carries whole days" $?
grep -q 'parts.days > 0' channel/components/lib/Premium.brs; b22_check "the Premium label renders the day field when a day or more remains" $?
# --- (D) release title + exactly two credits
CREDIT_COUNT=$(grep -rho '@SkyeProbably' channel/components channel/source | wc -l)
[ "$CREDIT_COUNT" -eq 2 ]; b22_check "the @SkyeProbably credit appears exactly twice in the app (found $CREDIT_COUNT)" $?
grep -q '@SkyeProbably' channel/components/HomeScreen.xml; b22_check "credit spot 1: the Home screen footer" $?
grep -q '@SkyeProbably' channel/components/AccountScreen.xml; b22_check "credit spot 2: beside the portrait on the Account page" $?
b22_absent x 'menuCredit' channel/components/MainScene.xml; b22_check "the drawer credit is removed" $?
[ -f channel/images/avatar_account_glass.png ]; b22_check "the liquid-glass account portrait ships in the package" $?
grep -q 'pkg:/images/avatar_account_glass.png' channel/components/AccountScreen.xml; b22_check "the Account page shows the portrait on its right side" $?
grep -q 'Public Release V2' README.md; b22_check "the README carries the Public Release V2 title" $?
if [ "$B22_FAIL" -ne 0 ]; then
    echo "BUILD-22 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build22: observed-state panel, hold delay, D:H:M premium and the two-credit rule hold"

echo "== structural: build 00023 (player focus fix / Netflix panel / scrub / live sync / gradients / Rated)"
# Pins the 00023 order from the owner's 00022 bugtest:
# (A) THE FOCUS FIX - the Video node is never focused;
# the screen keeps focus, the subtitle list is the only
# child focus and it returns focus to the SCREEN;
# (B) the Netflix-shaped panel (baked scrim, seek bar
# row, glyph row, centre flash) and the scrub machine;
# (C) live time sync (guide passes EPG boundaries + the
# archive flag; the library owns the progress math);
# (D) baked gradient PNGs replace every stepped-rect
# fake; (E) "Rated" is a real classification or absent.
B23_FAIL=0
b23_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - build23: $1"
    else
        echo "STRUCTURAL FAIL: build23: $1"
        B23_FAIL=1
    fi
}
b23_absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}
# --- (A) the focus hand-off
b23_absent x 'm.video.SetFocus' channel/components/PlayerScreen.brs; b23_check "the Video node is NEVER given focus (the 00022 panel-selection root cause)" $?
grep -q 'm.top.SetFocus(true)' channel/components/PlayerScreen.brs; b23_check "focus returns to the SCREEN (subtitle close / menu timeout)" $?
grep -q 'm.subList.SetFocus(true)' channel/components/PlayerScreen.brs; b23_check "the subtitle list is the one sanctioned child focus" $?
grep -q 'lib/Scroll.brs' channel/components/PlayerScreen.xml; b23_check "the player loads the Scroll machine (scrub glide)" $?
grep -q 'lib/Epg.brs' channel/components/PlayerScreen.xml; b23_check "the player loads the Epg library (live time sync frame)" $?
grep -q 'id="scrubTimer"' channel/components/PlayerScreen.xml; b23_check "the player declares the scrub glide Timer" $?
grep -q 'id="flashTimer"' channel/components/PlayerScreen.xml; b23_check "the player declares the centre-flash Timer" $?
# --- (B) panel shape + scrub
grep -q 'sub PlayerPanelScrubBegin' channel/components/lib/PlayerPanel.brs; b23_check "the library owns the scrub state (begin)" $?
grep -q 'function PlayerPanelScrubStep' channel/components/lib/PlayerPanel.brs; b23_check "the library owns the scrub step/clamp" $?
grep -q '"scrubcommit"' channel/components/lib/PlayerPanel.brs; b23_check "the machine commits a scrub only on OK" $?
grep -q '"scrubcancel"' channel/components/lib/PlayerPanel.brs; b23_check "the machine cancels a scrub on Back" $?
grep -q 'm.video.seek = GetIntCI(m.panel, "scrubSec")' channel/components/PlayerScreen.brs; b23_check "the screen seeks the node ONLY from the commit path" $?
# Superseded in build 00025: the panel scrim is the GLASS
# edition of the baked gradient (milky rim + sheen).
# Superseded in build 00026: the scrim is GONE entirely -
# the owner ordered the shadow band behind the controls
# removed; the flat player has no panelScrim node at all.
b23_absent x 'id="panelScrim"' channel/components/PlayerScreen.xml; b23_check "the panel has NO scrim node (glass gradient retired, 00026)" $?
grep -q 'id="progThumb"' channel/components/PlayerScreen.xml; b23_check "the seek bar paints a thumb" $?
grep -q 'id="progBuffer"' channel/components/PlayerScreen.xml; b23_check "the seek bar has the buffered layer (painted when the node exposes it)" $?
grep -q 'HasField("bufferedPosition")' channel/components/PlayerScreen.brs; b23_check "the buffered layer is probed, never assumed" $?
grep -q 'id="centreFlash"' channel/components/PlayerScreen.xml; b23_check "the centre play/pause flash exists" $?
grep -q 'function PlayerGlyphFor' channel/components/PlayerScreen.brs; b23_check "control glyphs resolve through one painter helper" $?
# --- focus re-anchoring (Eden's carried defect)
grep -q 'sub PlayerPanelSetEpisodes' channel/components/lib/PlayerPanel.brs; b23_check "episode flags are set through the re-anchoring setter" $?
grep -q 'sub PlayerPanelSetLiveSeekable' channel/components/lib/PlayerPanel.brs; b23_check "live seekability latches through the re-anchoring setter" $?
grep -q 'sub PlayerPanelRefocus' channel/components/lib/PlayerPanel.brs; b23_check "the library re-anchors focus by control ID" $?
# --- (C) live time sync
grep -q 'function PlayerLiveProgress' channel/components/lib/PlayerPanel.brs; b23_check "the library owns live program progress (EPG boundaries)" $?
grep -q 'function PlayerLiveSeekable' channel/components/lib/PlayerPanel.brs; b23_check "the library owns the live seekability rule" $?
grep -q '"liveProgStartMin"' channel/components/LiveGuideScreen.brs; b23_check "the guide passes the program start (EPG minutes) to the player" $?
grep -q '"liveProgEndMin"' channel/components/LiveGuideScreen.brs; b23_check "the guide passes the program end (EPG minutes) to the player" $?
grep -q '"liveArchive"' channel/components/LiveGuideScreen.brs; b23_check "the guide passes the channel archive flag to the player" $?
grep -q '"archive": GetIntCI(item, "tv_archive")' channel/components/lib/Epg.brs; b23_check "the EPG parse carries tv_archive from the channel record" $?
grep -q 'id="liveBadge"' channel/components/PlayerScreen.xml; b23_check "the live panel paints a LIVE badge" $?
# --- (D) baked gradients everywhere a gradient appears
for img in grad_hero.png grad_details_title.png grad_details_lower.png grad_player.png grad_disc.png glyph_play.png glyph_pause.png glyph_rew.png glyph_ff.png glyph_prev.png glyph_next.png glyph_subs.png; do
    [ -f channel/images/$img ]; b23_check "asset ships: $img" $?
done
grep -q 'id="heroGradient"' channel/components/HomeScreen.xml; b23_check "the hero gradient is a baked Poster" $?
b23_absent x '0x0B1020E6' channel/components/HomeScreen.xml; b23_check "the hero's stepped alpha strips are GONE" $?
b23_absent x '0x0B10204D' channel/components/HomeScreen.xml; b23_check "no hero strip alpha survives in any form" $?
grep -q 'Poster id="titleScrim"' channel/components/DetailsScreen.xml; b23_check "the Details title scrim is a baked Poster" $?
grep -q 'Poster id="lowerScrim"' channel/components/DetailsScreen.xml; b23_check "the Details lower scrim is a baked Poster" $?
[ -f assets-src/bake_gradients.py ]; b23_check "the gradient/glyph bake script is in the tree" $?
# --- (E) Rated honesty, both meta builders
grep -q '"Rated " + f.cert' channel/components/DetailsScreen.brs; b23_check "Details shows Rated only from a real cert" $?
grep -q '"Rated " + f.cert' channel/components/HomeScreen.brs; b23_check "the Home hero shows Rated only from a real cert" $?
b23_absent x '"Rated " + f.rating' channel/components/HomeScreen.brs; b23_check "the Home hero never labels the score as Rated" $?
grep -q 'cert: FirstStr(rec' channel/components/lib/Parser.brs; b23_check "DetailFields maps a classification field when one exists" $?
grep -q 'function TmdbCertification' channel/components/lib/TmdbFallback.brs; b23_check "the TMDB path extracts a real certification" $?
# --- polish: the Home status leaves the footer line
grep -q 'id="homeStatus" translation="\[628,664\]"' channel/components/HomeScreen.xml; b23_check "the Home status sits in its own band, off the credit line" $?
if [ "$B23_FAIL" -ne 0 ]; then
    echo "BUILD-23 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build23: focus fix, Netflix panel, scrub, live sync, gradients and Rated shapes hold"

echo "== structural: build 00024 (Final Polish: crossfade / drawer slide / resume bars / copy)"
# Presentation-layer only: build 00023 is PROVEN on the
# owner's TV, so every pin here guards a polish shape
# WITHOUT touching a proven mechanism (the build23 stage
# above still pins those).
B24_FAIL=0
b24_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - build24: $1"
    else
        echo "STRUCTURAL FAIL: build24: $1"
        B24_FAIL=1
    fi
}
b24_absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}
# --- resume progress bars
grep -q 'function ResumeFraction' channel/components/lib/Parser.brs; b24_check "Parser owns ResumeFraction" $?
grep -q '"resumePos"' channel/components/lib/Parser.brs; b24_check "VideoToAA carries resumePos" $?
grep -q 'id="progTrack"' channel/components/PosterCell.xml; b24_check "PosterCell declares the resume track" $?
grep -q 'id="progFill"' channel/components/PosterCell.xml; b24_check "PosterCell declares the resume fill" $?
grep -q 'sub onProgress' channel/components/PosterCell.brs; b24_check "PosterCell paints the resume bar from the progress field" $?
grep -q 'cell.progress = ResumeFraction' channel/components/HomeScreen.brs; b24_check "Home feeds resume fractions to its cells" $?
grep -q 'cell.progress = ResumeFraction' channel/components/GridScreen.brs; b24_check "Grid feeds resume fractions to its cells" $?
# --- hero crossfade
grep -q 'id="heroBackdropB"' channel/components/HomeScreen.xml; b24_check "Home declares the crossfade partner poster" $?
grep -q 'id="heroFadeA"' channel/components/HomeScreen.xml; b24_check "Home declares fade animation A" $?
grep -q 'id="heroFadeB"' channel/components/HomeScreen.xml; b24_check "Home declares fade animation B" $?
grep -q 'sub swapHeroBackdrop' channel/components/HomeScreen.brs; b24_check "Home routes backdrop swaps through swapHeroBackdrop" $?
grep -q 'sub finalizeHeroFade' channel/components/HomeScreen.brs; b24_check "Home can finalize a fade instantly (interruptible)" $?
b24_absent x 'm.heroBackdrop.uri =' channel/components/HomeScreen.brs; b24_check "no direct hero backdrop writes bypass the crossfade" $?
# --- drawer slide
grep -q 'id="menuSlideIn"' channel/components/MainScene.xml; b24_check "Scene declares the drawer slide-in animation" $?
grep -q 'id="menuSlideOut"' channel/components/MainScene.xml; b24_check "Scene declares the drawer slide-out animation" $?
grep -q 'id="menuHideTimer"' channel/components/MainScene.xml; b24_check "Scene declares the drawer hide timer" $?
grep -q 'sub onMenuHideTimer' channel/components/MainScene.brs; b24_check "Scene hides the drawer only after the slide lands" $?
grep -q 'if m.menuOpen then return' channel/components/MainScene.brs; b24_check "the hide timer re-checks the logical open state" $?
# --- micro-copy sweep
b24_absent x 'Opening failed' channel/components/HomeScreen.brs; b24_check "Home no longer says 'Opening failed'" $?
grep -q 'Could not open that title' channel/components/HomeScreen.brs; b24_check "Home uses the Could-not copy pattern" $?
b24_absent x 'Nothing found.' channel/components/GridScreen.brs; b24_check "Grid no longer mislabels results/parse states 'Nothing found.'" $?
grep -q 'Nothing matched that search' channel/components/GridScreen.brs; b24_check "Grid search has a friendly empty state with a next action" $?
b24_absent x 'Viu stream failed' channel/components/PlayerScreen.brs; b24_check "Player fallback copy uses the Could-not pattern" $?
# --- research-desk cheap adds
grep -q 'signalBeacon("AppLaunchComplete")' channel/components/MainScene.brs; b24_check "Scene fires the AppLaunchComplete performance beacon" $?
grep -q 'sub hideDrawerNow' channel/components/MainScene.brs; b24_check "hard-hide paths share hideDrawerNow (Eden hygiene)" $?
# --- release naming (Polished Beta Prerelease)
# Superseded in build 00026: the release is Modern
# Player now; the Subtitles & Glass line is history.
grep -q 'UI Beauty (build 00028)' channel/components/AccountScreen.brs; b24_check "Account version line names UI Beauty (00028)" $?
if [ "$B24_FAIL" -ne 0 ]; then
    echo "BUILD-24 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build24: crossfade, drawer slide, resume bars and copy shapes hold"

echo "== structural: build 00025 (Subtitles Rebuilt / Deep Red / Small Rows + Peek / Trailer Previews / Glass Player)"
# Build 00025's five items, pinned by shape: the subtitle
# engine (language mapping, caption-mode enforcement,
# focus-order fix + watchdog), the deep-red accent sweep,
# the smaller-row geometry with the clipped peek, the
# trailer preview lifecycle, and the baked glass player.
B25_FAIL=0
b25_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - build25: $1"
    else
        echo "STRUCTURAL FAIL: build25: $1"
        B25_FAIL=1
    fi
}
b25_absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}
# --- deep red: token owned once, old value nowhere
grep -q 'function AccentRed' channel/components/lib/Config.brs; b25_check "Config owns the accent token" $?
grep -q '#C1121F' channel/components/lib/Config.brs; b25_check "the accent is deep crimson #C1121F" $?
if grep -rq 'FF3131' channel/components channel/source; then B25_OLD=1; else B25_OLD=0; fi
b25_check "no trace of the old bright-red accent remains in channel source" $B25_OLD
for f in HomeScreen GridScreen PlayerScreen LiveGuideScreen; do
    grep -q 'AccentRedARGB()' channel/components/$f.brs; b25_check "$f takes the accent from the token" $?
done
grep -q '#C1121F' channel/components/MainScene.xml; b25_check "the drawer/logo literals carry the deep red" $?
grep -q '0xC1121FFF' channel/components/PosterCell.xml; b25_check "the resume fill carries the deep red" $?
grep -q '0xC1121FFF' channel/components/PlayerScreen.xml; b25_check "the player progress fill carries the deep red" $?
# --- subtitles rebuilt
grep -q 'function Iso6391ToRoku' channel/components/lib/Parser.brs; b25_check "Parser maps ISO 639-1 to Roku's 639-2/B codes" $?
grep -q 'Iso6391ToRoku(GetStrCI' channel/components/lib/Parser.brs; b25_check "ExtractSubtitles routes iso_lang through the mapper" $?
grep -q 'sub subEnforce' channel/components/PlayerScreen.brs; b25_check "the player has the subtitle enforcement engine" $?
grep -q 'globalCaptionMode' channel/components/PlayerScreen.brs; b25_check "the engine drives the global caption mode with the track" $?
grep -q 'ObserveField("availableSubtitleTracks"' channel/components/PlayerScreen.brs; b25_check "the engine re-asserts when the node's track list settles" $?
grep -q 'stored = "off"' channel/components/PlayerScreen.brs; b25_check "an explicit Off persists as the off sentinel (distinct from never-chosen)" $?
grep -q 'sub releaseSubFocus' channel/components/PlayerScreen.brs; b25_check "the player has the focus-release helper" $?
CSM_REL=$(awk '/^sub closeSubMenu/,/^end sub/' channel/components/PlayerScreen.brs | grep -n 'releaseSubFocus()' | head -1 | cut -d: -f1)
CSM_HIDE=$(awk '/^sub closeSubMenu/,/^end sub/' channel/components/PlayerScreen.brs | grep -n 'm.subPanel.visible = false' | head -1 | cut -d: -f1)
[ -n "$CSM_REL" ] && [ -n "$CSM_HIDE" ] && [ "$CSM_REL" -lt "$CSM_HIDE" ]; b25_check "closeSubMenu releases the list focus BEFORE hiding its container (the menu-break fix)" $?
grep -q 'scene.dialog = invalid' channel/components/PlayerScreen.brs; b25_check "the panel tick carries the focus watchdog (dialog-guarded)" $?
# --- smaller rows + peek
grep -q 'm.COLS = 6' channel/components/HomeScreen.brs; b25_check "Home shows six posters across (00025 tiles)" $?
grep -q 'm.ROW_PITCH = 264' channel/components/HomeScreen.brs; b25_check "Home rows pitch at 264 (00025 tiles)" $?
grep -q 'm.PITCH_Y = 238' channel/components/GridScreen.brs; b25_check "Grid rows pitch at 238 (00025 tiles)" $?
grep -q 'm.PAGE = 12' channel/components/GridScreen.brs; b25_check "Grid pages hold 12 cells (6x2 at the new size)" $?
grep -q 'width="176" height="220"' channel/components/PosterCell.xml; b25_check "PosterCell poster fills the 176x220 cell (the tile plate was deleted in 00028; footprint unchanged since 00025)" $?
grep -q 'width="176" height="220"' channel/components/TextCell.xml; b25_check "TextCell tile matches PosterCell (176x220)" $?
grep -q 'height="336"' channel/components/HomeScreen.xml; b25_check "the hero grew to 336 tall" $?
grep -q 'translation="\[48,352\]"' channel/components/HomeScreen.xml; b25_check "the rows start under the taller hero (y352)" $?
grep -q 'clippingRect' channel/components/HomeScreen.brs; b25_check "the next row peeks through a clipped group (header + poster tops)" $?
grep -q 'grad_peek.png' channel/components/HomeScreen.xml; b25_check "the peek shadow strip is declared over the rows viewport" $?
# --- trailer previews
grep -q 'function ExtractTrailerUrl' channel/components/lib/Parser.brs; b25_check "Parser extracts the links payload's trailer_url" $?
grep -q 'function TrailerDue' channel/components/lib/Parser.brs; b25_check "Parser owns the pure 5s hover rule" $?
grep -q 'function TrailerPreviewsEnabled' channel/components/lib/Config.brs; b25_check "the feature has a single kill-switch flag" $?
if grep 'id="heroVideo"' channel/components/HomeScreen.xml | grep -q 'enableUI="false"'; then B25_HV=0; else B25_HV=1; fi
b25_check "the hero trailer node exists with its native UI off" $B25_HV
grep -q 'm.trailerVideo.mute = true' channel/components/HomeScreen.brs; b25_check "the preview is muted before play" $?
grep -q 'sub startTrailer' channel/components/HomeScreen.brs; b25_check "Home implements the preview start" $?
grep -q 'sub stopTrailer' channel/components/HomeScreen.brs; b25_check "Home implements the preview stop" $?
b25_absent x 'trailerVideo.SetFocus' channel/components/HomeScreen.brs; b25_check "the trailer node is never focused (it cannot eat keys)" $?
# --- glass player
# Superseded in build 00026: the glass player is RETIRED
# (owner: the scrim/shadow behind the controls "looks
# terrible"). The glass buttons, the glass scrim and the
# glass subtitle panel no longer ship and nothing in the
# player references them; the knob and the home peek
# shadow survive. The build26 stage pins the flat shapes.
for img in knob.png grad_peek.png; do
    [ -f channel/images/$img ]; b25_check "surviving baked asset ships: $img" $?
done
for img in glass_btn.png glass_btn_focus.png glass_btn_disabled.png grad_glass_player.png glass_panel.png; do
    if [ -f channel/images/$img ]; then B25_GONE=1; else B25_GONE=0; fi
    b25_check "retired glass asset no longer ships: $img (00026)" $B25_GONE
done
[ -f assets-src/bake_glass.py ]; b25_check "the glass bake script is in assets-src (knob/peek/recolor since 00026)" $?
if grep -A1 'id="progThumb"' channel/components/PlayerScreen.xml | grep -q 'knob.png'; then B25_KNOB=0; else B25_KNOB=1; fi
b25_check "the seek thumb is the baked round knob" $B25_KNOB
b25_absent x 'pkg:/images/glass_btn' channel/components/PlayerScreen.brs; b25_check "no glass button texture is painted (flat row since 00026)" $?
b25_absent x 'pkg:/images/glass_panel' channel/components/PlayerScreen.xml; b25_check "the subtitle menu no longer sits on the glass panel (sub_card since 00026)" $?
if [ "$B25_FAIL" -ne 0 ]; then
    echo "BUILD-25 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build25: subtitle engine, deep red, small rows + peek, trailers and glass shapes hold"

echo "== structural: build 00026 (Details menu fit / season hover episodes)"
# Pins the 00026 Details order from the owner's 00025 TV
# photo: (1) the action buttons truncated ("Remove from
# Fav..." at minWidth 220, "Resume" cramped at 180) - the
# buttons are now sized from the lib/TextFit.brs constants,
# the XML carries the same values statically, init
# re-applies them at runtime, and the host suite asserts
# every label variant fits; the episode column widens so
# long titles fit. (2) The episode list follows the
# FOCUSED season (itemFocused), served by the SeasonHover
# machine: per-season cache, request token, stale
# completions discarded. Selection/play behaviour is
# unchanged and stays pinned below.
B26_FAIL=0
b26_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - build26: $1"
    else
        echo "STRUCTURAL FAIL: build26: $1"
        B26_FAIL=1
    fi
}
# --- menu fit: XML widths == TextFit constants
grep 'id="playBtn"' channel/components/DetailsScreen.xml | grep -q 'minWidth="220"'; b26_check "play button minWidth is 220 (TextFit DetailsPlayBtnW; was 180 in 00025)" $?
grep 'id="favBtn"' channel/components/DetailsScreen.xml | grep -q 'minWidth="384"'; b26_check "favorite button minWidth is 384 (TextFit DetailsFavBtnW; was 220 in 00025, truncated on TV)" $?
grep 'id="listBtn"' channel/components/DetailsScreen.xml | grep -q 'minWidth="240"'; b26_check "list button minWidth is 240 (TextFit DetailsListBtnW)" $?
grep -q 'return 220' channel/components/lib/TextFit.brs; b26_check "TextFit play width constant is 220" $?
grep -q 'return 384' channel/components/lib/TextFit.brs; b26_check "TextFit favorite width constant is 384" $?
grep -q 'return 240' channel/components/lib/TextFit.brs; b26_check "TextFit list width constant is 240" $?
grep -q 'm.playBtn.minWidth = DetailsPlayBtnW()' channel/components/DetailsScreen.brs; b26_check "Details init sizes the play button from the constant" $?
grep -q 'm.favBtn.minWidth = DetailsFavBtnW()' channel/components/DetailsScreen.brs; b26_check "Details init sizes the favorite button from the constant" $?
grep -q 'm.listBtn.minWidth = DetailsListBtnW()' channel/components/DetailsScreen.brs; b26_check "Details init sizes the list button from the constant" $?
grep -q 'lib/TextFit.brs' channel/components/DetailsScreen.xml; b26_check "DetailsScreen loads the TextFit library" $?
grep 'id="episodeList"' channel/components/DetailsScreen.xml | grep -q 'itemSize="\[820,44\]"'; b26_check "episode rows are 820 wide (was 560 in 00025)" $?
grep 'id="episodeHead"' channel/components/DetailsScreen.xml | grep -q 'width="820"'; b26_check "the episode head matches the widened column (820)" $?
grep 'id="seasonList"' channel/components/DetailsScreen.xml | grep -q 'itemSize="\[300,44\]"'; b26_check "the season column keeps its proven 300 width" $?
# --- season hover: focus drives episodes, cache + token guard
grep -q 'lib/SeasonHover.brs' channel/components/DetailsScreen.xml; b26_check "DetailsScreen loads the SeasonHover library" $?
grep -q 'ObserveField("itemFocused", "onSeasonFocused")' channel/components/DetailsScreen.brs; b26_check "the season list's focused-item changes are observed" $?
grep -q 'sub onSeasonFocused' channel/components/DetailsScreen.brs; b26_check "Details implements the season focus handler" $?
grep -q 'SeasonHoverFocus(m.hover, idx)' channel/components/DetailsScreen.brs; b26_check "focus moves go through the SeasonHover machine (cache + token)" $?
grep -q 'plan.action = "cached"' channel/components/DetailsScreen.brs; b26_check "a cached season paints instantly from the hover handler" $?
grep -q 'sub loadHoverEpisodes' channel/components/DetailsScreen.brs; b26_check "hover loads complete through loadHoverEpisodes" $?
grep -q 'SeasonHoverShouldApply(m.hover, token, seasonIdx)' channel/components/DetailsScreen.brs; b26_check "hover completions are token-guarded before painting (stale responses discarded)" $?
grep -q 'SeasonHoverStore(m.hover, seasonIdx, episodes)' channel/components/DetailsScreen.brs; b26_check "episode loads are banked in the per-season cache" $?
grep -q 'm.hover = SeasonHoverNew()' channel/components/DetailsScreen.brs; b26_check "hover state is (re)created - a fresh seasons reply starts a new cache/token epoch" $?
grep -q 'sub paintEpisodes' channel/components/DetailsScreen.brs; b26_check "selection and hover share the one episode painter" $?
# --- selection behaviour unchanged
awk '/sub onSeasonSelected/,/^end sub/' channel/components/DetailsScreen.brs | grep -q 'showEpisodes(idx)'; b26_check "season selection still loads episodes via showEpisodes" $?
awk '/sub onEpisodeSelected/,/^end sub/' channel/components/DetailsScreen.brs | grep -q 'playEpisode(m.episodeList.itemSelected)'; b26_check "episode selection still plays via the one play chain" $?
if [ "$B26_FAIL" -ne 0 ]; then
    echo "BUILD-26 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build26: Details menu fit and season hover shapes hold"

echo "== structural: build 00026 (flat player redesign: no scrim / thin bar / flat row / subtitle card / label fit)"
# Pins the 00026 order from the owner's 00025 bugtest: the
# transparent shadow/scrim behind the player controls
# "looks terrible" - REMOVE it. The player is flat, Apple
# TV / Netflix style: controls float over the video with
# NO background panel/scrim/pill of any kind (and no
# legibility scrim either - the brief's default), title
# top-left, ONE thin seek bar with a small knob, a flat
# glyph+label control row whose focus is an accent
# underline + glyph grow + white type, and the subtitle
# picker as a small near-solid rounded card. The proven
# mechanics (PlayerKey, the 00025 subtitle engine, the
# focus discipline) are pinned AGAIN here so this stage
# proves the redesign did not touch them.
B26_FAIL=0
b26_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - build26: $1"
    else
        echo "STRUCTURAL FAIL: build26: $1"
        B26_FAIL=1
    fi
}
b26_absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}
# --- no scrim / panel / pill behind the controls
b26_absent x 'id="panelScrim"' channel/components/PlayerScreen.xml; b26_check "no scrim node exists in the player" $?
b26_absent x 'pkg:/images/grad_glass_player' channel/components/PlayerScreen.xml; b26_check "the glass scrim texture is not referenced" $?
b26_absent x 'pkg:/images/grad_player' channel/components/PlayerScreen.xml; b26_check "the 00023 gradient scrim texture is not referenced either" $?
b26_absent x 'id="ctrlBg' channel/components/PlayerScreen.xml; b26_check "no button background nodes exist (no glass pills)" $?
b26_absent x 'ctrlBg' channel/components/PlayerScreen.brs; b26_check "the painter never touches a button background" $?
b26_absent x 'pkg:/images/glass_' channel/components/PlayerScreen.brs; b26_check "the painter loads no glass texture" $?
b26_absent x 'pkg:/images/glass_' channel/components/PlayerScreen.xml; b26_check "the player XML loads no glass texture" $?
# --- title clean at the top-left, LIVE badge beside it
grep 'id="panelTitle"' channel/components/PlayerScreen.xml | grep -q 'translation="\[72,40\]"'; b26_check "the title sits at the top-left (72,40)" $?
grep -q 'badgeW + 14, 40\]' channel/components/PlayerScreen.brs; b26_check "the live title shifts right of the badge on the same top line" $?
grep 'id="liveBadge"' channel/components/PlayerScreen.xml | grep -q 'translation="\[72,45\]"'; b26_check "the LIVE badge sits on the top line in the new style" $?
grep 'id="panelInfo"' channel/components/PlayerScreen.xml | grep -q 'translation="\[72,82\]"'; b26_check "the info line (program / Season-Episode) sits under the title" $?
# --- ONE thin seek bar, small knob, times under the ends
grep 'id="progTrack"' channel/components/PlayerScreen.xml | grep -q 'width="1136" height="4"'; b26_check "the seek track is ONE thin 1136x4 bar spanning the width" $?
grep 'id="progFill"' channel/components/PlayerScreen.xml | grep -q 'width="0" height="4"'; b26_check "the seek fill is the same thin 4px" $?
grep -A1 'id="progFill"' channel/components/PlayerScreen.xml | grep -q '0xC1121FFF'; b26_check "the seek fill is the accent #C1121F" $?
grep 'id="progThumb"' channel/components/PlayerScreen.xml | grep -q 'width="20" height="20"'; b26_check "the knob is small: 20px when the bar is focused (was 18px in 00026; resized in 00027 round 2)" $?
grep -q 'kSize = 22 else kSize = 20' channel/components/PlayerScreen.brs; b26_check "the knob grows only to 22px while scrubbing (20px focused; single centred computation since 00027 round 2)" $?
# Superseded in build 00027 round 2 (Skye-ordered): the
# 3px barFocus underline sat 8px under the 4px bar and
# the pair read on her TV as a doubled red line - the
# node is DELETED and the knob alone is the focus cue
# (pinned in full by tests/struct27_player2.sh).
b26_absent x 'id="barFocus"' channel/components/PlayerScreen.xml; b26_check "seek focus is the knob alone (barFocus underline deleted in 00027 round 2)" $?
grep 'id="panelTime"' channel/components/PlayerScreen.xml | grep -q 'translation="\[72,600\]"'; b26_check "elapsed time sits under the bar's left end" $?
grep 'id="panelTimeR"' channel/components/PlayerScreen.xml | grep -q 'translation="\[888,600\]"'; b26_check "remaining time sits under the bar's right end" $?
# --- flat control row: glyph + label + focus underline
grep -q 'id="ctrlFocus0"' channel/components/PlayerScreen.xml; b26_check "control slots carry a focus underline node" $?
grep 'id="ctrlFocus0"' channel/components/PlayerScreen.xml | grep -q 'width="32" height="3"'; b26_check "the focus underline is a 32x3 accent mark" $?
grep -q 'm.ctrlFocus\[i\].visible = focused' channel/components/PlayerScreen.brs; b26_check "the underline shows only on the focused control" $?
grep -q 'm.ctrlFocus\[i\].color = AccentRedARGB()' channel/components/PlayerScreen.brs; b26_check "the focused underline takes the accent token" $?
grep -q 'm.ctrlGlyph\[i\].width = 44' channel/components/PlayerScreen.brs; b26_check "the focused glyph grows one step (40 -> 44) as a focus cue" $?
grep 'id="ctrlGlyph0"' channel/components/PlayerScreen.xml | grep -q 'width="40" height="40"'; b26_check "control glyphs are a flat 40px" $?
grep 'id="ctrlTxt0"' channel/components/PlayerScreen.xml | grep -q 'translation="\[72,672\]"'; b26_check "control labels sit under their glyphs in the flat row" $?
# --- subtitle picker: small clean card, Apple TV style
[ -f channel/images/sub_card.png ]; b26_check "the subtitle card asset ships: sub_card.png" $?
[ -f assets-src/bake_sub_card.py ]; b26_check "the subtitle card bake script is in assets-src" $?
grep 'id="subCard"' channel/components/PlayerScreen.xml | grep -q 'width="320" height="408"'; b26_check "the subtitle card is compact: 320x408 (was 352x480 glass)" $?
grep 'id="subCard"' channel/components/PlayerScreen.xml | grep -q 'sub_card.png'; b26_check "the subtitle menu sits on the baked clean card" $?
grep -A1 'id="subList"' channel/components/PlayerScreen.xml | grep -q 'itemSize="\[272,40\]"'; b26_check "subtitle rows are 272x40 inside the card" $?
# --- label fit audit (no ellipsis on controls / menu)
# Control labels: the slot is 140 wide at SmallSystemFont.
# The longest label the library can emit is measured from
# the source, not assumed: at that face even a pessimistic
# 15px per glyph gives 9 * 15 = 135 <= 140, so no control
# label can ellipsize. (Title/info keep ellipsizeMode by
# design - they are data, not controls.)
MAXLBL=$(awk '/function PlayerPanelLabel/,/^end function/' channel/components/lib/PlayerPanel.brs | grep -o '"[^"]*"' | tr -d '"' | awk '{ if (length($0) > m) m = length($0) } END { print m }')
[ -n "$MAXLBL" ] && [ "$MAXLBL" -le 9 ]; b26_check "the longest control label is $MAXLBL glyphs (fits the 140px slot at SmallSystemFont, no truncation)" $?
grep 'id="ctrlTxt0"' channel/components/PlayerScreen.xml | grep -q 'width="140"'; b26_check "control label slots are 140 wide" $?
grep -A1 'id="ctrlTxt0"' channel/components/PlayerScreen.xml | grep -q 'font:SmallSystemFont'; b26_check "control labels render at SmallSystemFont (the audited face)" $?
if grep 'id="ctrlTxt' channel/components/PlayerScreen.xml | grep -q 'ellipsizeMode'; then B26_EL=1; else B26_EL=0; fi
b26_check "control labels carry no ellipsize (they fit, so none is needed)" $B26_EL
# Subtitle entries: rows are 272 wide; the checkmark
# prefix the screen adds is 2 glyphs, and language names
# from the service are display names (fixture: English /
# Espanol). 272px at the list's small face fits ~24
# glyphs - name + prefix fit with room; the empty-state
# and footer labels are fixed strings inside 272 too.
grep 'id="subList"' channel/components/PlayerScreen.xml | grep -q 'width="272"'; b26_check "the subtitle list is 272 wide (names + checkmark fit, no truncation)" $?
grep -q 'label = Chr(10003) + " " + label' channel/components/PlayerScreen.brs; b26_check "the selected subtitle carries the checkmark prefix the fit audit counted" $?
grep 'id="subEmpty"' channel/components/PlayerScreen.xml | grep -q 'width="272"'; b26_check "the subtitle empty state fits the card width (wraps by design)" $?
# --- proven mechanics preserved (re-pinned for 00026)
grep -q 'function PlayerKey' channel/components/lib/PlayerPanel.brs; b26_check "PlayerKey still owns every player key (D-pad never seeks, FF/RW seek)" $?
grep -q 'sub subEnforce' channel/components/PlayerScreen.brs; b26_check "the 00025 subtitle wanted-state engine is intact" $?
grep -q 'ObserveField("availableSubtitleTracks", "onAvailSubTracks")' channel/components/PlayerScreen.brs; b26_check "the availableSubtitleTracks re-assert observer is intact" $?
grep -q 'replay25' tests/test_lib.brs; b26_check "the replay25 menu-break host replay still exists" $?
REL_COUNT=$(grep -c 'releaseSubFocus()' channel/components/PlayerScreen.brs || true)
[ "$REL_COUNT" -ge 4 ]; b26_check "releaseSubFocus still runs in every hide path (found $REL_COUNT call sites + definition)" $?
b26_absent x 'm.video.SetFocus' channel/components/PlayerScreen.brs; b26_check "the Video node is still never given focus (00023 fix intact)" $?
if [ "$B26_FAIL" -ne 0 ]; then
    echo "BUILD-26 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build26: flat player, thin bar, subtitle card, label fit and preserved mechanics hold"

echo "== build 00027 host tests (fit / tips / player rounds 1+2)"
# The 00027 workstreams shipped standalone suites during
# the parallel build; this stage runs them in the suite
# proper, each with exactly the lib copies it needs
# (copied in and removed per run, like the library stage).
B27_FAIL=0
b27_run() {
    echo "$1"
    if echo "$1" | grep -q "^FAIL:"; then B27_FAIL=1; fi
    if ! echo "$1" | grep -q "ALL TESTS PASSED"; then B27_FAIL=1; fi
}
cp channel/components/lib/TextFit.brs channel/components/lib/Premium.brs channel/components/lib/Epg.brs channel/components/lib/Parser.brs tests/
OUT=$(npx -y brs tests/test27_fit.brs tests/TextFit.brs tests/Premium.brs tests/Epg.brs tests/Parser.brs 2>/dev/null | grep -v "^npm" || true)
rm -f tests/TextFit.brs tests/Premium.brs tests/Epg.brs tests/Parser.brs
b27_run "$OUT"
cp channel/components/lib/HelpPages.brs channel/components/lib/TextFit.brs tests/
OUT=$(npx -y brs tests/test27_tips.brs tests/HelpPages.brs tests/TextFit.brs 2>/dev/null | grep -v "^npm" || true)
rm -f tests/HelpPages.brs tests/TextFit.brs
b27_run "$OUT"
cp channel/components/lib/PlayerPanel.brs channel/components/lib/Parser.brs tests/
OUT=$(npx -y brs tests/test27_player.brs tests/PlayerPanel.brs tests/Parser.brs 2>/dev/null | grep -v "^npm" || true)
b27_run "$OUT"
OUT=$(npx -y brs tests/test27_player2.brs tests/PlayerPanel.brs tests/Parser.brs 2>/dev/null | grep -v "^npm" || true)
rm -f tests/PlayerPanel.brs tests/Parser.brs
b27_run "$OUT"
if [ "$B27_FAIL" -ne 0 ]; then
    echo "BUILD-27 HOST TESTS FAILED"
    exit 1
fi
echo "build27: host tests pass"

echo "== structural: build 00027 (UI Beauty Update pins)"
for s in fit cards tips player player2; do
    if ! sh "tests/struct27_$s.sh"; then
        echo "BUILD-27 STRUCTURAL CHECK FAILED ($s)"
        exit 1
    fi
done
echo "build27: structural pins hold"

echo "== structural: build 00028 (Public Release V3 - poster cells are pure poster)"
# Pins the 00028 order (Skye's final touch on the UI
# Beauty line): poster cells lose the under-poster title
# AND the gray backing plate - the poster artwork is the
# whole cell. The title's sanctioned homes are unchanged:
# the Home hero (title + rating) and the Details page.
# The resume bar survives, riding the cell's bottom edge.
B28_FAIL=0
b28_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - build28: $1"
    else
        echo "STRUCTURAL FAIL: build28: $1"
        B28_FAIL=1
    fi
}
b28_absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}
# --- the cell carries no text and no backing
b28_absent x 'id="tile"' channel/components/PosterCell.xml; b28_check "PosterCell has no backing tile node" $?
b28_absent x 'color="0x16203AFF"' channel/components/PosterCell.xml; b28_check "PosterCell paints no gray backing plate colour" $?
b28_absent x '<Label' channel/components/PosterCell.xml; b28_check "PosterCell declares no Label at all (no under-poster title)" $?
b28_absent x 'id="cellTitle"' channel/components/PosterCell.xml; b28_check "the cellTitle label is deleted" $?
b28_absent x 'titleText' channel/components/PosterCell.xml; b28_check "PosterCell exposes no titleText field" $?
b28_absent x 'titleText' channel/components/PosterCell.brs; b28_check "PosterCell.brs never touches a title" $?
b28_absent x 'onTitle' channel/components/PosterCell.brs; b28_check "PosterCell.brs has no title handler" $?
b28_absent x 'TextFit' channel/components/PosterCell.xml; b28_check "PosterCell no longer loads TextFit (no title to fit)" $?
b28_absent x 'PosterCellTitleFontPx' channel/components/lib/TextFit.brs; b28_check "the PosterCell title step-down helper is deleted from TextFit" $?
b28_absent x 'PosterCellTitleW' channel/components/lib/TextFit.brs; b28_check "the PosterCell title width helper is deleted from TextFit" $?
# --- the poster is the whole cell, whole art, no crop
grep 'id="poster"' channel/components/PosterCell.xml | grep -q 'width="176" height="220"'; b28_check "the poster fills the full 176x220 cell (footprint unchanged)" $?
grep -A1 'id="poster"' channel/components/PosterCell.xml | grep -q 'loadDisplayMode="scaleToFit"'; b28_check "the poster still renders scaleToFit (whole art, no crop)" $?
# --- the resume bar survives at the cell's bottom edge
grep 'id="progTrack"' channel/components/PosterCell.xml | grep -q 'translation="\[0,216\]" width="176"'; b28_check "the resume track spans the cell width at its bottom edge (y216)" $?
grep 'id="progFill"' channel/components/PosterCell.xml | grep -q 'translation="\[0,216\]" width="2"'; b28_check "the resume fill starts at the cell's bottom-left (y216)" $?
grep -q 'Int(176 \* f)' channel/components/PosterCell.brs; b28_check "onProgress measures the fill against the full 176 cell width" $?
# --- screens no longer feed titles to poster cells
b28_absent x 'titleText' channel/components/HomeScreen.brs; b28_check "HomeScreen never sets a cell title (poster cells are text-free)" $?
TT_COUNT=$(grep -c 'cell.titleText' channel/components/GridScreen.brs || true)
[ "$TT_COUNT" -eq 1 ]; b28_check "GridScreen's only titleText write is the TextCell branch (found $TT_COUNT)" $?
awk '/^sub renderGrid/,/^end sub/' channel/components/GridScreen.brs | grep -q 'cell.posterUrl = item.cover'; b28_check "GridScreen's renderGrid still feeds the cover to poster cells" $?
# --- the title's sanctioned homes are intact
grep -q 'id="heroTitle"' channel/components/HomeScreen.xml; b28_check "the Home hero still carries the title (beside the rating in heroMeta)" $?
grep -q 'id="heroMeta"' channel/components/HomeScreen.xml; b28_check "the Home hero meta (rating line) is intact" $?
grep -q 'id="titleLabel"' channel/components/DetailsScreen.xml; b28_check "the Details page still carries the title" $?
# --- wall geometry untouched (frame hugs the same cell)
grep -q 'm.PITCH_X = 188' channel/components/HomeScreen.brs; b28_check "Home pitch is still 188 (no layout shift)" $?
grep -q 'm.ROW_PITCH = 264' channel/components/HomeScreen.brs; b28_check "Home row pitch is still 264" $?
grep -q 'm.PITCH_Y = 238' channel/components/GridScreen.brs; b28_check "Grid row pitch is still 238" $?
grep -qF '[0, 0, 186, 5]' channel/components/HomeScreen.brs; b28_check "Home focus frame still hugs the 176x220 cell (186 top edge)" $?
grep -qF '[0, 0, 186, 5]' channel/components/GridScreen.brs; b28_check "Grid focus frame still hugs the 176x220 cell (186 top edge)" $?
if [ "$B28_FAIL" -ne 0 ]; then
    echo "BUILD-28 STRUCTURAL CHECK FAILED"
    exit 1
fi
echo "build28: poster cells are pure poster; hero and Details remain the title's only homes"

echo "== package currency: viu-channel.zip matches the source tree"
# Added at Eden's direction in the 00017 grade round: the
# tree was finished and graded while the shipped zip was
# still the previous build, and no stage noticed. The
# deliverable is now pinned: the zip must exist, carry the
# tree's build_version, and byte-match channel/ (excluding
# the bsconfig and the out/ staging dir, as packaged).
PKG_FAIL=0
pkg_check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - package: $1"
    else
        echo "STRUCTURAL FAIL: package: $1"
        PKG_FAIL=1
    fi
}
[ -f viu-channel.zip ]; pkg_check "viu-channel.zip exists" $?
if [ -f viu-channel.zip ]; then
    TREE_BV=$(grep '^build_version=' channel/manifest | cut -d= -f2)
    ZIP_BV=$(unzip -p viu-channel.zip manifest 2>/dev/null | grep '^build_version=' | cut -d= -f2)
    [ "$TREE_BV" = "$ZIP_BV" ]; pkg_check "zip manifest build_version matches the tree ($TREE_BV)" $?
    PKG_TMP=$(mktemp -d)
    unzip -q viu-channel.zip -d "$PKG_TMP"
    PKG_DIFF=0
    diff -r --exclude=out --exclude=bsconfig.json channel "$PKG_TMP" >/dev/null 2>&1 || PKG_DIFF=1
    pkg_check "zip contents byte-match channel/ (excluding out/ and bsconfig.json)" $PKG_DIFF
    rm -rf "$PKG_TMP"
fi
if [ "$PKG_FAIL" -ne 0 ]; then
    echo "PACKAGE CURRENCY CHECK FAILED - repackage: cd channel && zip -r ../viu-channel.zip . -x bsconfig.json 'out/*'"
    exit 1
fi
echo "package: zip is current with the source tree"

echo "== done"
