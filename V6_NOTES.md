# Viu for Roku — V6 (build 00012) notes
(Builds 00007–00009 were packaged, then superseded before
release — 00007 by the selection-hardening amendment, 00008
by the series + playback-blocker amendment, 00009 as the
pre-polish candidate. Per Skye's direction there is NO early
delivery: the team polishes until the 2:00 PM EST packaging
target, and the last verified build before 2PM is the
deliverable. 00012 is the frozen build (00011 was the
pre-freeze candidate; 00010 was the pre-conformance polish
candidate). Skye's final
clarifications also exonerated selection entirely — the
details screen DID open; the fetches returned nothing usable
— so the fetch/playback/series work below is the substance
of this release, and the selection hardening remains only
as cheap insurance.)

## Polish pass (fresh-eyes defect review, post-00011;
## each fix verified by a full suite run before the next)
A hostile re-read of the entire channel/ tree (every screen,
task, lib, and XML id cross-checked against its FindNode
calls - all match) plus the two routed gap items:
- **Home wall focus/window divergence (HomeScreen):** moving
  DOWN into a row whose saved column window no longer
  contained the focus column updated that row's colWin but
  never flagged the window changed - the wall kept showing
  the row's old columns while positionFrame placed the frame
  by the new window, so the frame landed on the wrong poster
  (or off the rendered cells). The dRow branch now sets
  winChanged like the dCol branch always did.
- **Stacked error dialogs could eat each other (MainScene):**
  buttonSelected and wasClosed shared one handler that set
  Close on whatever m.top.dialog then held. When a second
  showError replaced an open dialog, the replaced dialog's
  wasClosed fired the handler and closed the NEW dialog
  before it was read. Split: the button handler closes;
  wasClosed only restores focus.
