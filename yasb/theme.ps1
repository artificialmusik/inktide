# Writes themes\blackgold.qml with accent colors taken from the wallpaper.
#   theme.ps1 [-Scheme fire|match|vivid|soft|mono|gruvbox|kanagawa|catppuccin|crimson|olive|forest|ocean|violet|rose|slate|onyx|retro|cream|custom] [-Wallpaper <picture>]
# Without -Scheme the last choice is kept. "fire" is the fixed red and orange.
param([string]$Scheme, [string]$Wallpaper, [string]$Accent, [string]$Second, [ValidateSet('', 'dark', 'light')][string]$Mode = '',
    [ValidatePattern('^(all|main|side(-[a-z0-9-]+)?)$')][string]$Target = 'all',   # a bar's name
    [int]$Opacity = -1,   # bars and drop-downs, 30 to 100 percent
    [int]$Contrast = -1,  # text and panels against the background, 0 to 100, 50 is as designed
    [int]$Saturation = -1)   # strength of the two colors, 0 (grey) to 100 (double), 50 is as designed
# Scheme "custom" is two colors of your own, given as -Accent and -Second (#RRGGBB) and remembered
# The main screen's bar uses themes\blackgold.qml; every other screen's bar has themes\<bar name>.qml
$main = "$env:LOCALAPPDATA\YASB\theme.json"
$saved = if ($Target -like 'side*') { "$env:LOCALAPPDATA\YASB\theme-$Target.json" } else { $main }
$last = Get-Content $saved -Raw -ErrorAction SilentlyContinue | ConvertFrom-Json
if (-not $last) { $last = Get-Content $main -Raw -ErrorAction SilentlyContinue | ConvertFrom-Json }
# Two colors of your own, kept while other schemes are in use
$own = @(
    if ($Accent -match '^#[0-9A-Fa-f]{6}$') { $Accent } elseif ($last.own) { $last.own[0] } else { '#FF5C05' }
    if ($Second -match '^#[0-9A-Fa-f]{6}$') { $Second } elseif ($last.own) { $last.own[1] } else { '#38B6FF' }
)
if (-not $Scheme) { $Scheme = $last.scheme }
if (-not $Scheme) { $Scheme = 'fire' }
# Dark or light goes with any scheme, and is kept until changed
if (-not $Mode) { $Mode = $last.mode }
if (-not $Mode) { $Mode = 'dark' }
if ($Opacity -lt 0) { $Opacity = if ($last.opacity) { $last.opacity } else { 80 } }
$Opacity = [math]::Max(30, [math]::Min(100, $Opacity))
if ($Contrast -lt 0) { $Contrast = if ($null -ne $last.contrast) { $last.contrast } else { 50 } }
if ($Saturation -lt 0) { $Saturation = if ($null -ne $last.saturation) { $last.saturation } else { 50 } }
$Contrast = [math]::Min(100, $Contrast); $Saturation = [math]::Min(100, $Saturation)
if (-not $Wallpaper) { $Wallpaper = (Get-ItemProperty 'HKCU:\Control Panel\Desktop').WallPaper }

function ConvertTo-Hex([double]$h, [double]$s, [double]$v) {
    $c = $v * $s; $x = $c * (1 - [math]::Abs((($h / 60) % 2) - 1)); $m = $v - $c
    $rgb = switch ([int][math]::Floor($h / 60) % 6) { 0 { $c, $x, 0 } 1 { $x, $c, 0 } 2 { 0, $c, $x } 3 { 0, $x, $c } 4 { $x, 0, $c } 5 { $c, 0, $x } }
    '#{0:X2}{1:X2}{2:X2}' -f [int](255 * ($rgb[0] + $m)), [int](255 * ($rgb[1] + $m)), [int](255 * ($rgb[2] + $m))
}

# The two strongest hues in the picture, or nothing when it is all but grey
function Get-Hues($path) {
    Add-Type -AssemblyName System.Drawing
    $source = [System.Drawing.Image]::FromFile($path)
    $small = New-Object System.Drawing.Bitmap $source, 96, 54
    $source.Dispose()
    $weight = New-Object double[] 24
    foreach ($x in 0..95) { foreach ($y in 0..53) {
        $p = $small.GetPixel($x, $y)
        $max = [math]::Max($p.R, [math]::Max($p.G, $p.B)) / 255
        $min = [math]::Min($p.R, [math]::Min($p.G, $p.B)) / 255
        if ($max -lt 0.18) { continue }
        $sat = ($max - $min) / $max
        if ($sat -lt 0.2) { continue }
        $weight[[int][math]::Floor($p.GetHue() / 15) % 24] += $sat * $sat * $max
    } }
    $small.Dispose()
    $order = 0..23 | Sort-Object { $weight[$_] } -Descending
    if ($weight[$order[0]] -lt 4) { return }
    $first = $order[0] * 15 + 7
    $second = $order | Where-Object { $d = [math]::Abs($_ * 15 + 7 - $first); [math]::Min($d, 360 - $d) -ge 30 -and $weight[$_] -gt $weight[$order[0]] * 0.15 } | Select-Object -First 1
    $first
    if ($null -ne $second) { $second * 15 + 7 } else { ($first + 35) % 360 }
}

