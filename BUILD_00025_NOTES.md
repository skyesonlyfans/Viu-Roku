# Build 00025 — Subtitles Rebuilt · Deep Red · Small Rows + Peek · Trailer Previews · Glass Player

Public Release V2 line. Manifest `build_version=00025`; Account
version line "Version: Public Release V2 — Subtitles & Glass
(build 00025)". This build exists because of the owner's report
on 00024 (her photo of the player, Street Fighter — 2026):
subtitles never rendered, choosing subtitles broke the player
menu for the rest of the session, the accent read ORANGE on her
TV, the player buttons were sharp slate rectangles and the seek
knob a small white square. Her delivery condition: every item
finished, or an item proven impossible with evidence. All five
items are finished; nothing is stubbed.

## Item 1 — Subtitles, reverse-engineered and rebuilt

### The subtitle map of the service (what Viu actually does)

Sources: `API_SPEC.md` (the channel's recovered contract),
`apk/V6_FLOWS_2.md` §1.2/§1.3/§1.6 (the Android app's playback
flows), the links-payload fixture
`tests/fixtures/movie_links_full.json`.

- Subtitles arrive ONLY in the links payload,
  `VideoLinks.subtitles[]` — the same reply that carries
  `sd_link`/`hd_link`/`uhd_link`/`trailer_url`. There are no
  subtitle renditions in any manifest for VOD: VOD sources are
  progressive files, and the app's HLS machinery appears only
  in its live-TV classes. Nothing is embedded; everything is a
  sidecar.
- Each entry: `URL` (capitalised — the caption file URL),
  `iso_lang` (ISO 639-1 **two-letter**: `"en"`, `"es"`),
  `display_language` (the app's picker label: `"English"`,
  `"Espanol"`), `file_name` (the app's internal track id).
  The declared MIME is `application/x-subrip`: **the sidecars
  are SRT files**.
- What the app does with them (ExoPlayer): it registers each
  sidecar as a text track whose language tag is `iso_lang`
  plus the decimal index (`"en0"`, `"es1"` — a uniqueness
  hack, not a real language code). Its default selection is
  the device-locale match, else the first track. Subtitles
  are skipped entirely for trailer playback. The app's
  "no track" value is `"0"`.
- Fixture example: `en.srt` / `es.srt` under the title's CDN
  folder, `iso_lang` `"en"` / `"es"`.

### How Roku renders them (the contract the channel must meet)

From Roku's developer documentation (Closed Caption and
Content Metadata references, read 2026-11-28):

- Sideloaded SRT **is** supported: "Roku supports SubRip Text
  (SRT) captions as sideloaded files; the Roku OS downloads
  the caption track from that URL." No format conversion is
  needed or possible in-channel (a channel cannot serve files
  to itself); the service's SRT sidecars are directly usable.
- `ContentNode.SubtitleTracks` takes `[{Language, Description,
  TrackName}]` with `TrackName` = the caption file URL, and
  **`Language` must be the ISO 639-2/B three-character code**
  (`"eng"`) — "the OS uses the language to match the caption
  track with the audio language."
- `Video.subtitleTrack` selects by TrackName; the node adds
  sideloaded tracks to `availableSubtitleTracks` **after** it
  has downloaded them.
- **`Video.globalCaptionMode`** ("Off" / "On" / "Instant
  replay" / "When mute") "is how you turn on and off closed
  captioning of the current playing video" — rendering follows
  the viewer's system caption mode unless the channel drives
  this field. The ContentNode `ClosedCaptions` flag is only
  the CC-badge metadata, not a render switch.
- Roku's own integration guidance: the OS auto-selects by
  system language; a channel should persist only an explicit
  user override and re-apply it after the track list
  populates.

### Root cause A — why selected subtitles never rendered

Three stacked defects, each sufficient on its own:

1. **Wrong language codes.** `ExtractSubtitles` passed the
   service's two-letter `iso_lang` straight into Roku's
   `Language` field, violating the three-letter 639-2/B
   contract. The OS could not match the track, so a
   "selected" track rendered nothing.
2. **Caption mode never driven.** The channel never set
   `Video.globalCaptionMode`. With the viewer's system
   caption mode Off, even a correctly selected track is
   not rendered — the channel set tracks and ignored the
   one field that decides whether captions show at all.
3. **Selection applied before the track existed.**
   `subtitleTrack` was assigned once at play start (and the
   D-1 preference path marked itself done on assignment).
   Sideloaded tracks register only after the OS fetches
   them; an assignment made before registration can be
   silently dropped, and nothing re-asserted it.

### The rebuilt engine (PlayerScreen + Parser)

- `Parser.Iso6391ToRoku()` maps ISO 639-1 → 639-2/B
  (en→eng, es→spa, fr→fre, de→ger, zh→chi, cs→cze, nl→dut,
  fa→per, el→gre, ro→rum, ms→may, …); three-letter input
  passes through, unknown codes pass through unchanged.
  `ExtractSubtitles` routes `iso_lang` through it.
  (Build note: the first version of this function named its
  table local `m` — which is the component global in
  BrightScript, so every lookup silently missed. The host
  suite caught it; the local is `langMap` now, with the
  lesson commented in place.)
- The screen keeps a **wanted state** (`m.subWantSet`,
  `m.subWantTrack`): set by a hand pick, or derived from
  the stored preference by `applySubPref()`. `subEnforce()`
  applies it idempotently — `subtitleTrack` **and**
  `globalCaptionMode` together (a track want turns
  captioning On; an Off want turns it Off) — and it runs
  from `playCurrent`, from `onVideoState`, and from the new
  `availableSubtitleTracks` observer (`onAvailSubTracks`),
  so the selection lands whenever the OS finishes
  registering the tracks and is verified by read-back.
- With **no** want (the viewer never chose), the engine
  touches neither field: the system caption setting rules,
  per Roku's guidance.
- The preference now distinguishes three states the old
  `""`-for-everything scheme could not: absent (never
  chose → system rules), the sentinel `"off"` (explicit
  Off, enforced on every title), or a TrackName (enforced
  wherever a title offers it; a title that lacks it selects
  nothing — never a random other track).
- The honest empty state stays: no tracks → "No subtitles
  available for this stream."

### Root cause B — why choosing subtitles broke the menu

The `PlayerKey` state machine is **not** the fault: a host
replay of the owner's exact sequence (open panel → CC →
pick → close → resume → pause again → panel must appear)
passes against the unmodified library, and that replay is
now a permanent test (`replay25` in `tests/test_lib.brs`).

The fault is the screen's focus hand-off. `closeSubMenu()`
hid `subPanel` — the container of the currently focused
subtitle list — **before** calling `SetFocus(true)`, all
inside the list's own `itemSelected` event. When the return
fails to take against the just-hidden focused node, focus
strands on an invisible list (or drops entirely): no key
ever reaches the screen's `onKeyEvent` again, so the panel
can never be raised — while playback, which needs no focus,
continues. Exactly the reported symptom. The same
hide-then-focus order existed in the idle-expiry path.

Fix, in three layers:

1. **Order**: `releaseSubFocus()` (list `SetFocus(false)`,
   then screen `SetFocus(true)`) now runs **before** any
   hide — in `closeSubMenu()`, in the panel-tick expiry
   path, and in the observed-state reconcile-hide path.
   The ordering is pinned structurally (awk line-order
   check in the build25 suite stage).
2. **Watchdog**: the 1-second panel tick now re-asserts
   screen focus whenever the player is topmost and visible,
   the subtitle menu is closed, no scene dialog is up, and
   the screen does not hold focus — a lost hand-off
   self-heals within a tick instead of ending the session.
3. **Regression pins**: the host replay above plus the
   structural ordering pin.

## Item 2 — Deep red

The accent is now **#C1121F** (deep crimson; ARGB
`0xC1121FFF`, glow alpha form `0xC1121F40`), chosen over the
darker Netflix-family candidates for legibility on black
(~3.4:1 against the navy/black chrome). It lives once in
`lib/Config.brs` (`AccentRed()` / `AccentRedARGB()`); every
code-side colour goes through it (Home/Grid focus frames,
player LIVE badge, guide header buttons and NOW line).
XML literals (which cannot call functions) carry the same
value: drawer selection bars and VIU logo (MainScene), Home
logo, Login logo, PosterCell resume fill, player progress
fill, bar-focus wash, LIVE badge. Baked assets that embedded
the old red were regenerated: splash HD/SD and channel icons
HD/SD recolored in place by blend recompute (anti-aliasing
preserved exactly — the art is red text on solid navy), the
focused glass button and the seek knob baked in the new red.
The suite pins that **no `FF3131` survives anywhere** in
`channel/components` + `channel/source`.

