# Build 00020 — Live guide fixes + player control panel

Eden grade: **95/100 PASS** (Correctness 29/30, Completeness 19/20,
Edge Cases 13/15, Security 15/15, Readability 9/10, Verification 10/10).
Suite: **779 checks green, bsc 0 errors**. Package: viu-channel.zip,
639,136 bytes, md5 `aea88077b2d34e2103ce293d7f3b9758`, byte-identical
to `channel/` (verified by the builder and independently by Eden).
Manifest `build_version=00020`.

Built from the owner's bugtest of 00019 (her video + photos): the guide
worked, but navigation/selection felt broken, the categories list
appeared over the guide uninvited with overlapping text, descriptions
showed raw HTML entities, times were 24-hour, and selecting a program
landed on a channel Details page instead of playing.

## What changed

### 1. The guide opens directly on the USA category
Boot fetches `epg_tags.php` once; `EpgPickDefaultTag` (lib/Epg.brs,
host-tested) picks the USA tag — parameter_name exactly "usa", or a
display name of "USA" / "USA …" (a name merely containing "usa" does
not qualify). No match, an empty list, or a failed tags fetch falls
back to the unfiltered guide ("All Channels"). There is no categories
stage any more.

### 2. Categories: a dedicated button + a restyled panel
The guide header carries two actions — **Categories** and **Search
Channels** — reached by pressing Up from the top channel row (Down
returns to the grid). The categories panel is an overlay opened ONLY
from the Categories action. Root cause of the 00019 behaviour, found
in the audit: categories were a *stage* of the screen, reachable
implicitly via Back (guide Back dropped into the stage) and via the
search-from-tags path, and the stage's own hint label sat at y168 on
top of the list rows starting at y120 — the overlap in the owner's
photos. The stage, `backToTags`, and both implicit paths are deleted.
The new panel's geometry is separated by construction (panel
84..636; title 108..144; hint 150..174; list 190..590 with 52px rows)
and pinned by structural tests. While the panel is open, the key
handler routes it first: the list owns Up/Down/OK, Back closes it,
everything else is swallowed — the guide underneath is inert. If the
Categories action is pressed before the tags have landed, the panel
opens when they arrive (`catPending`).

