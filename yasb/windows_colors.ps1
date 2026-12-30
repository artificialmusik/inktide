# Makes Windows wear the bar's colors: accent color and dark or light mode.
#   -Do on      remember how Windows looked, then follow the bar
#   -Do off     stop following and put Windows back as it was
#   -Do sync    follow again after a color change (does nothing unless it is on)
#   -Do info    say whether it is on
param([ValidateSet('on', 'off', 'sync', 'info')][string]$Do = 'info')

$backup = "$env:LOCALAPPDATA\YASB\windows-colors.before.json"    # there while it is on
$base = 'HKCU:\Software\Microsoft\Windows'
$values = @(
    @("$base\CurrentVersion\Explorer\Accent", 'AccentColorMenu', 'DWord'),
    @("$base\CurrentVersion\Explorer\Accent", 'StartColorMenu', 'DWord'),
    @("$base\CurrentVersion\Explorer\Accent", 'AccentPalette', 'Binary'),
    @("$base\DWM", 'AccentColor', 'DWord'),
    @("$base\DWM", 'ColorizationColor', 'DWord'),
    @("$base\DWM", 'ColorizationAfterglow', 'DWord'),
    @("$base\CurrentVersion\Themes\Personalize", 'AppsUseLightTheme', 'DWord'),
    @("$base\CurrentVersion\Themes\Personalize", 'SystemUsesLightTheme', 'DWord'),
    @('HKCU:\Control Panel\Desktop', 'AutoColorization', 'DWord')    # 1 lets the wallpaper pick the accent
)

if ($Do -eq 'info') { @{ on = (Test-Path $backup) } | ConvertTo-Json -Compress; return }

# Tells running programs to read the colors again
function Send-ColorChange {
    Add-Type 'using System; using System.Runtime.InteropServices; public static class Tell { [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessageTimeout(IntPtr w, uint m, UIntPtr wp, string lp, uint f, uint t, out UIntPtr r); }'
    $r = [UIntPtr]::Zero
    [void][Tell]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'ImmersiveColorSet', 2, 2000, [ref]$r)
}
function Set-Value($path, $name, $type, $value) {
    if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
    New-ItemProperty -Path $path -Name $name -PropertyType $type -Value $value -Force | Out-Null
}

if ($Do -eq 'off') {
    if (-not (Test-Path $backup)) { return }
    foreach ($item in Get-Content $backup -Raw | ConvertFrom-Json) {
        if ($null -eq $item.value) { Remove-ItemProperty -Path $item.path -Name $item.name -ErrorAction SilentlyContinue; continue }
        $value = if ($item.type -eq 'Binary') { [byte[]]$item.value } else { $item.value }
        Set-Value $item.path $item.name $item.type $value
    }
    Remove-Item $backup
    Send-ColorChange
    return
}

if ($Do -eq 'sync' -and -not (Test-Path $backup)) { return }
if (-not (Test-Path $backup)) {
    $before = foreach ($v in $values) {
        $now = (Get-ItemProperty -Path $v[0] -Name $v[1] -ErrorAction SilentlyContinue).($v[1])
        @{ path = $v[0]; name = $v[1]; type = $v[2]; value = $now }
    }
    New-Item -ItemType Directory -Force (Split-Path $backup) | Out-Null
    ConvertTo-Json -Depth 4 @($before) | Set-Content $backup
}

# The main screen's bar decides
$theme = Get-Content "$PSScriptRoot\themes\blackgold.qml" -Raw
$accent = [regex]::Match($theme, '(?m)^\s+accent: "#([0-9A-Fa-f]{6})"').Groups[1].Value
if (-not $accent) { return }
$light = (Get-Content "$env:LOCALAPPDATA\YASB\theme.json" -Raw | ConvertFrom-Json).mode -eq 'light'
$r, $g, $b = 0, 2, 4 | ForEach-Object { [convert]::ToInt32($accent.Substring($_, 2), 16) }

# Registry colors are 0xAABBGGRR for the accent and 0xAARRGGBB for the window tint
function ConvertTo-Dword([byte[]]$low) { [BitConverter]::ToInt32($low, 0) }
$abgr = ConvertTo-Dword ([byte[]]($r, $g, $b, 0xFF))
$argb = ConvertTo-Dword ([byte[]]($b, $g, $r, 0xC4))

# Eight shades, light to dark, the way Windows keeps them: the fourth is the accent itself
$shades = foreach ($step in 0.6, 0.4, 0.2, 0, -0.2, -0.4, -0.6) {
    foreach ($c in $r, $g, $b) { [byte][math]::Round($(if ($step -ge 0) { $c + (255 - $c) * $step } else { $c * (1 + $step) })) }
    [byte]0
}
$palette = [byte[]](@($shades) + @(0x88, 0x17, 0x98, 0x00))

$explorer = "$base\CurrentVersion\Explorer\Accent"
Set-Value $explorer 'AccentColorMenu' DWord $abgr
Set-Value $explorer 'StartColorMenu' DWord (ConvertTo-Dword ([byte[]]([byte]($r * 0.8), [byte]($g * 0.8), [byte]($b * 0.8), 0xFF)))
Set-Value $explorer 'AccentPalette' Binary $palette
Set-Value "$base\DWM" 'AccentColor' DWord $abgr
Set-Value "$base\DWM" 'ColorizationColor' DWord $argb
Set-Value "$base\DWM" 'ColorizationAfterglow' DWord $argb
Set-Value "$base\CurrentVersion\Themes\Personalize" 'AppsUseLightTheme' DWord ([int]$light)
Set-Value "$base\CurrentVersion\Themes\Personalize" 'SystemUsesLightTheme' DWord ([int]$light)
Set-Value 'HKCU:\Control Panel\Desktop' 'AutoColorization' DWord 0
Send-ColorChange
