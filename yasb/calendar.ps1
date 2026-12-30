# Upcoming events for the bar. Reads the calendar links in
# %LOCALAPPDATA%\YASB\calendar-urls.txt (one per line: an https or webcal .ics
# link, or a path to an .ics file). The links are secrets: never printed.
param(
    [string]$List = "$env:LOCALAPPDATA\YASB\calendar-urls.txt",
    [string]$Cache = "$env:LOCALAPPDATA\YASB\calendar-cache.json",
    [datetime]$Now = (Get-Date),
    [int]$Days = 14
)
$ErrorActionPreference = 'Stop'
$from = $Now.Date
$to = $from.AddDays($Days)
$local = [TimeZoneInfo]::Local
$culture = [Globalization.CultureInfo]::InvariantCulture
$codes = @{ SU = 0; MO = 1; TU = 2; WE = 3; TH = 4; FR = 5; SA = 6 }

function ConvertFrom-IcsTime($prop) {
    $value = $prop.Value
    if ($value.Length -eq 8) {
        return @{ Wall = [datetime]::ParseExact($value, 'yyyyMMdd', $culture); Zone = $local; AllDay = $true }
    }
    $zone = $local
    if ($value.EndsWith('Z')) { $zone = [TimeZoneInfo]::Utc }
    elseif ($prop.Params.TZID) { try { $zone = [TimeZoneInfo]::FindSystemTimeZoneById($prop.Params.TZID.Trim('"')) } catch {} }
    @{ Wall = [datetime]::ParseExact($value.TrimEnd('Z'), 'yyyyMMddTHHmmss', $culture); Zone = $zone; AllDay = $false }
}

function ConvertTo-Local([datetime]$wall, $zone) {
    $w = [datetime]::SpecifyKind($wall, 'Unspecified')
    if ($zone.IsInvalidTime($w)) { $w = $w.AddHours(1) }
    [TimeZoneInfo]::ConvertTime($w, $zone, $local)
}

# The days a BYDAY / BYMONTHDAY rule picks within one month
function Get-MonthDays([datetime]$month, $rule, [int]$defaultDay) {
    $count = [datetime]::DaysInMonth($month.Year, $month.Month)
    $days = @()
    if ($rule.BYDAY) {
        foreach ($item in $rule.BYDAY -split ',') {
            if ($item -notmatch '^([+-]?\d+)?(SU|MO|TU|WE|TH|FR|SA)$') { continue }
            $nth = [int]($Matches[1] ?? 0)
            $match = @(1..$count | Where-Object { [int]$month.AddDays($_ - 1).DayOfWeek -eq $codes[$Matches[2]] })
            if ($nth -gt 0 -and $nth -le $match.Count) { $days += $match[$nth - 1] }
            elseif ($nth -lt 0 -and -$nth -le $match.Count) { $days += $match[$match.Count + $nth] }
            elseif ($nth -eq 0) { $days += $match }
        }
    } elseif ($rule.BYMONTHDAY) {
        foreach ($item in $rule.BYMONTHDAY -split ',') {
            $d = [int]$item
            if ($d -lt 0) { $d = $count + 1 + $d }
            if ($d -ge 1 -and $d -le $count) { $days += $d }
        }
    } elseif ($defaultDay -le $count) { $days += $defaultDay }
    $days = @($days | Sort-Object -Unique)
    if ($rule.BYSETPOS -and $days.Count) {
        $days = @(foreach ($p in $rule.BYSETPOS -split ',') { $i = [int]$p; if ($i -lt 0) { $days[$days.Count + $i] } else { $days[$i - 1] } })
    }
    $days
}

