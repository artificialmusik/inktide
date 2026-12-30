# Eyedropper: freezes a picture of all screens, and the pixel you click becomes a theme color.
#   pick_color.ps1 [-Well main|second]     Esc or right-click cancels.
# The color is also copied to the clipboard. The screen picture stays in memory only.
# Run with Windows PowerShell (powershell.exe).
param([ValidateSet('main', 'second')][string]$Well = 'main', [int]$GiveUpAfter = 30)
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type 'using System; using System.Runtime.InteropServices; public class Dpi { [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value); }'
[void][Dpi]::SetProcessDpiAwarenessContext([IntPtr](-4))   # true pixels on screens of different scaling
Start-Sleep -Milliseconds 450                              # let the island fold away first

$area = [System.Windows.Forms.SystemInformation]::VirtualScreen
$shot = New-Object System.Drawing.Bitmap $area.Width, $area.Height
$g = [System.Drawing.Graphics]::FromImage($shot)
$g.CopyFromScreen($area.Location, [System.Drawing.Point]::Empty, $area.Size)
$g.Dispose()

$form = New-Object System.Windows.Forms.Form
$form.FormBorderStyle = 'None'
$form.StartPosition = 'Manual'
$form.Bounds = $area
$form.TopMost = $true
$form.ShowInTaskbar = $false
$form.Cursor = [System.Windows.Forms.Cursors]::Cross
$form.KeyPreview = $true
[System.Windows.Forms.Form].GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic, Instance').SetValue($form, $true, $null)
$state = @{ at = [System.Drawing.Point]::new(-999, -999); color = $null }
$hex = { param($c) '#{0:X2}{1:X2}{2:X2}' -f $c.R, $c.G, $c.B }
$font = New-Object System.Drawing.Font 'Segoe UI', 11, ([System.Drawing.FontStyle]::Bold)

$form.Add_Paint({
    param($s, $e)
    $e.Graphics.DrawImageUnscaled($shot, 0, 0)
    $p = $state.at
    if ($p.X -lt 0) { return }
    # A magnifier beside the pointer: 15 pixels across, each drawn 10 wide
    $x = if ($p.X + 190 -lt $area.Width) { $p.X + 24 } else { $p.X - 174 }
    $y = if ($p.Y + 220 -lt $area.Height) { $p.Y + 24 } else { $p.Y - 204 }
    $e.Graphics.InterpolationMode = 'NearestNeighbor'
    $e.Graphics.PixelOffsetMode = 'Half'
    $e.Graphics.FillRectangle([System.Drawing.Brushes]::Black, $x - 3, $y - 3, 156, 186)
    $e.Graphics.DrawImage($shot, (New-Object System.Drawing.Rectangle $x, $y, 150, 150), (New-Object System.Drawing.Rectangle ($p.X - 7), ($p.Y - 7), 15, 15), 'Pixel')
    $e.Graphics.DrawRectangle([System.Drawing.Pens]::White, $x + 70, $y + 70, 10, 10)
    $c = $shot.GetPixel($p.X, $p.Y)
    $brush = New-Object System.Drawing.SolidBrush $c
    $e.Graphics.FillRectangle($brush, $x, $y + 155, 40, 22)
    $brush.Dispose()
    $e.Graphics.DrawString("$(& $hex $c)  $Well", $font, [System.Drawing.Brushes]::White, $x + 46, $y + 156)
})
$form.Add_MouseMove({ param($s, $e) $state.at = $e.Location; $form.Invalidate() })
$form.Add_MouseClick({
    param($s, $e)
    if ($e.Button -eq 'Left') { $state.color = & $hex $shot.GetPixel($e.X, $e.Y) }
    $form.Close()
})
$form.Add_KeyDown({ param($s, $e) if ($e.KeyCode -eq 'Escape') { $form.Close() } })
# Never leave a frozen screen behind
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = $GiveUpAfter * 1000
$timer.Add_Tick({ $form.Close() })
$timer.Start()
$form.Add_Shown({ $form.Activate() })
[void]$form.ShowDialog()
$shot.Dispose()

if (-not $state.color) { return }
Set-Clipboard -Value $state.color
$flag = if ($Well -eq 'main') { @{ Accent = $state.color } } else { @{ Second = $state.color } }
& "$PSScriptRoot\theme.ps1" -Scheme custom @flag
$chosen = "$env:LOCALAPPDATA\YASB\data\Island\theme-scheme"
if (Test-Path (Split-Path $chosen)) { [IO.File]::WriteAllText($chosen, 'custom') }