# Schemes with their own colors, whatever the wallpaper
$fixed = @{ fire = '#FF5C05', '#FFBD0D'; gruvbox = '#FE8019', '#FABD2F'; kanagawa = '#7E9CD8', '#E6C384'; catppuccin = '#CBA6F7', '#F5C2E7' }
$accent, $second = $fixed['fire']
$card, $control, $controlHover = '#161618', '#1C1C1F', '#29292D'
# Themes made around one wallpaper each: accent, second, card, control, control under the pointer
$made = @{
    crimson = '#FF5436', '#FF9A5C', '#1C1311', '#261917', '#35221F'
    olive = '#D6E63A', '#9BB81E', '#17180F', '#202116', '#2D2F1E'
    forest = '#5BE03C', '#A8F28A', '#111A10', '#172315', '#21311D'
    ocean = '#2E9BFF', '#4FD8E8', '#0F161F', '#151F2B', '#1D2C3C'
    violet = '#A66BFF', '#E08BFF', '#171120', '#1F182C', '#2C223D'
    rose = '#FF3D6E', '#FF8FA8', '#1D1015', '#28161D', '#381E28'
    slate = '#C9CAD1', '#8E9099', '#17181B', '#202125', '#2C2E33'
    onyx = '#EDEDED', '#7A7A7A', '#0F0F10', '#171718', '#222224'
    retro = '#D79921', '#689D6A', '#1D1B18', '#282520', '#37332C'
    cream = '#EBDBB2', '#FB4934', '#1C1A16', '#27241E', '#36322A'
}
if ($Scheme -eq 'custom') {
    $accent, $second = $own
    # Cards and controls take a little of the main color
    $card, $control, $controlHover = @(@('#141416', 0.05), @('#19191C', 0.08), @('#262629', 0.12)) | ForEach-Object {
        $base, $share = $_
        '#' + -join (1, 3, 5 | ForEach-Object { '{0:X2}' -f [int]([convert]::ToInt32($base.Substring($_, 2), 16) * (1 - $share) + [convert]::ToInt32($accent.Substring($_, 2), 16) * $share) })
    }
} elseif ($made.ContainsKey($Scheme)) {
    $accent, $second, $card, $control, $controlHover = $made[$Scheme]
} elseif ($fixed.ContainsKey($Scheme)) {
    $accent, $second = $fixed[$Scheme]
} else {
    $hues = @()
    if ($Scheme -ne 'mono') { try { $hues = @(Get-Hues $Wallpaper) } catch {} }
    if ($hues.Count -eq 2) {
        $sat = switch ($Scheme) { 'vivid' { 1.0 } 'soft' { 0.42 } default { 0.78 } }
        $accent = ConvertTo-Hex $hues[0] $sat 1.0
        $second = ConvertTo-Hex $hues[1] ($sat * 0.85) 1.0
    } else {
        $accent, $second = '#E4E4EA', '#A6A6B0'
    }
}
function Get-Luminance($hex) {
    $lin = 1, 3, 5 | ForEach-Object { $v = [convert]::ToInt32($hex.Substring($_, 2), 16) / 255
        if ($v -le 0.04045) { $v / 12.92 } else { [math]::Pow(($v + 0.055) / 1.055, 2.4) } }
    0.2126 * $lin[0] + 0.7152 * $lin[1] + 0.0722 * $lin[2]
}
# Mixes two colors; $share is how much of the second
function Join-Color($base, $tint, $share) {
    '#' + -join (1, 3, 5 | ForEach-Object { '{0:X2}' -f [int]([convert]::ToInt32($base.Substring($_, 2), 16) * (1 - $share) + [convert]::ToInt32($tint.Substring($_, 2), 16) * $share) })
}

# Pushes a color away from its brightest part, or back toward grey
function Set-Saturation($hex) {
    $rgb = 1, 3, 5 | ForEach-Object { [convert]::ToInt32($hex.Substring($_, 2), 16) }
    $top = ($rgb | Measure-Object -Maximum).Maximum
    '#' + -join ($rgb | ForEach-Object { '{0:X2}' -f [int][math]::Max(0, $top - ($top - $_) * $Saturation / 50) })
}
if ($Saturation -ne 50) { $accent = Set-Saturation $accent; $second = Set-Saturation $second }

