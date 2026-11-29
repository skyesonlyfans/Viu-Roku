# V6 Release Checklist — Viu for Roku, build 00009 (QA interim gate)

QA/release gate for Eden's V6 package. Every item is verified against the
actual files (source tree, zip contents, docs) — not against the builder's
report. Status key: ☐ unchecked · ☑ pass · ☒ FAIL (with note).
QA stage-2 executed 2026-11-26 ~12:2x EST against build **00009** (Eden
iterated past the original 00007 target; 00009 is the current package in
viu-channel.zip). Eden is still polishing until the 2PM EST freeze, so
this is an INTERIM gate: items that depend on the final frozen tree must
be re-run at the freeze. Full evidence: V6_QA_REPORT.md.

Target of this build (per Skye's hardware report on V5.1/00006): titles load,
but opening a title shows no description, no details, and no playable stream.
V6 must fix Details + playback + Search end-to-end. Live TV is explicitly
out of scope for this round (later fix) — do not fail the build on Live TV.

## 1. Package integrity

- ☒ `viu-channel.zip` exists at project root and was regenerated for this
  build (timestamp newer than the last `channel/` source edit).
  **FAIL (interim):** zip built 12:16:03 UTC; `channel/components/ApiTask.brs`
  and `channel/components/lib/Parser.brs` were edited 12:19:57 UTC (post-package
  polish). Eden must repackage at the freeze.
- ☒ Zip contents diff clean against the source tree: unzip to a scratch dir
  and `diff -r` against `channel/` — no missing files, no extras, no
  byte differences. (Method used for V5/V5.1 verification.)
  **FAIL (interim):** 5 files differ (ApiTask.brs, DetailsScreen.brs,
  DetailsScreen.xml, PlayerScreen.brs, lib/Parser.brs) — post-package polish
  not yet in the zip. Exact diffs quoted in V6_QA_REPORT.md. Only other
  delta: `bsconfig.json` present in source, deliberately excluded from the
  zip (expected).
- ☑ `channel/manifest` inside the zip reads `build_version=00009`
  (checklist target updated from 00007: Eden superseded 00007/00008;
  zip manifest and source manifest agree at 00009).
- ☑ No staging/dev artifacts inside the zip: no `bsconfig.json`, no bsc
  `out/` directory, no test files (`tests/` is NOT shipped), no `.md`
  project docs, no backup/`~` files. (Verified by zip listing grep.)
- ☑ Zip file list matches the V5.1 baseline shape (source/, components/,
  images/, manifest) — 36 entries, same shape as V5.1.
- ☑ Splash/icon images present at Roku sizes: icon_focus_hd 336×210,
  icon_focus_sd 246×140, splash_hd 1280×720, splash_sd 720×480.
  (Verified with `file`: exact dimensions on all four.)

## 2. Tests

- ☑ `tests/run_tests.sh` runs green: BrighterScript validation 0 errors,
  all assertions passing (V5.1 baseline: 61; V6 must be ≥ that, with new
  assertions covering the details/links/search parsing it changes).
  **QA ran it directly: exit 0, bsc 0 errors, 142 ok / 0 FAIL** against the
  current tree. (V6_NOTES says 140 — the tree gained 2 assertions in the
  post-package polish; the count in the notes is stale by the same drift
  as §1.)
- ☑ The structural task-attachment guard still passes (every
  `control = "RUN"` site preceded by an `AppendChild` of the task) — this
  was the V5 root-cause class and must never regress.
  (Suite structural stage: "all tasks attached before RUN".)
- ☑ New/updated fixtures reflect the APK-verified payload shapes
  (bare replies, `code` as the only Video id, detail record's
  `uhd`/`hd`/`sd` as "1"/"0" availability **flags** — never URLs,
  subtitle key `URL` capitalised). (Wording corrected 2026-11-26 per
  apk/V6_DETAIL_FLOW.md + the errata in apk/V5_EVIDENCE.md; fixture-based
  assertions and the V6 flags contract stage all pass.)

## 3. Standing requirements (Skye's, every build)

- ☑ Red accent `#FF3131` present in the UI source (MainScene, Login, Home,
  Details, Grid, Debug) — no leftover gold `#F5C542` anywhere in `channel/`.
  (grep: zero F5C542 in source; FF3131 present in every listed screen's
  XML and/or .brs.)
- ☑ "Created by @SkyeProbably on Instagram" credit present in the menu UI
  (HomeScreen) and Account screen, as in prior builds.
  (HomeScreen.xml:31, AccountScreen.xml:20.)
- ☑ Token masking intact in ALL shipped diagnostics: the Details screen
  raw-reply strip and the `*` DebugScreen render the token as `***` —
  grep the built source for any code path that could print the raw token
  into a label, the debug body, or a log string.
  (All debug path strings are built with a literal `/***` —
  DetailsScreen.brs:132/289/451, HomeScreen.brs:108/310,
  GridScreen.brs:285 — or carry no token at all; no raw-token
  concatenation into any label/debug string found.)
- ☑ Password handling unchanged: password exists only in memory for the
  login request; the registry holds token + email only (Session lib).
  (Session.brs reads/writes only "token" + "email"; LoginScreen.brs:124
  drops the password immediately after the request is built.)

## 4. V6 functional scope (code-level verification)

- ☑ Details: opening a title issues detail + links requests keyed off the
  Video model's `code` field (the only id the APK model carries).
  (ApiUrls movie/detail + movie/links builders take the id the screens
  derive from `code`; fixture tests assert ids come from `code`;
  links are fetched at details open via DetailsScreen `loadLinksAtOpen()`,
  called from `onDetailResult` — the app's flow.)
- ☑ Details screen populates title, description/overview, year, runtime,
  and IMDb fields from the detail reply — no code path that leaves the
  params-painted stub as the final state on a successful reply.
  (DetailFields fixture-tested field-for-field; a nameless record is a
  failure state — "This title is unavailable right now." in both the
  status line and the description area, DetailsScreen.brs:173-174 —
  never a painted stub.)
- ☑ Stream candidates come ONLY from the links reply's quality keys
  (`hd_link`/`sd_link`/`uhd_link`), walked in the app's precedence
  hd → sd → uhd with fall-through on Video error. The DETAIL record's
  `uhd`/`hd`/`sd` fields are "1"/"0" availability **flags**: they gate
  watch availability only and are NEVER used as URLs.
  (Requirement corrected 2026-11-26: the earlier "detail fields as
  fallback" wording implemented a feature RETRACTED per
  apk/V6_DETAIL_FLOW.md — both app consumers parse the flags with
  Integer.valueOf(); the errata is also recorded in
  apk/V5_EVIDENCE.md. Verified in code: Config.brs QualityOrder() =
  ["hd_link", "sd_link", "uhd_link"]; Parser.brs reads the flags only
  as `= "1"` booleans (watchUhd/watchHd/watchSd, Parser.brs:266-268);
  PickStreamUrls accepts only `*_link` keys, trailer excluded; the
  test suite's V6 flags contract stage pins all of this — 9/9 pass.)
- ☑ Player walks the candidate chain on stream error before surfacing an
  error to the user; empty chain produces a clear on-screen message.
  (PlayerScreen.brs urlIdx chain walk at :105-106; final failure dialog
  carries errorMsg + errorStr category + errorInfo debug text;
  empty queue shows "No playable URL was provided for this title."
  and never focuses the Video node.)
- ☑ Subtitles: extractor reads the capitalised `URL` key; tracks are built
  with Roku's contract keys {TrackName, Language, Description} and assigned
  via `content.SubtitleTracks` (the V5.1 auditor fix — confirm no regress).
  (Parser.brs ExtractSubtitles reads "URL" first at :349; PlayerScreen.brs:86
  assigns content.SubtitleTracks directly.)
- ☑ Series: seasons reply parsed in its real shape
  (`{seasons, serie_name, serie_backdrop, serie_overview}` tolerated);
  episode play uses series/links order `{code}/{season}/{episode}/{token}`.
  (Config.brs SeriesLinksPath builds exactly that order; DetailsScreen
  consumes serie_overview/serie_backdrop at :311/:315; ListSeason fixture
  assertions pass.)
- ☑ Search end-to-end: menu → Search screen → keyboard dialog opens from
  the New Search button press (not from setParams) → query → results wall →
  selecting a result opens its Details with the correct `code` id.
  (KeyboardDialog is created only in GridScreen `askQuery()` (:219),
  reached from the New Search button handler; `setParams` contains zero
  dialog creation. Query encoding is percent-encoding via UrlEscape —
  the documented wire-parity decision in V6_NOTES (the app appends raw
  in code but OkHttp canonicalises on the wire). Search fixture
  assertions: bare array unwraps, ids from `code`, click-through params
  complete.)
- ☑ Nothing that worked in V5.1 regressed: login/session restore, home
  poster wall + row/title counts, account info, sign-out, Back/exit.
  (Code-level: all screens and the structural attach guard intact,
  full suite green. Hardware re-confirmation remains Skye's test —
  see §6.)
- ☑ Live TV: untouched or no worse than V5.1 (out of scope this round).
  (Per V6_NOTES, live handlers received only the shared error-surfacing
  fixes; no live-specific changes.)

## 5. Documentation

- ☑ `README.md` title/version line reads V6 (build 00009); install steps,
  remote map, and troubleshooting still accurate for the shipped screens.
  (Title line verified. Two stale body statements found — see FAIL below;
  install/remote-map/troubleshooting sections themselves are accurate.)
- ☒ README feature/build descriptions match the shipped build.
  **FAIL (minor, docs):** (1) Features claims playback candidates are
  collected "best-first (UHD → HD → SD)" — the shipped QualityOrder is
  the app's precedence hd → sd → uhd. (2) Build section says the test
  suite is "(59 checks)" — the suite is 142 assertions as run by QA.
  Exact quotes in V6_QA_REPORT.md.
- ☑ `V6_NOTES.md` exists and is complete: what changed vs V5.1 and why
  (tied to evidence — APK flow maps, auditor findings), test counts,
  package verification statement, and an explicit "what remains unproven
  on hardware" section. No claim of hardware success.
  (All present. One stale number: notes claim 140 assertions; QA
  measured 142 on the current tree — same post-package drift as §1.)
- ☑ `V6_QUEUE.md` items folded into V6 are marked done or carried forward
  explicitly — nothing silently dropped.
  (Item 1 struck in-file with the full correction; item 2 recorded as
  confirmed/no-action; item 3 (highlight-row parity, nice-to-have)
  remains open in the queue = carried forward. V6_NOTES does not
  mention item 3 — noted, not a silent drop.)

## 6. Hardware test script for Skye (ship with the delivery message)

Sideload: Roku dev installer → upload the new `viu-channel.zip` (replaces
in place; sign-in is preserved). Then, in order:

1. **Open a movie:** Home → pick any movie tile → Details must show the
  title, a description, year/runtime/IMDb. Press Play → the movie must
  start playing. Let it run ~30 seconds.
2. **Open a series episode:** Home → pick a series → Details must show
  description + season/episode pickers → choose an episode → Play → the
  episode must start playing.
3. **Run a search:** Home → Search → New Search → type a title you know
  exists (e.g. a movie you just opened) → results must appear → open one
  → its Details must load (description visible) → Play must work.
4. **Sanity:** Back out to Home (rows still there), open Account (info
  shows), sign still saved after leaving and relaunching the channel.

**If anything fails, photograph this before backing out:**
- On the failing Details screen: the **raw-reply strip at the bottom of
  the screen** (request path + HTTP status + start of the service reply).
  One photo of that strip is the single most useful piece of evidence.
- Also note which step failed (movie / episode / search) and what the
  screen showed instead (blank, stub year like 1969, an error message —
  quote it if you can).

## 7. Post-verification

- ☐ Project Space entry for the Roku channel updated to V6 status —
  ONLY after sections 1–5 pass.
  **DEFERRED at this interim gate:** §1 currently fails (zip behind the
  polished tree) and Eden is still editing until the 2PM freeze.
  Execute at the final gate once the repackaged zip diffs clean.
- ☑ QA report to the coordinator: pass/fail per section, with any FAIL
  item quoted exactly (file, line, evidence) for Eden's fix pass.
  (This checklist + V6_QA_REPORT.md.)
