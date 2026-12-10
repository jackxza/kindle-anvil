<#
.SYNOPSIS
  Kindle Anvil - add Kindle tweaks from any GitHub page, from your PC, over USB.

.EXAMPLES
  .\anvil.ps1 setup                                  # put the Anvil + Disable Ads menus on the Kindle
  .\anvil.ps1 add https://github.com/owner/repo      # download, show a plan, install
  .\anvil.ps1 add owner/repo -DryRun                 # show the plan only, touch nothing
  .\anvil.ps1 list | update | remove <name> | status
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$Command = 'help',
    [Parameter(Position = 1)][string]$Target,
    [switch]$Yes,
    [switch]$DryRun,
    [string]$Asset
)
$ErrorActionPreference = 'Stop'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12 } catch {}

$Root    = $PSScriptRoot
$PkgDir  = Join-Path $Root 'packages'
$WorkDir = Join-Path $Root '.work'
$Headers = @{ 'User-Agent' = 'kindle-anvil' }

function Say($m, $c = 'Gray') { Write-Host $m -ForegroundColor $c }

function Get-KindleRoot {
    $vols = Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Removable' }
    foreach ($v in $vols) {
        $p = "$($v.DriveLetter):\"
        if (Test-Path (Join-Path $p 'system\version.txt')) { return $p }
    }
    return $null
}

function Get-RequiredKindle {
    $k = Get-KindleRoot
    if (-not $k) { throw 'No Kindle found. Plug it in by USB and wait for it to show as a drive.' }
    return $k
}

function ConvertTo-Repo([string]$text) {
    if ($text -match 'github\.com[/:]([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)') {
        $o = $Matches[1]; $r = $Matches[2]
    } elseif ($text -match '^([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+)$') {
        $o = $Matches[1]; $r = $Matches[2]
    } else {
        throw "Not a GitHub address: $text"
    }
    $r = $r -replace '\.git$', ''
    [pscustomobject]@{ Owner = $o; Name = $r }
}

function New-Item2($src, $dest, $type) {
    [pscustomobject]@{ Src = $src; Dest = $dest; Type = $type }
}

# Decide what goes where on the Kindle, based on what is inside the download.
function Get-Plan([string]$dir) {
    $plan = @()
    $skip = @('extensions', 'documents', 'mrpackages', '.git', '.github', 'docs', 'assets')

    $ext = Join-Path $dir 'extensions'
    if (Test-Path $ext) {
        foreach ($d in Get-ChildItem $ext -Directory) { $plan += New-Item2 $d.FullName "extensions\$($d.Name)" 'KUAL extension' }
    }
    $docs = Join-Path $dir 'documents'
    if (Test-Path $docs) {
        foreach ($i in Get-ChildItem $docs) { $plan += New-Item2 $i.FullName "documents\$($i.Name)" 'library item' }
    }
    $mrp = Join-Path $dir 'mrpackages'
    if (Test-Path $mrp) {
        foreach ($i in Get-ChildItem $mrp -Filter *.bin -File) { $plan += New-Item2 $i.FullName "mrpackages\$($i.Name)" 'MRPI package' }
    }
    foreach ($d in Get-ChildItem $dir -Directory) {
        if ($skip -contains $d.Name) { continue }
        if ((Test-Path (Join-Path $d.FullName 'config.xml')) -and (Test-Path (Join-Path $d.FullName 'menu.json'))) {
            $plan += New-Item2 $d.FullName "extensions\$($d.Name)" 'KUAL extension'
        }
    }
    foreach ($f in Get-ChildItem $dir -File -Filter *.bin) {
        $plan += New-Item2 $f.FullName "mrpackages\$($f.Name)" 'MRPI package'
    }
    foreach ($f in Get-ChildItem $dir -File -Filter *.sh) {
        $head = Get-Content $f.FullName -TotalCount 15 -ErrorAction SilentlyContinue
        if ($head -match '^#\s*Name:') {
            $plan += New-Item2 $f.FullName "documents\$($f.Name)" 'scriptlet'
            $sib = Join-Path $dir ([IO.Path]::GetFileNameWithoutExtension($f.Name))
            if (Test-Path $sib -PathType Container) {
                $plan += New-Item2 $sib "documents\$([IO.Path]::GetFileNameWithoutExtension($f.Name))" 'scriptlet data'
            }
        }
    }
    # A KUAL extension may ship a library shortcut script (# Name: header). Copy it to documents too.
    foreach ($p in @($plan | Where-Object { $_.Type -eq 'KUAL extension' })) {
        foreach ($f in Get-ChildItem $p.Src -File -Filter *.sh -ErrorAction SilentlyContinue) {
            $head = Get-Content $f.FullName -TotalCount 15 -ErrorAction SilentlyContinue
            if ($head -match '^#\s*Name:') { $plan += New-Item2 $f.FullName "documents\$($f.Name)" 'library shortcut' }
        }
    }
    # de-duplicate by destination
    $seen = @{}; $out = @()
    foreach ($p in $plan) { if (-not $seen.ContainsKey($p.Dest)) { $seen[$p.Dest] = 1; $out += $p } }
    return $out
}

