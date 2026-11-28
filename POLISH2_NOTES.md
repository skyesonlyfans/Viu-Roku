# Polish Build 00018 — Notes

Second polish round on top of Production Release 00017 (Eden
96 PASS). Eden grade for 00018: **96/100 PASS** (her two minor
defects, D-1/D-2 below, were fixed after grading and the suite
re-run green; the fixes did not change any graded behaviour
surface beyond what she prescribed).

Verification: **526 host checks green** (334 library assertions
+ structural stages incl. the new polish18 stage), bsc 0
errors, `viu-channel.zip` byte-identical to `channel/`
(excluding `out/` and `bsconfig.json`). Zip: 616,381 bytes,
md5 `52fca8b1a6d63307f39c0d8c7c1b4384`.

## 1. Beautification

- **Spacing rhythm:** 48px side margins everywhere; poster
  pitch unified at 228 (216 cell + 12 gutter) on Home AND
  Grid; Home row pitch 312 with a 34px header band, so
  headers never crowd the posters above them; the next row's
  header peeks dimmed at the bottom edge, Netflix-style.
- **Focus treatment:** the outline frame gains soft glow
  edges (`0xFF313140`) and a 1.03 scale about the cell
  centre on Home and Grid. Still edges only — never an
  opaque fill.
- **Details:** scrims deepened (`0x0B102099` / `0x0B1020B3`),
  a matte behind the cover, meta text lifted to `#D7E0F0`.
  The raw reply strip now starts hidden and appears only on
  a REAL failure outcome (see D-2) — successful loads never
  flash raw text.
- **Hero billboard (Home):** full-bleed backdrop (1280×296,
  loaded once per settle at display size), stepped left
  gradient + bottom fade, large title, meta line
  (year • kind • runtime • IMDb rating • Rated • quality),
  2–3 line synopsis; rows beneath (one row visible under the
  hero). The hero updates on focus SETTLE: every focus move
  restarts a 0.6s timer; only when it fires does the hero
  repaint and fetch detail enrichment, through the screen's
  own consume-once task slot with an id stale-guard, so fast
  scrolling never thrashes image loads or paints stale data.
  First paint is immediate on data load.
- **Icon rail:** with the drawer closed, a slim 44px rail
  stays visible at the left edge with shipped line-glyph
  icons (home, search, lists, live, account; tips at the
  bottom) and a red `*` badge beside search. The rail hides
  on the Login screen and the Player, and whenever the
  drawer is open. Left expands the full drawer as before;
  drawer rows gained a red accent bar on the selected row.
- **\* Search hint:** a persistent `* Search` label sits in
  the Home header (top right), the rail carries the badge,
  and Tips states it in words.

## 2. Held-direction accelerated scrolling

`lib/Scroll.brs` is a pure state machine: a fresh press is
always exactly 1 step; repeats arriving inside a 300ms
window grow the step every 4 repeats (1→2→3→4, capped at 4);
a pause, a release, or a different key resets to single-step
precision. Home rows and Grid walls both drive movement
through it, measuring the real gap between key events. At
the left edge the side menu opens ONLY on a fresh press —
a held scroll stops at the edge instead of flinging the
menu open mid-hold. The state machine is host-tested
(boundaries included: a gap at exactly the window edge still
counts as a hold; one past it is a fresh press).

## 3. Episode-level actions

- **Mechanism:** long OK is not reliably detectable in
  SceneGraph, so episode actions live on `*` while focus is
  in the Details episode list. The scoping is exact:
  Details consumes `options` ONLY when its focus zone is
  "episodes"; everywhere else `*` still bubbles to the
  scene's quick search. Documented here and in Tips.
- **Favorite episodes are LOCAL ONLY, honestly:** the
  service's favorite call is title-level
  (`{title_id, title_type, stream_id}` — `apk/
  API_CONFORMANCE.md` §1.15); the app cannot favorite an
  episode, so neither can we. Episode favorites live in the
  channel's own registry store (`lib/EpFavs.brs`, key
  `epfavs`, cap 200), keyed `seriesId:season:episode`, and
  favorited episodes show a ♥ prefix in the episode list.
  They do not sync to the Viu account.