- **Malformed bodies never reach ParseJson (Parser):**
  ParseJsonBody now rejects any body whose first
  non-whitespace character is not { or [ (a retained HTML
  error page, a plain-text refusal, a bare scalar). Every
  legitimate reply is a record or an array; ParseJson's
  behaviour on malformed input is the one parser property
  no desk test can certify for the device, and a handler or
  task thread dying on it is a silent-blank path. Four
  assertions pin the guard both directions.
- **Release timestamps bounded (Parser):** DetailYear only
  converts digit strings in the plausible seconds range
  (1973..2100); a millisecond-shaped or corrupt digit string
  is shown verbatim instead of being handed to FromSeconds.
  Two assertions pin it.
- **Fall-through keeps the viewer's place (PlayerScreen):**
  when a rendition errored mid-play, the next candidate
  restarted at spec.playStart - the ORIGINAL resume point.
  The current position is now banked into the spec before
  the chain advances.
- **Taglist paging hole (GridScreen):** m.page advanced when
  a page request STARTED, so a transport failure silently
  skipped that page's items forever (the next trigger asked
  for page+1). The page counter now rolls back on a task
  error, so the failed page is retried.
- **Search "nil" sentinel (GridScreen):** the app treats
  the literal query "nil" as empty and makes no call
  (apk/API_CONFORMANCE.md S1.8, the last non-deliberate
  divergence there); the dialog handler now does the same.
- **DetailsScreen header comment** described the pre-V6
  press-time links flow; rewritten to the shipped
  open-time flow - stale comments are how retracted claims
  regrow.
- **Jumped-episode episode_id 0 - reviewed, left as
  disclosed:** at history-save time the player holds only
  the spec and the links reply; neither carries an episode
  id for the jump target (the links record has code +
  next/previous season/number only). No usable id is
  reachable without adding a seasons fetch to the jump
  chain on the eve of a freeze; resume still keys off the
  episode number, so the gap stays a save-key nuance, and
  the disclosure above stands.
- Remaining DIVERGES entries in apk/API_CONFORMANCE.md are
  the deliberate, owned set listed below (home 3/4, -1
  handling, Accept header, 15s saves, save-result session
  check, harvest superset, decoupled details/links,
  tolerant parsing) - none re-opened.

### Polish pass, cycle 3 (hostile hardware-walk simulation,
### V6_HARDWARE_WALK.md; suite green after each fix)
The §6 hardware test script was simulated against the code
hostile-style (slow network, failing requests, empty
replies). It found no hard dead-ends; the six MINOR defects
it did find are handled here - 1-5 fixed, 6 recorded as an
observation (see "What remains unproven"). The five fixes
are pinned by eight structural guards in a new cycle-3
stage of tests/run_tests.sh (screen behavior cannot
execute under the brs interpreter; the guards pin the
shapes, the same pattern as attach-before-RUN).
- **Player: no retry after the fallback chain was
  exhausted (walk 1):** dismissing the error dialog left a
  stopped Video node where Play/OK did nothing and only
  Back escaped - the trap cycle 2 closed for failed jumps,
  still open on the plain error path. The exhausted branch
  now banks the viewer's position into spec.playStart and
  arms m.chainFailed; Play (state neither playing nor
  paused) or OK then calls retryChain, which re-walks the
  chain from the first candidate at the banked position
  and restarts the history timer. Deliberately key-driven,
  not an automatic restart on dismissal: an auto-restart
  would re-error through the whole chain behind the dialog
  and replace the dialog the viewer is still reading.
- **Series Details: Play was a dead key after a seasons
  failure (walk 2):** onSeasonsResult's failure paths
  (transport, unreadable body, envelope refusal) now set
  m.seasonsFailed, and Play with an empty seasons slot and
  no fetch in flight re-issues loadSeasons instead of
  requiring Back + re-enter. The failure message is not
  touched by the retry press - and a Play press during the
  retry leaves it on screen too; onSeasonsResult clears
  it only when a retry succeeds.
- **Race: Play was actionable before the detail reply
  landed (walk 3):** onDetailResult sets m.detailDone the
  moment the consumed reply is processed (every terminal
  path), and onPlayPressed (non-live) shows "Loading..."
  and returns until then. Both halves of the race close: a
  Continue movie can no longer start from 0 because the
  resume state did not exist yet, and a late envelope 3/4
  can no longer tear down a just-started player via
  session-expire. Behavior after the reply is unchanged.
- **Raw-reply strip clipped the last reply kind on series
  titles (walk 4):** strip height 86 -> 126 (top moved to
  y560; the status line is unmoved) - six SmallSystemFont
  lines, so detail + links + seasons fit in the one photo
  together. The display order already prints links before
  seasons; the showRaw comment now records that the order
  is deliberate, so the playback-critical links line is
  never the one clipped. Full bodies remain one * press
  away on the DebugScreen.
- **Search dialog: Cancel button and Back key disagreed
  (walk 5):** onQueryDone's Cancel branch no longer calls
  goBack. Cancel now does exactly what the remote's Back
  key does - closeQueryDlg closes the dialog and refocuses
  the New Search button - and leaving Search is the
  screen-level Back key's job. An accidental Cancel no
  longer throws away the trip into Search. closeQueryDlg's
  comment, written for the old pop behavior, was updated
  with it.

### Polish pass, cycle 2 (key/focus audit + layout +
### conformance re-read; suite green after each fix)
A screen-by-screen walk of every remote key (Login, Home,
Grid, Details, Player, Account, Debug + MainScene back
handling): focus always lands on a valid node, Back always
reaches a sane place, no invisible-focus traps remain
except the two fixed here:
- **Focus could enter an empty episode list
  (DetailsScreen):** OK on a season with zero episodes (and
  Right from the season list) moved focus into an empty
  LabelList - an invisible focus target with nothing to
  select. Both paths now check the episode count first; a
  season with no episodes keeps focus on the season list.
- **A failed episode jump left a dead player
  (PlayerScreen):** jumpEpisode stopped the current episode
  before fetching the target; every failure path in
  onJumpLinksResult then left a stopped, black Video node
  where Play does nothing (state is neither "playing" nor
  "paused") and only Back escaped. jumpEpisode now banks
  the current position first (the fall-through pattern),
  and the failure paths restart the CURRENT episode from
  that position behind the error dialog
  (recoverAfterFailedJump, scene-guarded; the queue still
  describes the current episode because it is only replaced
  on success).
- **Layout polish:** ellipsizeMode="on" added to the three
  long-text single-line labels that hard-clipped (Details
  title "name - release", Grid "Results for: <query>", Home
  status line). The Details raw-reply strip's per-entry cap
  drops 160 -> 120 chars so all four reply kinds fit the
  strip's fixed height in one photo; the full body remains
  one * press away on the DebugScreen. All other labels
  verified: fixed boxes clip internally, nothing overflows
  its row, credit lines fit.
- **Conformance re-read (apk/API_CONFORMANCE.md):** most
  DIVERGES rows are stale against the shipped tree (history
  path/units/title_type, favorite enum, jump code keying,
  non-2xx envelope message - all already aligned during
  V6). One live item aligned: the channel-only
  `Accept: application/json` header is removed from
  ApiTask - the app's GET helper sends only the User-Agent,
  and the service provably serves that client without an
  Accept header. (This re-opens one entry from the "owned
  set" summary above deliberately: the conformance entry
  itself never marked it deliberate, and exact header
  parity with the reference client is the safer side.)
  Explicitly passed, with reasons: home envelope 3/4
  (deliberate, defended in code - only 401/403 proves the
  session over, and every other screen clears on 3/4);
  history-save 3/4 session check (tearing down playback
  mid-stream over a background write is disproportionate;
  a dead token is caught at the next user-facing fetch);
  error -1 (same outcome class - the message is shown);
  UrlEscape tail (apostrophe %27 vs OkHttp's raw ') -
  already a pinned, documented decision, and both forms
  decode identically server-side.
- **Dead Play key on a series whose seasons are still
  loading (DetailsScreen):** onPlayPressed's series branch
  did nothing at all until seasons arrived. It now shows
  "Loading seasons..." while the fetch is in flight (the
  seasons slot is non-empty exactly then); a failed load's
  own status message is never overwritten.

## Polish log (post-00009, each item verified by a full
## suite run + zip diff before the next began)
- **Envelope variants completed:** EnvelopeError now also
  accepts a Boolean error field (true = error), alongside
  the numeric and string-numeric forms. Reason: a
  string-typed envelope was the known stub-disguise; the
  Boolean form is the last JSON type the field could take.
  Two assertions pin both directions (true errors, false
  does not).
- **Transport error copy, couch-readable:** ApiTask's
  messages rewritten — "The service answered with an error
  (HTTP n).", "Connection problem: <reason>" (or a plain
  check-your-connection line when no reason is reported),
  "The service took too long to answer. Check your
  connection and try again." The technical detail still
  lives in the debug stash/strip; the dialogs speak plainly.
