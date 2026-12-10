# Kindle Anvil

A tiny, working replacement for the retired KindleForge. Point it at any GitHub
page, and it downloads the tweak, shows exactly what it will copy, and installs
it on your jailbroken Kindle over USB. No Wi-Fi on the Kindle needed.

Built and tested on a Paperwhite 3, firmware 5.16.2.1.1 (KUAL + MR Packages installed).

## Use it

**Easiest:** double-click `Anvil Manager.cmd`. It shows your Kindle's storage, what each app uses, lets you remove apps, and install new ones from the catalog or any GitHub address (with a preview first).

Or use the command line:

Plug the Kindle in (it must show up as a drive), open PowerShell in this folder:

```powershell
.\anvil.ps1 status                                   # is the Kindle seen, what is installed
.\anvil.ps1 setup                                    # put the Anvil + Disable Ads menus on the Kindle
.\anvil.ps1 browse                                   # vetted apps with short names (catalog.json)
.\anvil.ps1 add kwordle                              # install by short name
.\anvil.ps1 add https://github.com/owner/repo        # any GitHub page. Shows a plan, asks "yes"
.\anvil.ps1 add owner/repo -DryRun                   # preview only, touches nothing
.\anvil.ps1 add owner/repo -Asset hf                 # pick one of several downloads
.\anvil.ps1 list                                     # what Anvil installed
.\anvil.ps1 update                                   # re-install anything with a newer release
.\anvil.ps1 remove <name>
```

Eject the Kindle from Windows before unplugging.

## On the Kindle (no PC needed)

Open **KUAL > Anvil**. Tap **Refresh list** first. You get:
- **Storage**: used and free space
- **Installed apps**: each app Anvil installed, with its size and a **Remove** button
- **Other extensions (read-only)**: sizes of KOReader, MR Installer, etc. (can't be removed here)

Installing new apps still happens from the PC (Anvil Manager or `anvil.ps1`). The Kindle can reach GitHub (checked 2026-12-10), so installing on the Kindle itself is a possible next step.

## Adding something new later

Just give `add` the GitHub address. Anvil works out where things go:

| Found in the download | Goes to the Kindle at |
|---|---|
| `extensions/<name>/` or any folder with `config.xml` + `menu.json` | `extensions/` (shows in KUAL) |
| `.sh` with a `# Name:` line (plus a same-named folder) | `documents/` (shows in the library) |
| `Update_*.bin` | `mrpackages/` (install with MR Installer) |
| `documents/…`, `mrpackages/…` folders | same folder names |

To add a favourite permanently, add a line to `catalog.json` (name, repo, category, desc).

If it can't tell, it copies nothing and prints the layout. Add a rule in `Get-Plan`
in `anvil.ps1`. Every install is recorded in `packages/<name>.json`.

## Safety

- Anvil always shows the plan and lists every `.sh` script (they run as root on the Kindle). Read before you type `yes`.
- Downloads are unpacked into `.work/` first and checked for unsafe paths.
- Only install from pages you trust. Anvil does not vet code for you.

## What's in the repo

- `anvil.ps1` - the installer tool (PC side)
- `kindle/extensions/DisableAds` - KUAL menu that removes home-screen ads (hardened: placeholder file, logs, status check)
- `kindle/extensions/Anvil` - KUAL menu with an on-device check for whether the Kindle could download by itself later
- `packages/` - one JSON record per installed package
- `docs/` - notes and log
- `CHANGELOG.md` - every change

## Not included

Anvil does not bundle KindleFetch or other tools aimed at pirated books.
You can still `add` any page yourself; that is your call.

## Credits

Built because KindleForge (KindleTweaks) was retired in 2026. Thanks to the
KindleModding and KindleTweaks communities for the jailbreak and KUAL ecosystem.