# Start times (in the event's own zone) from the first one up to the window's end
function Get-Starts($start, [string]$text, [datetime]$limit) {
    $first = $start.Wall
    if (-not $text) { return $first }
    $rule = @{}
    foreach ($part in $text -split ';') { $k, $v = $part -split '=', 2; $rule[$k] = $v }
    $every = [Math]::Max(1, [int]($rule.INTERVAL ?? 1))
    $count = [int]($rule['COUNT'] ?? 0)    # .COUNT would be the table's size
    $until = $null
    if ($rule.UNTIL) {
        $u = ConvertFrom-IcsTime @{ Value = $rule.UNTIL; Params = @{} }
        $until = if ($rule.UNTIL.EndsWith('Z')) { [TimeZoneInfo]::ConvertTime([datetime]::SpecifyKind($u.Wall, 'Utc'), [TimeZoneInfo]::Utc, $start.Zone) }
        elseif ($u.AllDay) { $u.Wall.AddDays(1).AddSeconds(-1) } else { $u.Wall }
    }
    $seen = 0
    $weekStart = $first.Date.AddDays(-(([int]$first.DayOfWeek + 6) % 7))
    $monthStart = [datetime]::new($first.Year, $first.Month, 1)
    for ($n = 0; $n -lt 20000; $n++) {
        $batch = switch ($rule.FREQ) {
            'DAILY' {
                $d = $first.AddDays($n * $every)
                if (-not $rule.BYDAY -or ($rule.BYDAY -split ',' | Where-Object { $codes[$_] -eq [int]$d.DayOfWeek })) { $d }
                $period = $d
            }
            'WEEKLY' {
                $week = $weekStart.AddDays(7 * $n * $every)
                $wanted = if ($rule.BYDAY) { $rule.BYDAY -split ',' | ForEach-Object { $codes[$_] } } else { [int]$first.DayOfWeek }
                $wanted | ForEach-Object { $week.AddDays(($_ + 6) % 7).Add($first.TimeOfDay) } | Sort-Object
                $period = $week
            }
            'MONTHLY' {
                $month = $monthStart.AddMonths($n * $every)
                Get-MonthDays $month $rule $first.Day | ForEach-Object { $month.AddDays($_ - 1).Add($first.TimeOfDay) }
                $period = $month
            }
            'YEARLY' {
                $months = if ($rule.BYMONTH) { $rule.BYMONTH -split ',' | ForEach-Object { [int]$_ } } else { $first.Month }
                foreach ($m in $months) {
                    $month = [datetime]::new($first.Year + $n * $every, $m, 1)
                    Get-MonthDays $month $rule $first.Day | ForEach-Object { $month.AddDays($_ - 1).Add($first.TimeOfDay) }
                }
                $period = [datetime]::new($first.Year + $n * $every, 1, 1)
            }
            default { return $first }
        }
        if ($period -gt $limit) { break }
        foreach ($s in $batch) {
            if ($s -lt $first) { continue }
            $seen++
            if (($count -and $seen -gt $count) -or ($until -and $s -gt $until) -or $s -gt $limit) { return }
            $s
        }
    }
}

function Read-Events([string]$ics) {
    $lines = ($ics -replace "`r?`n[ `t]", '') -split "`r?`n"
    $events = [Collections.Generic.List[hashtable]]::new()
    $event = $null; $nested = 0
    foreach ($line in $lines) {
        if ($line -eq 'BEGIN:VEVENT') { $event = @{ EXDATE = @() }; $nested = 0; continue }
        if ($null -eq $event) { continue }
        if ($line -eq 'END:VEVENT') { $events.Add($event); $event = $null; continue }
        if ($line.StartsWith('BEGIN:')) { $nested++; continue }
        if ($line.StartsWith('END:')) { $nested--; continue }
        if ($nested -gt 0 -or $line -notmatch '^([A-Z-]+)((?:;[^=;:]+=(?:"[^"]*"|[^;:]*))*):(.*)$') { continue }
        $name = $Matches[1]; $value = $Matches[3]; $params = @{}
        foreach ($m in [regex]::Matches($Matches[2], ';([^=;:]+)=("[^"]*"|[^;:]*)')) { $params[$m.Groups[1].Value] = $m.Groups[2].Value }
        $prop = @{ Value = $value; Params = $params }
        if ($name -eq 'EXDATE') { foreach ($v in $value -split ',') { $event.EXDATE += @{ Value = $v; Params = $params } } }
        else { $event[$name] = $prop }
    }
    $events
}

function Get-Text($prop) {
    if (-not $prop) { return '' }
    ($prop.Value -replace '\\[nN]', ' ' -replace '\\([,;\\])', '$1').Trim()
}