- **Episodes in lists:** list entries gained an episode
  kind (`lib/Lists.brs`): series id + season + episode,
  display title "Series S# E#: Name", identity key
  `e:vid:season:episode` vs a title's `t:vid` — an episode
  and its own series coexist in one list, duplicates dedupe,
  removal is entry-exact, and the picker is the same one
  titles use. Opening an episode entry from My Lists opens
  the series' Details with an open-target (season/episode,
  quoted keys) and runs the exact `playEpisode` chain a
  manual pick runs.

## 4. Tips and Help

Sixth side-menu destination, at the BOTTOM below a divider:
a plain-language screen covering the side menu (Left),
`*` quick search, hold-to-scroll, resuming, episode `*`
actions and the ♥ marker, Add to List / My Lists, Live TV,
and subtitles via the player's own caption (CC) options.
Short lines, no jargon, no raw text.

## 5. Login

- **Save login info?** A fourth form row, a toggle.
  **Default OFF** (the safest choice). ON: after a successful
  sign-in the email + password are stored in the channel's
  device registry (`credEmail`/`credPass`) and the next
  launch prefills and auto-signs-in through the very same
  sign-in path as the button. OFF: nothing is stored and any
  previously saved pair is cleared at sign-in. An explicit
  sign-out on the Account screen suppresses auto sign-in, so
  signing out never bounces straight back in. The decisions
  are pure functions in `lib/Session.brs` and host-tested.
  **Honesty note:** Roku registry storage is device-local
  and NOT encrypted at rest; it is readable only by this
  channel on this device, but it is not a vault. That is why
  the default is OFF and the choice is the viewer's.
  Password hygiene: the password is captured at request
  build, the form field is zeroed immediately, and the
  captured copy is cleared on every result path.
- **Greeting avatar:** Skye's cinematic side-view frame from
  her intro animation, the subject used unmodified, baked
  into a **liquid-glass frame**: the packaged PNG
  (`images/avatar_greeting_glass.png`, 544×907) composites
  the sharp image over a frost layer made from the image
  itself stretched and heavily blurred (a blurred extension
  of its own edge colours), a translucent milky overlay, a
  feathered inner melt, a soft white highlight rim, and an
  alpha-feathered rounded outer edge — so it melts into the
  login page instead of sitting as a hard rectangle. Baked
  at packaging time because Roku has no runtime blur. The
  earlier PS2 and peace-sign variants are NOT packaged.

## 6. TMDB credentials

The fallback now uses **Skye's own TMDB API read token**
(her account), replacing the public TMDB-Player repo token.
It stays isolated in `Config.brs TmdbReadToken()` exactly as
before, and the resolver was **live-validated against the
TMDB API (HTTP 200 on /3/configuration and /3/search/movie)
before shipping**. The value appears nowhere in these notes,
the tests, or any log.

## Eden's defects, fixed after the 96 PASS

- **D-1:** a stale comment in LoginScreen.xml described the
  old avatar dimensions; corrected to the shipped asset.
- **D-2:** the reply strip's failure detection originally
  sniffed reply text ("fail", "http 4/5"), which could
  false-positive on a synopsis and miss quiet failures. It
  now rides on the real outcome: callers pass `TaskFailed`
  (task status / HTTP code / failure reason), HTTP-200
  service failures (unparseable body, envelope refusal)
  unhide it at their branches, terminal links failure
  unhides it in the failure funnel, and the TMDB trail
  passes an explicit failure flag (the fallback only runs
  when Viu failed).

## Honest unproven list (nothing here is hardware-proven)

Build 00015's playback/data paths are unchanged and remain
the TV-proven core. Everything NEW in 00018 is verified by
the host suite only: the hero billboard + enrichment and its
settle behaviour, the icon rail, the accelerated scrolling
feel, the focus glow/scale, episode actions/favorites/♥
markers, episode entries opening from My Lists, the Tips
screen, save-login + auto sign-in, sign-out suppression,
and the liquid-glass avatar's on-screen blend. Skye's TV is
the arbiter for all of it.