function Get-Download($repo, [string]$work) {
    $api = "https://api.github.com/repos/$($repo.Owner)/$($repo.Name)"
    $dl  = Join-Path $work 'dl'
    New-Item -ItemType Directory -Force $dl | Out-Null
    $tag = $null; $rel = $null
    try { $rel = Invoke-RestMethod "$api/releases/latest" -Headers $Headers } catch { $rel = $null }
    $files = @(); $kind = 'source'
    if ($rel) {
        $tag = $rel.tag_name
        $desktop = '(?i)(windows|win32|win64|linux|macos|darwin|x86|amd64|arm64|aarch64|kobo|remarkable|nook|\.exe|\.msi|\.dmg|\.deb|\.apk|\.tar)'
        $zips = @($rel.assets | Where-Object { $_.name -like '*.zip' -and $_.name -notmatch $desktop })
        $bins = @($rel.assets | Where-Object { $_.name -like '*.bin' })
        if ($Asset) { $zips = @($rel.assets | Where-Object { $_.name -like '*.zip' -and $_.name -match $Asset }) }
        # This Kindle (Paperwhite 3) is soft-float: prefer legacy/armel builds when several exist.
        if ($zips.Count -gt 1 -and -not $Asset) {
            # order: named soft-float builds, then unmarked builds, hard-float (armhf/hf) builds last
            $hardRx = '(?i)armhf|hardfloat|hard-float|(^|[-_.])hf([-_.]|$)'
            $soft   = @($zips | Where-Object { $_.name -match '(?i)legacy|armel|soft' })
            $hard   = @($zips | Where-Object { $_.name -match $hardRx -and $soft -notcontains $_ })
            $plain  = @($zips | Where-Object { $soft -notcontains $_ -and $hard -notcontains $_ })
            $zips   = @($soft) + @($plain) + @($hard)
        }
        if ($zips.Count -gt 1) {
            Say "Several downloads exist: $(($zips | ForEach-Object { $_.name }) -join ', ')" Yellow
            Say "Using '$($zips[0].name)'. Re-run with -Asset <part of name> to choose another (e.g. hf vs legacy = hard-float vs soft-float Kindles)." Yellow
        }
        if ($zips.Count -ge 1) {
            $a = $zips[0]; $out = Join-Path $dl $a.name
            Say "Downloading release asset $($a.name) ($tag)..."
            Invoke-WebRequest $a.browser_download_url -OutFile $out -Headers $Headers
            $files += $out; $kind = 'zip'
        } elseif ($bins.Count -ge 1) {
            foreach ($a in $bins) {
                $out = Join-Path $dl $a.name
                Say "Downloading release asset $($a.name) ($tag)..."
                Invoke-WebRequest $a.browser_download_url -OutFile $out -Headers $Headers
                $files += $out
            }
            $kind = 'bins'
        }
    }
    if ($files.Count -eq 0) {
        try { $tag = (Invoke-RestMethod "$api/commits/HEAD" -Headers $Headers).sha.Substring(0, 7) } catch { $tag = 'HEAD' }
        $out = Join-Path $dl 'source.zip'
        Say "No release files found, downloading the repo source ($tag)..."
        Invoke-WebRequest "https://github.com/$($repo.Owner)/$($repo.Name)/archive/HEAD.zip" -OutFile $out -Headers $Headers
        $files += $out; $kind = 'source'
    }
    [pscustomobject]@{ Tag = $tag; Files = $files; Kind = $kind }
}

