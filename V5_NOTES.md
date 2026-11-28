# V5 notes — what changed and why

Author: Eden (builder for V5, at Skye's reassignment).
Build: manifest build_version 00006 (V5.1). UI: red accent #FF3131 and
the "Created by @SkyeProbably on Instagram" credit in the menu
UI, per Skye's standing requirements.

## V5.1 (build 00006) — the unattached-task fix

V5 was packaged, and THEN the runtime-hazard auditor's report
landed. Its critical finding explains the total hardware failure
of every version, v1 through V5:

**No screen-level ApiTask was ever added to the scene graph.**
Every screen's runRequest created its ApiTask, observed it, and
set control="RUN" — but a Task node that is not a child of some
node in the graph never starts its thread. The request silently
never ran. Only MainScene's two tasks (service check, logout)
were AppendChild'd — which is exactly why login's aftermath,
Home's "Loading...", details, search, categories and live all
hung while the few scene-owned paths behaved. Desktop validation
cannot see this: the code compiles, the library tests pass, and
the task object exists — it just never executes.

Fixes applied in this pass:

- **Finding 1 (CRITICAL):** all six screen runRequest sites
  (Login, Home, Grid, Details, Account, Player) now
  `m.top.AppendChild(task)` before control="RUN", mirroring
  MainScene's working pattern.
  *Task-accumulation choice:* consume-once. At most one task
  per slot is ever in the graph — runRequest detaches the slot's
  previous task before attaching the new one, and each handler
  clears its slot and detaches the task it processes. Player's
  15-second history saves can no longer pile up children.
- **Finding 3 (HIGH):** handlers no longer re-read a shared
  slot after the fact in a way that can double-process. With
  consume-once slot discipline, a superseded task's late
  terminal event finds an empty slot (already consumed) or a
  newer task still "running" — both return unprocessed, so
  results are handled exactly once, always from the current
  task, and overlapping Play presses cannot push the player
  twice. (Event-capture via GetCurrentRoSGNodeEvent was tried
  first and rejected: BrighterScript's toolchain does not know
  the function, BS1140.)
- **Finding 2 (HIGH):** GridScreen.closeQueryDlg's focus
  restore moved inside the m.queryDlg guard (the Cancel path
  pops the screen before wasClosed fires; focus calls now
  happen only while the dialog is actually being closed by
  this screen, before any goBack). LoginScreen.closeKeyboard
  fixed to the same shape.
- **Finding 4 (MEDIUM):** subtitle tracks now use Roku's real
  contract — Parser.ExtractSubtitles emits
  {TrackName, Language, Description} with TrackName the caption
  file URL, and PlayerScreen assigns content.SubtitleTracks
  directly instead of via AddFields.
- **Finding 5 (MEDIUM):** every scene call reachable from a
  task/video-state handler (Details links/favorites error
  dialogs, startPlayback's playVideo, Home's sessionExpired,
  Player's error/finished paths, Login's resetTo) now checks
  getScene() <> invalid first — a handler firing after its
  screen was popped can no longer crash the render thread.
- **Finding 9 (LOW-SUSPECT):** DetailsScreen no longer
  overwrites m.videoId from the detail record's title_id. The
  APK-verified contract keys detail/links off the Video model's
  `code` — the id the screen was opened with.
- **Finding 6 (LOW):** PlayerScreen only focuses its Video
  node when a playable URL exists (m.hasPlayable); the
  empty-queue error path no longer focuses a content-less
  player behind the error dialog.

**Regression guard:** tests/run_tests.sh gained a structural
stage that fails the run if any file sets control="RUN" on a
task without an AppendChild(task) before it — this defect class
can never again pass silently. Library assertions: 61, all
passing (the ExtractSubtitles assertion now checks the Roku
keys, plus new Language/Description assertions).

## The evidence V5 is built on

Skye's own report, which outranks every earlier frame-by-frame
reading of her test videos: in EVERY version (v1–v4) the channel
displayed no working rows and nothing usable — no rows, no
working search, details stuck on a blank stub reading
"1969 / IMDb NA", no playback. Code grades (95/98/95/98) never
predicted any of it. Two consequences drove this build:

1. There is no known-good base to revert to. Default RowList
   rendering (v1), a custom item component fed by ObserveField
   (v2), and one fed by interface onChange (v4) all failed, so
   V5 bets on none of them.
2. A failure identical across every renderer points at the
   common layers: response parsing (the reply shapes in
   API_SPEC.md are model-derived, never confirmed against a
   live reply) and flows built on unverifiable timing (the
   search dialog). V5 hardens both, and instruments the result
   so the next test produces ground truth either way.

## Changes

**Hand-built poster walls replace all list components.**
HomeScreen and GridScreen no longer use RowList, MarkupGrid,
HomeRowItem, or GridItem (files deleted). Each screen creates
plain PosterCell/TextCell nodes itself, sets their fields
directly, and moves a red focus frame by hand; cells rebuild
only when the visible window (5×2) changes, so posters don't
reload on focus moves. If parsing returns titles, their tiles
and title labels are on screen by construction — a screen can
no longer be silently blank while data sits in memory. Home's
status line always reports "N rows · M titles" (or an honest
"0 titles parsed" with a pointer to the raw reply).

**Parsing moved into the tested lib layer and made
shape-tolerant** (channel/components/lib/Parser.brs):
- `ParseHomeRows` accepts row items under items/videos/list/
  data/movies/titles/results and drops empty rows.
- `VideoToAA` reads title from title/name and cover from
  cover/poster/image/thumbnail/img.
- `DetailFields` maps a detail reply with alias keys
  (description/synopsis/plot/overview, imdb_vote/imdb,
  cover/poster/image).
- `DetailYear` handles a plain year, a date string, and a Unix
  timestamp in seconds (epoch-based dates are a concrete
  candidate explanation for a phantom "1969": epoch 0 is
  Dec 31, 1969 in US timezones).
- `UnwrapRecord` peels {data:…}/{result:…}/{video:…}/{detail:…}
  wrappers and single-element arrays. NOTE, corrected by the
  APK evidence below: the app's own parsing proves the real
  replies are BARE, so wrappers are not the expected shape —
  UnwrapRecord remains only as zero-cost tolerance (it returns
  bare records unchanged), not as the theory of the failure.
- `PickStreamUrls` additionally searches a {result:…} wrapper.
- Fixed a latent type bug found by the test interpreter:
  `GetLong` returned plain Integers/Doubles from a
  LongInteger-typed function on several paths — a runtime type
  mismatch on the resume/playStart path, which hardware never
  reached only because links failed first. All paths now coerce
  through `* 1&`.

**Search rebuilt around a user action.** GridScreen no longer
opens the KeyboardDialog inside setParams (its state in v1–v4,
and search never worked). Search mode now lands focus on the
New Search button by construction (m.focusTarget), and the
dialog opens only from that button press. Cancel returns to the
button; a submitted query moves focus to the results grid.

**Raw replies are visible in one step — zero, actually.** The
Details screen prints the head of the raw detail reply (and,
after Play, the links reply) in a strip at the bottom of the
screen itself, with request path and HTTP status. The existing
\* diagnostics screen (full body, token always masked) remains
on Home, Details, and Grid, and Home also captures the raw home
reply. One photo of any broken screen now settles what the
service actually sent.

**Untouched, deliberately:** login/session handling, ApiTask
and its handler contract, account screen, logout, MainScene
navigation/Back behavior, the player's fallback chain and
history writes, subtitle plumbing. These were either
Skye-reported as working (login, account) or never exercised
on hardware; V5 doesn't churn them.

**Release packaging.** Debug/diagnostics screen SHIPS, on
purpose: it's the only ground-truth instrument for the
still-unproven reply shapes, and every path it displays masks
the token (verified at each call site; the authenticate reply
is never captured). The package excludes bsconfig.json and the
bsc out/ staging dir; contents verified file-by-file against
channel/ (see the build report).

## APK evidence established firsthand during the V5 dig

Decompiled from v12-real.apk with androguard (model classes +
com.viu.viuapp.api.HttpApiCalls), cross-checked against
API_SPEC.md:

- Every Call* method parses the raw body directly with
  `Gson.fromJson(body, ModelClass)` — HomeRow[] for home,
  VideoDetail for detail, VideoLinks for links, Video[] for
  search/list, EPG[] for the guide. There is no JSONObject
  wrapper extraction anywhere in the class. **The service's
  replies are bare.** API_SPEC's shapes are the real ones.
- URLs match the channel exactly, e.g. CallMovieDetail builds
  `https://api.viu.rs/api/4/movie/detail/{id}/{token}` and
  CallHome builds `.../home/{token}`.
- Model field names are plain Gson fields (no @SerializedName
  remapping): Video{code, title, year, imdb, cover, background,
  is_series, is_live, live_url, season_episode, season_number,
  episode_number}; HomeRow{header, highlight, items};
  VideoDetail{name, release, imdb_vote, rating, runtime,
  description, cover, backdrop, title_id, code, hd/sd/uhd, …};
  VideoLinks{sd_link, hd_link, uhd_link, trailer_url,
  subtitles, …}. All match the channel's primary mappings.
- Transport: the app sends exactly one header,
  `User-Agent: viutvapp/1.12 LH` — no Authorization, no
  cookies. ApiTask sends the identical UA from Config.
- CallMovieDetail treats a parsed record with a null name as
  a session/lookup failure (throws "token"). The sparse stub
  seen on hardware (empty name, literal "1969" / "NA" values)
  is therefore what a NON-RESOLVING id returns, not a parsing
  artifact — the open question is which int the app's UI feeds
  the call, which the APK evidence analyst's pass over the
  click path (apk/V5_EVIDENCE.md) is settling. The channel's
  VideoId reads `code` first, per the earlier bytecode finding
  that VideoDetailsFragment passes Video.getCode().

## Verification performed

- tests/run_tests.sh: BrighterScript validation 0 errors;
  59 assertions, ALL TESTS PASSED (43 carried over + 16 new for
  UnwrapRecord / DetailFields / DetailYear / ParseHomeRows /
  VideoToAA aliases / result-wrapper links).
- Mutation check: removing "data" from UnwrapRecord's wrapper
  keys fails exactly the 4 wrapper assertions.
- The GetLong type fault was found BY the suite (the run
  stopped mid-way until it was fixed) — evidence the
  interpreter stage guards device-runtime compatibility, not
  just logic.
- Zip diffed against the source tree; no out/ or bsconfig.json
  inside.

## Research desk findings (research/001, integrated)

The Dev Team research desk's first note (Roku's own docs and
samples) supplies the first explanation that fits Skye's
record of total row failure in every version:

