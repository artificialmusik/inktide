# The Settings page's helper: the launcher, the bars and backups.
#   -Do launcher / launcher-save   the search popup's settings, kept in widgets\QuickLaunch\QuickLaunch.qml
#   -Do bars / bars-save / bars-undo   what is on each bar in config.yaml, with a copy kept before every change
#   -Do bars-add / screens / screen-name   give a monitor its own bar; each monitor's bar and your name for it
#   -Do backups / backup / restore / open   zipped copies of this folder, under Documents
param([ValidateSet('launcher', 'launcher-save', 'bars', 'bars-save', 'bars-undo', 'bars-add', 'screens', 'screen-name', 'toggle', 'undone', 'backups', 'backup', 'restore', 'open')][string]$Do = 'bars',
    [string]$Data = '')
$ErrorActionPreference = 'Stop'
$utf8 = New-Object Text.UTF8Encoding $false
$config = "$PSScriptRoot\config.yaml"
$widgets = "$PSScriptRoot\widgets"
$launcher = "$widgets\QuickLaunch\QuickLaunch.qml"
$history = "$PSScriptRoot\history"
$namesFile = "$PSScriptRoot\screen-names.json"
$backups = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'YASB backups'

# Plain ASCII out, so symbols survive whatever the console's code page is
function Out-Plain($value) {
    $json = ConvertTo-Json -InputObject $value -Depth 6 -Compress
    [regex]::Replace($json, '[^\x00-\x7F]', { param($m) '\u{0:x4}' -f [int][char]$m.Value })
}
function Get-Sent { [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Data)) | ConvertFrom-Json }

# ---------------------------------------------------------------- the launcher
$sourceNames = [ordered]@{
    apps = 'Apps', 'your installed apps'; fileSearch = 'Files', 'find files'; windowSwitcher = 'Open windows', 'jump to a window'
    calculator = 'Calculator', 'sums'; unitConverter = 'Units', 'convert'; currency = 'Currency', 'exchange rates'
    clipboardHistory = 'Clipboard', 'what you copied'; emoji = 'Emoji', 'find and paste'; snippets = 'Snippets', 'your saved text'
    windowsSettings = 'Windows settings', 'open a settings page'; systemCommands = 'Power commands', 'lock, sleep, restart'
    killProcess = 'End a task', 'close a stuck program'; webSearch = 'Web search', 'search the web'; bookmarks = 'Bookmarks', 'browser bookmarks'
    color = 'Colors', 'convert color codes'; vscode = 'VS Code', 'recent projects'; windowsTerminal = 'Terminal', 'open a profile'
    wsl = 'WSL', 'Linux distributions'; ssh = 'SSH', 'your saved hosts'; devTools = 'Developer tools', 'encode, hash, format'
    worldClock = 'World clock', 'time elsewhere'; portViewer = 'Ports', 'what is listening'; ipInfo = 'IP address', 'look one up'
    githubNotifications = 'GitHub', 'your notifications'; hackerNews = 'Hacker News', 'front page'; binance = 'Crypto', 'prices'
}
$online = 'currency', 'webSearch', 'githubNotifications', 'hackerNews', 'ipInfo', 'binance'
$switches = @{ compactMode = $false; homePage = $false; showIcons = $true; rememberLastQuery = $false }