- **Details raw strip geometry:** lines trimmed to 160
  chars and the strip given real height (86px, status moved
  to y690) so the detail + links lines are both actually
  readable in one photo instead of clipping at two lines.
- **Player timer hygiene:** when the fallback chain is
  exhausted and the error dialog opens, the history timer
  stops — no pointless progress writes behind the dialog.
- **Tags envelope parity:** onTagsResult took the same
  silent-degradation path the auditor flagged in seasons —
  an envelope refusal became an empty category list. It now
  surfaces the message, with the 3/4 session-clear, matching
  search results exactly.
- **Episode row fallback:** an episode record with no name
  rendered as a bare number in the picker; it now falls back
  to "Episode N".
## Conformance round (apk/API_CONFORMANCE.md + APP_INVENTORY.md)
The conformance table confirmed every READ path (detail,
links, seasons, series-links, search, code keying,
links-at-open) and clustered the divergences in writes and
positioning. All routed fixes are in:
- **History time units are MILLISECONDS on the wire**
  (the channel sent/scaled seconds — a 1000x divergence
  poisoning cross-client resume in both directions).
  Conversion lives only in Parser.brs MsToSeconds /
  SecondsToMs, applied at the save payload and at every
  resume-read consumption. Pinned by assertions.
- **History read path shape:** was the literal
  "history/2/..." (the channel's internal series type —
  a path no app request ever uses). Now
  history/{is_series}/{code}/{episode_number} with
  is_series 0 (movie) / 1 (series), the builder taking
  the segment as a parameter. ApiHistoryPosition's
  signature changed accordingly — TEST TEAM: the pinned
  assertion was updated to the new shape, plus a movie
  form added.
- **Movie resume source:** the channel read the detail
  record's continue_watching_time — a field the app
  NEVER reads (zero call sites), its wire value
  unproven. Movies now resume via the app's own route:
  the continue_watching flag marks a Continue title,
  and Play fetches history/{0}/{detail code}/{0} first
  (fetchMovieResume / onMovieResumeResult, chaining
  with the links state exactly like episode resume).
  DetailFields still extracts the field (faithful map);
  nothing consumes it.
