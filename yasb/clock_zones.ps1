# Each city's offset from UTC right now, in minutes, so daylight saving is right.
$cities = [ordered]@{ 'New York' = 'Eastern Standard Time'; 'London' = 'GMT Standard Time'; 'Berlin' = 'W. Europe Standard Time'; 'Tokyo' = 'Tokyo Standard Time' }
$now = [DateTime]::UtcNow
$list = foreach ($name in $cities.Keys) {
    [pscustomobject]@{ name = $name; offset = [int][TimeZoneInfo]::FindSystemTimeZoneById($cities[$name]).GetUtcOffset($now).TotalMinutes }
}
ConvertTo-Json -Compress -InputObject @($list)
