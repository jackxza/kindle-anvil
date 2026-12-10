# Changelog

Newest first. Update this with every change.

## 0.4.1 - 2026-12-10
- Fix: adding an app by catalog name crashed under Windows PowerShell 5.1 (what the double-click launcher uses): the catalog list came back as one object, so `kterm` expanded to every repo. Fixed in anvil.ps1 and anvil-gui.ps1.
- Fix: build choice for this soft-float Kindle. Never picks Kobo/reMarkable/Nook builds; prefers legacy/armel, then unmarked, then armhf (hard-float) last. kterm now gets `kterm-kindle-2.6.zip`, not the armhf one.
- Safety: Anvil now refuses a package if part of it can't be placed (e.g. zips laid out as a copy of the Kindle root, like KinAMP and LARK), instead of installing a broken half. KinAMP and LARK are marked unsupported in the catalog. Needs a root-layout rule before they can be added.
- Dry-run checked all 10 catalog apps under PowerShell 5.1: 8 plan correctly, 2 refused.

## 0.4.0 - 2026-12-10
- Manager now recognises apps added by hand: extensions, library scripts (`# Name:` scriptlets + data folder) and MR Package .bin files show as 'Other (removable)' and can be removed after a strong warning. Jailbreak/setup parts (Anvil, Disable Ads, KOReader, MR Installer, OTA rename tool, KUAL hotfix) stay protected. Every other top-level folder is listed read-only with its size so storage adds up (e.g. a 523 MB 'privacy' folder).
- Reinstalled GnomeGames v1.1 after the Remove test.
- On-device Remove confirmed working on the real Kindle (GnomeGames removed: folder, both shortcuts, record). Verified from the PC afterwards.
- PC tool and Manager now forget an app's record when it was removed on the Kindle (`Sync-Records`), so the two sides stay in step.
- Tidied the Kindle: removed old KindleForge leftovers (documents/assets, documents/binaries) and the old disable_ads.sh + its .sdr from documents (freed 4.2 MB). KUAL.kual, dictionary and GnomeGames shortcuts kept.
- On-device manager: KUAL > Anvil now has Refresh list, Storage line, Installed apps (size + Remove for each), Other extensions (read-only sizes), and the Wi-Fi check. Scripts: `refresh.sh` (builds menu.json), `remove.sh`, `noop.sh`.
- Remove is limited to paths in the app's record, only under extensions/, documents/, mrpackages/, and never touches Anvil, Disable Ads, KOReader, MR Installer or renameotabin. Tested against a fake Kindle folder (protected paths, `..` paths and bad names are refused).
- PC tool writes a record per app to the Kindle (`extensions/Anvil/packages/<name>.txt`); `setup` also records everything already installed.
- `add` now prefers legacy/armel builds when a release has several (this Kindle is soft-float).
- Not yet confirmed on the real Kindle screen: Refresh list and Remove.

- Wi-Fi probe run on the Kindle: curl + HTTPS to GitHub work, unzip present, device is soft-float.

- Wi-Fi probe run on the Kindle: curl + HTTPS to GitHub work, unzip present, device is soft-float. On-device installer is feasible.

## 0.3.0 - 2026-12-10
- Anvil Manager (`anvil-gui.ps1`, open with `Anvil Manager.cmd`): window showing Kindle storage, every app with its size, Remove for Anvil-installed apps, and Preview-then-install from the catalog or any GitHub address. Other things on the Kindle (KOReader, MR Installer...) are listed read-only.
- Fix: storage bar crashed (`[math]::Max` picked the 32-bit overload for a 3 GB size). Added `-Dump` and `-SelfTest` modes.
- GnomeGames confirmed working on the Paperwhite 3.
- KindleFetch / Anna's Archive tools: deliberately not bundled, catalogued or made one-click (see docs/notes.md).

## 0.2.0 - 2026-12-10
- Installed GnomeGames v1.1 on the Paperwhite 3 (extension + 2 library shortcuts). Not yet confirmed working on the device.
- Package records use the catalog short name, so `remove gnomegames` works.
- `catalog.json` + `anvil.ps1 browse`: short names (`add kwordle`) for vetted GitHub pages. KindleFetch deliberately not included.
- Bug fix: a zip whose single folder is itself a KUAL extension (GnomeGames, Gambatte-K2) was unwrapped, so only the launcher scripts would have been installed. It now installs the whole extension folder.
- KUAL extensions that ship a `# Name:` shortcut script also get it copied to `documents/` (as the authors instruct).
- Script list in the plan is de-duplicated.
- Looked at KPM: it is a package format shipped with the newer `hdnext` hotfix, not a downloadable app (no releases), so not installed on this Kindle.
- Catalog entries are all untested on the Kindle (dry runs only).

## 0.1.0 - 2026-12-10
- First version of `anvil.ps1`: add / list / update / remove / setup / status, `-DryRun`, `-Asset`, `-Yes`.
- Layout detection for KUAL extensions, scriptlets (+ data folder), MRPI `.bin` packages.
- Safety: plan + script list shown before any copy, typed confirmation, unsafe-path check, Unix line-ending repair for `.sh`.
- `kindle/extensions/DisableAds`: hardened ad blocker (placeholder file for the ad folder, logging, status entry). Ads stayed gone after the hardened run.
- `kindle/extensions/Anvil`: on-device probe for curl/wget/HTTPS (to decide if a Wi-Fi version is possible).
- Dry-run tested against KindleTweaks/HotfixUpdater and crizmo/KWordle.
