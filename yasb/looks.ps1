# A look of its own for each workspace: bar colors and wallpaper.
#   -Do switch -Screen main|side -Spot "x,y" -Workspace N   run by the bar when a screen changes workspace
#   -Do keep   -Screen main|side|all     keep what is showing for the workspace that screen is on
#   -Do forget -Screen main|side|all     that workspace goes back to the everyday look
#   -Do on | off | info
# Workspaces without a look of their own show the everyday look: whatever was showing on
# them before you went to one that has its own.
param([ValidateSet('switch', 'keep', 'forget', 'on', 'off', 'info')][string]$Do = 'info',
    [ValidatePattern('^(all|main|side(-[a-z0-9-]+)?)$')][string]$Screen = 'main', [string]$Spot = '', [string]$Workspace = '')
$ErrorActionPreference = 'Stop'
# Astur names workspaces like m131073-w2; only the number lasts across restarts
$Workspace = $Workspace -replace '^m\d+-w', ''
$data = "$env:LOCALAPPDATA\YASB"
$file = "$data\looks.json"
$pictures = "$data\looks"
New-Item -ItemType Directory -Force $pictures | Out-Null

# The newest workspace asked for wins when several switches arrive close together
if ($Do -eq 'switch') { Set-Content "$pictures\want-$Screen" $Workspace }
$lock = New-Object Threading.Mutex($false, 'Local\yasb-looks')
try { [void]$lock.WaitOne(15000) } catch [Threading.AbandonedMutexException] {}

$state = @{ on = $false; at = @{}; everyday = @{}; saved = @{} }
if (Test-Path $file) { $read = Get-Content $file -Raw | ConvertFrom-Json -AsHashtable; foreach ($k in @($read.Keys)) { $state[$k] = $read[$k] } }
function Save-State { $state | ConvertTo-Json -Depth 6 | Set-Content $file }

function Get-Picture($spot) {
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\live_wallpaper.ps1" -Do which -Screen $spot | ConvertFrom-Json
}
function Get-Theme($screen) {
    $name = if ($screen -ne 'main' -and (Test-Path "$data\theme-$screen.json")) { "theme-$screen.json" } else { 'theme.json' }
    Get-Content "$data\$name" -Raw | ConvertFrom-Json -AsHashtable
}

# Only screens that are plugged in now; the others keep their saved looks for when they are back
function Get-Present {
    Add-Type -AssemblyName System.Windows.Forms
    $all = [System.Windows.Forms.Screen]::AllScreens
    foreach ($key in @($state.at.Keys)) {
        $x, $y = $state.at[$key].spot -split ',' | ForEach-Object { [int]$_ }
        if ($all | Where-Object { [math]::Abs($_.Bounds.X - $x) -lt 100 -and [math]::Abs($_.Bounds.Y - $y) -lt 100 }) { $key }
    }
}

# What a screen shows now
function Get-Look($screen) {
    $look = Get-Theme $screen
    $now = Get-Picture $state.at[$screen].spot
    $look.live = [bool]$now.live
    $picture = [string]$now.picture
    # Kept as a copy unless it is one of the wallpapers folder's own, which stay put
    if (-not $look.live -and $picture -and (Test-Path -LiteralPath $picture) -and -not $picture.StartsWith("$PSScriptRoot\wallpapers\", 'OrdinalIgnoreCase')) {
        $copy = "$pictures\$((Get-FileHash -LiteralPath $picture -Algorithm SHA1).Hash.Substring(0, 16))$([IO.Path]::GetExtension($picture))"
        if (-not (Test-Path $copy)) { Copy-Item -LiteralPath $picture $copy }
        $picture = $copy
    }
    $look.picture = $picture
    $look
}

function Set-Look($screen, $look) {
    $theme = Get-Theme $screen
    $differs = 'scheme', 'mode', 'opacity', 'contrast', 'saturation' | Where-Object { "$($theme[$_])" -ne "$($look[$_])" }
    if ($differs -or "$($theme.own)" -ne "$($look.own)") {
        $with = @{ Scheme = $look.scheme; Mode = $look.mode; Target = $screen }
        if ($look.own) { $with.Accent = $look.own[0]; $with.Second = $look.own[1] }
        foreach ($k in 'Opacity', 'Contrast', 'Saturation') { if ($null -ne $look[$k.ToLower()]) { $with[$k] = $look[$k.ToLower()] } }
        if ($look.picture -and (Test-Path -LiteralPath $look.picture)) { $with.Wallpaper = $look.picture }
        & "$PSScriptRoot\theme.ps1" @with | Out-Null
    }
    $spot = $state.at[$screen].spot
    $now = Get-Picture $spot
    $run = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "$PSScriptRoot\live_wallpaper.ps1", '-Screen', $spot)
    if ($look.live) { if (-not $now.live) { powershell.exe @run -Do play } }
    elseif ($look.picture -and (Test-Path -LiteralPath $look.picture) -and ($now.live -or $now.picture -ne $look.picture)) { powershell.exe @run -Do still -Picture $look.picture }
}

$screens = if ($Screen -eq 'all') { @(Get-Present) } else { @($Screen) }
switch ($Do) {
    'switch' {
        if ((Get-Content "$pictures\want-$Screen" -ErrorAction SilentlyContinue) -ne $Workspace) { break }
        $from = $state.at[$Screen].ws
        $state.at[$Screen] = @{ ws = $Workspace; spot = $Spot }
        if ($state.on -and $from -and $from -ne $Workspace) {
            if (-not $state.saved[$Screen]) { $state.saved[$Screen] = @{} }
            $had = $state.saved[$Screen][$from]
            $has = $state.saved[$Screen][$Workspace]
            # Leaving an ordinary workspace for a special one: remember the ordinary look
            if ($has -and -not $had) { $state.everyday[$Screen] = Get-Look $Screen }
            $target = if ($has) { $has } elseif ($had) { $state.everyday[$Screen] }
            if ($target) { Set-Look $Screen $target }
        }
        Save-State
    }
    'keep' {
        foreach ($s in $screens) {
            if (-not $state.saved[$s]) { $state.saved[$s] = @{} }
            $state.saved[$s][$state.at[$s].ws] = Get-Look $s
        }
        Save-State
    }
    'forget' {
        foreach ($s in $screens) {
            if (-not $state.saved[$s] -or -not $state.saved[$s][$state.at[$s].ws]) { continue }
            $state.saved[$s].Remove($state.at[$s].ws)
            if ($state.on -and $state.everyday[$s]) { Set-Look $s $state.everyday[$s] }
        }
        Save-State
    }
    'on' {
        $state.on = $true
        foreach ($s in @(Get-Present)) { $state.everyday[$s] = Get-Look $s }
        Save-State
    }
    'off' {
        # A screen left on a special workspace goes back to the everyday look
        foreach ($s in @(Get-Present)) {
            if ($state.on -and $state.saved[$s] -and $state.saved[$s][$state.at[$s].ws] -and $state.everyday[$s]) { Set-Look $s $state.everyday[$s] }
        }
        $state.on = $false; Save-State
    }
    'info' {
        $out = @{ on = [bool]$state.on }
        foreach ($s in @($state.at.Keys)) { $ws = $state.at[$s].ws; $out[$s] = @{ at = $ws; saved = [bool]($state.saved[$s] -and $state.saved[$s][$ws]) } }
        $out | ConvertTo-Json -Compress
    }
}
$lock.ReleaseMutex()
