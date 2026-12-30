# Is the file share answering? Prints JSON for the bar, and notifies once when it
# stops answering (two checks in a row) and once when it comes back.
param([string]$Server = '{{SHARE_SERVER}}', [string]$State = "$env:LOCALAPPDATA\YASB\share_check.json", [switch]$NoToast)

$client = New-Object Net.Sockets.TcpClient
$online = try { $client.ConnectAsync($Server, 445).Wait(3000) -and $client.Connected } catch { $false }
$client.Dispose()

$old = try { Get-Content $State -Raw -ErrorAction Stop | ConvertFrom-Json } catch { $null }
$misses = if ($online) { 0 } else { 1 + [int]$old.misses }
$reported = [bool]$old.reported
$message = $null
if (-not $online -and $misses -ge 2 -and -not $reported) { $reported = $true; $message = "File share $Server stopped answering" }
if ($online -and $reported) { $reported = $false; $message = "File share $Server is back" }
[IO.File]::WriteAllText($State, (@{ misses = $misses; reported = $reported } | ConvertTo-Json -Compress))

if ($message -and -not $NoToast) {
    try {
        $null = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime]
        $xml = [Windows.UI.Notifications.ToastNotificationManager]::GetTemplateContent([Windows.UI.Notifications.ToastTemplateType]::ToastText02)
        $text = $xml.GetElementsByTagName('text')
        $null = $text.Item(0).AppendChild($xml.CreateTextNode('File server'))
        $null = $text.Item(1).AppendChild($xml.CreateTextNode($message))
        [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe').Show([Windows.UI.Notifications.ToastNotification]::new($xml))
    } catch {}
}

# "down" turns true with the notification, so a single missed check doesn't turn the icon red
@{ online = [bool]$online; down = $reported; message = $message } | ConvertTo-Json -Compress
