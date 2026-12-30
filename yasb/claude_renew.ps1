# Renews an expired Claude Code sign-in by sending one very short message with
# the Claude command line. Run by ai_usage.ps1 only when the sign-in has expired,
# at most once an hour. Delete this file to turn automatic renewal off.
param([switch]$Force)

$dir = Join-Path $env:LOCALAPPDATA 'YASB\claude-renew'
$null = New-Item -ItemType Directory -Force $dir
$stamp = Join-Path $dir 'last-attempt.txt'
if (-not $Force -and (Test-Path $stamp) -and ((Get-Date) - (Get-Item $stamp).LastWriteTime).TotalMinutes -lt 60) { return }
Set-Content $stamp (Get-Date -Format 's')

# Use the saved sign-in, not one handed down by whatever started the bar.
Get-ChildItem Env: | Where-Object Name -match '^(ANTHROPIC_|CLAUDE_CODE|CLAUDECODE|CLAUDE_AGENT)' |
    ForEach-Object { Remove-Item "Env:$($_.Name)" -ErrorAction SilentlyContinue }

$claude = Join-Path $HOME '.local\bin\claude.exe'
if (-not (Test-Path $claude)) { $claude = (Get-Command claude -ErrorAction SilentlyContinue).Source }
if (-not $claude) { Set-Content (Join-Path $dir 'result.txt') 'claude command not found'; return }

Set-Location $dir
$reply = '' | & $claude -p 'Reply with just OK' --model haiku --no-session-persistence '--tools=' 2>&1 | Select-Object -First 3
Set-Content (Join-Path $dir 'result.txt') "$(Get-Date -Format 's') exit $LASTEXITCODE $reply"