- **RowList `numRows` defaults to 0** — the number of VISIBLE
  rows; item components are created only for visible items.
  No version of HomeScreen.xml ever set numRows. Zero visible
  rows = zero items instantiated, in v1, v2, and v4 alike,
  regardless of rendering mode.
- **Array-typed RowList fields were set in scalar form**
  (rowItemSize="[200,280]" instead of "[[200,280]]",
  showRowLabel="true" instead of "[true]"), which can leave
  the firmware's arrays empty and items at zero extent.
- MarkupGrid's `numColumns` defaults to 0 and was likewise
  never set on GridScreen's grid.
- Content-tree shape, itemComponentName resolution, and
  build-then-assign-once discipline are all strict, silent-
  failure contracts that no desktop validator can check.

These are the leading root-cause candidates for the historical
row/grid failures (the detail stub is separately explained by
the non-resolving id, per the APK evidence). V5's response is
unchanged and, per the note's own taxonomy, deletes the whole
class: no RowList, no MarkupGrid, no numRows/array-form/content-
tree contracts anywhere in release UI. The wall's cells also
comply with the note's sizing rules anyway (explicit XML sizes
on every child; Poster loadDisplayMode set in XML before any
uri is assigned). If the poster wall ALSO fails on hardware,
the documented fallback is the note's known-good pattern:
RowList "simple" type, no custom component, numRows set,
array-form fields, content built fully and assigned once.
The desk's open queue (research/QUEUE.md) — Video node
behavior, dialog focus semantics, Task node rules, Poster
pipeline — remains standing input for V6.

## Still unproven until the next sideload (stated plainly)

Everything on-device: whether home rows render and posters
load, whether detail replies match any shape the new parser
accepts, whether search's dialog flow completes, whether any
stream plays, and the Config.brs positional assumptions
(series-links order, POST token placement). V5 is built so
that if any of these still fails, the failure photographs its
own evidence.