- **title_type enum on both POST bodies:** the app
  files history saves and favorite writes by is_series
  (0 movie / 1 series); the channel sent its internal
  1/2/3, a silent misfiling risk (the favorite label
  flips locally first). Both payloads now map to 0/1.
  Live favorites send 0 with stream_id carrying the id.
- **History-save title_id (S1.14):** series saves key
  off the DETAIL record's title_id, movie saves off
  the detail record's own code — computed at detail
  load as m.saveTitleId and carried in the play spec;
  the spec also gained videoId (the home code) so the
  two keys can never be conflated again. That
  conflation was live: the player's jump fetches keyed
  off spec.titleId — they now key off the links
  reply's own `code` (spec.seriesCode, refreshed from
  every links reply; the app's exact keying), falling
  back to the home code. Jumped episodes still save
  episode_id 0: the links reply carries no episode id
  (only next/previous season+number), so no better
  value exists; resume keys off the episode number.
- **Non-2xx envelope visibility:** ApiTask now appends
  the retained body's own envelope message to the
  user-facing error text (previously the server's words
  sat only in the debug strip while the couch read a
  generic HTTP line). Parser.brs is now imported by
  ApiTask for this.
- **UrlEscape trimmed to OkHttp's canonical segment
  set:** controls, space and  " # % / ? < > \ ^ ` { | } [ ]
  encoded; the rest printable stays raw (apostrophe
  included, where the old superset sent %27); non-ASCII
  encoded as UTF-8 bytes. TEST TEAM: the "star wars &
  more!" pin changed accordingly (& and ! now raw).
- **Config comment hygiene:** the series-links
  "ASSUMPTION" comment is graduated to CONFIRMED
  (S1.12) — no stale assumption markers in the tree.
