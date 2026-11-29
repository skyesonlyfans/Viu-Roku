# V7 Notes — build 00013

## The id-0 root cause

Build 00012 worked on the home wall (24 rows, 2306 titles) but every
title click failed with `GET movie/detail/0` and an empty stub record.
The cause is a device-only BrightScript semantic the host test
interpreter does not reproduce: on Roku OS, an **unquoted** key in an
associative-array literal is stored **lowercase**. `FormatJson` therefore
serialized the navigation params as
`{"videoid":39617,"isseries":false,...}`, and `MainScene`'s
`ParseJson(paramJson)` returns a **case-sensitive** AA by default, so
`DetailsScreen`'s `GetInt(params,"videoId")` / `GetBool(...,"isSeries")` /
`GetBool(...,"isLive")` / `GetStr(...,"liveUrl")` all missed and defaulted
to `0/false/""`. Every click, from every screen, converged on
`movie/detail/0`. The same defect corrupted the playback spec serialized
in `DetailsScreen.startPlayback` (`titleId`, `videoId`, `titleType`,
`episodeId`, `streamId`, `playStart`, `seriesCode`, and the
next/previous-episode fields, all read case-sensitively by
`PlayerScreen`), plus the subtitle-track keys nested inside it. The host
`brs` interpreter preserves literal key case, which is why the suite
never saw it.

## What was fixed

### Details / navigation (the id path)
- Every camelCase key in every AA literal that gets `FormatJson`'d is
  now **quoted**, so its case survives serialization on device:
  `HomeScreen.selectFocused` params; `GridScreen.selectFocused` (tags
  branch incl. `tagTitle`, live branch, normal branch);
  `MainScene.handleDeepLink`; the Home menu navigations. A full
  `FormatJson` audit of `channel/` found no other navigation payloads
  (API POST payloads in `ApiUrls`/`PlayerScreen`/`DetailsScreen` already
  use lowercase snake_case wire keys, which are unaffected).
- Defense at the receiver: `MainScene` `navigate()` now parses params
  with `ParseJson(paramJson, "i")` (case-insensitive), so even a
  differently cased key from any future sender cannot silently zero an
  id. Verified accepted by bsc (0 errors).
- Fail loud: `DetailsScreen.setParams` — if `videoId <= 0` and
  `liveUrl = ""`, it issues **no** detail/seasons/live-links request,
  paints "This title could not be opened (missing id)." in the status
  and description areas, and Play re-states the reason instead of
  fetching. A dropped id can never again become a `detail/0` request.

### Playback
- `DetailsScreen.startPlayback` spec: all keys quoted; the conditional
  neighbourhood keys (`nextSeason`, `nextEpisode`, `prevSeason`,
  `prevEpisode`, `seriesCode`) are added by **bracket assignment with
  quoted names** (`spec["nextSeason"] = ...`) instead of dot assignment.
- Subtitle tracks: `ExtractSubtitles` (Parser) and `PlayerScreen`'s
  track rebuild now quote `TrackName`/`Language`/`Description`, which
  ride inside the serialized spec.
- `PlayerScreen` spec mutations (fall-through/retry position banking,
  jump rebuild: `playStart`, `seriesCode`, `episodeId`, `season`,
  `title`) use bracket assignment with quoted keys, so later
  case-sensitive `Get*` reads see the intended spelling.
- `Parser.VideoToAA` / `DetailFields` quote their camelCase keys
  (`videoId`, `isSeries`, `isLive`, `liveUrl`, `titleId`) at the source.

### Search
- No wire change (V6 already matched the app: `GET search/{query}/{token}`,
  bare `[Video]`, same `code`). Search results flow through the same
  fixed nav-params path as home items; a new end-to-end assertion pins a
  parsed search-fixture item to `movie/detail/39617` — never `/0`.

### Live TV (now per the app, apk/V6_FLOWS_2.md §5.2/§5.3)
- New `ApiEpgTags(token)` → `GET https://api.viu.rs/epg_tags.php?token={token}`
  (bare `[Tag{displayname, parameter_name}]`).
- `ApiEpg(token, tag)` now builds
  `epgjson.php?token={token}&tag={UrlEscape(tag)}` (the app's
  `CallGetEPGV3` shape).
