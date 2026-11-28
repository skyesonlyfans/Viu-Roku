# api.viu.rs — wire spec recovered from the Android app (v12)

Method: androguard static analysis of `com.viu.viuapp` (viu-1.12),
class `com.viu.viuapp.api.HttpApiCalls` + `model/*` field layouts.
This is the contract the Roku channel is built against.

Corrected 2026-11-26 against the instruction-level traces
(`apk/V6_DETAIL_FLOW.md`, `apk/V6_PLAYBACK_FLOW.md`, `apk/V6_SEARCH.md`,
`apk/API_CONFORMANCE.md`, `apk/APP_INVENTORY.md`). Anything not
established by those traces is marked UNVERIFIED, not deleted.

## Transport rules (verified in bytecode)

- Base: `https://api.viu.rs/api/4/`
- Every API request carries header `User-Agent: viutvapp/1.12 LH`
  (OkHttp `addHeader` in both GET and POST helpers). It is the **only**
  header the app's GET helper adds — no Authorization header, no
  cookies, no signing. (The channel matches: it sends only the
  User-Agent on GETs, like the app. It previously also sent an
  `Accept: application/json` header with no app counterpart;
  that channel-only header was removed in V6 polish cycle 2 for
  app parity.)
- GET calls take the session **token as the final URL path segment**:
  `GET {endpoint}/{ids...}/{token}` (StringBuilder: base + token).
  POST calls likewise append the token to the URL path after the
  endpoint — confirmed app-wide for every POST (save/history,
  save/favorite, remove/favorite, save/stream/favorite,
  remove/stream/favorite, save/livetv/history,
  save/livestream/error). The token never travels in a header. The
  only exceptions are the root EPG scripts, which take `?token=` as a
  query parameter (`epgjsonV2.php` takes none).
- Responses are JSON, mapped with Gson; there is no `@SerializedName`
  anywhere in the app, so every JSON key is the Java field name
  verbatim, case-sensitive (including `Subtitles.URL`).
- **Reply shapes are bare.** Success replies parse directly as the
  target model or a bare array of it — no wrapper/envelope object on
  any call. The `{error, message}` envelope (`ExceptionSesionToken`)
  is the **failure shape**: it is only re-parsed from the body in the
  catch path, after the primary Gson parse fails or a validation
  check throws (e.g. detail `name == null`). `error`/`message` also
  exist as ordinary fields on some models (Video, VideoLinks,
  Sorting), but nothing is enveloped on the success path.

### Error codes (the app's consumer idiom, identical in every traced UI task)

