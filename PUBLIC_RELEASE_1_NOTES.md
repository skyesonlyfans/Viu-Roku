# Public Release 1 Notes — build 00015

## Release Gate 1: THE ID BUG — true root cause (proven, not theory)

Hardware evidence from build 00014 (Skye's photo): DetailsScreen's own
diagnostic printed `videoId key: present as "videoId", type roInt, value `
— with NOTHING after "value", because the value was printed via
`GetStrCI`, which also failed.

**Root cause:** every scalar getter in `channel/components/lib/Parser.brs`
dispatched on `type(v)` returning `"Integer"` / `"LongInteger"` /
`"Float"` / `"Double"` / `"String"` / `"Boolean"`. On device, integers
pulled out of an associative array (ParseJson output, AA literals) are
BOXED `roInt` objects and `type()` returns `"roInt"` (likewise
`roFloat` / `roLongInteger` / `roString` / `roBoolean`); the host `brs`
interpreter reports `"Integer"` for plain values, so all 195 host checks
passed while on device EVERY numeric field — `code`, `is_series`,
`is_live`, error codes, `title_id`, episode numbers, continue times —
silently read as 0. Strings report `"String"` both ways, which is why
titles/posters rendered in every build while every number died. This one
defect explains V6's detail/0, V7, and V8.

**File:line evidence**

- Pre-fix Parser.brs (build 00014 tree): `EnvelopeError` line 44
  (`type(e) = "Integer" or …`), line 47 (`type(e) = "Boolean"`),
  line 50 (`type(e) = "String"`); `GetStr` lines 69–71; `GetInt`
  lines 79–81; `GetLong` lines 94–97; `GetIntCI`/`GetStrCI`/`GetBoolCI`
  lines ~128–160 (`t = type(v)` compared against host names);
  `GetBool` lines 158–160; `ToLong` line ~488.
- Receiver diagnostic: `channel/components/DetailsScreen.brs` line 91
  (build 00015 numbering) builds the fail-loud paint with
  `type(v)` + `GetStrCI(params, "videoId")` — the line that printed
  `type roInt, value ` (empty) in Skye's build-00014 photo.

**Fix (build 00015, Parser.brs)**

- All scalar type-name dispatch replaced with boxing-proof checks:
  `IsIntVal` / `IsFloatVal` / `IsNumVal` / `IsStrVal` / `IsBoolVal`
  (Parser.brs lines 75–110) test `GetInterface(v, "ifInt")` /
  `"ifLongInt"` / `"ifFloat"` / `"ifDouble"` / `"ifString"` /
  `"ifBoolean"` — a boxed `roInt` and a plain Integer both expose
  `ifInt`, on host and on device.
- Canonical unboxes (`UnboxInt` / `UnboxLong` / `UnboxFloat` /
  `UnboxBool`, lines 117–155): a boxed value is an object, and
  returning it (or doing arithmetic on it) from a typed function is
  a type mismatch, so the getters now always yield native values —
  `Int()` for integers, digit-accumulation of the decimal rendering
  for full-range LongIntegers, `Val(FormatJson(v))` for floats,
  a `FormatJson` comparison for booleans. Every existing
  coercion/default contract is preserved exactly (including
  GetLong's `* 1&` semantics, now inside `UnboxLong`).
- Sites rewritten: `EnvelopeError` (line 39), `GetStr` (157),
  `GetInt` (166), `GetLong` (175), `GetIntCI` (212), `GetStrCI`
  (220), `GetBoolCI` (228), `GetBool` (245), `ToLong` (612);
  new `GetLongCI` (237) and `GetFloatCI` (640). Object-type checks
  (`roAssociativeArray`, `roArray`, `roSGNode`, `roUrlEvent`) are
  correct and untouched.
- `VideoId` hardened (line 321): after the existing alias chain, a
  normalized-key scan (`VideoIdScan`, line 353 — lowercase, strip
  `_`, matching {code, videoid, titleid, id, streamid, movieid,
  contentid, itemid, videocode}) plus one level of descent into
  nested AA values. Existing preference order runs first.
- Whole-tree sweep for the same class: `PlayerScreen.brs` queue
  build `type(u) = "String"` → `IsStrVal(u)` (inside
  `NormalizeQueue`). No other scalar `type()` dispatch remains in
  the source tree (verified by grep; the structural stage below
  pins it).

**Regression proof**

- The host `brs` interpreter DOES reproduce device boxing:
  `CreateObject("roInt")` with `SetInt(39617)`, stored in an AA,
  reads back `type() = "roInt"` (asserted in the suite).
- New library assertions: boxed-int `code` → `VideoId = 39617`;
  boxed home reply → `ParseHomeRows` yields non-zero `videoId`;
  boxed error code / float / bool / long through every getter;
  normalized-scan and nested-descent VideoId cases.
- **Verified FAILING against the pre-fix Parser.brs** (copy stashed
  before the fix, suite re-run against it): exactly the 11
  boxed/scan assertions fail — `VideoId`/`GetInt`/`GetStr`/`ToLong`
  read 0/"" for a boxed 39617, `EnvelopeError` misses a boxed error
  code, `GetInt` misses a boxed float, `GetBoolCI` misses a boxed
  bool, `GetLong` misses a boxed long, `ParseHomeRows` yields
  videoId 0, both VideoIdScan cases yield 0. All pass after the fix.
- New fixture `tests/fixtures/home_reply.json`: the true home shape
  (bare array of `{header, highlight, items:[full Video records
  with numeric code]}`), parsed end-to-end with non-zero id,
  series-flag and live-flag assertions.
- New structural stage in `tests/run_tests.sh` ("boxing"): fails
  if Parser.brs loses `GetInterface(` dispatch, if any old scalar
  dispatch pattern (`type(v) = "Integer"`, `t = "String"`, …)
  returns, if PlayerScreen's queue build regresses, or if the
  fallback wiring disappears.

## Full audit — every fix

Defect classes swept on every screen: (1) scalar type dispatch,
(2) case-sensitive exact reads of API-parsed data, (3) unattached
tasks, (4) envelope / HTTP 401/403 consistency.

1. **Parser.brs** — boxing-proof getters + unboxes + VideoId scan
   (Gate 1, above). `IsSeriesVideo`/`IsLiveVideo` now read via
   `GetIntCI`; `DetailFields` reads flags/runtime/rating/favorite/
   continue/title_id/code via CI getters; `DetailYear` via
   `GetStrCI`; `FirstStr` falls back to a CI pass; `ExtractSubtitles`
   reads via CI getters.
2. **PlayerScreen.brs** — `type(u) = "String"` queue dispatch →
   boxing-proof `IsStrVal` inside new `NormalizeQueue`; spec
   neighbourhood/head reads via CI getters; jump-flow history time
   via `GetLongCI`; jump links record (`code`, `name`,
   next/previous episode fields) via CI getters.
3. **DetailsScreen.brs** — `IsSessionError` error code via
   `GetIntCI` (a boxed error code previously slipped past the
   session-expired check); seasons record (`serie_overview`,
   `serie_backdrop`, `season_number`), episode records
   (`episode_number`, `episode_id`, `code`, name/title), both
   history-position reads (`GetLongCI`), live-links record
   (`live_link`, `is_favorite`), series links neighbourhood
   (`code`, next/previous fields, `hd_link`/`sd_link` incl. the
   quality chooser) — all via CI getters.
4. **GridScreen.brs** — envelope error-code reads (×3) via
   `GetIntCI`; category tag records (`title`/`tag`), EPG tag
   records (`parameter_name`/`displayname`), EPG channel records
   (`stream_icon`/`name`/`current_show`/`stream_id`) via CI getters.
5. **AccountScreen.brs** — account-info fields (`Username`,
   `First_Name`, `Last_Name`, `Your_Premium_Status`,
   `Premium_Expires_on`, `Account_Created_on`) via `GetStrCI`;
   version line added: "Public Release 1 (build 00015)".
6. **LoginScreen.brs** — session token read via `GetStrCI`.
7. **MainScene.brs** — deep-link `contentId` and service-check
   `message1` via CI getters.
8. **ApiTask.brs** — envelope message read via `GetStrCI`.
9. **HTTP 401/403 consistency** — previously only HomeScreen
   treated 401/403 as session-expired. Now: DetailsScreen detail,
   seasons, links and live-links error branches expire the session
   (envelope 3/4 already did); live-links envelope errors now also
   route 3/4 to `expireSession`; GridScreen tags/videos/live error
   branches expire the session on 401/403; AccountScreen expires
   and resets to login on 401/403. Login and the fire-and-forget
   history saves intentionally keep their existing behaviour.
   (GridScreen's background page-fetch keeps its keep-what-is-shown
   behaviour — reviewed, not a stall.)
10. **Unattached tasks** — verified, no fix needed: every
    `control = "RUN"` call site (Details, Home, Grid, Login,
    Account, Player ×2, MainScene ×2) appends its task before RUN;
    the pre-existing structural stage still guards it, and the new
    fallback runners reuse the same attach-before-RUN runners.

## Release Gate 2: TMDB fallback

Design follows `research/TMDB_FALLBACK_DESIGN.md` throughout.

**Per-server verdicts (from the design doc — only VixSrc ships)**

| # | Name (provider) | Verdict |
|---|---|---|
| 1 | Rakan (vixsrc.to) | **SHIP** — plain-GET + `window.masterPlaylist` regex/string-scan extraction |
| 2 | Bard (moviesapi.to) | EXCLUDE — web-embed-only (JS + Cloudflare) |
| 3 | Xayah (vidsrc-embed.ru) | EXCLUDE — Cloudflare Turnstile + multi-stage obfuscation |
| 4 | Ekko (cinesrc.st) | EXCLUDE — web-embed-only, encrypted payloads |
| 5 | Naafiri (vidfast.vc) | EXCLUDE — AES-256-CBC + Cloudflare bypass + external helper |
| 6 | Ryze (vidlink.pro) | EXCLUDE — WASM/NaCl encryption + origin-gated proxy |
| — | Rakan legacy (vidsrc.cc, commented out in repo) | EXCLUDE — RC4-encrypted API + HTTP 403 |

**Implementation**

- New lib `channel/components/lib/TmdbFallback.brs` (pure,
  host-tested): `TmdbSearchUrl`, `TmdbPickMatch` (exact-normalised
  title + year ±1, popularity tiebreak, one retry without the year
  filter, never a guess), `TmdbWebSearchId` (credential-free
  themoviedb.org scrape), `VixSrcPageUrl`, `ExtractMasterPlaylist`
  (positional url→token→expires scan of the `window.masterPlaylist`
  window, `.m3u8` fallback), `BuildVixSrcStreamUrl`
  (`{url}?token=…&expires=…&h=1&lang=en`), `IsPlaylistBody`
  (`#EXTM3U`), `TmdbDetailToFields`, `MergeDetailFields` (fills
  ONLY empty Viu fields), `BuildFallbackChain` (Viu first,
  fallback last), request builders, and the registry cache
  (`TmdbCacheGet`/`TmdbCacheSet`, section "viu", key `tmdb_<code>`).
- `Config.brs`: `TmdbReadToken()` (the v4 read token embedded in
  the public TMDB-Player repo, per the task brief for this
  release; replace with Skye's own credential when available),
  `TmdbApiBase()`, `BrowserUserAgent()` (current Chrome UA).
  The token exists ONLY in Config.brs — never in notes, tests,
  fixtures, debug strings, or this file (verified by grep).
- `ApiTask`: optional per-request User-Agent override (`userAgent`
  field) and optional extra headers (`headerJson` field); defaults
  preserve current behaviour for every existing caller. Every
  screen's `runRequest` forwards `req.userAgent`/`req.headers`.
- **Resolver flow (DetailsScreen):** TMDB API search with the
  read token → on any failure, the credential-free website-search
  scrape → resolved id cached in the registry. Play-press time
  only for streams; the tokenised playlist URL is never cached.
- **Playback chain:** Viu links remain first (existing chain).
  When the Viu links reply yields zero playable URLs (or errors),
  DetailsScreen engages the fallback once: resolve TMDB id →
  fetch the VixSrc page (browser UA) → extract → validate the
  playlist body (`#EXTM3U`) → play a queue entry
  `{url, format: "hls", headers: {Referer: "https://vixsrc.to/",
  User-Agent: browser UA}}`. If the player exhausts the Viu chain
  on Video errors, PlayerScreen engages the same fallback from
  the spec's fallback context (`viuCode`, `tmdbTitle`, `tmdbYear`,
  season/episode) and swaps in the validated entry. Player queue
  entries may now be AAs `{url, format, headers}` or plain strings
  (all existing callers unchanged).
- **Provider trail (visible):** DetailsScreen status line + raw
  strip ("tmdb" line) + DebugScreen body narrate each step —
  "Viu links failed - resolving TMDB..." → "TMDB id 693134" →
  "TMDB id 693134 - trying VixSrc..." → "VixSrc playlist found -
  validating..." → "VixSrc playlist OK" (or the failure reason at
  the failing step). PlayerScreen narrates the same trail on its
  new on-screen status label.
- **Metadata fallback:** when the Viu detail reply is a stub
  (name = ""), TMDB details are fetched
  (`append_to_response=credits`) and merged over the stub —
  only empty fields are filled (name, description, year, release,
  runtime, cover, backdrop, vote; casting/director/tagline added).
  The page is painted through the same `paintDetailFields` code
  and marked "Details from TMDB" in the meta line. If TMDB also
  fails, the original stub failure message is painted.

**Fallback tests** (in `tests/run_tests.sh`, all green):
extraction against the recorded fixtures (the recorded shell page
and API JSON both yield NO bogus stream) plus a synthetic
masterPlaylist page sample (dummy values) asserting the extracted
URL's shape/host and exact token+expires composition; resolver
ordering as a pure-function test (`BuildFallbackChain`: Viu URLs
first, fallback entry last); TMDB search matching against a
recorded-shape search fixture (exact title + year beats a
wrong-year decoy and a higher-popularity spoof); metadata fill on
a stub detail (filled from the TMDB fixture; non-empty Viu fields
NOT overwritten); website-search id scrape for movie and TV.

**Eden round 1 — 93/100 FAIL → revision fixes**

Eden graded build 00015 at 93/100 (gate: 95+) with exactly three
bounded defects; Gate 1 (boxing/id) needed no work and was not
touched. All three are fixed in this revision:

1. **Website-search scrape was a guess** (`TmdbFallback.brs`,
   `TmdbWebSearchId`): it returned the FIRST same-kind href with
   no title/year verification, violating design §4.1.
   `TmdbWebSearchId` now also takes the wanted title/year (both
   callers — DetailsScreen and PlayerScreen — pass theirs) and
   accepts a candidate only when confirmed: the href's slug must
   match the wanted title under `TmdbNormalizeTitle` (the
   `TmdbPickMatch` normalisation) when a slug is present, and the
   year printed beside the href (new `TmdbNeighbourYear` helper)
   must be within ±1 of the wanted year when both years are
   known; at least one check must apply and pass. No confirmable
   candidate → 0 (unresolved), so callers land on the honest
   failure path. New tests: synthetic fixture
   `tests/fixtures/tmdb_websearch_yearcheck.html.txt` (same slug,
   1984 vs 2021 neighbouring years — the non-matching first href
   is skipped, the matching later href is picked; a wanted year
   matching neither is unresolved) plus a slug-mismatch case, and
   the two pre-existing scrape assertions now pass title/year.
2. **Player-side fallback not excluded for live TV**
   (`PlayerScreen.brs`, `onVideoState`): the fallback engagement
   now also gates on `GetIntCI(m.spec, "titleType") <> 3`, matching
   DetailsScreen's refusal for live titles — an exhausted live
   chain (titleType 3, which carries a viuCode) no longer engages
   the TMDB movie resolver for a TV channel.
3. **Merge overwrote casting/director/tagline**
   (`TmdbFallback.brs`, `MergeDetailFields`): that loop ignored
   the fill-only-empty contract the main field list honours; it
   now applies the same empty-check — those fields are filled
   only when the Viu-side field is empty/missing. New assertions
   pin both halves (non-empty Viu casting preserved, empty Viu
   director filled).

## Housekeeping

- `channel/manifest`: `build_version=00015`.
- `README.md`: retitled "Viu for Roku — Public Release 1
  (build 00015)".
- AccountScreen shows "Public Release 1 (build 00015)".
- Preserved untouched: red #FF3131 UI, menu credit
  "Created by @SkyeProbably on Instagram", DebugScreen with token
  masking (Viu token masked as before; the TMDB credential is
  never emitted anywhere), fail-loud diagnostics with sender
  "Opening… (id N)" and receiver params print, hand-built poster
  walls, attach-before-RUN discipline.

## Tests

`tests/run_tests.sh` — **fully green, bsc 0 errors, 258 checks**
(252 at Eden round 1, +6 from the revision fixes above):

| Stage | Checks |
|---|---|
| bsc validation | 0 errors |
| Library logic tests (test_lib.brs) | 225 ok |
| Structural: attach-before-RUN | pass (no per-check lines) |
| Structural: cycle-3 polish guards | 8 ok |
| V6 contract: detail flags are never URLs | 9 ok |
| Structural: quoted camelCase keys | pass (no per-check lines) |
| Structural: v8nav native navigation | 9 ok |
| Structural: boxing-proof dispatch + fallback wiring | 7 ok |

(225 library checks = V8's 169 + 56 new: 16 boxed/scan, 5 home
fixture, 35 TMDB/VixSrc fallback — incl. the 6 Eden round-1
revision assertions.)

## Eden grade

Round 1: **93/100 FAIL** — Gate 1 (boxing fix) verified clean;
three bounded defects in the Gate-2 fallback edge paths
(unverified website-scrape resolver, live TV not excluded from
the player-side fallback, MergeDetailFields fill-only-empty
contract). All three fixed in the revision round above, with
discriminating new assertions (suite 252 → 258 checks).

Round 2 (re-grade): **98/100 PASS** (Correctness 29,
Completeness 20, Edge Cases 14, Security 15, Readability 10,
Verification 10). Eden re-verified all three fixes in source,
re-ran the full suite herself (exit 0, bsc 0 errors, 258
checks), confirmed the new scrape assertions are non-vacuous,
Gate 1 untouched, and token hygiene unchanged. Her two
withheld points are conservative-failure observations on the
website-scrape year/slug checks (they can only fail honest,
never guess wrong), not defects.

## Package

Build 00015 ("Public Release 1"), viu-channel.zip — 90,988
bytes, 37 entries, md5 **89b25ad72264815b413391fa056ae781**,
packaged 2026-11-27 after the Eden PASS and verified
byte-identical to the channel/ source tree (unzip + `diff -r`
clean; only the documented exclusions bsconfig.json and
channel/out/ are absent, as in every prior build). Manifest
build_version=00015.

## Unproven on hardware

Build 00015 has not been sideloaded yet. Still unproven:

- That the boxing-proof getters actually revive every numeric
  field on Roku OS (the mechanism is proven against the host
  interpreter's identical boxing behaviour, but only Skye's TV
  confirms it end-to-end: details open with a real id, seasons/
  episodes enumerate, continue-watching positions resume).
- The whole TMDB/VixSrc fallback on device: TMDB API search and
  website-search scrape from the TV's network, the VixSrc page
  fetch and masterPlaylist extraction against the LIVE page
  (the recorded capture could not expose script contents; the
  extraction shape is pinned by two independent extractor
  codebases and a synthetic fixture, not by a raw live capture),
  playlist validation, and `Video`-node playback of the tokenised
  playlist with the Referer/browser-UA headers (CDN header checks
  are the main risk).
- TMDB metadata fill on a real stub detail on device.
- Player-side fallback engagement after a Viu chain failure.
- Everything V8 listed as unproven that depends on details
  opening (episode picking, quality chooser, next/previous jumps,
  subtitles, Live TV links, deep-link launch) — all downstream of
  the id fix this build carries.