function Get-Upcoming($events, [string]$calendar) {
    # A moved or cancelled instance replaces the one its series would have produced
    $moved = @{}
    foreach ($e in $events) {
        if ($e.'RECURRENCE-ID') {
            $t = ConvertFrom-IcsTime $e.'RECURRENCE-ID'
            $moved["$($e.UID.Value)|$((ConvertTo-Local $t.Wall $t.Zone).ToString('s'))"] = $true
        }
    }
    foreach ($e in $events) {
        if (-not $e.DTSTART -or $e.STATUS.Value -eq 'CANCELLED') { continue }
        $start = ConvertFrom-IcsTime $e.DTSTART
        $length = [timespan]::Zero
        if ($e.DTEND) { $end = ConvertFrom-IcsTime $e.DTEND; $length = (ConvertTo-Local $end.Wall $end.Zone) - (ConvertTo-Local $start.Wall $start.Zone) }
        elseif ($e.DURATION) { try { $length = [Xml.XmlConvert]::ToTimeSpan($e.DURATION.Value) } catch {} }
        elseif ($start.AllDay) { $length = [timespan]::FromDays(1) }
        $skip = @{}
        foreach ($x in $e.EXDATE) { $t = ConvertFrom-IcsTime $x; $skip[(ConvertTo-Local $t.Wall $t.Zone).ToString('s')] = $true }
        $rule = if ($e.'RECURRENCE-ID') { '' } else { $e.RRULE.Value }
        foreach ($wall in Get-Starts $start $rule $to.AddDays(1)) {
            $s = ConvertTo-Local $wall $start.Zone
            $f = $s + $length
            if ($s -ge $to -or ($f -le $from -and -not ($length -eq [timespan]::Zero -and $s -ge $from))) { continue }
            $key = $s.ToString('s')
            if ($rule -and ($skip[$key] -or $moved["$($e.UID.Value)|$key"])) { continue }
            [pscustomobject]@{
                title    = (Get-Text $e.SUMMARY) ? (Get-Text $e.SUMMARY) : 'Busy'
                location = Get-Text $e.LOCATION
                calendar = $calendar
                allDay   = $start.AllDay
                start    = [DateTimeOffset]::new($s).ToUnixTimeMilliseconds()
                end      = [DateTimeOffset]::new($f).ToUnixTimeMilliseconds()
            }
        }
    }
}

function Write-Result($state, $events, $message) {
    @{ state = $state; events = @($events); message = $message } | ConvertTo-Json -Depth 4 -Compress -EscapeHandling EscapeNonAscii
}

$sources = @()
if (Test-Path $List) { $sources = @(Get-Content $List | ForEach-Object Trim | Where-Object { $_ -and -not $_.StartsWith('#') }) }
if (-not $sources) { Write-Result 'none' @() 'No calendar linked yet.'; return }

$all = @(); $failed = 0
foreach ($source in $sources) {
    try {
        $ics = if ($source -match '^(https?|webcal)://') {
            $response = Invoke-WebRequest -Uri ($source -replace '^webcal:', 'https:') -TimeoutSec 20
            if ($response.Content -is [byte[]]) { [Text.Encoding]::UTF8.GetString($response.Content) } else { $response.Content }
        } else { Get-Content -Raw -Encoding utf8 -LiteralPath $source }
        if ($ics -notmatch 'BEGIN:VCALENDAR') { throw 'not a calendar' }
        # An account's main calendar is named after its email address; keep the part before the @
        $name = if ($ics -match '(?m)^X-WR-CALNAME:([^\r\n]*)') { (Get-Text @{ Value = $Matches[1] }) -replace '@.*$', '' } else { '' }
        $all += @(Get-Upcoming (Read-Events $ics) $name)
    } catch { $failed++ }
}
$all = @($all | Sort-Object start, title | Select-Object -First 60)
if ($failed -eq $sources.Count) {
    if (Test-Path $Cache) {
        $old = Get-Content -Raw $Cache | ConvertFrom-Json
        Write-Result 'stale' $old.events 'Could not reach your calendar. Showing the last copy.'
    } else { Write-Result 'error' @() 'Could not read the calendar link.' }
    return
}
$message = if ($failed) { "$failed of $($sources.Count) calendars could not be read." } else { '' }
$out = Write-Result 'ok' $all $message
Set-Content -LiteralPath $Cache -Value $out -Encoding utf8
$out