function Expand-Safe($download, [string]$work) {
    $x = Join-Path $work 'x'
    New-Item -ItemType Directory -Force $x | Out-Null
    foreach ($f in $download.Files) {
        if ($f -like '*.zip') { Expand-Archive $f -DestinationPath $x -Force }
        else { Copy-Item $f $x -Force }
    }
    $xFull = (Resolve-Path $x).Path
    foreach ($i in Get-ChildItem $x -Recurse -Force) {
        if (-not $i.FullName.StartsWith($xFull)) { throw "Unsafe path in download: $($i.FullName)" }
    }
    $top = @(Get-ChildItem $x -Force)
    if ($top.Count -eq 1 -and $top[0].PSIsContainer) {
        $d = $top[0].FullName
        # Only strip a wrapper folder. If the single folder IS the package (a KUAL extension)
        # or is a known Kindle folder, keep it so it gets installed as itself.
        $isPkg    = (Test-Path (Join-Path $d 'config.xml')) -and (Test-Path (Join-Path $d 'menu.json'))
        $isLayout = @('extensions', 'documents', 'mrpackages') -contains $top[0].Name
        if (-not $isPkg -and -not $isLayout) { return $d }
    }
    return $xFull
}

function Show-Plan($plan) {
    Say ''
    Say 'Plan - these will be copied to the Kindle:' Cyan
    foreach ($p in $plan) {
        $m = Get-ChildItem $p.Src -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum
        if (-not $m.Count) { $m = [pscustomobject]@{ Count = 1; Sum = (Get-Item $p.Src).Length } }
        Say ("  {0,-16} -> {1}   ({2} files, {3} KB)" -f $p.Type, $p.Dest, $m.Count, [math]::Round($m.Sum / 1KB, 1))
    }
    $scripts = @()
    foreach ($p in $plan) { $scripts += Get-ChildItem $p.Src -Recurse -File -Filter *.sh -ErrorAction SilentlyContinue }
    if ($scripts.Count -gt 0) {
        Say ''
        Say 'Shell scripts included (they run as ROOT on the Kindle when you use them):' Yellow
        foreach ($s in ($scripts | Select-Object -ExpandProperty Name -Unique)) { Say "  $s" Yellow }
    }
    Say ''
}

function Save-Manifest($name, $repo, $tag, $plan) {
    New-Item -ItemType Directory -Force $PkgDir | Out-Null
    $m = [ordered]@{
        name        = $name
        repo        = "https://github.com/$($repo.Owner)/$($repo.Name)"
        tag         = $tag
        installedAt = (Get-Date).ToString('s')
        items       = @($plan | ForEach-Object { $_.Dest })
    }
    $m | ConvertTo-Json -Depth 4 | Set-Content (Join-Path $PkgDir "$name.json") -Encoding UTF8
}

function Get-Catalog {
    $f = Join-Path $Root 'catalog.json'
    if (Test-Path $f) {
        # Windows PowerShell 5.1 returns a JSON list as ONE object; assign first, then pipe to split it.
        $j = Get-Content $f -Raw | ConvertFrom-Json
        return @($j | ForEach-Object { $_ })
    }
    return @()
}

function Invoke-Browse {
    Say 'Catalog (add one with: .\anvil.ps1 add <name>). All are untested on your Kindle unless marked in docs/notes.md.' Cyan
    foreach ($c in Get-Catalog | Sort-Object category, name) {
        Say ("  {0,-14} {1,-13} {2}" -f $c.name, $c.category, $c.desc)
    }
}

# The on-device Anvil menu removes apps using these small records (one path per line, Unix line endings).
function Write-DeviceManifest([string]$k, [string]$name, $items) {
    $d = Join-Path $k 'extensions\Anvil\packages'
    New-Item -ItemType Directory -Force $d | Out-Null
    $text = (($items | ForEach-Object { $_ -replace '\\', '/' }) -join "`n") + "`n"
    [IO.File]::WriteAllBytes((Join-Path $d "$name.txt"), [Text.UTF8Encoding]::new($false).GetBytes($text))
}