# Which sources YASB has, and how it sets them, read from the installed launcher itself
function Get-Sources {
    $builtIn = [IO.File]::ReadAllText("$env:ProgramFiles\YASB\core\qml\Yasb\Widgets\QuickLaunch\QuickLaunch.qml")
    foreach ($m in [regex]::Matches($builtIn, 'property Provider (\w+): Provider \{\s*enabled: (true|false)\s*prefix: "([^"]*)"')) {
        @{ key = $m.Groups[1].Value; on = $m.Groups[2].Value -eq 'true'; prefix = $m.Groups[3].Value }
    }
}
function Get-Set {
    $set = @{}
    foreach ($m in [regex]::Matches([IO.File]::ReadAllText($launcher), '(?m)^\s*settings\.([\w.]+):\s*(.+?)\s*$')) { $set[$m.Groups[1].Value] = $m.Groups[2].Value }
    $set
}
function Get-Launcher {
    $set = Get-Set
    $read = { param($key, $otherwise) if ($set.ContainsKey($key)) { $set[$key].Trim('"') } else { $otherwise } }
    $backend = 'disk'
    if ($set['fileSearch.options'] -match 'backend:\s*"(\w+)"') { $backend = $Matches[1] }
    $out = @{ hotkey = & $read 'hotkey' ''; hotkeyScreen = & $read 'hotkeyScreen' 'active'; backend = $backend; taken = $false }
    # YASB only says so in its log when another program holds the key
    $running = @(Get-Process yasb -ErrorAction SilentlyContinue)[0]
    if ($out.hotkey -and $running -and (Test-Path "$PSScriptRoot\yasb.log")) {
        $since = (Get-Item $launcher).LastWriteTime.AddSeconds(-2)
        if ($running.StartTime -gt $since) { $since = $running.StartTime.AddSeconds(-2) }
        foreach ($line in Get-Content "$PSScriptRoot\yasb.log" -Tail 400) {
            if ($line -match '^(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d),.*Failed to register hotkey (\S+) ' -and $Matches[2] -eq $out.hotkey -and [datetime]$Matches[1] -ge $since) { $out.taken = $true }
        }
    }
    foreach ($k in $switches.Keys) { $out[$k] = "$(& $read $k $switches[$k])" -eq 'true' }
    $have = @{}; foreach ($s in Get-Sources) { $have[$s.key] = $s }
    $out.sources = @(foreach ($key in @($sourceNames.Keys) + @($have.Keys | Where-Object { $_ -notin $sourceNames.Keys })) {
            if (-not $have.ContainsKey($key)) { continue }
            $label, $hint = if ($sourceNames.Contains($key)) { $sourceNames[$key] } else { $key, '' }
            @{ key = $key; label = $label; hint = $hint; prefix = $have[$key].prefix; online = $key -in $online
                on = "$(& $read "$key.enabled" $have[$key].on)" -eq 'true' }
        })
    $out
}
# Takes only the settings that changed; anything else in the file is left as written
function Save-Launcher($changes) {
    $keys = @(Get-Sources | ForEach-Object { $_.key })
    $lines = @{}
    foreach ($p in $changes.PSObject.Properties) {
        $name = $p.Name; $value = $p.Value
        if ($name -eq 'hotkey') {
            $value = "$value".ToLower().Replace(' ', '')
            if ($value -and $value -notmatch '^((alt|ctrl|shift|win)\+)+([a-z0-9]|space|f([1-9]|1[0-9]|2[0-4]))$') { throw "That is not a shortcut key: $value" }
            $lines[$name] = "`"$value`""
        } elseif ($name -eq 'hotkeyScreen' -and $value -in 'active', 'cursor', 'primary') { $lines[$name] = "`"$value`"" }
        elseif ($switches.ContainsKey($name) -or ($name -match '^(\w+)\.enabled$' -and $Matches[1] -in $keys)) { $lines[$name] = "$([bool]$value)".ToLower() }
        elseif ($name -eq 'backend' -and $value -in 'auto', 'disk', 'everything', 'index') {
            $lines['fileSearch.options'] = "({ backend: `"$value`", show_path: true, show_preview: false })"
        }
    }
    $text = [IO.File]::ReadAllText($launcher)
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $begin = '    // --- set on the Settings page ---'; $end = '    // --- end of Settings page ---'
    # Gather what the page set before, then drop every line being rewritten so nothing is set twice
    $block = [ordered]@{}
    $inside = [regex]::Match($text, "(?s)$([regex]::Escape($begin))(.*?)$([regex]::Escape($end))")
    if ($inside.Success) {
        foreach ($m in [regex]::Matches($inside.Groups[1].Value, '(?m)^\s*settings\.([\w.]+):\s*(.+?)\s*$')) { $block[$m.Groups[1].Value] = $m.Groups[2].Value }
        $text = $text.Remove($inside.Index, $inside.Length)
    }
    foreach ($k in $lines.Keys) {
        $block[$k] = $lines[$k]
        $text = [regex]::Replace($text, "(?m)^[ \t]*settings\.$([regex]::Escape($k)):[^\r\n]*\r?\n", '')
    }
    $body = $text.TrimEnd()
    if (-not $body.EndsWith('}')) { throw 'QuickLaunch.qml does not end as expected' }
    $body = $body.Substring(0, $body.Length - 1).TrimEnd()
    $made = @($begin) + @($block.Keys | ForEach-Object { "    settings.$($_): $($block[$_])" }) + @($end)
    Start-Guard @($launcher)
    [IO.File]::WriteAllText($launcher, $body + $nl + $nl + ($made -join $nl) + $nl + '}' + $nl, $utf8)
}

# ---------------------------------------------------------------- the bars
$labels = @{
    HomeMenu = 'Logo menu'; GlazewmWorkspaces = 'Workspaces'; LayoutMain = 'Layout (main)'; LayoutSide = 'Layout (second)'; ActiveWindow = 'Active app'
    MediaPill = 'Media'; AiUsage = 'AI usage'; Island = 'Date and island'; WeatherPill = 'Weather'; Notices = 'Notifications'
    TraySlide = 'Tray'; Updates = 'Updates'; Apps = 'App shortcuts'; Bin = 'Recycle bin'; FileShare = 'File share'
    Bluetooth = 'Bluetooth'; Network = 'Network'; Drawer = 'App drawer arrow'; Dnd = 'Do not disturb'; BatteryRing = 'Battery'
    QuickLaunch = 'Search'; SystemOverview = 'System overview'; PowerMenu = 'Power'; EdgeVolume = 'Edge volume'; Dock = 'Dock'
    Clock = 'Clock'; AudioMix = 'Audio mixer'; Cpu = 'Processor'; Gpu = 'Graphics'; Memory = 'Memory'; Disk = 'Disks'
    Media = 'Media controls'; Microphone = 'Microphone'; NetworkTraffic = 'Network speed'; ServerMonitor = 'Server monitor'
    SystemStatus = 'System status'; Taskbar = 'Taskbar'; Volume = 'Volume'; Weather = 'Weather (plain)'; Agenda = 'Agenda'
}
$hidden = 'Looks'        # takes no room and must stay where it is

function Read-Bars($text) {
    if (-not $text) { $text = [IO.File]::ReadAllText($config) }
    $bars = [ordered]@{}; $top = ''; $name = ''; $list = ''
    $lines = $text -split "`r?`n"
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]
        if ($line -match '^(\S[^:]*):') { $top = $Matches[1]; $name = ''; continue }
        if ($top -ne 'bars') { continue }
        if ($line -match '^  ([^\s:#][^:]*):\s*$') {
            $name = $Matches[1]
            $bars[$name] = @{ name = $name; head = $i; edge = 'top'; thickness = 40; enabled = $true; screens = @(); widgetsAt = -1; rows = @{} }
            continue
        }
        if (-not $name) { continue }
        $bar = $bars[$name]
        if ($line -match '^    (\w+):\s*(.*?)\s*$') {
            $list = $Matches[1]
            if ($list -eq 'edge') { $bar.edge = $Matches[2] }
            elseif ($list -eq 'thickness') { $bar.thickness = [int]$Matches[2] }
            elseif ($list -eq 'enabled') { $bar.enabled = $Matches[2] -ne 'false' }
            elseif ($list -eq 'widgets') { $bar.widgetsAt = $i }
        } elseif ($list -eq 'screens' -and $line -match '^\s+-\s*(.+?)\s*$') { $bar.screens += $Matches[1].Trim("'", '"') }
        elseif ($line -match '^      (left|center|right):\s*\[(.*)\]\s*$') {
            $bar.rows[$Matches[1]] = @{ line = $i; items = @($Matches[2] -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }) }
        }
    }
    $bars
}
function Get-Available($bars) {
    $used = @($bars.Values | ForEach-Object { $_.rows.Values } | ForEach-Object { $_.items })
    $found = Get-ChildItem $widgets -Directory | Where-Object {
        $file = "$($_.FullName)\$($_.Name).qml"
        (Test-Path $file) -and ($_.Name -in $used -or [IO.File]::ReadAllText($file) -match '(?m)required property BarBase bar|^import Yasb\.Widgets')
    } | ForEach-Object { $_.Name }
    @($found | Where-Object { $_ -notin $hidden })
}
function Get-Bars($note = '') {
    $bars = Read-Bars
    @{
        note = $note
        undo = @(Get-ChildItem $history -Filter 'config-*.yaml' -ErrorAction SilentlyContinue).Count
        available = @(Get-Available $bars | ForEach-Object { @{ name = $_; label = $(if ($labels[$_]) { $labels[$_] } else { $_ }) } } | Sort-Object { $_.label })
        bars = @($bars.Values | ForEach-Object {
                $bar = $_; $out = @{ name = $bar.name; edge = $bar.edge; thickness = $bar.thickness; enabled = $bar.enabled; screens = @($bar.screens) }
                foreach ($side in 'left', 'center', 'right') { $out[$side] = @(if ($bar.rows[$side]) { $bar.rows[$side].items | Where-Object { $_ -notin $hidden } }) }
                $out
            })
    }
}
# Before a save that makes the bar reload: keep the files as they are, and start the watcher that
# puts them back if the bar breaks (guard.ps1)
function Start-Guard([string[]]$files) {
    $kept = Join-Path $history "safe\$(Get-Date -Format 'yyyyMMdd-HHmmss-fff')"
    New-Item -ItemType Directory -Force $kept | Out-Null
    $n = 0
    $list = @(foreach ($file in $files) {
            if (Test-Path -LiteralPath $file) {
                $copy = Join-Path $kept "$($n)-$([IO.Path]::GetFileName($file))"
                Copy-Item -LiteralPath $file $copy
                $n++
                @{ file = $file; copy = $copy }
            }
        })
    [IO.File]::WriteAllText("$kept\files.json", (ConvertTo-Json -InputObject $list -Compress), $utf8)
    Get-ChildItem "$history\safe" -Directory | Sort-Object Name -Descending | Select-Object -Skip 10 | Remove-Item -Recurse -Force
    $from = 0
    if (Test-Path "$PSScriptRoot\yasb.log") {
        $log = [IO.File]::Open("$PSScriptRoot\yasb.log", 'Open', 'Read', 'ReadWrite, Delete')
        $from = $log.Length
        $log.Close()
    }
    Start-Process conhost.exe -ArgumentList "--headless powershell.exe -NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\guard.ps1`" -Kept `"$kept`" -From $from"
}
function Save-Config($text) {
    Start-Guard @($config)
    New-Item -ItemType Directory -Force $history | Out-Null
    Copy-Item $config "$history\config-$(Get-Date -Format 'yyyyMMdd-HHmmss-fff').yaml"
    Get-ChildItem $history -Filter 'config-*.yaml' | Sort-Object Name -Descending | Select-Object -Skip 30 | Remove-Item
    [IO.File]::WriteAllText($config, $text, $utf8)
}
# One bar's change, made to the text of config.yaml
function Edit-Bar($text, $wanted, $known) {
    $bars = Read-Bars $text
    $bar = $bars[[string]$wanted.name]
    if (-not $bar) { return @{ note = 'No bar by that name' } }
    if ($bar.widgetsAt -lt 0) { return @{ note = 'This bar has no widget list' } }
    $rows = @{}
    foreach ($side in 'left', 'center', 'right') {
        $kept = @(if ($bar.rows[$side]) { $bar.rows[$side].items | Where-Object { $_ -in $hidden } })
        $rows[$side] = @($kept) + @($wanted.$side | Where-Object { $_ -and $_ -in $known -and $_ -notin $hidden })
    }
    $enabled = [bool]$wanted.enabled

    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = [Collections.Generic.List[string]]($text -split "`r?`n")
    $end = $bar.head + 1
    while ($end -lt $lines.Count -and $lines[$end] -notmatch '^(\S|  [^\s#])') { $end++ }
    $block = [Collections.Generic.List[string]]$lines.GetRange($bar.head, $end - $bar.head)
    function Set-Line($pattern, $line) {
        $at = -1
        for ($i = 0; $i -lt $block.Count; $i++) { if ($block[$i] -match $pattern) { $at = $i; break } }
        if ($at -ge 0) { if ($null -eq $line) { $block.RemoveAt($at) } else { $block[$at] = $line } }
        elseif ($null -ne $line) { $block.Insert(1, $line) }
    }
    if ($wanted.edge -in 'top', 'bottom') { Set-Line '^    edge:' "    edge: $($wanted.edge)" }
    $height = [int]$wanted.thickness
    if ($height -ge 24 -and $height -le 80) { Set-Line '^    thickness:' "    thickness: $height" }
    Set-Line '^    enabled:' $(if ($enabled) { $null } else { '    enabled: false' })
    foreach ($side in 'left', 'center', 'right') {
        $line = "      ${side}: [$($rows[$side] -join ', ')]"
        $at = -1; $under = -1
        for ($i = 0; $i -lt $block.Count; $i++) {
            if ($block[$i] -match "^      ${side}:") { $at = $i }
            if ($block[$i] -match '^    widgets:') { $under = $i }
        }
        if ($at -ge 0) { $block[$at] = $line } elseif ($rows[$side] -and $under -ge 0) { $block.Insert($under + 1, $line) }
    }
    $lines.RemoveRange($bar.head, $end - $bar.head)
    $lines.InsertRange($bar.head, $block)
    @{ note = ''; text = $lines -join $nl }
}

# Every changed bar goes into config.yaml in one write, so the bar reloads once
function Save-Bars($sent) {
    $original = [IO.File]::ReadAllText($config)
    $before = Read-Bars $original
    $known = @(Get-Available $before) + @($before.Values | ForEach-Object { $_.rows.Values } | ForEach-Object { $_.items })
    $text = $original
    foreach ($one in @($sent | ForEach-Object { $_ })) {
        $made = Edit-Bar $text $one $known
        if ($made.note) { return $made.note }
        $text = $made.text
    }
    # The island holds this Settings page: never leave every bar without it
    $islands = @((Read-Bars $text).Values | Where-Object { $_.enabled -and ('Island' -in @($_.rows.Values | ForEach-Object { $_.items })) })
    if (-not $islands) { return 'Keep "Date and island" on at least one bar that is on: Settings lives there' }
    if ($text -ne $original) { Save-Config $text }
    ''
}

# The switches that change config.yaml, applied together
function Set-Toggles($sent) {
    Start-Guard @($config)
    foreach ($one in @($sent | ForEach-Object { $_ })) {
        switch ($one) {
            'pin' { & "$PSScriptRoot\dock_pin.ps1" -Toggle | Out-Null }
            'second' { & "$PSScriptRoot\second_bar.ps1" -Toggle | Out-Null }
            'flip' { & "$PSScriptRoot\flip_bars.ps1" | Out-Null }
        }
    }
}

# ---------------------------------------------------------------- screens
# Settings belong to a monitor through the bar that names it: "side", or "side-<monitor name>"
function Get-Screens {
    $keys = @{}
    foreach ($bar in (Read-Bars).Values) {
        if ($bar.name -match '^side(-|$)') { foreach ($monitor in $bar.screens) { $keys[$monitor] = $bar.name } }
    }
    $names = @{}
    if (Test-Path $namesFile) {
        foreach ($p in ([IO.File]::ReadAllText($namesFile) | ConvertFrom-Json).PSObject.Properties) { $names[$p.Name] = [string]$p.Value }
    }
    @{ keys = $keys; names = $names }
}
# An empty name goes back to the screen's position
function Set-ScreenName($sent) {
    $monitor = [string]$sent.monitor
    if (-not $monitor) { return }
    $names = (Get-Screens).names
    $name = ([string]$sent.name).Trim()
    if ($name.Length -gt 24) { $name = $name.Substring(0, 24) }
    if ($name) { $names[$monitor] = $name } else { $names.Remove($monitor) }
    [IO.File]::WriteAllText($namesFile, (ConvertTo-Json -InputObject $names -Compress), $utf8)
}
function Add-Bar([string]$monitor) {
    $bars = Read-Bars
    if (-not $monitor) { return 'No screen named' }
    if (-not $bars['side']) { return 'There is no second screen bar to copy' }
    if ($bars.Values | Where-Object { $_.name -ne 'dock' -and $monitor -in $_.screens }) { return 'That screen already has a bar' }
    # An install that was never told its second monitor's name: the first screen added is that one
    $unnamed = 'SECOND_' + 'SCREEN_NAME'   # written apart so the installer leaves it alone
    if ($unnamed -in $bars['side'].screens) {
        Save-Config ([IO.File]::ReadAllText($config).Replace($unnamed, "'$($monitor.Replace("'", "''"))'"))
        return ''
    }
    $slug = ($monitor.ToLower() -replace '[^a-z0-9]+', '-').Trim('-')
    if (-not $slug) { $slug = 'screen' }
    $name = "side-$slug"
    for ($n = 2; $bars[$name]; $n++) { $name = "side-$slug-$n" }
    $quoted = "      - '$($monitor.Replace("'", "''"))'"

    $text = [IO.File]::ReadAllText($config)
    $nl = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lines = [Collections.Generic.List[string]]($text -split "`r?`n")
    $head = $bars['side'].head
    $end = $head + 1
    while ($end -lt $lines.Count -and $lines[$end] -notmatch '^(\S|  [^\s#])') { $end++ }
    $block = [Collections.Generic.List[string]]::new()
    $block.Add("  ${name}:")
    $inScreens = $false
    foreach ($line in $lines.GetRange($head + 1, $end - $head - 1)) {
        if ($inScreens -and $line -match '^\s+-') { continue }
        $inScreens = $false
        if (-not $line.Trim() -or $line -match '^\s*#|^    enabled:') { continue }
        if ($line -match '^    theme:') { continue }
        if ($line -match '^    screens:') { $block.Add($line); $block.Add($quoted); $inScreens = $true; continue }
        # The layout button reads the second screen only, so a further screen goes without it
        $block.Add(($line -replace '\bLayoutSide\b,\s*|,\s*\bLayoutSide\b|\bLayoutSide\b', ''))
    }
    $block.Insert(1, "    theme: $name")
    $lines.InsertRange($end, $block)

    # The dock shows there too
    if ($bars['dock'] -and $monitor -notin $bars['dock'].screens) {
        $at = $bars['dock'].head
        while ($at -lt $lines.Count -and $lines[$at] -notmatch '^    screens:') { $at++ }
        if ($at -lt $lines.Count) { $lines.Insert($at + 1, $quoted) }
    }

    # It starts out looking like the second screen
    Copy-Item "$PSScriptRoot\themes\side.qml" "$PSScriptRoot\themes\$name.qml" -Force
    $look = "$env:LOCALAPPDATA\YASB\theme-side.json"
    if (-not (Test-Path $look)) { $look = "$env:LOCALAPPDATA\YASB\theme.json" }
    if (Test-Path $look) { Copy-Item $look "$env:LOCALAPPDATA\YASB\theme-$name.json" -Force }
    Save-Config ($lines -join $nl)
    ''
}

# ---------------------------------------------------------------- backups
function Get-Backups($note = '') {
    @{ note = $note; folder = $backups; list = @(Get-ChildItem $backups -Filter 'yasb-*.zip' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending |
                Select-Object -First 9 | ForEach-Object { @{ name = $_.Name; when = $_.LastWriteTime.ToString('ddd d MMM, h:mm tt'); size = '{0:N0} KB' -f ($_.Length / 1KB) } }) }
}
# Settings only: logs, programs and your pictures are left out
function New-Backup($tag = '') {
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    New-Item -ItemType Directory -Force $backups | Out-Null
    $name = "yasb-$(Get-Date -Format 'yyyy-MM-dd-HHmmss')$tag.zip"
    $zip = [IO.Compression.ZipFile]::Open((Join-Path $backups $name), 'Create')
    try {
        foreach ($f in Get-ChildItem $PSScriptRoot -Recurse -File -Force) {
            $rel = $f.FullName.Substring($PSScriptRoot.Length + 1)
            if ($rel -match '^(wallpapers|history)\\' -or $f.Name -match '\.log(\.\d+)?$|\.exe$|\.pre-|\.bak$|^\.env|\.env$') { continue }   # .env holds API keys
            [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, $f.FullName, $rel.Replace('\', '/'))
        }
    } finally { $zip.Dispose() }
    $name
}
function Restore-Backup($name) {
    $from = Join-Path $backups $name
    if ($name -notmatch '^yasb-[\w-]+\.zip$' -or -not (Test-Path $from)) { return 'That backup is gone' }
    [void](New-Backup '-before-restore')
    Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
    $root = [IO.Path]::GetFullPath($PSScriptRoot) + '\'
    $zip = [IO.Compression.ZipFile]::OpenRead($from)
    try {
        Start-Guard @($zip.Entries | ForEach-Object { [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $_.FullName)) } |
                Where-Object { $_.StartsWith($root, 'OrdinalIgnoreCase') -and $_ -notmatch '\\guard\.ps1$' })
        foreach ($entry in $zip.Entries) {
            $to = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $entry.FullName))
            if (-not $to.StartsWith($root, 'OrdinalIgnoreCase') -or -not $entry.Name) { continue }
            New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $to, $true)
        }
    } finally { $zip.Dispose() }
    'Restored. Your settings from a moment ago were saved first.'
}

try {
    switch ($Do) {
        'launcher' { Out-Plain (Get-Launcher) }
        'launcher-save' { Save-Launcher (Get-Sent); Out-Plain (Get-Launcher) }
        'bars' { Out-Plain (Get-Bars) }
        'bars-save' { $note = Save-Bars (Get-Sent); Out-Plain (Get-Bars $note) }
        'toggle' { Set-Toggles (Get-Sent); Out-Plain @{ done = $true } }
        'undone' {
            $file = "$env:LOCALAPPDATA\YASB\settings-undone.txt"
            $said = if (Test-Path $file) { [IO.File]::ReadAllText($file).Trim(); Remove-Item $file } else { '' }
            Out-Plain @{ undone = [string]$said }
        }
        'bars-undo' {
            $last = Get-ChildItem $history -Filter 'config-*.yaml' -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
            if ($last) { Start-Guard @($config); Copy-Item $last.FullName $config -Force; Remove-Item $last.FullName }
            Out-Plain (Get-Bars $(if ($last) { 'Undone' } else { 'Nothing to undo' }))
        }
        'bars-add' { $note = Add-Bar ([string](Get-Sent)); Out-Plain (Get-Bars $note) }
        'screens' { Out-Plain (Get-Screens) }
        'screen-name' { Set-ScreenName (Get-Sent); Out-Plain (Get-Screens) }
        'backups' { Out-Plain (Get-Backups) }
        'backup' { $made = New-Backup; Out-Plain (Get-Backups "Saved $made") }
        'restore' { $note = Restore-Backup ([string](Get-Sent)); Out-Plain (Get-Backups $note) }
        'open' { New-Item -ItemType Directory -Force $backups | Out-Null; Start-Process explorer.exe "`"$backups`"" }
    }
} catch {
    Out-Plain @{ error = "$_" }
}