## Item 3 — Smaller rows + peek

| | 00024 | 00025 |
|---|---|---|
| PosterCell tile | 216×272 | **176×220** |
| Poster inside | 204×230 @ [6,6] | **166×184 @ [5,5]** |
| Resume bar | [6,232] w204 | **[5,190] w166** |
| Cell title | [6,244] w204 h26 | **[5,198] w166 h20** |
| Home columns / pitch X | 5 / 228 | **6 / 188** |
| Home row pitch / header | 312 / 34 | **264 / 30** |
| Hero height | 296 | **336** |
| Rows start (rowsGroup y) | 312 | **352** |
| Hero title / meta / desc y | 84 / 148 / 184 (h72) | **88 / 152 / 188 (h96)** |
| Grid columns / page / pitch | 5 / 10 / 228×290 | **6 / 12 / 188×238** |
| Focus frame (both walls) | 226×282 | **186×230**, centre [93,115] |
| TextCell tile | 216×272 | **176×220** (label re-centred) |

The next row now **peeks**: `renderRows` renders the next
row's header and poster tops inside a Group clipped to
`[0, 264, 1184, 48]` (rows-group coordinates), and the
screen lays the baked `grad_peek.png` strip (transparent →
solid navy, smoothstep) over the viewport's bottom edge at
[0,618] — the waiting row sits under a soft shadow,
Netflix-style. The status line keeps its own band below it.
Focus movement, window and scroll math all run off the same
constants, so the smaller size is coherent end-to-end;
superseded geometry pins were updated in place with
"Superseded in build 00025" comments, per house pattern.

