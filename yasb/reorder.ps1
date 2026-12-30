# Moves one widget on one bar in config.yaml: before another widget, or to the
# end of a section. Run by Ctrl+drag on the bar (layouts\islands.qml).
param(
    [Parameter(Mandatory)][string]$Bar,
    [Parameter(Mandatory)][string]$Name,
    [Parameter(Mandatory)][ValidateSet('left', 'center', 'right')][string]$Section,
    [string]$Before = '',
    [string]$Config = "$PSScriptRoot\config.yaml"
)
$ErrorActionPreference = 'Stop'
$text = [IO.File]::ReadAllText($Config)
$nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
$lines = $text -split "`r?`n"

$inBars = $false; $current = ''; $rows = @{}
for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i] -match '^(\S[^:]*):') { $inBars = $Matches[1] -eq 'bars'; continue }
    if (-not $inBars) { continue }
    if ($lines[$i] -match '^  ([^\s:][^:]*):\s*$') { $current = $Matches[1]; continue }
    if ($current -eq $Bar -and $lines[$i] -match '^\s+(left|center|right):\s*\[(.*)\]\s*$') {
        $rows[$Matches[1]] = @{ Line = $i; Items = [Collections.Generic.List[string]]@($Matches[2] -split ',' | ForEach-Object Trim | Where-Object { $_ }) }
    }
}
$from = $rows.Values | Where-Object { $_.Items.Contains($Name) } | Select-Object -First 1
$to = $rows[$Section]
if (-not $from -or -not $to -or $Before -eq $Name) { return }
[void]$from.Items.Remove($Name)
$at = if ($Before) { $to.Items.IndexOf($Before) } else { -1 }
if ($at -lt 0) { $to.Items.Add($Name) } else { $to.Items.Insert($at, $Name) }
foreach ($side in $rows.Keys) {
    $i = $rows[$side].Line
    $lines[$i] = ($lines[$i] -replace '\[.*\]\s*$', '') + '[' + ($rows[$side].Items -join ', ') + ']'
}
$new = $lines -join $nl
if ($new -ne $text) {
    Copy-Item $Config "$Config.pre-drag" -Force
    [IO.File]::WriteAllText($Config, $new)
}
