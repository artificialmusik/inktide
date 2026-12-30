# Battery of a phone connected over Bluetooth for calls (an iPhone through Phone
# Link, say). The phone reports it to Windows in coarse steps; nothing else is read.
$battery = '{104EA319-6EE2-4701-BD47-8DDBF425BBE5} 2'
$connected = '{83DA6326-97A6-4088-9453-A1923F573B29} 15'
$out = @{ state = 'none' }
# "Hands-Free HF" is this PC acting as a phone's hands-free unit, so these are phones
foreach ($d in Get-PnpDevice -FriendlyName '*Hands-Free HF' -ErrorAction SilentlyContinue) {
    if (-not (Get-PnpDeviceProperty -InstanceId $d.InstanceId -KeyName $connected -ErrorAction SilentlyContinue).Data) { continue }
    $level = (Get-PnpDeviceProperty -InstanceId $d.InstanceId -KeyName $battery -ErrorAction SilentlyContinue).Data
    if ($null -ne $level) {
        $out = @{ state = 'ok'; model = ($d.FriendlyName -replace ' Hands-Free HF$', ''); level = [int]$level }
        break
    }
}
$out | ConvertTo-Json -Compress -EscapeHandling EscapeNonAscii
