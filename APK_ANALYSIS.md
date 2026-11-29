# Viu Android APK (v12) — Static Analysis

Source: APK uploaded by Skye 2026-11-26 (the copy hosted at
viu.to/v12.apk is unreachable to non-browser clients — Cloudflare).
- File: 11,131,538 bytes, SHA-256
  c877d995df3343118cd964a2cac2b5b72f8385af24ea8a0a3c499d13e5107271
- Android TV app (Leanback `lb_*` resources), 8 dex files,
  player = ExoPlayer (HLS + DASH modules present, `.m3u8` referenced).

## The headline finding

The app does **not** scrape viu.to. It talks to a clean REST API on a
separate host: **`https://api.viu.rs/api/4/`**. That host answers
plain HTTP clients directly — verified 2026-11-26: `GET
/api/4/checkservice/` and `/api/4/home/` returned HTTP 200 with a
plain "Error 2" body (missing auth/params), **no Cloudflare
challenge**. This removes the Roku design's #1 risk: the channel can
talk to the same API the app uses.

## Endpoint map (from dex strings)

| Endpoint | Purpose (inferred from name) |
|---|---|
| `POST /api/4/authenticate` | Login (fields include `email`, `password`, device info) |
| `/api/4/accountinfo/` | Account/profile for the session |
| `/api/4/logout/` | End session |
| `/api/4/checkservice/` | Service availability check at startup |
| `/api/4/home/` | Home screen rows |
| `/api/4/list/`, `/api/4/list/movies/` | Catalog browsing |
| `/api/4/getMovieSorting/` | Sort options for lists |
| `/api/4/movie/detail/` | Movie details |
| `/api/4/movie/links/` | Stream links for a movie |
| `/api/4/series/links/` | Stream links for a series episode |
| `/api/4/seasons/v2/`, `/api/4/episodes/` | Series structure |
| `/api/4/search/` | Search |
| `/api/4/history/`, `/api/4/save/history/` | Watch history / progress (Continue Watching) |
| `/api/4/save/favorite/`, `/api/4/remove/favorite/`, `/api/4/save/stream/favorite/`, `/api/4/remove/stream/favorite/` | Favorites/watchlist |
| `/api/4/live-tv/links/` | Live TV channels |
| `/api/4/save/livetv/history/`, `/api/4/save/livestream/error/` | Live TV state/error reporting |
| `/epgjson.php?token=`, `/epgjsonV2.php`, `/epg_tags.php?token=` | Live TV EPG (token as query param) |

## Auth model (partial, from strings)

- Login fields: `email`, `password` (+ device identifiers).
- Session carried as a **token**; `Authorization` header and
  `apiKey` strings present; EPG endpoints take `?token=`.
- Exact token acquisition/refresh flow still needs a decompile pass
  (jadx) or a captured login from the signed-in dive to confirm:
  response shape of `/authenticate`, where the token is stored, and
  whether requests sign anything beyond the token.

## What this changes for the Roku design

- Architecture flips from "scrape the website" to **API client**:
  every screen in DESIGN.md maps 1:1 to an endpoint above. No HTML
  parsing, no Cloudflare exposure on the main flows.
- Confirmed features to design for: Continue Watching (history),
  Favorites, Live TV + EPG, series seasons/episodes, search.
- Player: streams resolved via `movie/links` / `series/links`;
  ExoPlayer + `.m3u8` evidence says HLS is the expected format —
  Roku's Video node plays HLS natively. DASH-only sources, if any,
  would not play on Roku (Roku has no DASH) — watch for this when
  link responses are inspected.
