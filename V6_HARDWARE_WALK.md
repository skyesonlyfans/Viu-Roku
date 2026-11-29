# V6 Hardware Walk — §6 test script simulated against the current code

Verification walk, 2026-11-26, read-only against `channel/` as it stands
(post-QA interim gate, build 00009 tree). Each §6 step is traced the way a
person with a remote experiences it: code path (file:function), what paints,
what the player/requests receive, and the hostile variants (slow network —
every ApiTask has a 20 s ceiling, ApiTask.brs `runRequest` — one request
failing, empty replies).

## Defects found

1. **MINOR — Player: no retry path after the fallback chain is exhausted.**
   `PlayerScreen.brs:onVideoState` (final error branch) stops the history
   timer and shows the error dialog. When the user dismisses it,
   `MainScene.brs:onErrorDialogClosed` refocuses the PlayerScreen and
   `PlayerScreen.brs:onFocusChanged` refocuses the Video node — whose state
   is now stopped/errored. The `play` key handler in
   `PlayerScreen.brs:onKeyEvent` only acts on state `"playing"` or
   `"paused"`, and there is no OK handler, so Play/OK do nothing on a black
   screen; only Back escapes. (The failed-jump path got
   `recoverAfterFailedJump` for exactly this trap; the plain
   chain-exhausted path did not.)

2. **MINOR — Series Details: Play is a dead key after a seasons failure,
   and there is no retry.** `DetailsScreen.brs:onSeasonsResult` error and
   envelope paths set the status text and consume the task
   (`m.seasonsTask = invalid`). `DetailsScreen.brs:onPlayPressed` (series
   branch) only acts when `m.seasons.Count() > 0` or
   `m.seasonsTask <> invalid` — after a failure neither holds, so further
   Play presses produce no feedback and no refetch. The failure message
   stays visible, but the only recovery is Back + re-enter the title.
   (Home has an OK-to-retry path for its load failure,
   `HomeScreen.brs:onKeyEvent`; Details seasons has none.)

3. **MINOR — Race: Play is actionable before the detail reply lands.**
   `DetailsScreen.brs:setParams` paints the stub and the Play button takes
   focus immediately; `onPlayPressed` never checks whether
   `onDetailResult` has run. Pressing Play inside that window:
   (a) a Continue Watching movie starts from 0 — the resume fetch is keyed
   off detail state (`m.needResume`/`m.resumeFetched`) that does not exist
   yet, and `onLinksResult` starts playback with `m.resumeTime = 0`;
   (b) if the in-flight detail reply then arrives as envelope error 3/4,
   `expireSession()` → `resetTo("login")` tears down the whole stack,
   including the just-started player.

4. **MINOR — Raw-reply strip can clip the last reply kind on series
   titles.** `DetailsScreen.xml` gives `rawLabel` height 86 (≈4
   SmallSystemFont lines). `DetailsScreen.brs:showRaw` joins up to three
   kinds for a series title (detail, seasons, links), each up to ~120 body
   chars plus prefix ≈ 2 wrapped lines at 1184 px width — up to ~6 lines
   into a ~4-line label, so the `seasons`/`links` line can be clipped out
   of the one-photo diagnosis the strip exists for. Movies (detail +
   links, ≤4 lines) are borderline-fine.

5. **MINOR — Search dialog: Cancel button and Back key disagree.**
   `GridScreen.brs:onQueryDone`: choosing the dialog's **Cancel** button
   calls `goBack` and pops the whole Search screen to Home. Closing the
   same dialog with the remote's **Back** key (`onQueryClosed` →
   `closeQueryDlg`) merely returns focus to the New Search button.
   Cancel = abandon search entirely; Back = stay. Not a dead-end, but
   inconsistent, and an accidental Cancel throws away the trip into
   Search.

