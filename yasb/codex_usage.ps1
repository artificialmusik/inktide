# Asks the Codex program for your ChatGPT limits (codex app-server, the same way
# YASB 2's widget did) and saves them for the AI tooltip and panel. It does not
# read Codex's sign-in files.
$ErrorActionPreference = 'Stop'
$path = Join-Path $env:LOCALAPPDATA 'YASB\codex_usage_widget_cache.json'
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$cached = try { Get-Content $path -Raw | ConvertFrom-Json } catch { $null }
if ($cached -and -not $cached.stale -and ($now - $cached.fetched_at) -lt 300) { return }

$process = $null
try {
    # The folder name changes when Codex updates, so take the newest one.
    $codex = Get-ChildItem "$env:LOCALAPPDATA\OpenAI\Codex\bin\*\codex.exe" |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
    if (-not $codex) { $codex = (Get-Command codex).Source }

    $start = New-Object Diagnostics.ProcessStartInfo $codex, 'app-server --stdio'
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardInput = $true
    $start.RedirectStandardOutput = $true
    # Windows PowerShell would otherwise start the pipe with a byte-order mark, which Codex rejects.
    [Console]::InputEncoding = New-Object Text.UTF8Encoding $false
    $process = [Diagnostics.Process]::Start($start)

    function Send($message) { $process.StandardInput.WriteLine(($message | ConvertTo-Json -Compress -Depth 5)); $process.StandardInput.Flush() }
    function Receive($id) {
        $clock = [Diagnostics.Stopwatch]::StartNew()
        while ($clock.ElapsedMilliseconds -lt 12000) {
            $read = $process.StandardOutput.ReadLineAsync()
            if (-not $read.Wait([int](12000 - $clock.ElapsedMilliseconds))) { break }
            if ($null -eq $read.Result) { break }
            $reply = try { $read.Result | ConvertFrom-Json } catch { continue }
            if ($reply.id -eq $id) {
                if ($reply.error) { throw $reply.error.message }
                return $reply.result
            }
        }
        throw 'no reply from Codex'
    }

    Send @{ id = 1; method = 'initialize'; params = @{ clientInfo = @{ name = 'yasb-panel'; title = 'Bar usage'; version = '1.0' } } }
    $null = Receive 1
    Send @{ method = 'initialized' }
    Send @{ id = 2; method = 'account/rateLimits/read' }
    $result = Receive 2

    $limits = if ($result.rateLimitsByLimitId.codex) { $result.rateLimitsByLimitId.codex } else { $result.rateLimits }
    if (-not $limits) { throw 'no limits returned' }
    function Window($w) {
        if ($null -ne $w.usedPercent) { @{ used = [double]$w.usedPercent; resets_at = $w.resetsAt } }
    }
    $record = @{ primary = Window $limits.primary; secondary = Window $limits.secondary; plan = $limits.planType; fetched_at = $now; stale = $false; error = $null }
} catch {
    # Keep the last numbers, marked out of date.
    $record = @{ primary = $cached.primary; secondary = $cached.secondary; plan = $cached.plan; fetched_at = $cached.fetched_at; stale = $true; error = "$($_.Exception.Message)" }
} finally {
    if ($process) {
        try { $process.StandardInput.Close(); if (-not $process.WaitForExit(2000)) { $process.Kill() } } catch {}
    }
}
[IO.File]::WriteAllText($path, ($record | ConvertTo-Json -Compress -Depth 4))
