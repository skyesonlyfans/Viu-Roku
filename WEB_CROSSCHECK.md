# Web version cross-check — viu.to signed-in dive, 2026-11-26

Observed on Skye's iPhone (her own network passed the checks that
rejected every cloud browser). Account area (Settings/Payment) was
not opened; everything else below was directly observed.

## Login
- viu.to redirects to /login: username + password fields, a "Show"
  password link, an hCaptcha "I am human" checkbox, red Login
  button, Forgot Password / Contact us links.
- Skye's saved login filled from secure storage; she ticked the
  hCaptcha box herself (no puzzle round) and landed on the home
  page. Session persisted across reloads.

## Home (signed in)
- Nav: Search box, Home, Movies, TV Series, Episodes, Live TV,
  Payment, Apps, Contact, Sign out, Settings.
- Rows in order: Noteworthy, Continue Watching, My Favorites,
  Critically Acclaimed, Most Popular, New Movie Arrivals, Recently
  Added Movies, Recent Episodes.
- Continue Watching is real (Roseanne, Jingle All The Way);
  My Favorites exists as its own row.
- Channel impact: none — the channel renders the rows home/{token}
  returns, in order, whatever they are.

## Catalog / search
- Movies: /movies.php?page=1&abc=All&genres=&sortby=New%20Arrivals
  &quality=All&type=movie — paged poster grid (10+ pages).
- TV Series: /tv.php · Episodes: /new-episodes · Live TV: /livetv.
- Search is the header box + magnifier; results land on a filtered
  catalog URL (q=...). No live suggestions.

## Title pages
- Movies: /wm/{id}/{slug} (e.g. /wm/39617/Way-of-the-Warrior-Kid).
  Poster, 0/10 star rating, year, runtime, genres, synopsis;
  Watch Trailer, favorite ("Added to favourites!"), Watch later,
  Watch now. No cast/director list, NO server list — the player is
  embedded at the top of the page.
- Series: /wtv/{id}/{slug}. Seasons 1–10 listed; season/episode
  switching is JavaScript-only (URL never changes, no per-episode
  URL). The page opens already positioned at the resume episode
  (Roseanne S4E10 "Thanksgiving '91"), with an Autoplay Episodes
  toggle. Episode rows show number, title, air date.
- Channel impact: confirms the channel's shape — no server picker
  anywhere in the product; series resume is per-episode, which is
  exactly what the channel's history-position lookup implements.

## Player (embedded, web)
- Controls: Play/Pause, Rewind 10s, seek bar, Mute, elapsed/total,
  AirPlay, Settings (playback rates ONLY), Fullscreen.
- No quality/resolution selector. No subtitle/captions control
  anywhere in the web player.
- Channel impact: the channel's automatic uhd→hd→sd pick matches
  the product's "no quality UI" reality; native Roku captions are
  a superset of what the web offers (none).

## Not covered
- Settings/Payment pages (plan, expiry) — the channel's account
  screen is fed by the API's accountinfo instead, so this gap does
  not block anything.