### 3. No Details page from the guide — OK plays
`selectFocused` on an airing program calls the guide's own links
fetch (`ApiLiveLinks`, the same `live-tv/links/{stream_id}` endpoint
and reply contract DetailsScreen uses for live) and hands the spec
straight to the player via `scene.callFunc("playVideo", spec)` —
quoted keys, `titleType: 3`, subtitles from `ExtractSubtitles`, plus
`liveChannel`/`liveProgram` for the player panel. DetailsScreen is
never in this path (a structural pin asserts the guide contains no
Details navigation). OK on a future program stays in-guide ("Starts
at 6:30 PM"); on an ended program, "This program has already ended.";
a schedule-less channel still plays directly.

### 4. * on a program = enlarged info
`*` while a program cell is focused opens the info overlay: full
title (wrapped), channel • full start–end range • "On now", and the
complete untruncated description (honest "No description available
for this program." when the EPG carries none). Back / * / OK close
it; all other keys are swallowed while it is open. Search moved to
the header Search Channels action (same KeyboardDialog + filter as
00019, scoped to the current category; picking a category clears the
filter). This screen remains a scoped exception to the scene's *
quick search — now for info; Tips says so.

### 5. 12-hour times everywhere in the guide
`EpgFormat12` (lib/Epg.brs): "12:00 AM", "12:30 AM", "6:30 PM",
"11:59 PM" — no leading zero on the hour, minutes zero-padded,
midnight/noon correct, negative minutes wrap. Slot headers, the
preview range, program `startTxt`/`endTxt` (now rendered at parse),
"Starts at …", and the info overlay all use it. The 24-hour
`EpgFormatTime` remains in the library for compatibility; nothing in
the guide calls it.

### 6. HTML entities decoded at parse
`EpgDecodeEntities` (lib/Epg.brs): one left-to-right pass decoding
`&amp; &apos; &quot; &#39; &lt; &gt; &nbsp;` and decimal numeric
references. Unknown entities and bare ampersands pass through; the
single pass means `&amp;apos;` decodes to the literal text `&apos;`,
never double-decoded. Applied in `EpgParseChannels` /
`EpgParseSchedule` to channel names, `current_show`, program names
and descriptions — the owner's "can&apos;t" case is pinned by a test.

### 7. Player control panel (supersedes the native Video UI)
PlayerScreen sets `enableUI="false"`: exactly one playback UI now.
The state machine is pure library code (lib/PlayerPanel.brs,
host-tested): controls, focus movement (clamped), 5-second
auto-hide, subtitle option building, clock formatting.

- Any d-pad/OK/Play press during playback shows the panel
  (1s tick drives auto-hide + progress repaint). Left/Right also
  keep their direct ∓10s seek when the panel is hidden; OK/Play
  with the panel hidden toggle pause directly (documented in
  Tips). Up/Down and FF/RW keep the series episode jumps.
- With the panel up: Left/Right choose a control, OK activates
  it — Play/Pause, −10s, +10s (VOD), Subtitles. Live bars carry
  Play/Pause + Subtitles only (nothing to seek). Back dismisses
  the panel before it pops the player. The subtitle menu never
  auto-hides (its list may hold focus; it closes on Back/pick).
- Subtitles: options are built at open time from BOTH real
  sources — the links payload's sidecars (`ExtractSubtitles`,
  Roku SubtitleTracks shape) and the Video node's
  `availableSubtitleTracks` (embedded tracks) — deduped by
  TrackName, Off first, labelled by description else language.
  No tracks → the menu's honest empty state ("No subtitles
  available for this stream."). A pick sets
  `m.video.subtitleTrack` and persists the TrackName in the
  registry (`viu` / `subtitlePref`); `applySubPref` re-applies
  it on the next play when the new title carries that track.
- Live playback shows channel + current program (from the
  guide's spec) in the panel; VOD shows title + progress bar
  with a `PlayerFormatClock` position/duration readout.

### 8. Polish
Accelerated holds run through the same Scroll state machine as
Home/Grid; the header zone entry/exit is symmetric and repaints;
dialog close follows the invalidate-before-Close pattern and
refocuses to the screen (or the categories list when open); cell
and channel labels keep `ellipsizeMode` truncation inside their
cells; panel and overlay geometries are separated by construction
and pinned structurally (46 new build20 pins).

## Eden's minor defects — recorded for 00021 (non-blocking)
1. **Embedded-track subtitle preference not re-applied**
   (PlayerScreen.applySubPref): options are built from sidecars
   only at play start, so a stored preference naming an embedded
   track resolves to Off on the next play (the library resolves
   it correctly — there is a test; the screen wiring drops it).
   Fix in 00021: feed the Video node's tracks into applySubPref
   once content is set, or defer pref application to the first
   panel/menu build.
2. **Categories-before-tags race** (LiveGuideScreen): pressing
   Categories during the initial tags fetch, then Backing out of
   the panel without picking, leaves the guide on "Loading
   channels…" — no `loadGuide` ever ran. Recoverable via the
   Categories button; the close path should fall through to the
   boot load when no guide has loaded yet.
3. **Entity decoder is ASCII-only** (lib/Epg.brs): numeric
   references ≥ 128 (e.g. `&#8217;`) and hex references
   (`&#x27;`) render literally. The owner's observed `&apos;`
   case is fixed; this is the remaining tail.
4. Cosmetic: the routing-order comment above the guide's key
   handler misstates where the `options` check sits relative to
   the header-zone branch, and * in the header zone is not
   mentioned in Tips.

## Honest unproven-on-hardware list
Nothing new in 00020 has touched the owner's TV: the USA default
landing, the header focus zone's feel, the categories panel and
its focus behaviour, the info overlay, direct play from the guide
(the links→player path itself is the 00015-proven one), 12-hour
rendering against the real EPG payload, entity decoding against
real descriptions, and the whole player panel — key routing
against the real Video node with `enableUI="false"`, panel
paint/auto-hide timing, subtitle menu behaviour with real track
lists (sidecar and embedded), and preference persistence across
plays. Her TV remains the arbiter.
