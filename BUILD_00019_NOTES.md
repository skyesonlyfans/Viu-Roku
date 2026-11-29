# Build 00019 — RAW removal + cable-style Live TV guide

Owner's orders (2026-11-27, from her 00018 TV test): (1) remove the
RAW data still spilling onto Details pages; (2) rebuild Live TV as
the cable-style EPG guide the Android app shows, with searchable
live TV. Eden grade: see the delivery report (graded after these
notes were written). Suite: 648 checks green, bsc 0 errors.

## 1. The RAW strip is DELETED, not hidden

On the owner's TV, build 00018's Details page rendered the
"RAW detail (GET movie/detail/7847 HTTP 200 - OK): {...}" and
"RAW links (id 7847 ...)" lines — including stream URLs — at the
bottom of a SUCCESSFUL load. 00018 had tied the strip's
visibility to the real task outcome (Eden D-2 fix), and it still
showed. The strip is therefore removed entirely:

- DetailsScreen.xml: the `rawLabel` node and its comment are
  gone. No node moved; the area simply stays clean.
- DetailsScreen.brs: `showRaw()`, `TaskFailed()` and `FailInfo()`
  are deleted, along with every call site (detail, seasons,
  links, live links, tmdb trail) and every `m.raw.visible = true`
  unhide (unparseable-body branch, envelope-error branch,
  linksFailed). All surrounding failure handling is unchanged:
  failures still paint the server's message in the status line
  and the description area, session errors still expire the
  session, and a waiting Play press still gets its dialog.
- The TMDB fallback trail is narrated in the status line only.
- paintDetailFields: "No metadata in the reply - see the raw
  reply below." → "No metadata available for this title."
- setParams fail-loud: the received-params diagnostic ("Failed
  step: ... videoId key: present as ..., type ..., value ...")
  is retired with the rest of the debug surfaces. A missing id
  still fails loud with the user message only: "This title could
  not be opened (missing id)." (The hand-off has been
  hardware-proven since build 00015.)
- The "(id N)" suffix in Home's and Grid's "Opening..." status
  lines is removed for the same reason — debug text does not
  belong on user screens. Immediate visible feedback on OK is
  unchanged.
- ApiTask.brs: comments only — the retained error body now
  exists so handlers can surface the server's own message in
  user-facing text; the strip references are gone.
- Guards: the structural checks that pinned the strip's
  existence (cycle-3 walk 4, prod17 geometry, polish18
  visibility/outcome pins, the v8nav "(id" and "Failed step:"
  pins) are rewritten as ABSENCE pins with supersession
  comments, and a new build19 stage sweeps the whole channel:
  no `rawLabel`, no `showRaw`, no `"RAW ` text built anywhere,
  no "raw strip" references in screen code.

## 2. Live TV is now a cable-style EPG guide (LiveGuideScreen)

### The data (established first, per the brief)

Per-program EPG data EXISTS in the API and the channel already
fetched it — it just threw the schedule away. Evidence:

- Endpoint: `GET https://api.viu.rs/epgjson.php?token=<redacted>&tag={tag}`
  (the app's CallGetEPGV3), preceded by `epg_tags.php?token=<redacted> for
  the category list (CallGetTag) — the same two calls the old
  Live screen already made.
- Wire contract (apk/V6_FLOWS_2.md §5.3, field tables traced
  from the APK's dex; also API_SPEC.md): each channel record
  carries `schedule: [{name, description, timestart, timeend,
  timezone}]` — all strings, times formatted
  "yyyy-MM-dd HH:mm:ss", parsed by the app's guide naively as
  local wall-clock (SimpleDateFormat) and displayed "HH:mm".
  Plus name, stream_icon, stream_id, num, current_show, tags.
- The old GridScreen live mode read only name/stream_icon/
  stream_id/current_show and rendered logo tiles. The schedule
  was in every payload, unused.
- Fixture honesty: tests/fixtures/epg_guide.json follows that
  contract field-for-field, with values modelled on the real
  guide in the owner's 2026-11-27 photo of the app (ABC
  Cleveland / "Live: College Football" 19:30–23:00, Bravo /
  "Below Deck", CBS Cincinnati / "Soul Train Awards"). It is
  CONTRACT-DERIVED, not a live capture: an authenticated
  capture is impossible from the build VM (unauthenticated
  probes of the EPG scripts return "Error 2"/empty bodies, and
  the account login lives in the Secure Vault, which agents
  cannot read back). The test file header says the same.

### The screen

New component LiveGuideScreen (MainScene routes "live" to it;
GridScreen's live mode is deleted — its other modes are
untouched). Two stages, the app's flow: category list first
(LabelList; any tags failure falls back to the unfiltered EPG,
as before), then the guide for that category (Favorites
included — it is one of the service's tags).

- Preview pane (top): focused program's channel logo
  (contain-fit), title, channel name • start - end (• On now),
  and its description — the APK's preview arrangement.
- Grid: channel column (logo CONTAIN-fit via scaleToFit —
  the old tiles used scaleToZoom and cropped logos, one named
  defect in the owner's photo — plus the channel name) and
  30-minute time columns across a 3-hour window (6 slots ×
  162px) starting at the current half hour. Program cells are
  sized by duration via the library's clamped spans; the
  currently-airing cell is tinted; a red 3px NOW line sits at
  the current time, on top of the cells.
- Focus moves cell to cell (edge-only focus frame, as
  everywhere); the preview follows focus. Left/Right move
  through programs and shift the window in 1-hour steps (never
  before the current half hour); Up/Down move channels,
  landing on the program covering the same time. Held
  directions accelerate through lib/Scroll.brs, as on the
  walls. Left at the first program on a fresh press opens the
  side menu, like every screen.
- OK on the currently-airing program plays the channel through
  the EXISTING proven path (navigate to Details with the live
  params; Details resolves live-tv/links and plays). OK on a
  future program only shows its info in the preview pane +
  "Starts at HH:mm" — no recording/reminder fiction. OK on an
  ended program says so.
- Back in the guide returns to the category list; Back again
  pops to Home (scene).
- A 60-second clock timer repositions the NOW line and, when
  the half hour rolls or the focused program ends, re-renders
  preserving focus by (streamId, program start).
- Performance: one EPG fetch per category in the screen's
  attached task (attach-before-RUN, consume-once, as pinned);
  rendering is windowed (6 channel rows × the 3-hour window);
  no per-cell network calls. The library caps parsed payloads
  at 150 channels / 64 schedule entries per channel.

### Time math (lib/Epg.brs, host-tested)

Pure library: stamp parsing ("yyyy-MM-dd HH:mm:ss", digit- and
range-validated) to naive wall-clock minutes since 1970-01-01
via days-from-civil; window flooring to the half hour;
program-at/near; airing checks; cell span clamping; channel +
program-title filtering. 91 assertions in tests/test_epg.brs
against the fixture plus synthetic edge channels.
One implementation note: minute fields (~3×10^7) exceed the
host interpreter's exact-integer range through Int() (a host
brs artifact — device Int() is exact), so Epg.brs reads its own
minute fields through the FormatJson digit-accumulation
technique Parser's UnboxLong documents. Wire fields still go
through the boxing-proof Parser getters.

## 3. Searchable Live TV

On the Live screen, * is scoped to live search (the one scoped
exception to the global * = title search, same mechanism as
Details' episode *): it opens a "Search Channels" KeyboardDialog
in both stages; the header hint ("* Search channels") and the
Tips screen say so. Submitting filters the guide via
EpgFilterChannels: channels whose NAME matches, plus channels
containing a PROGRAM whose title matches — when a program
matches, focus jumps to the first matching program and the
status reports the counts ("3 channels match 'deck' - 1 program
match."). From the category stage, search loads the unfiltered
EPG and applies the filter on arrival ("Searching all
channels."). No matches keeps the current view with an honest
status. While filtered, the status reads "Search active - Back
returns to categories."; going back to categories clears it.
The drawer's Search entry and * on every other screen still
run the global title search, unchanged.

## 4. Tips

The Live TV section now teaches the guide: category → guide,
OK on an on-now program plays it, OK on a later program shows
its details, * on the Live screen searches channel names and
program titles, hold Left/Right to move through the day.

## Eden grade and post-grade fixes

Eden graded build 00019 at **95/100 PASS** (Correctness 28,
Completeness 19, Edge 14, Security 15, Readability 9,
Verification 10 — she re-ran the suite and re-verified the zip
independently). Her five findings were all minor and all five
were fixed after grading, with the full suite re-run green
(648 checks) and the zip repackaged:

1. The fixture now carries every field of the §5.3 table
   (`stream_type` and `direct_source` added to each channel),
   so the "field-for-field" claim is exact.
2. A pending tags-stage search can no longer leak into a later
   load: `m.pendingSearch` is cleared on every onGuideResult
   error exit and in backToTags().
3. OK on a channel with no schedule entries now plays the
   channel (same Details live hand-off, factored into
   playChannel()) instead of being a dead key.
4. The guide screen reads minute fields through EpgMinField
   everywhere, matching the library's documented convention.
5. The search status uses the singular "1 channel matches".

## Regression notes

Sign-in, home/hero/rail, details (minus RAW), playback, title
search, favorites, lists, episode actions and save-login are
untouched except as listed above. No focusable Buttons were
added to any poster screen (the guide has none; its only
dialogs are scene-owned, as elsewhere). The focus frame stays
an outline.

## Unproven on hardware (the owner's TV is the arbiter)

Everything new in this build: the guide's rendering and focus
feel, window shifting and NOW-line placement against the real
payload (whose per-channel schedule density is contract-known
but not capture-verified), logo contain-fit, the clock
refresh, live search behaviour, Back-to-categories, and the
RAW-free Details page. The playback path the guide hands off
to is the proven one.