- `GridScreen` mode `live`: first fetches the tags and shows them as a
  TextCell list (sub-mode `m.liveStage = "tags"`); picking a tag loads
  that tag's EPG into the same screen (`m.liveStage = "channels"`,
  `m.tag` set) and shows PosterCells (channel name + `stream_icon`,
  with `current_show` appended to the title text when present). Picking
  a channel keeps the existing flow (Details with `isLive`, stream
  resolved via `live-tv/links/{stream_id}` at Play; the EPG item AA
  keeps `videoId` from `stream_id`).
- If the tags fetch fails, is unreadable, is an envelope error, or
  returns no usable tags, the screen falls back to the unfiltered EPG
  (`ApiEpg` with tag `""`), so Live TV still attempts to load.

### Tests / guards
- New structural stage in `tests/run_tests.sh`: fails if any audited
  camelCase key (`videoId, isSeries, isLive, liveUrl, tagTitle, titleId,
  titleType, episodeId, streamId, playStart, seriesCode, nextSeason,
  nextEpisode, prevSeason, prevEpisode`) appears as an **unquoted**
  AA-literal key in `channel/components/*.brs`, and pins
  `ParseJson(paramJson, "i")` in `MainScene`. The grep pattern was
  verified against a synthetic old-style snippet in /tmp (it fires
  there, including on multi-line literals) and passes on the fixed tree.
- New assertions in `tests/test_lib.brs`: home-row items carry
  `videoId` (= fixture code, two items); the serialized nav params for a
  home item contain the exact substring `"videoId":11` and round-trip;
  the same for a search item (`"videoId":39617`); exact URLs for
  `ApiMovieDetail`, `ApiMovieLinks` (existing), `ApiSeriesLinks`
  (existing), `ApiLiveLinks`, `ApiEpg` with/without tag, and
  `ApiEpgTags`. (The one old `ApiEpg("TOK")` assertion was updated to
  the new two-arg signature/shape.)

## Verification

- `tests/run_tests.sh`: **bsc 0 errors**; **179 checks green**
  (171 library assertions — 162 in `test_lib.brs` + 9 in
  `test_v6_detail_flags.brs` — plus the 8 cycle-3 structural guards;
  the attach-before-RUN and camelCase structural stages also pass).
  That is the 167 pre-V7 checks plus 12 new assertions.
- Manifest `build_version` bumped to **00013**.
- Preserved, untouched: the hand-built poster walls, red `#FF3131`
  focus frames, "Created by @SkyeProbably on Instagram" menu credit,
  DebugScreen, and token masking (no raw token in any label/debug
  string; debug paths still show `***`).

## Unproven on hardware

Everything below still needs Skye's TV (build 00013 has not been
sideloaded yet):

- That quoted literal keys + case-insensitive receiver parsing actually
  restore the id on Roku OS (the root-cause mechanism is traced from
  device semantics and the 00012 hardware symptom; it cannot be
  reproduced under the host interpreter).
- Details open end-to-end: detail/links/seasons replies for a real
  clicked title, Play, resume, episode picking, quality chooser,
  next/previous-episode jumps, subtitle rendering.
- Live TV: the `epg_tags.php` list rendering, per-tag EPG loads, the
  empty-tag fallback, and live playback via `live-tv/links`.
- Search results → details on device (same shared nav path as home).
- Deep-link launch into details.

## Eden grade / package

Eden graded V7 in two rounds. Round 1: **93/100 FAIL** — the
root-cause fix itself verified complete, but (1) the camelCase
structural guard did not scan channel/components/lib/*.brs and
missed TrackName/Language/Description/tagValue in its key list,
(2) Parser.DetailFields still emitted unquoted camelCase keys
(watchUhd/watchHd/watchSd/watchTrailer/isFavorite/
continueWatching/continueTime), and (3) GridScreen.onLiveResult
lacked the invalid-body/envelope (3/4 session-clear) handling
its sibling handlers have. All three were fixed in a bounded
revision round (suite still 179 green, bsc 0 errors, verified
independently by the coordinator). Round 2: **96/100 PASS**
(Correctness 29, Completeness 19, Edge Cases 14, Security 15,
Readability 10, Verification 9 — her deductions both note the
one honest limit: the device case-lowering mechanism cannot be
reproduced on the host interpreter, so the guard pins source
shape, not device behaviour).

Package: build 00013, viu-channel.zip (78,788 bytes, 36 files),
md5 **629a3aad17308eb9455ca6d724a5d9ff**, packaged 2026-11-27
after the PASS and verified byte-identical to the channel/
source tree (unzip + diff -r clean; only the documented
exclusions bsconfig.json and channel/out/ are absent, as in
every prior build).
