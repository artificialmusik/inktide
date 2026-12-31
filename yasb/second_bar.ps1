# Says whether the second screen's bar (side: in config.yaml) is on; with -Toggle, flips it first.
# YASB notices the change and adds or removes the bar by itself.
param([switch]$Toggle)
$file = "$PSScriptRoot\config.yaml"
$text = [IO.File]::ReadAllText($file)
$side = [regex]::Match($text, '(?ms)^  side:\r?\n.*?(?=^  \S|^\S|\z)')
if (-not $side.Success) { '{"on":false}'; exit }
$on = $side.Value -notmatch '(?m)^    enabled: false'
if ($Toggle) {
    $on = -not $on
    $block = $side.Value -replace '(?m)^    enabled: \w+\r?\n', ''
    if (-not $on) {
        $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
        $block = $block -replace '\A(  side:\r?\n)', "`$1    enabled: false$nl"
    }
    [IO.File]::WriteAllText($file, $text.Remove($side.Index, $side.Length).Insert($side.Index, $block))
}
ConvertTo-Json -Compress @{ on = [bool]$on }
