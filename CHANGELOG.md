# Changelog

Newest first. Update this with every change.

## 0.1.0 - 2026-12-10
- First version of `anvil.ps1`: add / list / update / remove / setup / status, `-DryRun`, `-Asset`, `-Yes`.
- Layout detection for KUAL extensions, scriptlets (+ data folder), MRPI `.bin` packages.
- Safety: plan + script list shown before any copy, typed confirmation, unsafe-path check, Unix line-ending repair for `.sh`.
- `kindle/extensions/DisableAds`: hardened ad blocker (placeholder file for the ad folder, logging, status entry). Ads stayed gone after the hardened run.
- `kindle/extensions/Anvil`: on-device probe for curl/wget/HTTPS (to decide if a Wi-Fi version is possible).
- Dry-run tested against KindleTweaks/HotfixUpdater and crizmo/KWordle.
