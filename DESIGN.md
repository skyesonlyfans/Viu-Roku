# Viu.to — Roku Channel Design

Status: design v1 (pre-reference). Visual identity, exact endpoints, and
stream format are marked **[TO CONFIRM]** where they depend on Skye's
Android APK, web screenshots, and a signed-in dive of https://viu.to.

## 1. What this is

A private, sideloaded Roku channel (BrightScript + SceneGraph, classic
SDK) that lets Skye use her own Viu.to account on a Roku: sign in with
email + password using the Roku remote, browse the catalog, and play
movies/shows in Roku's native player.

- **Distribution:** developer-mode sideload only. This is a personal
  channel for a third-party site; it is not a Roku Streaming Store
  candidate and the design does not pretend otherwise.
- **One sideloaded channel per device** is Roku's dev-mode rule; the
  install flow (deploy script, §10) accounts for that.

## 2. Reference inputs

| Input | What it decides |
|---|---|
| Android APK | API/base URLs, auth request shape, session cookie/token handling, catalog & details endpoints or HTML structure, stream resolver chain, data models |
| Web screenshots | Visual identity: background/accent colours, logo treatment, home layout, poster style |
| Signed-in site dive | Real login flow (captcha? Cloudflare check?), signed-in home rows, movie/series page structure, player behaviour, watchlist/history features |

## 3. Architecture

```
MainScene (screen stack + focus root)
 ├─ SplashScreen      session check → Login or Home
 ├─ LoginScreen       email/password via KeyboardDialog
 ├─ HomeScreen        top bar + RowList rows
 ├─ BrowseScreen      MarkupGrid (genre / all)
 ├─ SearchScreen      keyboard + results grid
 ├─ DetailsScreen     metadata, Play, episode list (series)
 ├─ PlayerScreen      Video node + custom HUD
 └─ AccountScreen     profile, sign out
Tasks (background threads):
 ├─ AuthTask          login POST, session validate
 ├─ CatalogTask       home rows, browse pages, search
 └─ ResolveTask       title page → server list → stream URL
Lib:
 ├─ Http.brs          roUrlTransfer wrapper, persistent cookie jar
 ├─ Session.brs       registry-backed session (see §5)
 └─ Config.brs        base URL + parser rules, remotely overridable
                      via a config.json (same trick the APK uses:
                      site changes shouldn't need a channel rebuild)
```

All network work happens in Task nodes — never on the render thread.
Screens communicate through ContentNode trees and observed fields.

## 4. Screens

**Splash.** Logo on brand background **[TO CONFIRM colours]**. Checks
stored session (§5): valid → Home; expired/absent → Login.

**Login.** Two rows: Email, Password (masked, with Show/Hide toggle),
then a full-width **Sign In** button, plus a small "Forgot password?"
line that opens a dialog explaining to reset on the web (the site
exposes a Forgot Password flow; in-channel reset is out of scope).
Selecting a field opens Roku's KeyboardDialog:
- Email keyboard: lowercase layout with `@`, `.com` shortcuts.
- Password keyboard: full layout incl. symbols; input masked in the
  field behind it.
- Focus order: Email → Password → Sign In. Back from a keyboard
  returns to the field without clearing it.
Errors render inline under the form (wrong credentials, network
down, site challenge — see Risks), never as raw HTTP text.

**Home.** Top bar: logo left; Search, Account right. Rows (RowList,
poster cards 2:3):
- Continue Watching (if the account/site tracks progress) **[TO CONFIRM]**
- Trending / Popular **[TO CONFIRM from screenshots]**
- Movies, TV Shows rows as the site presents them
Row titles + card titles match the site's own labels where possible.

**Browse.** MarkupGrid, 6 posters across at 1080p, endless scroll
with page fetching at the last row. Genre filter chips on top if the
site exposes genres **[TO CONFIRM]**.

**Search.** KeyboardDialog-style search screen: text entry left,
results grid right, results update on submit (not per keystroke —
Roku remotes make per-keystroke searching miserable).

**Details.** Backdrop/poster left, title, year, duration, rating,
genres, synopsis right. Actions: **Play** (or **Resume from mm:ss**),
**+ Watchlist** if the site supports it **[TO CONFIRM]**, server/source
picker when the site offers multiple servers. Series: season tabs +
episode list under the actions.

**Player.** Roku `Video` node, `streamFormat = "hls"` **[TO CONFIRM
HLS vs MP4 from APK]**:
- Buffering UI: poster + spinner + title.
- Trickplay: thumbnail-less seek bar is acceptable v1; progress bar
  with current/total time.
- Resume: position saved locally per title (registry) and synced to
  the site if it supports progress tracking **[TO CONFIRM]**.
- Subtitles: if streams carry caption tracks, expose Roku's native
  caption settings; sidecar subtitle URLs **[TO CONFIRM]** get wired
  via the Video node's subtitle config.
