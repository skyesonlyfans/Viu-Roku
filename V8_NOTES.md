# V8 Notes — build 00014

## The hardware verdict on V7

Build 00013 reached the TV and EVERY title — home wall, search,
categories, live — opened to the V7 fail-loud screen: "This title
could not be opened (missing id)." in both the status and
description areas (Skye's photo, 2026-11-27). That single fact
re-draws the map:

- Navigation works on device: the click reaches
  `DetailsScreen.setParams` (the fail-loud paint lives there and
  nowhere else), `MainScene.navigate` runs, and
  `ParseJson(paramJson, "i")` returns an AA (otherwise setParams
  is never called and the screen would sit at "Loading...").
- The id is nevertheless ≤ 0 (and liveUrl empty) at that point,
  for every title, despite quoted sender keys AND a
  case-insensitive receiver parse.

So V7's mechanism — unquoted literal keys stored lowercase,
fixed by quoting + `"i"` — is **disproven as the whole story**.
Whatever zeroes the id on device lives inside (or before) the
FormatJson → ParseJson hop and cannot be reproduced by the host
`brs` interpreter, which is why 179 green V7 checks never saw it.

## Fresh trace of the click path (file:line, re-verified in source)

1. API reply item → `Parser.VideoToAA` (lib/Parser.brs): reads the
   id via `VideoId(v)` — `code` first (the app's only Video id,
   APP_INVENTORY §3), then title_id/id/stream_id. Title/cover read
   through alias lists. Home renders 24 rows / 2,306 titles with
   posters on hardware, so this parse demonstrably runs; the id
   is the one field never displayed on the wall, so its value
   there was never hardware-observed before V8.
2. `ParseHomeRows` → `HomeScreen.m.rowsData` (plain AAs, no
   ContentNodes anywhere in the wall — nothing to drop fields).
3. `HomeScreen.selectFocused` (HomeScreen.brs): indexes
   `m.rowsData[m.focusRow].items[m.focusCol]` — the same indices
   the focus frame renders from, so a wrong-index bug would open
   the wrong title, not a zero id for all titles.
4. Params AA built with quoted keys → **FormatJson** →
   `MainScene.navigate` → **ParseJson(..., "i")** →
   `node.callFunc("setParams", params)`.
5. `DetailsScreen.setParams`: `GetInt(params, "videoId")` —
   exact-case `DoesExist` + index on the parsed AA.

Hop 4/5 is where V7 aimed and hardware says the id still dies.
Contributing device semantics, confirmed against Roku's own docs
(Global utility functions) during the V8 investigation:
**ParseJson returns case-SENSITIVE AAs by default**; the `"i"`
flag exists, but the interaction between a sender AA's stored
key case, FormatJson's enumeration of it, and the parsed AA's
case flavour is exactly the class of behaviour that differs
between firmware and the host interpreter. Rather than bet a
third build on a more precise theory of that hop, V8 removes
the hop.

## What V8 changed

### Navigation and playback: serialization deleted
- `MainScene.navigate(name, params as dynamic)` — params is the
  AA itself, passed via `node.callFunc("setParams", params)`;
  `ParseJson(paramJson...)` is gone from MainScene entirely.
  `playVideo(spec as object)` passes the playback spec natively
  the same way. An AA handed through callFunc on the render
  thread keeps its native values: an Integer id arrives as that
  Integer, under its key, in the AA's own case flavour, which
  the receiver reads case-insensitively (below). There is no
  string form to lose case, typing, or the value itself in.
- All call sites converted: HomeScreen (details + 3 grid modes +
  account), GridScreen (taglist + live + details),
  DetailsScreen.startPlayback (spec), MainScene (init,
  resetTo, showDebug, handleDeepLink). The only FormatJson left
  in components is display-only debug copies (never parsed
  back) and the API POST body builder in lib/ApiUrls.brs, which
  is wire format, not navigation.

### Receive-side reads that do not depend on AA case flavour
- lib/Parser.brs: `LookupCI` — exact key first, then a scan of
  the AA's stored keys compared case-insensitively — with
  `GetIntCI` / `GetStrCI` / `GetBoolCI` (string/float coercion
  matching the exact getters). Non-AA input degrades to
  0/""/false, never a crash.
- `DetailsScreen.setParams` reads videoId/isSeries/isLive/
  liveUrl/title/cover/background/year through the CI getters;
  `GridScreen.setParams` reads mode/tag/tagTitle through them.
- `VideoId` hardened: `code` read via GetIntCI (a case-variant
  wire key can no longer zero it while title/cover still
  render), plus alias fallbacks video_id / movie_id /
  content_id / item_id / video_code for list shapes that name
  the id differently.

### Diagnostics: one photo now bisects the chain
- Sender side: HomeScreen and GridScreen "Opening..." status
  now reads `Opening {title}... (id {videoId})` — the id the
  SENDER read from the focused item, visible on the wall
  before navigation.
- Receiver side: DetailsScreen prints the received params into
  its raw strip on EVERY open — `RAW nav (params received by
  Details): {json}` — and the DebugScreen (*) body leads with
  them. Nav params never carry the session token (ids, titles,
  flags, artwork URLs), so this is safe to show; API debug
  paths still mask the token as before.
- Fail-loud paint upgraded: status keeps "This title could not
  be opened (missing id)."; the description adds the failing
  step ("DetailsScreen.setParams read the navigation params"),
  the exact arrival state of the id (key absent / present as
  "videoid", value type, value), and the received params
  verbatim. Home/Grid DebugScreens also append the params the
  sender sent ("NAV params sent on last open: ...").
- Reading a future photo: sender id real + receiver params
  show id 0/absent → hand-off (now native; would indict
  callFunc itself). Sender id 0 → the parsed home/search data
  itself (the wall's * DebugScreen shows the raw home reply —
  its item keys settle what the server actually sends).

## Live API probe (honest result)

Unauthenticated probes on 2026-11-27 (app User-Agent):
`checkservice/`, `home/`, `movie/detail/2357/` and
`movie/detail/2357` all return the plain-text body `Error 2`
(missing/invalid auth, per API_SPEC) — no contract data is
available without a session token, and no token was used,
stored, or printed for this work. The detail/links contracts
therefore stand on the APK instruction-level traces
(API_SPEC.md, apk/V6_DETAIL_FLOW.md): `movie/detail/{code}/{token}`
→ bare VideoDetail; `movie/links/{code}/{token}` → VideoLinks
with sd_link/hd_link/uhd_link as the only playable URLs. The
web title page Skye cited (viu.to/wm/2357/How-the-Grinch-Stole-
Christmas) confirms the id model from the product side: the
/wm/{id}/ id is the same `code` (2357), series under /wtv/{id}/.

## Tests / guards

- `tests/run_tests.sh`: **bsc 0 errors; 195 checks green**
  (169 library assertions in test_lib.brs, 9 flags-contract,
  8 cycle-3 structural, 9 new v8nav structural; attach-before-RUN
  and camelCase quoted-key stages also pass). That is V7's 179
  plus 16 net new checks (V7's serialization round-trip
  assertions were replaced, not kept).
- New library assertions: native-pass params read at the
  receiver; the lowercased-key worst case (`{"videoid":39617,
  ...}`) read correctly by every CI getter; LookupCI absent-key;
  string and float id coercion; VideoId video_id fallback and
  case-variant `Code`; end-to-end search item → native params →
  `movie/detail/39617`, never /0.
- New structural stage "v8nav": fails the run if
  `ParseJson(paramJson` reappears in MainScene, if any
  `callFunc("navigate"...)` line serializes its params, if
  playVideo is handed a FormatJson, or if the native setParams
  pass / CI receive reads / sender-id status / received-params
  print disappear. The two serialization greps were verified to
  fire on synthetic old-style snippets in /tmp.

## Eden grade / package

Eden graded V8 in two rounds. Round 1: **85/100 FAIL** — she
verified every source claim herself (native pass, CI getters,
diagnostics, suite re-run green, no token leakage) and found
no defect in the fix logic; the build failed on Completeness
because the deliverable zip was still build 00013 and
V8_NOTES.md did not exist yet, plus a minor: DetailsScreen's
display-field reads (title/cover/background/year) still used
exact GetStr. All three were closed in the revision: display
fields now read via GetStrCI, this notes file written, and the
package rebuilt from the 00014 tree and verified (below).
Round 2: **97/100 PASS** (Correctness 29, Completeness 20,
Edge Cases 14, Security 15, Readability 10, Verification 9 —
she re-extracted and re-diffed the package herself, re-ran
the suite, and found no remaining defects; her two withheld
points are for the one honest limit: the native hand-off is
still unproven on Skye's TV).

Package: build 00014, viu-channel.zip (80,898 bytes, 36
entries), md5 **fc163757fced51771be28c039cae1d54**, verified
byte-identical to the channel/ source tree (unzip + `diff -r`
clean; only the documented exclusions bsconfig.json and
channel/out/ are absent, as in every prior build). Manifest
build_version=00014.

Preserved, untouched: the hand-built poster walls, red
#FF3131 focus frames, "Created by @SkyeProbably on Instagram"
menu credit, DebugScreen, and token masking.

## Unproven on hardware

Build 00014 has not been sideloaded yet. Still unproven:

- That the native AA hand-off actually delivers the id on
  Roku OS (the mechanism is chosen to be independent of every
  serialization/case behaviour that failed in 00012/00013, but
  only Skye's TV can confirm it). If it still fails, the new
  diagnostics bisect it in one photo (see above).
- Details open end-to-end: detail/links/seasons replies for a
  real clicked title, Play, resume, episode picking, quality
  chooser, next/previous-episode jumps, subtitle rendering.
- Live TV: tags list, per-tag EPG, empty-tag fallback, live
  playback via live-tv/links.
- Search results → details on device (same native path).
- Deep-link launch into details.
