# V6 QA Report — INTERIM GATE

**URGENT FAIL — §1 Package integrity: the shipped `viu-channel.zip` (build 00009, built 12:16:03 UTC) is BEHIND the source tree. Eden's post-package polish (ApiTask.brs, Parser.brs, DetailsScreen.brs/.xml, PlayerScreen.brs — newest edit 12:19:57 UTC) is NOT in the zip. Eden must repackage before the 2PM freeze or the polish will not ship. Details and exact diffs in §1 below.**

- **Version verified:** build **00009** (zip manifest and `channel/manifest` agree: `build_version=00009`). Eden superseded the checklist's original 00007 target (00007/00008 were packaged then superseded pre-release, per V6_NOTES.md); the checklist has been updated to 00009.
- **Gate type:** interim. Eden is still polishing until 2PM EST, so §1 must be re-run against the frozen, repackaged zip at the freeze. All other sections were verified against the current tree and are expected to carry over unless the remaining polish touches them.
- **Summary:** §1 FAIL (2 items, interim — repackage required) · §2 PASS · §3 PASS · §4 PASS (after the S4 correction below) · §5 FAIL (1 minor docs item) · §6 script present · §7 Project Space update DEFERRED (gated on §1 passing at the freeze).
- **Checklist correction made this pass:** §4's stream-candidate item previously required "the DETAIL record's `uhd`/`hd`/`sd` fields are used as fallback (V6_QUEUE item 1 — the app's own behavior per apk/V5_EVIDENCE.md)". That requirement implemented a RETRACTED feature: per `apk/V6_DETAIL_FLOW.md` (instruction-level trace; both app consumers parse the fields with `Integer.valueOf()` to gate WATCH NOW buttons) the detail `uhd`/`hd`/`sd` fields are "1"/"0" availability **flags**, not URLs; the errata is also recorded in `apk/V5_EVIDENCE.md` (line 202). The corrected requirement — playable URLs ONLY from VideoLinks `sd_link`/`hd_link`/`uhd_link`, flags gate availability — is what §4 now states and what was verified. The §2 fixture bullet's stale "detail-carried `uhd`/`hd`/`sd`" wording was corrected the same way, and quality-order wording now reads the app's precedence **hd → sd → uhd** (channel chain falls through on Video error).

---

## §1 Package integrity — FAIL (interim)

- ☒ **Zip regenerated for this build / newer than last source edit — FAIL.**
  Evidence: `stat` → `viu-channel.zip` 2026-11-26 12:16:03 UTC. `find channel -type f` newest edits: `channel/components/ApiTask.brs` and `channel/components/lib/Parser.brs` at epoch 1795695597 = **12:19:57 UTC**, ~4 minutes AFTER the zip.
- ☒ **Zip diff clean vs source tree — FAIL.** Command: `unzip -q viu-channel.zip -d /tmp/qa_zip && diff -r --exclude=out /tmp/qa_zip channel/`. Exit 1. Exact differing files and hunks:
  - `components/ApiTask.brs` — error-message wording differs (zip: `"Service returned HTTP " + …`; tree: `"The service answered with an error (HTTP " + …`, plus a friendlier network-error branch and timeout message `"The service took too long to answer. Check your connection and try again."` in the tree).
  - `components/DetailsScreen.brs` — strip truncation: zip `if Len(flat) > 200 then flat = Left(flat, 200)`; tree `> 160 … Left(flat, 160)`.
  - `components/DetailsScreen.xml` — raw strip geometry: zip `rawLabel translation="[48,606]" height="56"`, `detailStatus translation="[48,672]" height="30"`; tree `[48,598]` height `86` and `[48,690]` height `26`.
  - `components/PlayerScreen.brs` — tree adds 3 lines the zip lacks (stop the history timer when the stream chain is exhausted).
  - `components/lib/Parser.brs` — tree adds the Boolean-typed envelope-error case (`else if type(e) = "Boolean" and e then code = 1 …`).
  - Only other delta: `Only in channel/: bsconfig.json` — present in source, deliberately excluded from the zip (expected; matches V6_NOTES' packaging method).
  The zip is internally consistent (its own code is the pre-polish 00009); it simply does not contain the latest polish. **Route to Eden: repackage at the freeze, then QA re-runs this diff.**
- ☑ **Manifest in zip reads build_version=00009 — PASS** (`unzip -p viu-channel.zip manifest` → `build_version=00009`; source manifest identical).
- ☑ **No staging/dev artifacts in the zip — PASS.** `unzip -l viu-channel.zip | grep -iE "bsconfig|out/|\.md|~$|tests/"` → none. (The `channel/out/` bsc staging dir exists in the source tree only.)
- ☑ **File list shape — PASS.** 36 entries: `source/`, `components/` (+ `components/lib/`), `images/`, `manifest` — same shape as the V5.1 baseline.
- ☑ **Image sizes — PASS.** `file channel/images/*.png`: icon_focus_hd 336×210, icon_focus_sd 246×140, splash_hd 1280×720, splash_sd 720×480 — all exact Roku sizes.

## §2 Tests — PASS (run by QA, not taken from the builder's report)

Command: `bash tests/run_tests.sh` (run twice; identical result).
- Exit code **0**.
- `bsc: 0 errors`.
- Assertions: **142 `ok` / 0 `FAIL`** across the library suite and the V6 flags contract stage ("ALL TESTS PASSED" in both stages).
- Structural stage: "structural: all tasks attached before RUN" — the V5 root-cause regression guard passes.
- V6 flags contract stage (9 assertions): detail record yields zero stream candidates; flags `"1"`/`"0"` never appear as URLs; merged detail flags do not leak into the chain; links reply yields its 3 candidates, **hd first (app precedence)**.
- Fixture assertions cover: bare detail records (movie + series), full/empty links replies, subtitle extraction from the capitalised `URL` key, bare search array (ids from `code` for movie/series/episode), ListSeason shape, string-typed AND boolean-typed envelope errors.
- Note: the suite runs against the current source **tree** (which is ahead of the zip, per §1). V6_NOTES claims 140 assertions; QA measured 142 — the +2 are the post-package polish assertions. Recount at the freeze after repackaging.

## §3 Standing requirements — PASS

- ☑ **Red, no gold:** `grep -rn "F5C542" channel/ --include="*.brs" --include="*.xml"` (excluding `out/` staging) → no matches. `FF3131` present in MainScene.xml, LoginScreen.xml, HomeScreen.xml + HomeScreen.brs, DetailsScreen.xml, GridScreen.brs, DebugScreen.xml — every listed screen carries the red accent.
- ☑ **Instagram credit:** `components/HomeScreen.xml:31` and `components/AccountScreen.xml:20` both carry `text="Created by @SkyeProbably on Instagram"`.
- ☑ **Token masking:** every shipped debug path string is built with a literal `/***` — `DetailsScreen.brs:132` (`"GET movie/detail/" + id + "/***  HTTP " …`), `:289` (seasons), `:451` (live links), `HomeScreen.brs:108` and `:310` (`"GET home/***"`), `GridScreen.brs:285` (`"GET getMovieSorting/***"`); other grid debug paths (`GridScreen.brs:378`, `:414`) contain no token at all. A targeted grep for token concatenations into label/debug strings found none. DebugScreen renders only these pre-masked stashes.
- ☑ **Password/session:** `components/lib/Session.brs` reads/writes only the registry keys `"token"` and `"email"` in section `"viu"`. `LoginScreen.brs:124`: `m.pass = "" ' password's job is done; drop it immediately` — the password lives only in memory for the login request and is never persisted.

## §4 Functional scope (code-level) — PASS, after the S4 correction

- ☑ **Details keyed off `code`:** `ApiUrls.brs:59/63` build `movie/detail/{id}/{token}` and `movie/links/{id}/{token}` from the id the screens derive from the Video model's `code` (fixture tests assert `videoId` comes from `code` on raw records for movie, series, and episode items).
- ☑ **Links fetched at details open:** `DetailsScreen.brs` `loadLinksAtOpen()` (:226-229) is called from `onDetailResult`; the Play-press path (:442) is the retry/queue behind it. Failure renames Play to "Unavailable" (:237) with the reason in the status line.
- ☑ **Details populates from the reply; no stub final state:** DetailFields is fixture-tested field-for-field (name, description, cover, backdrop, year from `release`, runtime, rating, imdb_vote, flags, continue-watching). A nameless record resolves to `DetailsScreen.brs:173-174`: status AND description both set to "This title is unavailable right now." Refusals surface the server's own envelope message (string-typed and boolean-typed envelope errors are both recognised — suite assertions at log lines 86-87).
- ☑ **Stream candidates (corrected requirement):** `Config.brs` `QualityOrder()` returns `["hd_link", "sd_link", "uhd_link"]` — the app's precedence (apk/V6_PLAYBACK_FLOW.md), trailer never a candidate; `Parser.brs` `PickStreamUrls` accepts only keys ending in `_link` with `trailer_url` explicitly excluded (:299). The detail flags are read ONLY as booleans — `Parser.brs:266-268`: `watchUhd: GetStr(rec, "uhd") = "1"`, `watchHd`, `watchSd` — and gate the Play button's availability. No code path reads a detail `uhd`/`hd`/`sd` value into the stream chain (also pinned by the 9-assertion flags contract stage, §2).
- ☑ **Player chain + failure surfacing:** `PlayerScreen.brs:105-106` advances `urlIdx` on Video error and retries the next candidate; on exhaustion the dialog carries `errorMsg` plus `errorStr` (failure category) and `errorInfo` debug text (:114-122). Empty chain → "No playable URL was provided for this title." with no focus on the content-less Video node. Playback content carries the app User-Agent: `PlayerScreen.brs:66` `content.HttpHeaders = { "User-Agent": ApiUserAgent() }`; PlayStart coerced via `CDbl` (:72).
- ☑ **Subtitles:** `Parser.brs:349` `ExtractSubtitles` reads `GetStr(s, "URL")` first (lowercase `url` only as fallback); tracks built as {TrackName, Language, Description} and assigned via `content.SubtitleTracks = tracks` (`PlayerScreen.brs:86`) — the V5.1 auditor fix has not regressed.
- ☑ **Series:** `Config.brs` `SeriesLinksPath(titleId, season, episode, token)` returns `"series/links/" + titleId + "/" + season + "/" + episode + "/" + token` — the confirmed order. Seasons ListSeason shape tolerated; `DetailsScreen.brs:311/315` consume `serie_overview`/`serie_backdrop`. `onSeasonsResult` now has the debug stash + raw-strip + envelope handling the V5.1-era code lacked (stash pattern verified at `DetailsScreen.brs:289`).
- ☑ **Search end-to-end (code-level):** the KeyboardDialog is created ONLY in `GridScreen.brs` `askQuery()` (:218-219), reached from the New Search button's `buttonSelected` handler (`onNewSearch`, observed at :29); `setParams` contains **zero** KeyboardDialog creations (grep count 0). `ApiUrls.brs:55`: `ReqGet("search/" + UrlEscape(query) + "/" + token)` — percent-encoding kept as the documented wire-parity decision (V6_NOTES: the app appends raw in code but OkHttp canonicalises on the wire; the suite's search-URL assertion pins the encoded form). Results are a bare [Video] array; fixture assertions verify unwrapping, wall items, and click-through params carrying the `code` id.
- ☑ **No V5.1 regressions (code-level):** login/session restore, home wall, account, sign-out, Back/exit code paths are intact; the structural attach guard passes; the full suite is green. Hardware re-confirmation is Skye's §6 test — QA makes no hardware claim.
- ☑ **Live TV:** no live-specific changes this round (shared error-surfacing only, per V6_NOTES) — not worse than V5.1. Out of scope per Skye.

## §5 Documentation — FAIL (1 minor item)

- ☑ **README version line:** `# Viu for Roku — V6 (build 00009)` — PASS. Install steps, remote map, and the diagnostics/troubleshooting section are accurate for the shipped screens.
- ☒ **README body accuracy — FAIL (minor, docs-only).** Two stale statements, quoted exactly:
  1. Features: "every stream candidate the service returns is collected best-first (UHD → HD → SD)" — the shipped `QualityOrder()` is the app's precedence **hd → sd → uhd** (V6 changed this deliberately; the README was not updated).
  2. Build/verify section: "assertion-based library tests (59 checks)" — the suite as run by QA is **142 assertions**.
  Route to Eden: two one-line README edits in the freeze pass.
- ☑ **V6_NOTES.md completeness:** present and thorough — changes vs V5.1 tied to evidence (APK flow maps, auditor findings, research note 002), the flags-correction narrative, test counts, package verification statement, and an explicit "What remains unproven — plainly" section. No claim of hardware success anywhere. One stale number (140 vs QA-measured 142 assertions) — same post-package drift as §1; refresh at the freeze.
- ☑ **V6_QUEUE.md accounting:** item 1 struck in-file with the full correction and reasoning; item 2 recorded as confirmed/no-action; item 3 (highlight-row parity, nice-to-have) remains open in the queue, i.e. carried forward — not silently dropped (V6_NOTES does not mention item 3; noted for completeness).

## §6 Hardware test script — present

The script in V6_RELEASE_CHECKLIST.md §6 stands (movie → episode → search → sanity, with the raw-reply-strip photo instruction). V6_NOTES adds the OK-press outcome table from the selection hardening. Ship both with the delivery message at the freeze.

## §7 Post-verification — DEFERRED

Project Space update to V6 status is **not executed**: its own precondition (checklist §1–5 pass) is not met at this interim gate because §1 fails until Eden repackages. Execute at the final gate after the repackaged zip diffs clean against the frozen tree.

---

## FINAL GATE — build 00011 (executed by QA against the frozen package)

Eden's build run ended without a final report; the coordinator verified
from disk (build 00011 in source manifest and zip, V6_NOTES claiming 154
assertions and a byte-identical zip). QA re-verified every claim
independently. **Verdict: §1 PASS · §2 PASS · §3 PASS · §4 PASS ·
§5 PASS. The interim §1 and §5 FAILs are closed. §7 Project Space
update executed.**

### §1 Package integrity — PASS

- **Zip regenerated for this build:** `viu-channel.zip` mtime
  2026-11-26 12:39:40 UTC — newer than the newest `channel/` source
  edit (`channel/manifest` 12:39:27 UTC; newest component edit
  PlayerScreen.brs 12:36:10 UTC).
- **Zip diff clean vs source tree:** `unzip -q viu-channel.zip -d
  /tmp/qa_final_zip && diff -r --exclude=out /tmp/qa_final_zip
  channel/` → the ONLY delta is `Only in channel/: bsconfig.json` —
  the documented, deliberately non-shipped file. Every shipped file is
  byte-identical to the source tree. (V6_NOTES' byte-identity claim
  confirmed independently.)
- **Manifest in zip:** `unzip -p viu-channel.zip manifest` →
  `build_version=00011`; source manifest agrees.
- **No staging/dev artifacts in the zip:** listing grep for
  bsconfig/out//.md/~/tests/ → 0 matches; 36 files, V5.1 baseline
  shape; image sizes verified at the interim gate and unchanged
  (zip is byte-identical to the tree that passed).

### §2 Tests — PASS (run by QA)

Command: `bash tests/run_tests.sh`. **Exit 0. bsc: 0 errors.
154 `ok` / 0 `FAIL`** — exactly the count V6_NOTES claims for
build 00011 (the interim gate's 140-vs-142 drift is gone).
Structural attach-before-RUN guard green (suite stage), V6 flags
contract stage green ("detail flags are never treated as URLs").

### §3 Standing requirements — PASS (re-checked on the 00011 tree)

- **Red, no gold:** `grep -rn "F5C542" channel/ --include="*.brs"
  --include="*.xml"` (excluding `out/`) → no matches. `FF3131`
  present (7 hits across component XML/.brs).
- **Instagram credit:** `HomeScreen.xml:31` and
  `AccountScreen.xml:20` carry `text="Created by @SkyeProbably on
  Instagram"`.
- **Token masking:** every shipped debug path string is built with
  a literal `/***` — `DetailsScreen.brs:137` (detail), `:307`
  (seasons), `:522` (live links), `HomeScreen.brs:108` and `:310`
  (home), `GridScreen.brs:285` (sorting); the `showRaw` strip lines
  (`DetailsScreen.brs:138`, `:308`) carry no token at all. No
  raw-token concatenation into any label/debug string found.
- **Password/session:** `Session.brs` reads/writes/deletes only the
  registry keys `"token"` and `"email"` (:13-14, :22, :28, :34).
  `LoginScreen.brs:124`: `m.pass = "" ' password's job is done;
  drop it immediately`.

### §4 Conformance fixes — PASS (each read in code, not taken from the notes)

- **History milliseconds, save side:** `PlayerScreen.brs:164-165` —
  the history-save payload builds `cur_time: SecondsToMs(position)`,
  `total_time: SecondsToMs(duration)`. Conversion defined at
  `Parser.brs:382` (`SecondsToMs`); inverse at `Parser.brs:377`
  (`MsToSeconds`).
- **History milliseconds, resume-read side:** every consumption of a
  history `time` value converts ms → s: `DetailsScreen.brs:425`
  (episode resume), `DetailsScreen.brs:453` (`m.resumeTime`, movie
  resume), `PlayerScreen.brs:257` (next/previous-episode jump
  resume). No raw `time` consumption found.
- **HistoryPositionPath shape:** `Config.brs:40-52` —
  `HistoryPositionPath(isSeries, code, episodeNumber, token)`
  returns `"history/" + isSeries + "/" + code + "/" + episodeNumber
  + "/" + token` = `history/{is_series}/{code}/{episode_number}`
  with is_series documented 0 (movie) / 1 (series); the comment
  records the old hardcoded `"2"` segment as replaced. CONFIRMED
  marker cites API_CONFORMANCE S1.13.
- **title_type = is_series 0/1, history POST:**
  `PlayerScreen.brs:158-159` maps the internal enum to
  `isSeriesVal` (0, or 1 iff `titleType = 2`); the payload at
  `:162` sends `title_type: isSeriesVal`.
- **title_type = is_series 0/1, favorite POST:**
  `DetailsScreen.brs:768-774` — `titleType = 0`, set to 1 iff
  `m.isSeries` (live sends 0 with `stream_id` carrying the id);
  payload `{ title_id: m.videoId, title_type: titleType,
  stream_id: 0 }` at `:774`.
- **Non-2xx envelope message in user-facing error text:**
  `ApiTask.brs:81-96` — on a non-2xx completion the retained body is
  parsed, `EnvelopeError(data)` (falling back to the body's
  `message` field) is appended to the user-facing text
  (`"The service answered with an error (HTTP n). <server's
  message>"`), and that combined string is assigned to
  `m.top.errorMessage` — the text handlers show the user, not only
  the debug strip.
- **UrlEscape trimmed toward OkHttp's set:** `ApiUrls.brs:115-136`
  — `encodeSet = " " + Chr(34) + "#%/?<>" + Chr(92) + "^`{}|[]"`
  plus control characters (code < 33 or = 127); all other printable
  characters stay raw, the apostrophe included (no more `%27`);
  non-ASCII encoded as UTF-8 bytes (:122-131). Header comment
  (:108-114) documents the wire-parity reasoning.
- **Config.brs stale ASSUMPTION comment updated:** the
  series-links marker is graduated — `Config.brs:33` now reads
  "CONFIRMED (apk/API_CONFORMANCE.md S1.12)"; the history-path
  marker likewise at `:41` (S1.13). The two remaining "ASSUMPTION"
  strings in the file are not stale: `:4` is the file-header legend
  defining the term, and `:55` is the POST token-in-path assumption
  that V6_NOTES explicitly owns as still live.

### §5 Documentation — PASS (interim FAIL closed)

- The two stale README statements routed at the interim gate are
  fixed: `README.md:24` now reads "(HD → SD → UHD)" (the app's
  precedence, matching `QualityOrder()`), and `README.md:77` now
  reads "(154 checks)" — the count QA measured this gate.
- `V6_NOTES.md` (build 00011) is complete: conformance round,
  polish log, deliberate divergences owned, test count (154 —
  matches QA's run exactly), package verification statement
  (confirmed in §1 above), and the explicit "What remains
  unproven — plainly" section. No claim of hardware success.

### §7 Post-verification — EXECUTED

Sections 1–5 all pass, so the Project Space entry for the Roku
channel was updated to V6 status (build 00011, Eden-built,
QA-verified at this final gate, hardware test pending Skye).

**QA's closing statement:** the package at `viu-channel.zip` is
build 00011, byte-identical to the verified source tree, with the
full suite green and every routed conformance fix present in code.
What remains unproven is exactly what V6_NOTES says: everything
on-device. The §6 hardware test script is the next step, and it is
Skye's.

---

### What QA needs at the 2PM freeze
1. Eden repackages `viu-channel.zip` from the frozen tree (picks up the 5 polished files).
2. Eden fixes the two README lines (§5) and refreshes the assertion count in V6_NOTES (140 → actual).
3. QA re-runs: zip↔tree diff (must be clean except the deliberate `bsconfig.json`/`out/` exclusions), manifest version, test suite recount, then executes the §7 Project Space update.
