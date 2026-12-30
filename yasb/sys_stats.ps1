# Keep the click panel (yasb-panel.exe) loaded in the background.
if (-not (Get-Process yasb-panel -ErrorAction SilentlyContinue)) { Start-Process "$PSScriptRoot\yasb-panel.exe" -ArgumentList '--start' }
# Feeds the side bar's system icon. Local readings only, no network access.
# Uses .NET calls instead of WMI so it stays light while a game is running.
function Format-Speed($bytes) {
    if ($bytes -ge 1MB) { '{0:N1} MB/s' -f ($bytes / 1MB) } else { '{0:N0} KB/s' -f ($bytes / 1KB) }
}

function Get-NetBytes {
    $down = 0L; $up = 0L
    foreach ($nic in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($nic.OperationalStatus -ne 'Up' -or $nic.NetworkInterfaceType -eq 'Loopback') { continue }
        $s = $nic.GetIPStatistics()
        $down += $s.BytesReceived; $up += $s.BytesSent
    }
    , @($down, $up)
}

$out = @{ cpu = 'n/a'; gpu = 'n/a'; vram = 'n/a'; ram = 'n/a'; net = 'n/a'; disk = 'n/a' }

# First samples; the second ones are taken after a one second wait.
$counter = $null
try {
    $counter = New-Object System.Diagnostics.PerformanceCounter 'Processor', '% Processor Time', '_Total'
    [void]$counter.NextValue()
} catch {}
try { $before = Get-NetBytes; $clock = [Diagnostics.Stopwatch]::StartNew() } catch {}

try {
    $line = & "$env:SystemRoot\System32\nvidia-smi.exe" --query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw --format=csv,noheader,nounits | Select-Object -First 1
    $gpu = $line -split ',\s*'
    $out.gpu = '{0}%, {1}{2}C, {3:N0} W' -f $gpu[0], $gpu[1], [char]0x00B0, [double]$gpu[4]
    $out.vram = '{0:N1} / {1:N1} GB' -f ([double]$gpu[2] / 1024), ([double]$gpu[3] / 1024)
} catch {}

try {
    Add-Type -AssemblyName Microsoft.VisualBasic
    $info = New-Object Microsoft.VisualBasic.Devices.ComputerInfo
    $out.ram = '{0:N1} / {1:N1} GB' -f (($info.TotalPhysicalMemory - $info.AvailablePhysicalMemory) / 1GB), ($info.TotalPhysicalMemory / 1GB)
} catch {}

try {
    $disk = New-Object System.IO.DriveInfo 'C'
    $out.disk = '{0:N0} GB free of {1:N0} GB' -f ($disk.AvailableFreeSpace / 1GB), ($disk.TotalSize / 1GB)
} catch {}

Start-Sleep -Milliseconds 1000

try { if ($counter) { $out.cpu = '{0:N0}%' -f $counter.NextValue() } } catch {}
try {
    $after = Get-NetBytes
    $seconds = $clock.Elapsed.TotalSeconds
    $out.net = "down $(Format-Speed (($after[0] - $before[0]) / $seconds)), up $(Format-Speed (($after[1] - $before[1]) / $seconds))"
} catch {}

# Warnings come from the panel program (it reads Nexus, the GPU and the drives).
$glyph = [char]::ConvertFromUtf32(0xF0379)
$out.icon = $glyph
$out.alerts = ''
try {
    $status = (& "$PSScriptRoot\yasb-panel.exe" status | Out-String) | ConvertFrom-Json
    if ($status.level -ge 1) {
        $color = if ($status.level -ge 2) { '#FF7B86' } else { '#FFC857' }
        $out.icon = "<font color='$color'>$glyph</font>"
        $out.alerts = "`n`n" + (@($status.alerts) -join "`n")
    }
} catch {}

# YASB reads this as UTF-8, so send everything outside ASCII as \u escapes.
[regex]::Replace(($out | ConvertTo-Json -Compress), '[^\x00-\x7F]', { param($m) '\u{0:x4}' -f [int][char]$m.Value })
