# Notes

## Why this exists
KindleForge (KindleTweaks) was retired: all releases removed, README says it
"does not work at all" until KindleForge 5 (built on KPM) ships. The master
branch is KindleForge 2 and says "Do not use this edition".

## Device
- Kindle Paperwhite 3, firmware 5.16.2.1.1, KUAL + MR Packages + KOReader installed.
- Ads: `/var/local/adunits` is re-created by the Kindle after syncing. Fix = delete it
  and leave a read-only placeholder file in its place + set `adunit.viewable` to false.
  Stayed gone after the hardened run (2026-12-10). Watch for a return; use
  KUAL > Disable Ads > Log ad status, then read `extensions/DisableAds/log.txt`.

## Open questions
- Does the Kindle have curl + working HTTPS? Run KUAL > Anvil > Check Wi-Fi tools, then read
  `extensions/Anvil/log.txt`. If yes, an on-device installer is possible.
- KPM (Gingrspacecadet/KPM) and HotfixUpdater are the first things to try installing.
- `add` picks the first non-desktop zip; check hard-float (hf) vs soft-float (legacy) for your model.

## Rules
- Never bundle KindleFetch / pirated-book tools.
- Read every `.sh` before installing; they run as root.

## Decisions
- 2026-12-10: GnomeGames works on the PW3 (first confirmed install).
- 2026-12-10: KindleFetch is not added, not in the catalog, and the manager has no shortcut for it. It downloads from Anna's Archive, which hosts pirated books. Legal sources worth adding later: Project Gutenberg, Standard Ebooks, Internet Archive public-domain, library loans (Libby). KOReader can browse OPDS catalogs of these.


## Wi-Fi probe result (2026-12-10, PW3, fw 5.16.2.1.1)
- curl at /usr/bin/curl, unzip and sqlite3 present, Wi-Fi CONNECTED, HTTPS to api.github.com returned 200.
- arch armv7l, **soft-float** (no /lib/ld-linux-armhf.so.3): choose armel / legacy builds.
- Conclusion: an on-device installer (KUAL menu that downloads from GitHub) is feasible.