6. **MINOR / server-dependent — Finishing a title saves 100% progress.**
   `PlayerScreen.brs:onVideoState` `"finished"` → `saveHistory(true)`
   with `position ≈ duration`, i.e. `cur_time = total_time` in the
   save/history POST. If the service keeps a fully-watched title in
   Continue Watching, the next Resume fetches that position
   (`DetailsScreen.brs:onMovieResumeResult`) and `PlayStart` lands at
   the very end, so playback immediately finishes again. Whether this
   bites depends on service-side Continue semantics, which the code
   cannot see.

No step in the §6 script breaks, dead-ends hard, or stalls >20 s without
feedback. Every request in every flow is ApiTask-bounded at 20 s and every
wait state has text on screen (status line, "Loading stream...", or a
dialog).

## Step 1 — Movie: Home tile OK → Details → Play → 30 s playback

- **Home OK:** `HomeScreen.brs:selectFocused` sets status
  `"Opening <title>..."` *before* navigating (an OK press always changes
  something on screen), then `MainScene.brs:navigate("details", …)` with
  params built from the item's `code`-derived `videoId`
  (`Parser.brs:VideoId`). User sees the Details stub instantly: title,
  cover, backdrop, year from the clicked item (`DetailsScreen.brs:setParams`),
  status line reads the XML default `"Loading..."`.
- **Requests, in order:** (1) `GET movie/detail/{code}/{token}`
  (`ApiUrls.brs:ApiMovieDetail`, fired by `loadDetail` in setParams);
  (2) on a good detail reply, `GET movie/links/{code}/{token}`
  (`loadLinksAtOpen`, called from `onDetailResult`) — links are fetched
  at open, app-style, not on Play. Both replies land in the raw strip
  under their own kinds (`showRaw("detail"…)`, `showRaw("links"…)`).
- **What paints when:** detail success refines title to
  `name + " - " + release` (release verbatim), meta line
  (runtime / IMDb vote / rating), description, favorite state; a
  nameless record paints "This title is unavailable right now." in both
  status and description (never the 1969 stub); a transport error paints
  the error text in the description area; envelope 3/4 clears the
  session and resets to Login. Links failure at open renames Play to
  "Unavailable" and puts the server's message in the status line
  (`refreshPlayState`); pressing it anyway retries the fetch.
- **Play pressed:** if links are ready, playback starts immediately
  (`startPlayback(m.preUrls[0], …, m.preUrls)`); if still loading, the
  press queues behind the fetch (`m.pendingPlay`) with
  `"Loading stream..."` on screen; for a Continue title the press first
  chains `GET history/0/{detail-code}/0/{token}`
  (`fetchMovieResume` → `onMovieResumeResult`), wire time ms →
  `playStart` seconds. Worst case two sequential 20 s ceilings, feedback
  visible throughout.
- **What the player receives** (`MainScene.brs:playVideo` →
  `PlayerScreen.brs:setParams` → `playCurrent`): the URL chain in the
  app's precedence hd → sd → uhd (`Config.brs:QualityOrder`,
  `Parser.brs:PickStreamUrls`; trailer never a candidate), head URL in
  `content.url`, `StreamFormat` from the URL suffix, `PlayStart` as an
  explicit `CDbl`, subtitles as `content.SubtitleTracks` entries
  {TrackName = the reply's capitalised `URL`, Language = `iso_lang`,
  Description = `display_language`} (`Parser.brs:ExtractSubtitles`), and
  `content.HttpHeaders = { "User-Agent": "viutvapp/1.12 LH" }` — the app
  UA presented to the stream host.