- **Deliberate divergences, owned (accepted by
  conformance/QA, not defects):** home envelope 3/4
  does not clear the session (details/search/tags do);
  the generic -1 handling vs the app's dedicated error
  screen; the extra Accept header; history saves every
  15s plus a final save vs the app's 30s loop; history-
  save results are not session-checked; PickStreamUrls
  harvests a superset of the app's single pick (the
  fall-through chain); details render when links fail
  (the app couples them); wrapper/alias-tolerant
  parsing where the app fail-parses. Favorites action
  semantics: the app's action int is 1 = save, 0 = remove
  (the inventory originally stated this inverted;
  corrected 2026-11-26, see apk/FAVORITES_TIEBREAK.md);
  the channel takes a boolean `save` instead and its
  endpoint switch matches the app's per intent; favorites
  token-in-path remains an app-consistent assumption
  (history's is trace-confirmed). Error 2 is inferred
  as missing/invalid auth (the app's live probe body);
  our handling treats it as a generic refusal with the
  server's message shown.
## Flows-2 verification (apk/V6_FLOWS_2.md)
- **Login error 7 (account locked, inferred):** verified
  against LoginScreen.onLoginResult — the handler has NO
  code-specific branching: any envelope refusal, 7
  included, is shown verbatim via setError(err), and
  nothing in the login flow force-logs-out (there is no
  session to clear yet). Matches the app's lock-screen
  message behavior with no special handling. No change.
- **Favorites surface:** the flows-2 trace confirms the
  app has NO favorites list endpoint — state is per-title
  via the detail record's is_favorite with an optimistic
  details-screen toggle. Verified the channel matches
  exactly: the only favorites code in the tree is the
  ApiFavorite save/remove write and the DetailsScreen
  toggle (state from is_favorite, optimistic flip). No
  locally-built favorites list, row, or screen exists —
  nothing beyond the app to flag. (The traces'
  save/remove action values were tiebroken in
  apk/FAVORITES_TIEBREAK.md: 1 = save, 0 = remove. The
  channel never used the action int — ApiFavorite takes
  a boolean and builds save/ and remove/ URLs directly
  — so the channel was CLEAN either way; no code
  impact.)
- Live TV's full trace (guide/stream chain) is on file
  for when Skye un-parks it; no action this build.
- Spirit's corruption check on this cycle (SPIRIT_CHECK_V6.md)
  found NO code findings — documents only, all since
  corrected by their owners (QA checklist, evidence errata,
  memory entry). A QA pass against the current package is
  running; any routed FAILs are in-scope until the freeze.

## The hardware result that drove this round
V5.1 (build 00006): **titles load** — the task-attach fix and the
hand-built poster wall work. But clicking a title showed **no
description, no details, and no playable stream**. Skye's
narrowing, which this round treats as the primary defect
statement: she WAS able to browse — directional movement on
the wall works — but **selecting a title at all didn't work**.
Live TV was explicitly out of scope for this round (later fix).

## Selection audit (suspect #1, per Skye's narrowing)
The entire click path was audited first-hand — Home and Grid
wall handlers, selectFocused, the navigate chain, Details
instantiation:

- **Key delivery is proven, not suspected.** Arrows move the
  wall frame on hardware, and arrows are handled by the same
  screens' onKeyEvent that handles OK — so the screen node
  holds focus and receives keys. PosterCells are plain Groups:
  never focusable, never SetFocus'd, they cannot intercept.
  Wall rebuilds on window shift replace child nodes only;
  focus lives on the screen and cannot be stranded by them.
- **The OK branch itself is correct on paper:** the key string
  is "OK" (Roku's documented casing — arrows are lowercase,
  OK is not), handled on press only (`if not press return`),
  index math in selectFocused is clamped on both axes in
  moveFocus (no out-of-bounds path), the params AA is flat
  (int/string/bool — FormatJson-safe), the navigate name map
  resolves "details" → "DetailsScreen", and every FindNode id
  in DetailsScreen.init matches its XML.
- **The one silent sink in the chain:** MainScene.navigate
  did `if node = invalid then return` — if the DetailsScreen
  component fails to instantiate on device for any reason
  (a device-only init fault is exactly the class desktop
  validation cannot see), an OK press produced *literally
  nothing*: no screen, no dialog, no status change.
- **What else could eat an OK press, for the record:** a
  scene-level dialog (e.g. the boot service-check notice)
  captures all keys while open — but it would eat arrows too,
  and browsing works, so it is not the standing cause; a
  late-arriving notice could still eat one individual press.
  After pressing Up into the menu bar, OK belongs to the menu
  button by design.

**Hardening shipped (selection is now responsive by
construction):**
1. navigate() no longer fails silently — an uninstantiable
   screen produces a visible "That screen could not be
   opened." dialog.
2. Home and Grid selectFocused paint **"Opening <title>..."**
   into the status line BEFORE navigating, and Home guards
   getScene(). An OK press now ALWAYS changes something
   visible immediately; if a future photo shows "Opening..."
   stuck on the wall, the break is proven to be downstream
   of the key handler, and if the details screen opens, it
   paints title/cover/year from the params instantly
   (setParams, as designed in V5) while the fetch fills in
   description and stream.

**Hardware test script addition:** press OK on a title and
report whether ANYTHING visibly changes. Outcomes: details
opens painted → selection chain works, judge the fetch by
the strip; "Opening..." appears but no screen → navigation
instantiation is the break, photograph it; error dialog →
read it; nothing at all changes → the OK press never reached
the handler, which would contradict the arrow evidence and
itself be the headline finding.

## What the investigation established (before any code changed)
A full audit traced Details/Player/Grid/Parser/ApiUrls against
apk/V5_EVIDENCE.md and API_SPEC.md and found the details/links/
search wiring **internally consistent**: every DetailFields key
exists in the real VideoDetail record (`name`, `description`,
`release`, `runtime`, `rating`, `imdb_vote`, …), the id chain
keys off the home item's `code` (the detail-flow trace,
apk/V6_DETAIL_FLOW.md, confirms ALL details-flow calls use the
HOME item's code — the detail record's own code is never used),
the play-spec keys match PlayerScreen's reads, and the token
path is identical to Home's (which works). So V6 is not a
rewiring; it is the set of verified defects and evidence gaps
below, each folded in from the auditor, the research desk, or
the APK traces.

## The correction that reversed a planned feature
V6_QUEUE item 1 proposed a detail-record stream fallback
(detail `uhd`/`hd`/`sd` merged into the play chain), based on
V5_EVIDENCE §3(c). The detail-flow trace
(**apk/V6_DETAIL_FLOW.md**) overturned that reading at
instruction level: **VideoDetail.sd/hd/uhd are "1"/"0"
availability FLAGS** — both app consumers parse them with
`Integer.valueOf()` to gate the WATCH NOW buttons (a URL value
would crash the app), and DetailsToPlayerTransition copies ONLY
the VideoLinks fields to the player. **The fallback was dropped
before implementation.** Had it shipped, the play queue would
have contained the string "1". The only playable URLs are the
links reply's `sd_link`/`hd_link`/`uhd_link`. The planted
contract test for the fallback was replaced by the test team
with tests/test_v6_detail_flags.brs, which pins the corrected
contract (a detail record yields zero stream candidates; flags
never leak into the chain) and passes. Fixtures were corrected
to the flag shape.

## Changes in V6

### Critical: error bodies and failure reasons now survive (ApiTask)
`roUrlTransfer.RetainBodyOnError` defaults to **false**: on any
non-2xx reply the body was discarded, so a detail/links refusal
arrived as an empty string, indistinguishable from a network
failure — the exact shape of the V5.1 symptom. ApiTask now calls
`RetainBodyOnError(true)` and captures the async event's
`GetFailureReason()` into a new `failureReason` task field on
every event. Details/Grid handlers append it to the debug stash
and the raw strip. **With the fallback dead, an empty links
chain means the links FETCH is the suspect** — the next
hardware test's strip now shows the HTTP code, the failure
reason, and the server's own error body in one photo, dividing
"server refused" from "network died" definitively.
(Research note: research/002-playback-and-fetch-failure-modes.md)

### Details screen
- **Links are fetched at details OPEN, not on Play** (the
  app's flow: detail → links in one pass when the screen
  opens). Play is then instant; a links failure becomes
  screen state immediately — the Play button renames to
  "Unavailable" and the status line carries the server's
  message, gated also on the detail record's watch flags
  (uhd/hd/sd == "1": if none is set, "No watch options were
  returned for this title."). Pressing Play while the fetch
  is in flight queues behind it; pressing it after a failure
  retries.
- **Refusals are prominent.** Every detail failure (task
  error, unreadable body, envelope refusal, nameless record)
  is written into the DESCRIPTION area as well as the status
  line — a blank screen with a whisper of status text is
  how four rounds read as "nothing was returned".
- **Verbatim text, like the app:** the header is
  name + " - " + release with the release string used AS-IS
  (the app never parses a year out of it); runtime, rating
  and imdb_vote render as the strings the service sent.
  EnvelopeError also accepts a STRING-typed error field
  ("3") — a string envelope previously fell through and was
  treated as a record.
- **A nameless detail record is now a FAILURE, not a stub.**
  The app treats `name == null` as fatal (CallMovieDetail
  throws into its error path and renders nothing —
  apk/V6_DETAIL_FLOW.md). Our screen painted the stub, which
  is precisely what the old "1969 / IMDb NA" display was.
  onDetailResult now stops at "This title is unavailable right
  now." and leaves the record visible in the raw strip.
- **Envelope messages are surfaced, not swallowed.**
  onLinksResult/onLiveLinksResult computed EnvelopeError and
  then showed a generic dialog; they now show the server's own
  message (a refusal IS the diagnosis), and split the
  unreadable-body case out separately.
- **Envelope error 3/4 = session expired** in the details flow
  (detail, links, seasons), matching the app, which force-
  clears the session on those codes: the channel clears the
  token and returns to login with the server's message.
- **onSeasonsResult parity:** it had no debug stash, no
  raw-strip update, and no envelope check (errors degraded
  silently to empty pickers). It now has all three.
- **The raw strip keeps every reply.** It was single-slot —
  the links reply overwrote the detail reply. Each kind
  (detail / links / seasons / live links) now keeps its own
  line; the * debug view also concatenates the seasons body.

### Search: the encoding decision (ApiUrls) — read this, test team
The auditor flagged a real divergence: CallSearch appends the
query **raw in code**, no encoding anywhere
(apk/V5_EVIDENCE.md), while our ApiSearch percent-encoded it.
Mid-round, this build briefly switched to raw to match. The
search trace (**apk/V6_SEARCH.md**) then supplied the deciding
fact: the app appends raw in code but **relies on OkHttp,
which canonicalises the URL when building the request** —
spaces and reserved characters go **on the wire
percent-encoded**. So "raw in code" IS "encoded on the wire"
for the app. The server provably accepts encoded segments (it
receives them from the app every day), while a literal space
inside a roUrlTransfer URL is the one form no working client
ever sends, and the risky form for the transfer itself (an
unencoded space in a request line).
**Decision: wire parity over code parity — ApiSearch keeps
percent-encoding (UrlEscape).** The mid-round raw change was
reverted before packaging.
**Note for the test engineer:** the suite followed the
in-flight raw change for one edit; the search-URL assertion in
tests/test_lib.brs has been set back by Eden to pin the FINAL
behavior (`search/a%20b/TOK`, labelled "wire parity with the
app's OkHttp canonicalisation"). The rest of the search flow
is unchanged and trace-confirmed: bare [Video] array, movies
and series together, no minimum query length, empty query
makes no call — dialog → query → results wall → click-through
to details. One parity addition did land: envelope error 3/4
on search results now clears the session and returns to
login, as it does in the details flow and in the app.

### Player (PlayerScreen)
- **User-Agent parity is now evidence, not speculation.** The
  playback trace (apk/V6_PLAYBACK_FLOW.md) shows the app's
  player sends `User-Agent: viutvapp/1.12 LH` to the stream
  host (the ExoPlayer data-source UA is built from that exact
  string; URLs used verbatim, no cookies/rewriting). The Video
  node runs its own HTTP stack (roHttpAgent), so the content
  node now carries `HttpHeaders: {"User-Agent": ApiUserAgent()}`
  — the only client contract the stream CDN ever sees.
- **PlayStart coercion:** the spec's playStart is a
  LongInteger; PlayStart is a Float field. The assignment now
  coerces explicitly via CDbl (the GetLong lesson: field type
  mismatches are device runtime errors).
- **Error diagnostics:** on Video error, the dialog now also
  carries `errorStr` (the failure category: http / drm /
  mediaerror / mediaplayer) and `errorInfo.dbgmsg`, dividing
  "the CDN refused the stream" from "the player could not
  decode it" in one photo. StreamFormat mapping was
  re-confirmed correct; SubtitleTracks shape ({Language,
  Description, TrackName}) re-confirmed verbatim against
  Roku's Content Metadata doc — no change.
- **Precedence: the app's order, adopted.** The app picks
  exactly ONE source in hd→sd→uhd order (trailer excluded).
  An earlier V6 draft kept a uhd-first chain as a deliberate
  divergence; Skye's playback release blocker overruled it —
  QualityOrder is now ["hd_link", "sd_link", "uhd_link"], the
  app's precedence, and the chain still falls through on
  Video error (the app has no fall-through; that robustness
  stays ours). The test assertions that pinned uhd-first were
  re-pinned to the app order in this build — test team, see
  tests/test_lib.brs and tests/test_v6_detail_flags.brs.
  The app has NO guard for all-empty links (it plays an
  empty source set and errors); our explicit "No playable
  URL was provided" dialog is better — kept. History saves
  run every 15s (app: 30s) — fine. The trace also confirms
  save/history carries the token in the PATH (former
  assumption #5 in Config.brs — now confirmed).

## Playback is a release blocker (Skye) — the chain as shipped
links fetched at details open (movies) / episode pick
(series) → candidate chain in the app's precedence
(hd → sd → uhd, trailer excluded) with fall-through on Video
error → Video content carrying the app User-Agent via
HttpHeaders → subtitles attached per the confirmed
{Language, Description, TrackName} contract → on final
failure, the dialog shows errorMsg + errorStr category +
errorInfo debug message. Every link of that chain is
implemented in this build; nothing in it is stubbed.
**What remains unproven until Skye's TV:** how the stream
CDN behaves with the Roku Video node's own HTTP agent
(roHttpAgent) — a different stack from both the app's
ExoPlayer and our roUrlTransfer client. The UA header is
parity with the only client the CDN knows, but header
handling, redirect behavior, and TLS on that stack cannot
be verified from a desk. The diagnostics (errorStr category
divides CDN refusal from decode failure in one photo) are
the mitigation, and they are in.

## Series (fully in scope for V6; only Live TV is parked)
- Series detail comes from the same movie/detail endpoint
  with the series' home code; seasons/v2's ListSeason object
  ({seasons, serie_name, serie_backdrop, serie_overview})
  drives the pickers, and serie_overview / serie_backdrop
  now fill any gaps the detail record left. The series
  overview offers favorites + the episode list — no direct
  watch — as in the app. Seasons fetch failures are visible
  (stash + strip + envelope), per the auditor's finding.
- **Episode quality chooser:** when an episode's links carry
  BOTH hd_link and sd_link, a two-option HD/SD dialog opens
  before playback (uhd is not offered for episodes), exactly
  as the app behaves; otherwise playback starts directly.
  The chosen quality heads the chain, the rest fall through.
- **Player next/previous episode:** when the links reply
  carries next_episode_*/previous_episode_*, FF/RW — and
  Up/Down, the reliable path, since the Video node consumes
  FF/RW for trickplay on several models — jump episodes:
  progress is saved, the target's resume position and links
  are fetched, and playback continues in place.
- **History-path correction:** the resume fetch is
  history/{is_series}/{code}/{episode_number} per the
  traces — an earlier build sent {title_id}/{season}/
  {episode_id} on a positional guess. ApiHistoryPosition and
  Config.HistoryPositionPath now build the app's shape;
  history SAVES still key title_id/episode_id off the
  episode record (jumped-to episodes save episode_id 0 —
  the links reply carries no episode_id — while their
  resume works via the episode number).

## Verification
- `tests/run_tests.sh` fully green: bsc **0 errors**; **167
  assertions** across the library suite and the V6 flags
  contract stage, all passing — including fixture-based
  assertions built field-for-field from the Android models
  (detail record, full/empty links replies, search results,
  the ListSeason object), the corrected history-position
  URL, the string-typed and Boolean envelope cases, and the
  search URL assertion pinning the final encoded
  (wire-parity) form.
- Structural stages still enforced: every ApiTask is attached
  before RUN (the V5 root-cause regression guard), plus
  eight cycle-3 guards pinning the hardware-walk fixes
  (player retry, seasons retry, detail gate, strip height,
  search Cancel) in tests/run_tests.sh.
- Package verified: zip contents diffed byte-identical to the
  source tree (excluding bsconfig.json and the bsc out/
  staging dir, deliberately not shipped); manifest
  build_version=00012 in both the zip and the source tree.
  viu-channel.zip: 76,986 bytes, packaged 2026-11-26
  13:44:17 EST; diff clean, no bsconfig.json or out/ entries
  in the zip.

## Freeze — 2026-11-26, 13:44 EST (2:00 PM deadline)
Build frozen at 00012: the only change at freeze was the
manifest bump 00011 → 00012; no code changed. Final
verification on the frozen tree: bsc 0 errors, 167
assertions, ALL TESTS PASSED; zip 76,986 bytes, diff
byte-identical to channel/ (bsconfig.json and out/
excluded), manifest 00012 in zip and source. The tree is
frozen — no further edits before the 2:00 PM wrap-up.

## What remains unproven — plainly
Everything on-device, as always; Eden's grades certify code,
not televisions. Specifically:
- Whether the detail/links fetches succeed on Skye's TV now —
  and if they still fail, the strip (HTTP code + failure
  reason + retained error body) plus the player's error
  category will identify the layer in ONE test instead of
  four rounds of guessing.
- Whether search returns results on device. The encoding
  question is settled analytically (the encoded form is the
  app's own wire form), so any remaining search failure would
  point at the results handling, not the query — and the grid's
  debug stash (now carrying the failure reason) covers it.
- Whether streams actually play, and whether the CDN accepts
  the app User-Agent from the Video node's stack.
- Live TV was out of scope this round by Skye's instruction;
  its handlers received only the shared fixes above (error
  surfacing, failure-reason stash), no live-specific work.
- Finishing a title saves cur_time = total_time in the
  save/history POST - app parity, observed in the hardware
  walk (V6_HARDWARE_WALK.md defect 6) and deliberately
  left as-is. If the service keeps a fully-watched title
  in Continue Watching, the next Resume would fetch that
  position and PlayStart would land at the very end, so
  playback would immediately finish again; whether it
  bites depends on service-side Continue semantics the
  code cannot see.
