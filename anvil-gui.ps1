<#
.SYNOPSIS
  Anvil Manager - a window to see what is on your Kindle, how much space it uses,
  remove things, and add new apps. Double-click "Anvil Manager.cmd" to open it.
  Use -Dump to print what it sees without opening the window (for testing).
#>
param([switch]$Dump, [switch]$SelfTest)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing

$Root   = $PSScriptRoot
$Anvil  = Join-Path $Root 'anvil.ps1'
$PkgDir = Join-Path $Root 'packages'
$PsExe  = (Get-Process -Id $PID).Path

function Get-KindleRoot {
    foreach ($v in (Get-Volume | Where-Object { $_.DriveLetter -and $_.DriveType -eq 'Removable' })) {
        $p = "$($v.DriveLetter):\"
        if (Test-Path (Join-Path $p 'system\version.txt')) { return $p }
    }
    return $null
}

function Get-PathSize([string]$p) {
    if (-not (Test-Path $p)) { return [int64]0 }
    if (Test-Path $p -PathType Container) {
        $s = (Get-ChildItem $p -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum
        if ($s) { return [int64]$s } else { return [int64]0 }
    }
    return [int64](Get-Item $p -Force).Length
}

function Format-Size([int64]$b) {
    if ($b -ge 1GB) { return ('{0:N2} GB' -f ($b / 1GB)) }
    if ($b -ge 1MB) { return ('{0:N1} MB' -f ($b / 1MB)) }
    return ('{0:N0} KB' -f ($b / 1KB))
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

$Protected = @('extensions\anvil', 'extensions\disableads', 'extensions\koreader', 'extensions\mrinstaller', 'extensions\renameotabin')

function New-Row($name, $kind, $size, $version, $note, $paths) {
    [pscustomobject]@{ Name = $name; Kind = $kind; Size = [int64]$size; Version = $version; Note = $note; Paths = @($paths) }
}

# Everything on the Kindle: apps Anvil installed, apps added by hand, and the rest (read-only) with sizes.
function Get-Rows([string]$k) {
    $rows = @(); $managed = @{}
    if (Test-Path $PkgDir) {
        foreach ($f in Get-ChildItem $PkgDir -Filter *.json) {
            $m = Get-Content $f.FullName -Raw | ConvertFrom-Json
            $left = @($m.items | Where-Object { Test-Path (Join-Path $k $_) })
            if ($left.Count -eq 0) { Remove-Item $f.FullName -Force; continue }   # removed on the Kindle itself
            $size = [int64]0
            foreach ($i in $m.items) { $managed[$i.ToLower()] = 1; $size += Get-PathSize (Join-Path $k $i) }
            $rows += New-Row $m.name 'Anvil' $size $m.tag $m.repo @($m.items)
        }
    }
    # KUAL extensions: Anvil-managed ones are above; protected setup tools are read-only; the rest were added by hand
    $ext = Join-Path $k 'extensions'
    if (Test-Path $ext) {
        foreach ($d in Get-ChildItem $ext -Directory) {
            $rel = "extensions\$($d.Name)"
            if ($managed.ContainsKey($rel.ToLower())) { continue }
            if ($Protected -contains $rel.ToLower()) {
                $rows += New-Row $d.Name 'Other (not managed)' (Get-PathSize $d.FullName) '' 'setup tool, protected' @()
            } else {
                $rows += New-Row $d.Name 'Other (removable)' (Get-PathSize $d.FullName) '' 'added by hand' @($rel)
            }
        }
    }
    $docs = Join-Path $k 'documents'
    if (Test-Path $docs) {
        # library scripts (scriptlets with a "# Name:" line) added by hand, plus a same-named data folder
        foreach ($f in Get-ChildItem $docs -File -Filter *.sh) {
            $rel = "documents\$($f.Name)"
            if ($managed.ContainsKey($rel.ToLower())) { continue }
            $head = Get-Content $f.FullName -TotalCount 15 -ErrorAction SilentlyContinue
            $hit = $head | Select-String '^#\s*Name:\s*(.+)$' | Select-Object -First 1
            if (-not $hit) { continue }
            $paths = @($rel); $size = [int64]$f.Length
            $baseName = [IO.Path]::GetFileNameWithoutExtension($f.Name)
            $sib = Join-Path $docs $baseName
            if (Test-Path $sib -PathType Container) { $paths += "documents\$baseName"; $size += Get-PathSize $sib }
            $rows += New-Row $hit.Matches[0].Groups[1].Value.Trim() 'Other (removable)' $size '' 'library script added by hand' $paths
        }
        $docSize = Get-PathSize $docs
        foreach ($i in $managed.Keys) { if ($i -like 'documents\*') { $docSize -= Get-PathSize (Join-Path $k $i) } }
        $rows += New-Row 'Books and documents' 'Info' $docSize '' 'documents folder' @()
    }
    # MR Packages (.bin installers). The KUAL booklet hotfix is part of the jailbreak setup: protected.
    $mrp = Join-Path $k 'mrpackages'
    if (Test-Path $mrp) {
        foreach ($f in Get-ChildItem $mrp -File -Filter *.bin) {
            if ($f.Name -like 'Update_KUALBooklet*') { continue }
            $rel = "mrpackages\$($f.Name)"
            if ($managed.ContainsKey($rel.ToLower())) { continue }
            $rows += New-Row $f.Name 'Other (removable)' $f.Length '' 'installer package added by hand' @($rel)
        }
    }
    # every other top-level folder, so the storage picture adds up (read-only)
    foreach ($d in Get-ChildItem $k -Directory -Force -ErrorAction SilentlyContinue) {
        if ($d.Attributes -band ([IO.FileAttributes]::Hidden -bor [IO.FileAttributes]::System)) { continue }
        if (@('extensions', 'documents') -contains $d.Name) { continue }
        $label = $d.Name
        if ($d.Name -eq 'koreader') { $label = 'koreader (app files)' }
        $rows += New-Row $label 'Other (not managed)' (Get-PathSize $d.FullName) '' 'folder' @()
    }
    return $rows
}

function Get-Space([string]$k) {
    $v = Get-Volume -DriveLetter $k.Substring(0, 1)
    [pscustomobject]@{ Total = [int64]$v.Size; Free = [int64]$v.SizeRemaining }
}

function Invoke-Anvil([string[]]$argsList) {
    $out = & $PsExe -NoProfile -ExecutionPolicy Bypass -File $Anvil @argsList *>&1 | Out-String
    return $out.Trim()
}

if ($Dump) {
    $k = Get-KindleRoot
    if (-not $k) { 'No Kindle found'; return }
    $sp = Get-Space $k
    "Kindle $k  free $(Format-Size $sp.Free) of $(Format-Size $sp.Total)"
    Get-Rows $k | ForEach-Object { '{0,-24} {1,-22} {2,10}  {3}' -f $_.Name, $_.Kind, (Format-Size $_.Size), $_.Version }
    return
}

function Show-Text([string]$title, [string]$text, [string]$okText) {
    $f = New-Object Windows.Forms.Form
    $f.Text = $title; $f.Size = New-Object Drawing.Size(720, 520); $f.StartPosition = 'CenterParent'
    $t = New-Object Windows.Forms.TextBox
    $t.Multiline = $true; $t.ReadOnly = $true; $t.ScrollBars = 'Vertical'; $t.Font = New-Object Drawing.Font('Consolas', 9.5)
    $t.Text = $text; $t.Dock = 'Fill'; $t.SelectionStart = 0; $t.SelectionLength = 0
    $p = New-Object Windows.Forms.FlowLayoutPanel
    $p.Dock = 'Bottom'; $p.Height = 44; $p.FlowDirection = 'RightToLeft'
    $ok = New-Object Windows.Forms.Button; $ok.Text = $okText; $ok.Width = 130; $ok.Height = 30; $ok.DialogResult = 'OK'
    $cancel = New-Object Windows.Forms.Button; $cancel.Text = 'Cancel'; $cancel.Width = 90; $cancel.Height = 30; $cancel.DialogResult = 'Cancel'
    if ($okText) { $p.Controls.Add($ok) }
    $p.Controls.Add($cancel)
    $f.Controls.Add($t); $f.Controls.Add($p)
    return $f.ShowDialog()
}

# ---- window ----
$form = New-Object Windows.Forms.Form
$form.Text = 'Anvil Manager'; $form.Size = New-Object Drawing.Size(920, 640); $form.StartPosition = 'CenterScreen'
$form.Font = New-Object Drawing.Font('Segoe UI', 9.5)

$lblKindle = New-Object Windows.Forms.Label; $lblKindle.Location = '12,10'; $lblKindle.Size = '880,22'; $lblKindle.Font = New-Object Drawing.Font('Segoe UI', 11, [Drawing.FontStyle]::Bold)
$bar = New-Object Windows.Forms.ProgressBar; $bar.Location = '12,38'; $bar.Size = '880,18'; $bar.Anchor = 'Top,Left,Right'
$lblSpace = New-Object Windows.Forms.Label; $lblSpace.Location = '12,60'; $lblSpace.Size = '880,20'

$lv = New-Object Windows.Forms.ListView
$lv.Location = '12,90'; $lv.Size = '580,440'; $lv.View = 'Details'; $lv.FullRowSelect = $true; $lv.GridLines = $true; $lv.MultiSelect = $false
$lv.Anchor = 'Top,Left,Bottom'
[void]$lv.Columns.Add('Name', 190); [void]$lv.Columns.Add('Kind', 140); [void]$lv.Columns.Add('Size', 90); [void]$lv.Columns.Add('Version', 90)

$btnRefresh = New-Object Windows.Forms.Button; $btnRefresh.Text = 'Refresh'; $btnRefresh.Location = '12,540'; $btnRefresh.Size = '100,32'; $btnRefresh.Anchor = 'Bottom,Left'
$btnRemove = New-Object Windows.Forms.Button; $btnRemove.Text = 'Remove selected'; $btnRemove.Location = '120,540'; $btnRemove.Size = '150,32'; $btnRemove.Anchor = 'Bottom,Left'
$lblHint = New-Object Windows.Forms.Label; $lblHint.Location = '280,546'; $lblHint.Size = '320,22'; $lblHint.Anchor = 'Bottom,Left'
$lblHint.Text = 'Anvil and hand-added apps can be removed.'; $lblHint.ForeColor = [Drawing.Color]::DimGray

$grp = New-Object Windows.Forms.GroupBox; $grp.Text = 'Add an app'; $grp.Location = '606,90'; $grp.Size = '290,482'; $grp.Anchor = 'Top,Right,Bottom'
$lblAdd = New-Object Windows.Forms.Label; $lblAdd.Text = 'Catalog name or GitHub address:'; $lblAdd.Location = '10,24'; $lblAdd.Size = '270,20'
$txtAdd = New-Object Windows.Forms.TextBox; $txtAdd.Location = '10,46'; $txtAdd.Size = '270,24'
$btnAdd = New-Object Windows.Forms.Button; $btnAdd.Text = 'Preview and install'; $btnAdd.Location = '10,78'; $btnAdd.Size = '270,32'
$lblCat = New-Object Windows.Forms.Label; $lblCat.Text = 'Catalog (double-click to pick):'; $lblCat.Location = '10,124'; $lblCat.Size = '270,20'
$lstCat = New-Object Windows.Forms.ListBox; $lstCat.Location = '10,146'; $lstCat.Size = '270,320'; $lstCat.Anchor = 'Top,Left,Right,Bottom'; $lstCat.HorizontalScrollBar = $true
$grp.Controls.AddRange(@($lblAdd, $txtAdd, $btnAdd, $lblCat, $lstCat))

$form.Controls.AddRange(@($lblKindle, $bar, $lblSpace, $lv, $btnRefresh, $btnRemove, $lblHint, $grp))

$catalog = Get-Catalog
foreach ($c in ($catalog | Sort-Object category, name)) { [void]$lstCat.Items.Add(("{0}  -  {1}" -f $c.name, $c.desc)) }
$lstCat.Add_DoubleClick({ if ($lstCat.SelectedItem) { $txtAdd.Text = ($lstCat.SelectedItem -split '  -  ')[0] } })

$script:rows = @()
function Update-View {
    $lv.Items.Clear()
    $k = Get-KindleRoot
    if (-not $k) {
        $lblKindle.Text = 'No Kindle found. Plug it in by USB and press Refresh.'
        $lblSpace.Text = ''; $bar.Value = 0; $btnRemove.Enabled = $false; $btnAdd.Enabled = $false
        return
    }
    $btnAdd.Enabled = $true; $btnRemove.Enabled = $true
    $lblKindle.Text = "Kindle at $k   -   $((Get-Content (Join-Path $k 'system\version.txt') -TotalCount 1))"
    $sp = Get-Space $k
    $used = $sp.Total - $sp.Free
    $pct = 0
    if ($sp.Total -gt 0) { $pct = [int][math]::Round(100.0 * [double]$used / [double]$sp.Total) }
    if ($pct -gt 100) { $pct = 100 }
    $bar.Value = $pct
    $lblSpace.Text = "Used $(Format-Size $used) of $(Format-Size $sp.Total)   -   $(Format-Size $sp.Free) free"
    $script:rows = @(Get-Rows $k | Sort-Object Size -Descending)
    foreach ($r in $script:rows) {
        $it = New-Object Windows.Forms.ListViewItem($r.Name)
        [void]$it.SubItems.Add($r.Kind); [void]$it.SubItems.Add((Format-Size $r.Size)); [void]$it.SubItems.Add([string]$r.Version)
        if ($r.Kind -eq 'Anvil') { $it.ForeColor = [Drawing.Color]::DarkGreen }
        if ($r.Kind -like 'Other*' -or $r.Kind -eq 'Info') { $it.ForeColor = [Drawing.Color]::DimGray }
        $it.Tag = $r
        [void]$lv.Items.Add($it)
    }
}

$btnRefresh.Add_Click({ $form.Cursor = 'WaitCursor'; try { Update-View } finally { $form.Cursor = 'Default' } })

$btnRemove.Add_Click({
    if ($lv.SelectedItems.Count -eq 0) { [void][Windows.Forms.MessageBox]::Show('Pick an item in the list first.', 'Anvil Manager'); return }
    $r = $lv.SelectedItems[0].Tag
    if ($r.Kind -eq 'Other (removable)') {
        $k = Get-KindleRoot
        $listText = ($r.Paths | ForEach-Object { "  $_" }) -join "`r`n"
        $ans = [Windows.Forms.MessageBox]::Show("'$($r.Name)' was added by hand, not by Anvil.`r`n`r`nThis permanently deletes these from the Kindle ($(Format-Size $r.Size)):`r`n$listText`r`n`r`nThere is no recycle bin. Continue?", 'Remove (added by hand)', 'YesNo', 'Warning')
        if ($ans -ne 'Yes') { return }
        $form.Cursor = 'WaitCursor'
        try {
            foreach ($p in $r.Paths) {
                $full = Join-Path $k $p
                # only ever inside extensions\, documents\ or mrpackages\
                if ($p -notmatch '^(extensions|documents|mrpackages)\\[^\\]+') { continue }
                if (Test-Path $full) { Remove-Item $full -Recurse -Force }
            }
            Update-View
        } finally { $form.Cursor = 'Default' }
        return
    }
    if ($r.Kind -ne 'Anvil') {
        [void][Windows.Forms.MessageBox]::Show("'$($r.Name)' is part of your Kindle or its jailbreak setup, so it is read-only here. Removing it could break things.", 'Anvil Manager')
        return
    }
    $ans = [Windows.Forms.MessageBox]::Show("Delete '$($r.Name)' from the Kindle and free $(Format-Size $r.Size)?", 'Remove', 'YesNo', 'Warning')
    if ($ans -ne 'Yes') { return }
    $form.Cursor = 'WaitCursor'
    try { $out = Invoke-Anvil @('remove', $r.Name, '-Yes'); Update-View } finally { $form.Cursor = 'Default' }
    [void](Show-Text 'Removed' $out '')
})

$btnAdd.Add_Click({
    $t = $txtAdd.Text.Trim()
    if (-not $t) { [void][Windows.Forms.MessageBox]::Show('Type a catalog name or a GitHub address first.', 'Anvil Manager'); return }
    $form.Cursor = 'WaitCursor'
    try { $plan = Invoke-Anvil @('add', $t, '-DryRun') } finally { $form.Cursor = 'Default' }
    if ($plan -notmatch 'Plan - these will be copied') { [void](Show-Text 'Could not make a plan' $plan ''); return }
    $msg = $plan + "`r`n`r`nOnly install from pages you trust. Shell scripts run as root on the Kindle."
    if ((Show-Text 'Preview - nothing is copied yet' $msg 'Install') -ne 'OK') { return }
    $form.Cursor = 'WaitCursor'
    try { $out = Invoke-Anvil @('add', $t, '-Yes'); Update-View } finally { $form.Cursor = 'Default' }
    [void](Show-Text 'Result' ($out + "`r`n`r`nEject the Kindle from Windows before unplugging.") '')
})

$form.Add_Shown({
    try { Update-View } catch {
        if ($SelfTest) { $script:selfErr = $_.Exception.Message; $form.Close(); return }
        [void][Windows.Forms.MessageBox]::Show("Could not read the Kindle: $($_.Exception.Message)", 'Anvil Manager')
    }
    if ($SelfTest) { $script:selfCount = $lv.Items.Count; $form.Close() }
})
[void]$form.ShowDialog()
if ($SelfTest -and $script:selfErr) { "SELFTEST FAILED: $($script:selfErr)"; exit 1 }
if ($SelfTest) { "SELFTEST OK: window opened, $($script:selfCount) rows listed, catalog $($lstCat.Items.Count) entries" }