- **30 s of playback — history saves:** `PlayerScreen.xml`'s
  `historyTimer` (duration 15, repeat) starts in setParams for
  non-live titles, so saves fire at ~15 s and ~30 s of wall-clock
  playback (plus on Back, on finish, on episode jump).
  `PlayerScreen.brs:saveHistory` POSTs `save/history/{token}`
  (`ApiUrls.brs:ApiSaveHistory`) with body
  `{title_id, title_type: 0 (movie) / 1 (series), episode_id,
  cur_time: ms, total_time: ms}` — seconds→ms via
  `Parser.brs:SecondsToMs`; `title_id` is the history-save key chosen in
  `onDetailResult` (detail record's own `code` for movies). A save is
  silently skipped while the Video node still reports duration 0
  (early HLS), and a failed save never interrupts playback
  (`onHistorySaved` is fire-and-forget; next tick retries). On a Video
  error mid-playback the next chain URL is tried from the *current*
  position (position banked into `spec.playStart` first); only the last
  URL's failure surfaces the dialog (see Defect 1).

## Step 2 — Series episode: Details → seasons → pick → play → jumps

- **Details → seasons:** detail success with `isSeries` calls
  `loadSeasons` instead of the movie links fetch:
  `GET seasons/v2/{code}/{token}` (`ApiSeriesSeasons`).
  `onSeasonsResult` tolerates the real ListSeason shape
  (`{seasons, serie_name, serie_backdrop, serie_overview}` — overview and
  backdrop backfill the detail's gaps), renders the season LabelList,
  and auto-shows season 0's episodes (`showEpisodes(0)`). Focus moves
  Down from the action buttons into seasons, Right into episodes —
  with an explicit guard so a season with zero episodes never strands
  focus on an empty list (`onSeasonSelected`, `onKeyEvent`).
  Hostile: seasons transport error / unreadable / envelope → status
  text ("Could not load seasons." or the server's message; 3/4 →
  session reset). See Defect 2 for the retry gap.
- **Episode pick** (`onEpisodeSelected`): status `"Loading stream..."`,
  then two chained requests — (1) `GET history/1/{episode-code or
  series code}/{episode_number}/{token}` for *this episode's* resume
  position (any failure just means start at 0), then (2)
  `GET series/links/{series code}/{season}/{episode}/{token}`
  (`Config.brs:SeriesLinksPath` — the episode record's own
  season/episode numbers).
- **Chooser:** if the links reply has BOTH `hd_link` and `sd_link`, a
  "Choose Quality" StandardMessageDialog offers HD/SD (uhd not offered
  for episodes, app parity); the pick heads the chain with the other
  candidates behind it as fall-through (`onQualityChosen`). Backing out
  of the chooser restores focus to the episode list and plays nothing
  (`onQualityClosed`). If only one quality exists, playback starts
  directly. Links failure with a pick waiting → the server's message as
  a dialog (`linksFailed`).
- **Play:** `startPlayback` hands the player the chain, this episode's
  resume `playStart`, `episodeId`, season, and the reply's
  next/previous episode neighbourhood plus the reply's own `code` as
  `seriesCode` for jump fetches.
- **Next-episode jump** (`PlayerScreen.brs:jumpEpisode`, FF or Up;
  RW/Down for previous): saves current progress as final, banks the
  current position, stops the Video node and timer, then chains the
  target's history position → its series/links → rebuilds the spec and
  `playCurrent`, timer restarted. (The reply carries no episode_id, so
  a jumped episode's history saves key `episode_id: 0`; its resume
  still works because resume keys off the episode *number* — noted in
  the code, accepted.)
- **FAILED jump — what recovers:** transport error, unreadable reply,
  envelope error, or an empty stream list each show a dialog
  ("That episode is unavailable right now." / "No playable stream was
  returned for that episode." / the transfer's message) and then
  `recoverAfterFailedJump` restarts the *current* episode from the
  banked position behind the dialog, timer restarted — the viewer is
  never left on a stopped black player. Dismissing the dialog returns
  focus to the playing Video node.

## Step 3 — Search: menu → Search → New Search → dialog → results → play

- **Entry:** Home menu Search button (`HomeScreen.brs:onSearch`) →
  `navigate("grid", {mode:"search"})`. `GridScreen.brs:setParams` shows
  the New Search button, sets `m.focusTarget = "newSearch"`, status
  "Press OK on New Search and type a title." Crucially, **no dialog is
  created in setParams** — the v1–v4 failure mode. The KeyboardDialo
...[truncated 2085 chars]