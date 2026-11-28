# Viu for Roku — Public Release V2 — Polished (Beta Prerelease, build 00024)

A sideloaded Roku channel for viu.to, built as an API client for
the same service the official Android app uses
(`api.viu.rs/api/4/`) — no website scraping, so Cloudflare never
enters the picture. The API contract was recovered from the
Android app (viu-1.12) by static analysis and is documented in
`API_SPEC.md`.

Created by @SkyeProbably on Instagram.

## Features

- Email + password sign-in with the Roku remote (on-screen
  keyboard). The password is never stored — only the session
  token persists, in the channel-private registry, and it is
  wiped on sign-out or on a real HTTP 401/403 from the service.
- **Left side menu** (Netflix-style): press Left at the edge of
  any content screen for Home, Search, My Lists, Live TV, and
  Account. There are no top-row menus and no buttons living on
  the poster screens at all — OK on a poster always opens the
  poster.
- Home rows exactly as the service returns them, full-text
  Search, and Live TV from the EPG feed.
- **Quick search:** press **\*** anywhere to open the search
  keyboard and jump straight to results.
- **My Lists:** create your own named lists (rename and delete
  included), add titles from the Details page's **Add to List**
  button, and browse each list as a poster grid. Lists are
  stored locally and persist across restarts. Anything saved
  to the old Watch Later list (build 00016) is migrated into a
  list named "Watch Later" automatically — nothing is lost.
- Movie and series details with IMDb vote, runtime, and
  description; season/episode pickers for series.
- Playback via Roku's native Video node: every stream candidate
  the service returns is collected in the app's own precedence
  (HD → SD → UHD) and the player falls through to the next
  candidate if one fails, so a single dead rendition doesn't
  end playback.
  Subtitle sidecars are passed to the player when present.
  If Viu has no playable stream, a TMDB/VixSrc fallback resolves
  one by title and year, with the attempt trail shown on screen.
- Resume from the service's continue-watching position
  (per-episode for series); FF/RW skip ∓10s, and the control
  panel offers the same skips plus Prev Ep / Next Ep on
  series. Progress is written back every 15s and on exit, so
  Continue Watching stays in sync with the app and web.
- Favorites add/remove, an account screen (plan, premium
  expiry), and sign-out that notifies the service.

## Install (developer sideload)

This channel is distributed as a developer build; Roku requires
Developer Mode to install it.

1. On the Roku remote: Home ×3, Up ×2, Right, Left, Right, Left,
   Right — this opens Developer Settings. Enable the installer
   and set a developer password.
2. On a computer on the same network, open `http://<roku-ip>`
   (the Roku's IP is shown in Developer Settings) and log in as
   `rokudev` with that password.
3. Choose **Upload**, select `viu-channel.zip`, then **Install**.
   Re-uploading a newer build replaces the old one in place;
   your sign-in and your lists are preserved.

## Remote map

- **OK** — select / open / play · **Back** — previous screen
  (exits the channel from Home); closes the side menu or a
  dialog when one is open
- **Left** — at the left edge of a content screen, opens the
  side menu; elsewhere moves focus left
- **Up/Down/Right** — move through rows, grids, and the side
  menu. In the player the arrow keys only work the control
  panel (Left/Right choose a control, Up/Down choose in the
  Subtitles menu) — they never seek or skip
- **OK in the player** — pause/resume, and the only key that
  pauses; pausing opens the control panel (Play/Pause,
  ∓10s skips, Subtitles, and Prev Ep / Next Ep on series)
- **FF/RW** — skip ∓10 seconds in the current video
- **\*** — quick search (opens the search keyboard from
  anywhere except the player)

## Troubleshooting

Failures surface as plain on-screen messages (a failed sign-in,
an unavailable title, a playback error with its category). If a
title looks wrong — empty metadata, no playable stream — a photo
of the message and the screen behind it is the useful thing to
share; the channel shows no raw API data on any screen.

## Build / verify from source

```
tests/run_tests.sh     # BrighterScript validation (0 errors) +
                       # assertion-based library tests
cd channel && zip -r ../viu-channel.zip . -x bsconfig.json out/\*
```

The test suite is mutation-verified: deliberately breaking a
parser behavior (e.g. dropping a response-wrapper key) fails the
run with exactly the assertions that guard that behavior.

## Honest status

The playback/data core has been confirmed working on the
owner's TV since Public Release 1 (build 00015), and every
release since has been bugtested on the same hardware — the
Live TV guide (00019/00020), the player control panel
(00020/00021), and held-direction scrolling among them.
Public Release V2 (build 00023) answers the owner's 00022
bugtest: the player panel's selection could not move
because focus sat on the Video node, which consumes the
D-pad internally - the screen now keeps focus for the
whole session, and the panel is rebuilt in the Netflix
shape (baked gradient scrim, scrubbable seek bar with
preview + OK commit, icon control row, centre play/pause
flash). Live channels get EPG-synced program progress
and honest seekability (archive channels seek; plain
live says so). The chunky stepped-rectangle gradients
are baked smooth PNGs, and the "Rated" meta now shows a
real content classification or nothing. The 00022
behaviours (observed-state panel, hold-delay scrolling,
D:H:M Premium, panel-only episode jumps) are preserved.
Hardware proof is the owner's next sideload.