| `error` | App behaviour |
|---|---|
| 0 / absent | Success |
| **3 or 4** | Session-expired: `MainActivity.ClearSession()` — forced logout, back to login. No silent retry or refresh exists. (The individual meanings of 3 vs 4 are UNVERIFIED — both are treated identically everywhere.) |
| **−1** | Generic error screen (`MainActivity.SendErrorScreen(...)`). −1 is also the value `CallHome` sets itself when the body is null (transport failure). |
| **2** | INFERRED missing/invalid auth parameters — from a live unauthenticated probe of `home/` and `checkservice/` returning a plain-text body "Error 2" (2026-11-26). Not read at instruction level. |
| Any other nonzero | Silent return — the screen stays blank/dead with no message. (A port that surfaces the server's `message` here is deviating deliberately.) |

Null body on any call → the call throws
`Exception("Can not perform action, please check your internet connection!")`
(`CallLogout`'s text differs: "Something was wrong, please check your
internet connection!") and the failure funnels into the same
envelope path.

## Login

- `POST /api/4/authenticate` (no trailing slash), JSON body
  `{"user": <email>, "password": <password>}` (model
  `LoginApiCallRequest{user,password}` — those are the only fields;
  no email-named field, no device info).
- Response `LoginApiCallResult{error:int, message:string,
  token:string}`. On success, keep `token`; never persist password.

## Endpoints used by the channel (app method → call)

Methods marked **dead** exist in `HttpApiCalls` but have zero UI call
sites in the app; they are recorded for completeness and must not be
treated as live contract.

| App method | Request | Response model (JSON keys) |
|---|---|---|
| CallStatusServices(arg) | GET `checkservice/{arg}` — one String argument is appended after the base (INFERRED: the token) | `StatusServices{message1, message2, message3}` |
| CallLogin | POST `authenticate` | `LoginApiCallResult{error, message, token}` |
| CallAccountInfo(token) | GET `accountinfo/{token}` | `AccountInfo{Username, First_Name, Last_Name, Your_Premium_Status, Premium_Expires_on, Account_Created_on}` |
| CallLogout(token) | GET `logout/{token}` | `LogoutResponse{operation}` |
| CallHome(token) | GET `home/{token}` | `[ {header, highlight, items: [Video]} ]` (bare array of HomeRow) |
| CallList(a, page, b, c, d, token) | GET `list/{a}/{page}/{b}/{c}/{d}/{token}` — positions and types verified; which of b/c/d is genre vs alphabet vs sort is UNVERIFIED | `ListItem{items: [Video], page}` (bare object) |
| CallMovieList(a, token) — **dead** | GET `list/movies/{a}/{token}` | `[Video]` |
| CallMovieSorting(token) — **dead** | GET `getMovieSorting/{token}` | `[Sorting{tag, title, error, message}]` (bare array). Note: the channel's category tags come through this shape in the spec's earlier reading; the live UI path is UNVERIFIED |
| CallSearch(query, token) | GET `search/{query}/{token}` (see Search below) | `[Video]` (bare array) |
| CallMovieDetail(code, token) | GET `movie/detail/{code}/{token}` | VideoDetail (below), bare object |
| CallMovieLinks(code, token) | GET `movie/links/{code}/{token}` | VideoLinks (below), bare object |
| CallSeriesList(code, token) | GET `seasons/v2/{code}/{token}` | ListSeason (below), bare object |
| CallSeriesSeason(code, token) — **dead** | GET `seasons/v2/{code}/{token}` (same URL as CallSeriesList) | `[SeriesSeason]` (bare array). The method has no catch handler at all |
| CallSeriesEpisodes(title, code, season, token) — **dead** | GET `episodes/{code}/{season}/{token}` (title is NOT in the URL; it stamps each result's tagline/season client-side) | `[VideoDetail]`. Its catch re-parses the envelope and **throws** `Exception(message)` instead of returning null — unique among the Call* methods |
| CallSeriesLinks(code, season, episode, token) | GET `series/links/{code}/{season}/{episode}/{token}` | VideoLinks |
| GetHistoryPosition(is_series, code, episode_number, token) | GET `history/{is_series}/{code}/{episode_number}/{token}` (see History) | `HistoryResult{result, message, time}` |
| SaveToHistory(req, token) | POST `save/history/{token}` | `HistoryResult{result, message, time}` |
| SaveOrRemoveToFavorites(req, token, action) | POST `save/favorite/{token}` or `remove/favorite/{token}` — chosen by `action`: **1 = save, 0 = remove** (any other value leaves the URL unassigned — POST to the empty URL) | `FavoritesResponse{result, message}` |
| CallAddFavoriteLive(token, req) | POST `save/stream/favorite/{token}` (note: token is the FIRST parameter) | `FavoritesResponse{result, message}` |
| CallRemoveFavoriteLive(token, req) | POST `remove/stream/favorite/{token}` | `FavoritesResponse{result, message}` |
| CallTVLiveLinks(code, token) | GET `live-tv/links/{code}/{token}` | LiveLinks (below) |
| CallSupportInfo() | GET `getlivehelpcode/<id>` — the full URL including a hardcoded numeric suffix is a single const-string in the binary; no token, no parameters | `SupportInfo{message, qrcodeurl}` |
| CallEPGList() | GET `https://api.viu.rs/epgjsonV2.php` — host root, **no token, no parameters** | `[EPG]` (bare array) |
| CallGetEPGV3(token, tag) | GET `https://api.viu.rs/epgjson.php?token={token}&tag={tag}` — host root | `[EPG]` (bare array) |
| CallGetTag(token) | GET `https://api.viu.rs/epg_tags.php?token={token}` — host root | `[Tag{displayname, parameter_name}]` (bare array) |
| CallSaveLiveStreamHistory(req, token) | POST `save/livetv/history/{token}`, body = LiveStreamError JSON | raw String (no model parse) |
| CallLiveStreamError(req, token) | POST `save/livestream/error/{token}`, body = LiveStreamError JSON | raw String (no model parse) |

There is **no `episodes/...` endpoint in the live flow**: series
episodes come only from `seasons/v2` (CallSeriesList), embedded in the
ListSeason reply. The `episodes/{code}/{season}/{token}` shape above
belongs solely to the dead CallSeriesEpisodes method.

## IDs — `code` is the identifier, everywhere

`Video.code` is the only identifier on the Video model — there is no
`id`, `title_id`, or `stream_id` on Video. Every details-flow call is
keyed by the **home/search item's `Video.code`**: movie/detail,
movie/links, seasons/v2, series/links, and the details screen's
favorites call all receive the home item's `code`. For series/links,
`season`/`episode` come from the clicked episode's VideoDetail record
(after the app stamps `season` from the parent
`SeriesSeason.season_number`). The detail record's own `code` is used
only inside the player (history lookup, player-side favorites);
`VideoDetail.title_id` is read only as the series history-save key
(see History). Any `title_id`/`id` fallbacks a port applies when
reading a Video are port-only defensiveness with no basis in the app.

## Search

- `GET search/{query}/{token}` — movies and series together in one
  bare `[Video]` array; no wrapper, no envelope on success, no
  pagination, no type filter.
- No minimum query length (1 char searches). An empty query — and the
  literal string `"nil"` — makes **no network call**. The query is
  never trimmed.
- **Query encoding — pinned DECISION (wire parity):** the app appends
  the query **raw in code** (zero `URLEncoder` references app-wide),
  but hands the URL to OkHttp, whose request builder canonicalises
  it: spaces and reserved characters go **on the wire
  percent-encoded**. The wire form — percent-encoded — is therefore
  the contract, and the channel percent-encodes the query segment
  (wire parity over code parity). The channel's encoder is trimmed
  to OkHttp's canonical path-segment set: it percent-encodes
  control characters, space, and the characters `"` `#` `%` `/`
  `?` `<` `>` `\` `^` `` ` `` `{` `|` `}` `[` `]`, encodes
  non-ASCII characters as their UTF-8 bytes, and passes every
  other printable character raw — including the apostrophe (an
  earlier superset encoder sent `%27` where the app sends `'`
  raw; that encoder was rewritten in V6). Caveat: OkHttp's exact
  canonicalisation set is itself UNVERIFIED (`apk/V6_SEARCH.md`),
  so byte-parity in the tail — titles containing unusual
  characters — is unproven rather than divergent.

## History / resume

- Read: `GET history/{is_series}/{code}/{episode_number}/{token}`,
  segments in the app method's signature order. `is_series` is **0
  (movie) or 1 (series)**; in the player context `code` and
  `episode_number` are the **detail record's own** values. The app
  calls this **only** when the player prepares with action 0 — the
  Continue action for movies, and series episodes (which launch with
  action 0). WATCH NOW and trailer plays never fetch a resume
  position.
- Write: `POST save/history/{token}`, body = HistoryRequest JSON.
  Body keys: movie → `title_id = detail.code, episode_id = 0`;
  series → `title_id = detail.title_id, episode_id =
  detail.episode_id`; `title_type = is_series` (0/1, see below).
- **Units are MILLISECONDS throughout**: `cur_time`/`total_time` are
  the player's millisecond position/duration, and the returned
  `time` is a long in milliseconds fed straight to the player's
  seek. (The channel conforms: it sends and reads milliseconds in
  both directions, and its resume-read path is built as
  `history/{is_series}/{code}/{episode_number}/{token}` with
  `is_series` ∈ {0,1}. An earlier build diverged on both points —
  seconds instead of milliseconds, and a hardcoded `history/2/…`
  first segment; both were fixed in V6, as recorded in
  `apk/API_CONFORMANCE.md`.)
- Cadence: nothing is saved at playback start or on pause; a handler
  loop saves first after 30 s, then every ~30 s during playback;
  never for trailers.
- Response rule: the save result is returned only if `result == 0`;
  otherwise the call throws into the envelope path — and an envelope
  error 3/4 on the save path forces session clear, like every other
  consumer.

## Favorites

- `SaveOrRemoveToFavorites(req, token, action)`: **action 1 = save,
  0 = remove** (any other value leaves the URL unassigned — the POST
  goes to the empty URL), selecting
  `save/favorite/{token}` vs `remove/favorite/{token}`. Token in the
  POST path is confirmed (see Transport rules). *(Corrected
  2026-11-26: originally written inverted as 0 = save / 1 = remove;
  settled by fresh instruction dump — see apk/FAVORITES_TIEBREAK.md.)*
- The details screen builds `FavoriteRequest{title_type = is_series,
  title_id = code, stream_id = 0}` from the **home item's**
  `is_series` and `code`. Player-side favorites use the detail
  record's own code.
- Live favorites are separate methods with the token as the FIRST
  parameter: `CallAddFavoriteLive(token, req)` →
  `save/stream/favorite/{token}`; `CallRemoveFavoriteLive(token,
  req)` → `remove/stream/favorite/{token}`.
- `FavoritesResponse.result`: −1 → the UI toasts "Can not add to
  favorites!". Other result handling is UNVERIFIED.

## `title_type` — the app's enum

Wherever `title_type` appears (HistoryRequest, FavoriteRequest) it
is the item's **`is_series` value: 0 = movie, 1 = series**. There is
no third value in the app. (The channel's internal 1 = movie /
2 = series / 3 = live enum on both POST bodies is a known divergence
from this contract.)

## Player-side contract (stream host)

Playback uses a **separate HTTP stack** from the API client
(ExoPlayer `DefaultHttpDataSourceFactory`), but the wire contract
mirrors it:

- Stream-host requests carry the same `User-Agent: viutvapp/1.12 LH`.
- Stream URLs are used **verbatim** — no cookies, no referer, no
  rewriting.
- Sources are built **only** from VideoLinks `sd_link` / `hd_link` /
  `uhd_link` / `trailer_url`. Selection is a **single source**: first
  non-empty in **hd → sd → uhd → trailer** order. The app has **no**
  fallback if that source fails, and **no guard** for an all-empty
  links record (it prepares an empty merge and calls play).
- Exception: series episodes with **both** `hd_link` and `sd_link`
  non-null first get an HD/SD chooser dialog (uhd is never offered);
  the chosen quality heads the chain.
- The details→player handoff filters links: the chosen quality is
  kept, the others (and trailer) are nulled. Continue (action 0)
  passes links unfiltered.
- Next/previous episode inside the player re-calls series/links keyed
  by the **current links record's own `code`** plus its
  `next_/previous_episode_*` fields.
- Subtitles come only from `VideoLinks.subtitles[]`: track URI =
  the capitalised `URL` key, language = `iso_lang` + the decimal
  index (an ExoPlayer uniqueness hack, e.g. "en0"), MIME
  `application/x-subrip`, id = `file_name`; `display_language` only
  labels the caption-picker UI. Subtitles are skipped entirely for
  trailer playback.
- VOD sources are `ProgressiveMediaSource` for every quality (no
  HLS/DASH source is constructed for VOD); `HlsMediaSource` appears
  only in the live-TV classes.

## Key models

Complete field lists (JSON key == Java field name). Types noted where
they matter.

- **Video** (catalog item): `{background (String), bufferTime (int),
  code (int), cover, episode_number (int), error (int), imdb,
  is_live (short), is_series (Short, nullable), language, live_url,
  maxbufferTime (int), message, rebufferTime (int),
  reconnectbufferTime (int), season_episode, season_number (int),
  sortingBy, title, year}`. `code` is the only identifier (see IDs).
  `error`/`message` are envelope fields riding on the model. The four
  `*bufferTime` fields are player buffer settings. `is_series`
  selects the details branch by value: 0 = movie, 1 = series,
  anything else = neither branch runs.
- **VideoDetail** (movie detail AND every series episode):
  Strings — `{backdrop, casting, cover, description, director, hd,
  imdb_logo, imdb_vote, name, rating, rating_logo, release,
  rotten_logo, rotten_vote, runtime, sd, tagline, uhd}`; ints —
  `{code, episode_id, episode_number, season, title_id}`; booleans —
  `{continue_watching, is_favorite}`; `continue_watching_time`
  (long); `is_series` (Integer, nullable); `trailer` (short).
  Display title is **`name`**; synopsis is **`description`**;
  `release` is a String shown verbatim (the app renders
  `name + " - " + release`); there is **no `year`, `title`, or
  `overview` key**. **Validity gate: `name == null` (or a null
  record) ⇒ total failure** — the call throws into the error-envelope
  path and the presenter renders nothing; a nameless record is never
  a displayable stub. Every other field is independently
  null-tolerant. **`sd`/`hd`/`uhd` are "1"/"0" availability flags**,
  parsed with `Integer.valueOf(...) == 1` to gate the WATCH NOW
  SD/HD/4K actions — they are **NOT stream URLs** (the exact wire
  values are UNVERIFIED — never observed live; "1"/"0" is inferred
  from the parse).
- **VideoLinks**: `{code (int), error (int), hd_link, message, name,
  next_episode_number (int), next_episode_season (int),
  previous_episode_number (int), previous_episode_season (int),
  sd_link, subtitles: [{URL, display_language, file_name, iso_lang}],
  trailer_url, uhd_link}`. The `code` field is real and load-bearing:
  the player's next/previous loader keys series/links off the links
  record's own `code`. **The only playable URLs are
  `sd_link`/`hd_link`/`uhd_link` (+ `trailer_url`).** The subtitles
  key really is capitalised `URL`.
- **HomeRow**: `{header, highlight (int), items: [Video]}`.
  `highlight == 1` = featured row (alternate header styling only).
- **ListItem**: `{items: [Video], page (int)}`.
- **ListSeason** (the seasons/v2 reply): `{seasons: [SeriesSeason],
  serie_backdrop, serie_name, serie_overview}`.
- **SeriesSeason**: `{episodes: [VideoDetail], season_number (int)}`.
  Episodes are full VideoDetail records embedded in the seasons
  reply; the app stamps each episode's `season` from its parent
  `season_number` before use. Post-parse check: `seasons == null` →
  the same token-exception failure path as a null detail name.
- **Sorting**: `{error (int), message, tag, title}`.
- **Tag**: `{displayname, parameter_name}`.
- **ExceptionSesionToken** (the error envelope): `{error (int),
  message}`.
- **AccountInfo**: `{Account_Created_on, First_Name, Last_Name,
  Premium_Expires_on, Username, Your_Premium_Status}` (all String).
- **StatusServices**: `{message1, message2, message3}` (all String).
- **SupportInfo**: `{message, qrcodeurl}`.
- **LogoutResponse**: `{operation (String)}`.
- **HistoryRequest**: `{title_id (int), title_type (int — is_series
  0/1), episode_id (int), cur_time (long), total_time (long)}` —
  times in **milliseconds**.
- **HistoryResult**: `{result (int), message, time (long,
  milliseconds)}`.
- **FavoriteRequest**: `{title_id (int), title_type (int — is_series
  0/1), stream_id (int)}`.
- **FavoritesResponse**: `{result (int), message}`.
- **LiveLinks**: `{bufferTime (int), code (int), error (int),
  is_favorite (boolean), live_link, maxbufferTime (int), message,
  rebufferTime (int), reconnectbufferTime (int),
  stream_display_name}`.
- **LiveStreamError** (request body for both live POSTs):
  `{device (String), stream_id (int), stream_name (String)}`.
- **EPG channel**: `{added, category_id, current_show, custom_sid,
  direct_source, epg_channel_id, name, num (int),
  schedule: [{description, name, timeend, timestart, timezone}],
  stream_icon, stream_id (int), stream_type, tags, tv_archive (int),
  tv_archive_duration (int)}`. (The model also carries a `logo`
  Bitmap field that is not JSON.)

## Details-flow notes (traced)

- Movie detail and movie links are fetched **sequentially at
  details-load**, in the same task (detail first, then links), both
  keyed by the home item's `code`. The player never fetches links for
  the initial play; it receives them from the details screen.
- If links return null, the app renders **no details UI at all** (the
  row build requires both records). A port that renders the detail
  and marks Play unavailable is deviating deliberately.
- Series overview offers **no direct Watch action** — favorites +
  episode list only; playback starts from an episode click.
- Detail watch actions are gated on the detail record's **flags**,
  not on the links contents — the app can offer a quality whose link
  is empty.

## Assumptions and open items (flagged in Config.brs where they touch the channel)

Graduated from assumption to confirmed by the V6 traces: series
links take `{code}/{season}/{episode}` before the token (the series'
home `code`, not a `title_id`); seasons come from `seasons/v2` as the
ListSeason object only; POST tokens are appended to the URL path
app-wide; search's wire form is percent-encoded (pinned as a decision
under Search above).

Still open:

1. `CallList` segment semantics: positions are verified
   (`list/{a}/{page}/{b}/{c}/{d}/{token}`) but which of b/c/d is
   genre vs alphabet vs sort is UNVERIFIED. The channel's
   `list/{tag}/{page}/{token}` shape rests on this gap.
2. `CallStatusServices`' appended argument is INFERRED to be the
   token (skeleton parity); not read directly.
3. The exact wire values of the VideoDetail `sd`/`hd`/`uhd` flags are
   UNVERIFIED (never observed live); the `Integer.valueOf` parse
   implies integer strings such as "1"/"0".
4. The individual meanings of error 3 vs 4 are UNVERIFIED; both mean
   session-expired in every consumer.
5. `FavoritesResponse.result` handling beyond −1 (toast) is
   UNVERIFIED.
6. `error == 0` (or absent) means success — retained from the
   original spec; consistent with the envelope reframing above.
