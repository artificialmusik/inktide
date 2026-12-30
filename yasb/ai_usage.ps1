# Keep the click panel (yasb-panel.exe) loaded in the background.
if (-not (Get-Process yasb-panel -ErrorAction SilentlyContinue)) { Start-Process "$PSScriptRoot\yasb-panel.exe" -ArgumentList '--start' }
# Feeds the bar's AI usage icon. Reads only the usage numbers that YASB's
# Claude and Codex widgets cache (no sign-in files, no network).
$dir = Join-Path $env:LOCALAPPDATA 'YASB'
# Several parts of the bar ask at once; one answer serves them all for a while
$last = "$dir\ai_usage_last.json"
if ((Get-Item $last -ErrorAction SilentlyContinue).LastWriteTime -gt (Get-Date).AddSeconds(-110)) { [IO.File]::ReadAllText($last); return }

# Refresh Claude's numbers with the Claude Usage add-on's script (it asks Anthropic
# for your limits) and save them where the tooltip and panel already look.
try {
    $reply = & "$PSScriptRoot\widgets\amnweb.claudeusage\claude_usage.ps1" usage 300000 cached -CacheHome "$dir\claude-usage" | ConvertFrom-Json
    $five = $reply.limits | Where-Object kind -eq 'session' | Select-Object -First 1
    $seven = $reply.limits | Where-Object kind -eq 'weekly_all' | Select-Object -First 1
    $old = try { Get-Content "$dir\claude_usage_cache.json" -Raw -ErrorAction Stop | ConvertFrom-Json } catch { $null }
    function Get-Iso($ms) { if ($ms) { [DateTimeOffset]::FromUnixTimeMilliseconds($ms).ToString('o') } }
    $record = [ordered]@{
        five = if ($five) { [math]::Round($five.percent) } else { $old.five }
        seven = if ($seven) { [math]::Round($seven.percent) } else { $old.seven }
        five_reset_iso = if ($five) { Get-Iso $five.resetsAt } else { $old.five_reset_iso }
        seven_reset_iso = if ($seven) { Get-Iso $seven.resetsAt } else { $old.seven_reset_iso }
        token_expired = [bool]$reply.expired
    }
    [IO.File]::WriteAllText("$dir\claude_usage_cache.json", ($record | ConvertTo-Json -Compress))
    # Expired sign-in: renew it in the background; the next check picks up the numbers.
    if ($reply.expired -and (Test-Path "$PSScriptRoot\claude_renew.ps1")) {
        Start-Process powershell -WindowStyle Hidden -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\claude_renew.ps1`""
    }
} catch {}

# Refresh ChatGPT's numbers the same way.
try { $null = & "$PSScriptRoot\codex_usage.ps1" } catch {}

function Read-Cache($name) {
    try { Get-Content (Join-Path $dir $name) -Raw -ErrorAction Stop | ConvertFrom-Json } catch { $null }
}

$claude = Read-Cache 'claude_usage_cache.json'
$codex = Read-Cache 'codex_usage_widget_cache.json'

$claudeText = 'no data'
if ($claude -and $null -ne $claude.five) {
    $claudeText = "$($claude.five)% used (week $($claude.seven)%)"
    if ($claude.token_expired) { $claudeText += ', sign-in expired' }
}

$codexText = 'no data'
if ($codex -and $null -ne $codex.primary.used) {
    $codexText = "$([math]::Round($codex.primary.used))% used (week $([math]::Round($codex.secondary.used))%)"
    if ($codex.stale) { $codexText += ', out of date' }
}

# When each window starts over, in milliseconds since 1970
function Get-Ms($iso) { if ($iso) { ([DateTimeOffset]$iso).ToUnixTimeMilliseconds() } else { 0 } }

$answer = @{ claude_week = [double]$claude.seven; claude_five_reset = Get-Ms $claude.five_reset_iso; claude_week_reset = Get-Ms $claude.seven_reset_iso
    chatgpt_week = [double]$codex.secondary.used; chatgpt_five_reset = 1000 * [double]$codex.primary.resets_at; chatgpt_week_reset = 1000 * [double]$codex.secondary.resets_at
    claude = $claudeText; chatgpt = $codexText; claude_five = [double]$claude.five; chatgpt_five = [double]$codex.primary.used } | ConvertTo-Json -Compress
try { [IO.File]::WriteAllText($last, $answer) } catch {}
$answer
