# Swaps top and bottom for every bar in config.yaml (the dock goes the other way to the main bar).
# YASB notices the change and redraws; run it again to swap back.
$file = "$PSScriptRoot\config.yaml"
$text = [IO.File]::ReadAllText($file)
$flipped = [regex]::Replace($text, '(?m)^(    edge: )(top|bottom)(?=\r?$)', {
    param($m) $m.Groups[1].Value + $(if ($m.Groups[2].Value -eq 'top') { 'bottom' } else { 'top' }) })
[IO.File]::WriteAllText($file, $flipped)