- On finish: return to Details; for series, offer Next Episode.

**Account.** Email (display), session status, **Sign Out** (clears
registry session + cookies), channel version.

## 5. Login & session design (security)

- Password exists **only in memory** during the login request. It is
  never written to the registry, logs, or config.
- What persists is the **session artifact** the site returns (cookie
  jar and/or token), stored in a channel-private registry section
  (`roRegistrySection`, only this channel can read it).
- Login request mirrors the web/APK flow exactly **[TO CONFIRM from
  APK]**: same endpoint, same fields, browser-like User-Agent.
- On launch, session is validated with a lightweight account request;
  401/redirect-to-login → Login screen with "Session expired."
- Sign Out wipes the registry section and cookie jar.
- Credentials transport: HTTPS only, certificate verification on.

## 6. Remote input map (the whole UX contract)

| Key | Global | In player |
|---|---|---|
| D-pad | Move focus (visible focus ring, no wrap surprises) | Up/Down: show HUD; Left/Right: seek ∓10 s |
| OK | Select / open keyboard | Play-pause toggle via HUD |
| Back | Previous screen; exits keyboard keeping text | Exit player (confirm if >5 min in? No — just exit, position is saved) |
| Play/Pause | — | Toggle |
| FF / RW | — | Seek ±30 s per press, accelerated on hold |
| * (Options) | Context menu where defined (Details: watchlist, server) | Captions / quality menu |
| Home | Roku exits channel (system behaviour) | Same |

Focus rules: every screen has exactly one initial focus target;
focus is restored when returning from a pushed screen; grids keep
focus memory per row.

## 7. Streaming / resolver design

```
Details.Play
 → ResolveTask: fetch watch page (session cookies attached)
 → parse server/source list [parser rules in Config.brs]
 → pick preferred server (saved choice) or auto-first
 → follow embed chain → final stream URL (HLS playlist expected)
 → build ContentNode: url, streamFormat, headers (Referer/UA if the
   CDN checks them), subtitle tracks
 → PlayerScreen plays; on HTTP 403/404 from CDN, auto-try next server
   once before showing an error
```
All parsing rules live in Config/Parser code isolated from UI, so a
site markup change is a parser fix, not a channel redesign — the same
separation the Android app uses.

## 8. Visual design

- 1080p SceneGraph canvas, TV safe margins (48 px sides).
- Dark theme **[TO CONFIRM exact palette from screenshots]**; single
  accent colour for focus + primary buttons; focus = accent outline
  + slight scale on poster cards.
- Type: Roku system font (no custom font loading in SceneGraph);
  titles 28–32 px in grids, 40+ px on Details.
- Artwork: channel icon 540×405, splash 1920×1080 **[from site logo]**.
- Motion: none beyond SceneGraph defaults — minimal UI, fast focus.

## 9. Risks & unknowns (ranked)

1. **Bot protection — RESOLVED by APK analysis (2026-11-26).** The
   website viu.to is behind Cloudflare's JS challenge (verified: a
   direct fetch of /v12.apk returned the challenge page, not the
   APK), so scraping the website from Roku was never viable. It
   doesn't matter: the Android app uses a clean REST API at
   **api.viu.rs/api/4/**, and that host answers plain HTTP clients
   with no challenge (verified: HTTP 200, "Error 2" without auth).
   The channel is therefore designed as an API client — see
   APK_ANALYSIS.md for the full endpoint map. Remaining auth unknown:
   the exact `/authenticate` response/token flow, to be confirmed by
   decompile or the signed-in dive.
2. **Stream format/DRM.** If streams are plain HLS/MP4, Roku plays
   them natively. If any source uses DRM or non-HLS containers, that
   source is unplayable on Roku — design falls back to other servers.
3. **Site volatility.** Streaming sites change domains/markup;
   Config.brs remote config + isolated parser rules are the defence.
4. **APK divergence.** If the APK talks to a private API with signed
   requests (app signatures, keys), replicating it may be blocked;
   the web flow is then the reference instead.

## 10. Install & test plan (build phase)

- Roku dev mode: Home×3, Up×2, Right, Left, Right, Left, Right →
  enable installer, set password, note device IP.
- `deploy.ps1 -RokuIp <ip> -Password <pw>`: zips the channel, removes
  prior sideload, installs, launches. Debug console: telnet <ip> 8085.
- Test matrix: fresh login, wrong password, expired session, search,
  movie play, series episode play, seek/resume, sign out, offline
  error states — on the oldest Roku Skye owns (performance floor).

## 11. Decisions needed from Skye

- Upload the APK + web screenshots (visual pass + endpoint pass).
- Which Roku model(s) this must run on.
- Does her account use anything beyond email/password (OTP, captcha
  on every login)? — the signed-in dive will reveal most of this.