function Invoke-Add([string]$text) {
    $hit = Get-Catalog | Where-Object { $_.name -eq $text.ToLower() } | Select-Object -First 1
    if ($hit) { Say "Catalog: $($hit.name) -> $($hit.repo)"; $text = $hit.repo }
    $repo = ConvertTo-Repo $text
    $name = $repo.Name.ToLower()
    if ($hit) { $name = $hit.name }
    $work = Join-Path $WorkDir $name
    if (Test-Path $work) { Remove-Item $work -Recurse -Force }
    New-Item -ItemType Directory -Force $work | Out-Null

    $dl      = Get-Download $repo $work
    $content = Expand-Safe $dl $work
    $plan    = @(Get-Plan $content)

    if ($plan.Count -eq 0) {
        Say "Could not work out where $name's files go. Downloaded layout:" Red
        Get-ChildItem $content -Recurse -Depth 2 | Select-Object -First 40 | ForEach-Object { Say "  $($_.FullName.Substring($content.Length))" }
        throw "Unknown layout. Nothing was copied. (Open an issue or add a rule in Get-Plan.)"
    }
    # Refuse partial installs: every top-level item in the download must be placed (or be a harmless doc file).
    $ignore = @('readme*', 'license*', 'licence*', 'changelog*', 'copying*', '.git*', '.github', 'docs', '*.md', '*.txt')
    $uncovered = @()
    foreach ($i in Get-ChildItem $content -Force) {
        $isCovered = $false
        foreach ($p in $plan) {
            if ($p.Src -eq $i.FullName -or $p.Src.StartsWith($i.FullName + '\')) { $isCovered = $true; break }
        }
        if ($isCovered) { continue }
        $skip = $false
        foreach ($g in $ignore) { if ($i.Name -like $g) { $skip = $true; break } }
        if (-not $skip) { $uncovered += $i.Name }
    }
    if ($uncovered.Count -gt 0) {
        throw ("This package also contains: $($uncovered -join ', '), which Anvil does not know where to put. " +
               "Installing only part of it would leave it broken, so nothing was copied. " +
               "(It is probably laid out as a copy of the Kindle's root folder, which Anvil does not support yet.)")
    }
    Show-Plan $plan
    if ($DryRun) { Say 'Dry run: nothing copied to the Kindle.' Green; return }

    $k = Get-RequiredKindle
    if (-not $Yes) {
        $a = Read-Host "Install $name $($dl.Tag) onto the Kindle at $k ? Type yes to continue"
        if ($a -ne 'yes') { Say 'Cancelled. Nothing copied.' Yellow; return }
    }
    foreach ($p in $plan) {
        $dest = Join-Path $k $p.Dest
        New-Item -ItemType Directory -Force (Split-Path $dest) | Out-Null
        if ((Test-Path $p.Src -PathType Container) -and (Test-Path $dest)) { Remove-Item $dest -Recurse -Force }
        Copy-Item $p.Src $dest -Recurse -Force
    }
    Repair-LineEndings $k $plan
    Save-Manifest $name $repo $dl.Tag $plan
    Write-DeviceManifest $k $name @($plan | ForEach-Object { $_.Dest })
    Say "Installed $name $($dl.Tag). Eject the Kindle, then look in KUAL / your library." Green
}

# Kindle shell scripts must use Unix line endings.
function Repair-LineEndings([string]$k, $plan) {
    foreach ($p in $plan) {
        $dest = Join-Path $k $p.Dest
        $files = if (Test-Path $dest -PathType Container) { Get-ChildItem $dest -Recurse -File -Filter *.sh } else { Get-Item $dest | Where-Object { $_.Extension -eq '.sh' } }
        foreach ($f in $files) {
            $b = [IO.File]::ReadAllBytes($f.FullName)
            if ($b -contains 13) {
                $t = [Text.Encoding]::UTF8.GetString($b) -replace "`r`n", "`n"
                [IO.File]::WriteAllBytes($f.FullName, [Text.UTF8Encoding]::new($false).GetBytes($t))
                Say "  fixed line endings: $($f.Name)"
            }
        }
    }
}

function Invoke-Remove([string]$name) {
    $mf = Join-Path $PkgDir "$($name.ToLower()).json"
    if (-not (Test-Path $mf)) { throw "No installed package called '$name'. Try: .\anvil.ps1 list" }
    $m = Get-Content $mf -Raw | ConvertFrom-Json
    $k = Get-RequiredKindle
    Say "Will delete from the Kindle:" Yellow
    $m.items | ForEach-Object { Say "  $_" Yellow }
    if (-not $Yes) { if ((Read-Host 'Type yes to delete') -ne 'yes') { Say 'Cancelled.'; return } }
    foreach ($i in $m.items) {
        $p = Join-Path $k $i
        if (Test-Path $p) { Remove-Item $p -Recurse -Force }
    }
    Remove-Item $mf
    $dm = Join-Path $k "extensions\Anvil\packages\$($name.ToLower()).txt"
    if (Test-Path $dm) { Remove-Item $dm -Force }
    Say "Removed $name." Green
}

# If an app was removed on the Kindle itself, forget its PC record (nothing from it is left on the Kindle).
function Sync-Records {
    $k = Get-KindleRoot
    if (-not $k -or -not (Test-Path $PkgDir)) { return }
    foreach ($f in Get-ChildItem $PkgDir -Filter *.json) {
        $m = Get-Content $f.FullName -Raw | ConvertFrom-Json
        $left = @($m.items | Where-Object { Test-Path (Join-Path $k $_) })
        if ($left.Count -eq 0) {
            Remove-Item $f.FullName -Force
            $dm = Join-Path $k "extensions\Anvil\packages\$($m.name).txt"
            if (Test-Path $dm) { Remove-Item $dm -Force }
            Say "Forgot $($m.name) (it is no longer on the Kindle)" Yellow
        }
    }
}

function Invoke-List {
    Sync-Records
    if (-not (Test-Path $PkgDir)) { Say 'Nothing installed through Anvil yet.'; return }
    $any = $false
    foreach ($f in Get-ChildItem $PkgDir -Filter *.json) {
        $m = Get-Content $f.FullName -Raw | ConvertFrom-Json
        Say ("{0,-20} {1,-12} {2}" -f $m.name, $m.tag, $m.repo); $any = $true
    }
    if (-not $any) { Say 'Nothing installed through Anvil yet.' }
}

function Invoke-Update {
    if (-not (Test-Path $PkgDir)) { Say 'Nothing to update.'; return }
    foreach ($f in Get-ChildItem $PkgDir -Filter *.json) {
        $m = Get-Content $f.FullName -Raw | ConvertFrom-Json
        $repo = ConvertTo-Repo $m.repo
        $latest = $null
        try { $latest = (Invoke-RestMethod "https://api.github.com/repos/$($repo.Owner)/$($repo.Name)/releases/latest" -Headers $Headers).tag_name } catch {
            try { $latest = (Invoke-RestMethod "https://api.github.com/repos/$($repo.Owner)/$($repo.Name)/commits/HEAD" -Headers $Headers).sha.Substring(0, 7) } catch {}
        }
        if ($latest -and $latest -ne $m.tag) { Say "$($m.name): $($m.tag) -> $latest" Cyan; Invoke-Add $m.repo }
        else { Say "$($m.name): up to date ($($m.tag))" }
    }
}

# Copy the menus in kindle/extensions to the Kindle (never touches log files).
function Invoke-Setup {
    $k = Get-RequiredKindle
    $src = Join-Path $Root 'kindle\extensions'
    foreach ($d in Get-ChildItem $src -Directory) {
        $dest = Join-Path $k "extensions\$($d.Name)"
        New-Item -ItemType Directory -Force $dest | Out-Null
        Copy-Item (Join-Path $d.FullName '*') $dest -Recurse -Force
        Say "Copied $($d.Name)"
    }
    $plan = @(Get-ChildItem $src -Directory | ForEach-Object { New-Item2 $_.FullName "extensions\$($_.Name)" 'KUAL extension' })
    Repair-LineEndings $k $plan
    # give the on-device menu a record of everything Anvil has installed
    Sync-Records
    if (Test-Path $PkgDir) {
        foreach ($f in Get-ChildItem $PkgDir -Filter *.json) {
            $m = Get-Content $f.FullName -Raw | ConvertFrom-Json
            Write-DeviceManifest $k $m.name @($m.items)
            Say "Recorded $($m.name) for the on-device menu"
        }
    }
    Say 'Done. Eject the Kindle, then open KUAL.' Green
}

function Invoke-Status {
    $k = Get-KindleRoot
    if (-not $k) { Say 'Kindle: not connected' Yellow; return }
    Say "Kindle: $k   $((Get-Content (Join-Path $k 'system\version.txt') -TotalCount 1))" Green
    Say 'KUAL extensions:'
    Get-ChildItem (Join-Path $k 'extensions') -Directory -ErrorAction SilentlyContinue | ForEach-Object { Say "  $($_.Name)" }
    Say 'Installed through Anvil:'
    Invoke-List
}

switch ($Command.ToLower()) {
    'add'     { if (-not $Target) { throw 'Usage: .\anvil.ps1 add <github url or owner/repo>' }; Invoke-Add $Target }
    'install' { if (-not $Target) { throw 'Usage: .\anvil.ps1 install <github url or owner/repo>' }; Invoke-Add $Target }
    'remove'  { if (-not $Target) { throw 'Usage: .\anvil.ps1 remove <name>' }; Invoke-Remove $Target }
    'browse'  { Invoke-Browse }
    'list'    { Invoke-List }
    'update'  { Invoke-Update }
    'setup'   { Invoke-Setup }
    'status'  { Invoke-Status }
    default   { Get-Help $PSCommandPath | Out-String | Write-Host }
}
