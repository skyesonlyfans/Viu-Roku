#!/bin/sh
# Build 00027 structural pins for the Tips and Help
# redesign: the wall-of-text label is gone, the screen is
# a thin renderer over lib/HelpPages.brs, and the library
# is actually loaded by the component. Screen behaviour
# cannot execute under the host interpreter, so these
# grep guards pin the shapes - the same enforcement
# pattern as tests/run_tests.sh. Run from the repo root:
#   sh tests/struct27_tips.sh
FAIL=0
check() {
    if [ "$2" -eq 0 ]; then
        echo "ok - struct27: $1"
    else
        echo "STRUCTURAL FAIL: struct27: $1"
        FAIL=1
    fi
}
absent() {
    if grep -q "$2" "$3"; then return 1; else return 0; fi
}

[ -f channel/components/lib/HelpPages.brs ]; check "the HelpPages library exists" $?
grep -q 'function HelpPages()' channel/components/lib/HelpPages.brs; check "HelpPages() serves the page data" $?
grep -q 'function HelpPagerKey' channel/components/lib/HelpPages.brs; check "HelpPagerKey() is the pager" $?
absent x 'id="tipsBody"' channel/components/TipsScreen.xml; check "TipsScreen.xml has no tipsBody wall label" $?
absent x 'width="1184"' channel/components/TipsScreen.xml; check "TipsScreen.xml has no 1184-wide body label" $?
grep -q 'id="pageHost"' channel/components/TipsScreen.xml; check "TipsScreen.xml declares the pageHost group" $?
grep -q 'id="dotsHost"' channel/components/TipsScreen.xml; check "TipsScreen.xml declares the dotsHost group" $?
grep -q 'lib/HelpPages.brs' channel/components/TipsScreen.xml; check "TipsScreen loads the HelpPages library" $?
grep -q 'HelpPages' channel/components/TipsScreen.brs; check "TipsScreen renders from HelpPages" $?
grep -q 'HelpPagerKey' channel/components/TipsScreen.brs; check "TipsScreen pages through HelpPagerKey" $?

if [ "$FAIL" -ne 0 ]; then
    echo "STRUCT27 CHECK FAILED"
    exit 1
fi
echo "struct27: all Tips redesign shapes hold"