## Item 4 — Trailer hover previews: SHIPPED (service's own source)

Source research, in the brief's order:

1. **The service itself — YES.** The links payload carries a
   first-class `trailer_url` next to the quality links
   (`API_SPEC.md`; fixture `movie_links_full.json` carries
   one). The app registers it as a playable source of its
   own kind (its source precedence names "trailer" as a
   separate, never-mixed-in candidate), and `VideoDetail`
   carries a `trailer` availability flag. It is a direct
   file on the service's CDN: playable on Roku as-is.
2. **TMDB /videos — REJECTED.** It returns YouTube keys.
   There is no lawful, reliable way to turn a YouTube key
   into a Roku-playable stream without extraction
   machinery; that is not a shippable source.
3. **Other free direct-file sources** — none with evidence
   of coverage or licence; not needed given (1).

Implementation (Home hero only): on hero settle,
`noteHeroSettled()` starts the 5-second hover clock
(`Parser.TrailerDue`, pure, host-pinned at the 4.999s/5s
boundary) and resolves the title's trailer URL — cache
first, else one movie-links fetch in its own task slot
(`ExtractTrailerUrl`, stream-shape validated; verdicts are
cached either way, so a trailerless title is never
re-asked). When due, `startTrailer()` fades the hero text
group out (0.5s animation) and plays the trailer in a
dedicated Video node confined to the hero rectangle
(1280×336), `enableUI="false"`, **`mute = true` set before
play**, no subtitle tracks (the app skips subtitles for
trailers too). The node is **never focused**, so it cannot
eat a key. `stopTrailer()` — text snaps back instantly —
fires on any key press, any focus move, the screen being
hidden, and the trailer ending or erroring. A `HasFocus`
guard keeps a preview from starting under the drawer or a
dialog. **Honest scope**: previews arm for movies — the
trailer-bearing links reply is the movie one; series links
are per-episode and the wall holds no episode context, and
live rows are channels. The whole feature sits behind the
single `TrailerPreviewsEnabled()` flag in `Config.brs`.

## Item 5 — Rounded liquid-glass player

Roku has no runtime blur, so the glass is baked
(`assets-src/bake_glass.py`, same family as the 00018
avatar glass): milky translucent fill, bright top rim,
inner sheen, soft shadow.

- **Buttons**: `glass_btn.png` / `glass_btn_focus.png` /
  `glass_btn_disabled.png` (280×156 baked, shown 140×78,
  corner radius 30 at 2x). The six `ctrlBg` Rectangles
  became Posters; `paintPanel` swaps the texture by state —
  focused is deep-red glass. Layout, positions and the
  control model are untouched.
- **Seek knob**: `knob.png` — a baked round deep-red disc
  with a white rim and highlight. `progThumb` is a Poster
  now (was a 16×20 white Rectangle); it centres on the fill
  edge at 26px and grows to 32px while scrubbing.
- **Panel scrim**: `grad_glass_player.png` — the 00023
  gradient plus a milky top rim and sheen band, so the
  panel reads as a sheet of smoked glass.
- **Subtitle menu**: its flat background rectangle is now
  `glass_panel.png` (rounded glass, same recipe), same
  352×480 geometry.

## Verification

- Full host suite: **1,259 checks green**, exit 0;
  BrighterScript **0 errors**. New host tests: the
  639-1→639-2/B map (incl. bibliographic forms and
  passthroughs), fixture subtitle languages (eng/spa),
  `ExtractTrailerUrl` (present/absent/non-stream/invalid),
  `TrailerDue` at the boundary, and the `replay25`
  menu-break sequence. New build25 structural stage pins
  the accent absence, the token, the subtitle engine
  shapes, the closeSubMenu focus ordering, the watchdog,
  the new geometry, the trailer lifecycle shapes, and the
  glass assets. Superseded pins (manifest, frame edge,
  pitch, header, glow, scrim, version lines) updated in
  place with audit comments.
- The package stage byte-compares the shipped zip against
  the tree: `viu-channel.zip` is build 00025 and identical.

## Unproven on hardware (the owner's TV is the arbiter)

- **Subtitle rendering itself** — above all. The track
  construction, language mapping, caption-mode enforcement
  and state machine are host-proven; only her TV can prove
  the OS renders the service's SRT sidecars under the
  enforced mode, and that her system caption styling suits
  her. If a title's SRT is served with a CORS/UA quirk the
  OS fetcher dislikes, the honest empty behaviour is the
  menu's, and the pick will simply not show — report the
  title and we will chase the file.
- Trailer previews: that her movie links replies carry
  `trailer_url` in practice (the contract and fixture say
  they do), that the CDN file plays in the hero node, and
  the mute behaviour of her firmware's Video node.
- The focus watchdog's `scene.dialog` read and the
  `availableSubtitleTracks` timing on her firmware build.
- The new geometry's feel: six-across density, the peek
  band and shadow at TV distance, glass contrast on her
  panel (the same panel that shifted the old red orange —
  #C1121F was picked for it, but her eyes confirm).