$text, $textSecondary, $textTertiary = '#ECECEE', '#B4B4BA', '#7C7C84'
$background, $edge, $barFill, $menuFill = '#0A0A0B', '#2C2C2E', '#CC0A0A0B', '#E60E0D0C'
if ($Mode -eq 'light') {
    # Bright schemes wash out on white, so both colors are deepened until they read on it
    $deepen = { param($hex) while ((Get-Luminance $hex) -gt 0.2) { $hex = Join-Color $hex '#000000' 0.08 }; $hex }
    $accent = & $deepen $accent
    $second = & $deepen $second
    $text, $textSecondary, $textTertiary = '#17171A', '#46464E', '#6E6E78'
    $background, $edge, $barFill, $menuFill = '#F4F4F6', '#D2D2D8', '#E6F4F4F6', '#F2F6F6F8'
    $card = Join-Color '#FFFFFF' $accent 0.05
    $control = Join-Color '#FFFFFF' $accent 0.11
    $controlHover = Join-Color '#FFFFFF' $accent 0.20
} else {
    # A very dark color of your own would vanish into the black, so it is lifted until it shows
    $lift = { param($hex) while ((Get-Luminance $hex) -lt 0.1) { $hex = Join-Color $hex '#FFFFFF' 0.08 }; $hex }
    $accent = & $lift $accent
    $second = & $lift $second
}
# Contrast: above 50 text and panels stand further from the background, below 50 they sink into it
$push = ($Contrast - 50) / 50
function Set-Contrast($hex, $strong, $more, $less) {
    if ($push -ge 0) { Join-Color $hex $strong ($push * $more) } else { Join-Color $hex $background (-$push * $less) }
}
$ink = if ($Mode -eq 'light') { '#000000' } else { '#FFFFFF' }
$text = Set-Contrast $text $ink 1 0.25
$textSecondary = Set-Contrast $textSecondary $ink 0.8 0.3
$textTertiary = Set-Contrast $textTertiary $ink 0.7 0.35
$card, $control, $controlHover, $edge = $card, $control, $controlHover, $edge | ForEach-Object { Set-Contrast $_ $ink 0.16 0.8 }

$r, $g, $b = 1, 3, 5 | ForEach-Object { [convert]::ToInt32($accent.Substring($_, 2), 16) / 255 }
$onAccent = if (0.2126 * $r + 0.7152 * $g + 0.0722 * $b -gt 0.3) { '#0E0E10' } else { '#FFFFFF' }

$barFill = '#{0:X2}{1}' -f [int](2.55 * $Opacity), $background.Substring(1)

$theme = @"
import QtQuick
import Yasb.Themes

// Written by theme.ps1 (scheme: $Scheme). Black, neutral edges, accents from the chosen scheme.
Theme {
    colors {
        text: "$text"
        textSecondary: "$textSecondary"
        textTertiary: "$textTertiary"
        textOnAccent: "$onAccent"
        background: "$background"
        card: "$card"
        cardBorder: "$edge"
        border: "$edge"
        divider: "$edge"
        hover: Qt.alpha("$accent", 0.22)
        pressed: Qt.alpha("$accent", 0.14)
        selected: Qt.alpha("$accent", 0.26)
        control: "$control"
        controlHover: "$controlHover"
        controlBorder: "$edge"
        accent: "$accent"
        warning: "$second"
        critical: "#FF2A1F"
    }

    bar {
        background: "$barFill"
        border: "$edge"
        // One glyph size for every icon on the bar
        iconFont.pixelSize: 16
    }

    popup {
        background: "$barFill"
        border: "$edge"
    }

    menu {
        background: "$menuFill"
        border: "$edge"
    }
}
"@
New-Item -ItemType Directory -Force (Split-Path $main) | Out-Null
$targets = @(if ($Target -eq 'all') { 'main'; (Get-ChildItem "$PSScriptRoot\themes\side*.qml").BaseName } else { $Target })
foreach ($key in $targets) {
    $name = if ($key -eq 'main') { 'theme.json' } else { "theme-$key.json" }
    @{ scheme = $Scheme; own = $own; mode = $Mode; opacity = $Opacity; contrast = $Contrast; saturation = $Saturation } | ConvertTo-Json | Set-Content "$env:LOCALAPPDATA\YASB\$name"
}
foreach ($key in $targets) {
    $name = if ($key -eq 'main') { 'blackgold' } else { $key }
    $file = "$PSScriptRoot\themes\$name.qml"
    if ((Get-Content $file -Raw -ErrorAction SilentlyContinue) -ne "$theme`r`n") { Set-Content $file $theme }
}
# Windows wears the main bar's colors too, when that switch is on
# Telling every open program takes a couple of seconds, so it runs on its own
if ($Target -in 'all', 'main' -and (Test-Path "$env:LOCALAPPDATA\YASB\windows-colors.before.json")) {
    Start-Process conhost.exe -ArgumentList "--headless pwsh -NoProfile -File `"$PSScriptRoot\windows_colors.ps1`" -Do sync"
}
ConvertTo-Json -Compress @{ scheme = $Scheme; mode = $Mode; opacity = $Opacity; contrast = $Contrast; saturation = $Saturation; accent = $accent; second = $second }
