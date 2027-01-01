# Watches the bar for half a minute after the Settings page saves. If YASB stops, or says it could not load what was
# saved, the files go back to how they were and the bar is started again if need be.
#   -Kept <folder>   copies of the files as they were, listed in files.json
#   -From <bytes>    how long yasb.log was before the save
param([string]$Kept, [long]$From = 0)
$ErrorActionPreference = 'SilentlyContinue'
$log = "$PSScriptRoot\yasb.log"
$bad = 'Error loading config|has errors, bars keep|" failed to load from|have errors and were left out'

function Get-NewLines {
    $stream = [IO.File]::Open($log, 'Open', 'Read', 'ReadWrite, Delete')
    if (-not $stream) { return '' }
    if ($stream.Length -ge $From) { [void]$stream.Seek($From, 'Begin') }
    $reader = New-Object IO.StreamReader $stream
    $reader.ReadToEnd()
    $reader.Close()
}

$why = ''
$gone = 0
for ($i = 0; $i -lt 15 -and -not $why; $i++) {
    Start-Sleep -Seconds 2
    # A restart takes the bar away for a moment, so it has to stay gone
    if (Get-Process yasb) { $gone = 0 } else { $gone++ }
    if ($gone -ge 3) { $why = 'the bar stopped' }
    elseif ((Get-NewLines) -match $bad) { $why = 'the bar could not load it' }
}
if (-not $why) { exit }

$files = Get-Content "$Kept\files.json" -Raw | ConvertFrom-Json
foreach ($one in $files) {
    Copy-Item -LiteralPath $one.file "$Kept\broken-$(Split-Path $one.copy -Leaf)" -Force
    Copy-Item -LiteralPath $one.copy $one.file -Force
}
# The copy kept for Undo now matches what is back in place, so it would undo nothing
$last = Get-ChildItem "$PSScriptRoot\history" -Filter 'config-*.yaml' | Sort-Object Name -Descending | Select-Object -First 1
if ($last -and (Get-FileHash $last.FullName).Hash -eq (Get-FileHash "$PSScriptRoot\config.yaml").Hash) { Remove-Item $last.FullName }
if (-not (Get-Process yasb)) { & "$env:ProgramFiles\YASB\yasbc.exe" start | Out-Null }
Set-Content "$env:LOCALAPPDATA\YASB\settings-undone.txt" "Your last change was undone because $why. The earlier settings are back."
