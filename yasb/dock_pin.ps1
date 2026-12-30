# Says whether the dock is pinned; with -Toggle, flips it first.
# Pinned: always shown, and windows stay clear of it. Unpinned: hides until the bottom edge is touched.
param([switch]$Toggle)
$file = "$PSScriptRoot\config.yaml"
$text = [IO.File]::ReadAllText($file)
$dock = [regex]::Match($text, '(?ms)^  dock:\r?\n.*?(?=^  \S|^\S|\z)')
if (-not $dock.Success) { '{"pinned":false}'; exit }
$pinned = $dock.Value -match '(?m)^    auto_hide: never'
if ($Toggle) {
    $pinned = -not $pinned
    $block = $dock.Value -replace '(?m)^(    auto_hide:) \w+', "`$1 $(if ($pinned) { 'never' } else { 'always' })"
    $block = $block -replace '(?m)^(    reserve_space:) \w+', "`$1 $("$pinned".ToLower())"
    [IO.File]::WriteAllText($file, $text.Remove($dock.Index, $dock.Length).Insert($dock.Index, $block))
}
ConvertTo-Json -Compress @{ pinned = [bool]$pinned }
