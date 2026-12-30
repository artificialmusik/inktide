# System panel for the side bar's monitor icon. It stays loaded and hidden so it
# opens at once; the icon toggles it by creating a signal file. Esc or x hides it. Local readings only, no network access.
# -View ai (the main bar's robot icon) shows only the Claude and ChatGPT usage.
param([string]$View = 'system')
$ErrorActionPreference = 'SilentlyContinue'

# One background copy per view: a second launch does nothing.
$created = $false
$signal = New-Object System.Threading.EventWaitHandle($false, 'AutoReset', "YasbPanel-$View", [ref]$created)
if (-not $created) { return }
$flag = Join-Path $env:LOCALAPPDATA "YASB\panel-$View.signal"
Remove-Item $flag -Force

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing, Microsoft.VisualBasic
Add-Type @'
using System;
using System.Runtime.InteropServices;
public static class PanelNative {
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr c);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int w, int ht, uint flags);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
}
'@
[void][PanelNative]::SetProcessDpiAwarenessContext([IntPtr](-4))

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="System" Width="340" SizeToContent="Height" WindowStyle="None"
        AllowsTransparency="True" Background="Transparent" Topmost="True"
        ShowInTaskbar="False" ResizeMode="NoResize" FontFamily="Segoe UI Variable Text, Segoe UI">
  <Window.Resources>
    <Style TargetType="TextBlock"><Setter Property="Foreground" Value="#E5E7EB"/><Setter Property="FontSize" Value="13"/></Style>
    <Style x:Key="Card" TargetType="Border">
      <Setter Property="Background" Value="#14FFFFFF"/><Setter Property="CornerRadius" Value="10"/>
      <Setter Property="Padding" Value="12,10"/><Setter Property="Margin" Value="0,0,0,8"/>
    </Style>
    <Style x:Key="Meter" TargetType="ProgressBar">
      <Setter Property="Height" Value="6"/><Setter Property="Margin" Value="0,7,0,0"/><Setter Property="Maximum" Value="100"/>
      <Setter Property="Foreground" Value="#60CDFF"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="ProgressBar">
            <Grid>
              <Border x:Name="PART_Track" Background="#22FFFFFF" CornerRadius="3"/>
              <Border x:Name="PART_Indicator" Background="{TemplateBinding Foreground}" CornerRadius="3" HorizontalAlignment="Left"/>
            </Grid>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
  </Window.Resources>
  <Border Background="#FF18181B" CornerRadius="16" BorderBrush="#38FFFFFF" BorderThickness="1" Padding="14">
    <StackPanel>
      <DockPanel Margin="2,0,0,12">
        <Button x:Name="Close" DockPanel.Dock="Right" Content="&#x2715;" Foreground="#A1A1AA" Background="Transparent" BorderThickness="0" FontSize="13" Cursor="Hand" Padding="6,0"/>
        <TextBlock x:Name="Heading" Text="System" FontSize="17" FontWeight="SemiBold"/>
      </DockPanel>
      <Border Style="{StaticResource Card}">
        <StackPanel>
          <DockPanel><TextBlock x:Name="CpuText" DockPanel.Dock="Right" FontWeight="SemiBold"/><TextBlock Text="Processor"/></DockPanel>
          <ProgressBar x:Name="CpuBar" Style="{StaticResource Meter}"/>
        </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
        <StackPanel>
          <DockPanel><TextBlock x:Name="GpuText" DockPanel.Dock="Right" FontWeight="SemiBold"/><TextBlock Text="Graphics"/></DockPanel>
          <ProgressBar x:Name="GpuBar" Style="{StaticResource Meter}"/>
          <TextBlock x:Name="GpuExtra" Foreground="#A1A1AA" FontSize="11" Margin="0,6,0,0"/>
          <DockPanel Margin="0,10,0,0"><TextBlock x:Name="VramText" DockPanel.Dock="Right" FontWeight="SemiBold"/><TextBlock Text="Video memory"/></DockPanel>
          <ProgressBar x:Name="VramBar" Style="{StaticResource Meter}"/>
        </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
        <StackPanel>
          <DockPanel><TextBlock x:Name="RamText" DockPanel.Dock="Right" FontWeight="SemiBold"/><TextBlock Text="Memory"/></DockPanel>
          <ProgressBar x:Name="RamBar" Style="{StaticResource Meter}"/>
          <TextBlock x:Name="TopText" Foreground="#A1A1AA" FontSize="11" Margin="0,7,0,0"/>
        </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
        <StackPanel>
          <DockPanel><TextBlock x:Name="DownText" DockPanel.Dock="Right" FontWeight="SemiBold"/><TextBlock Text="Download"/></DockPanel>
          <DockPanel Margin="0,4,0,0"><TextBlock x:Name="UpText" DockPanel.Dock="Right" FontWeight="SemiBold"/><TextBlock Text="Upload"/></DockPanel>
        </StackPanel>
      </Border>
      <Border Style="{StaticResource Card}">
        <StackPanel>
          <TextBlock Text="Disks (free space)" Margin="0,0,0,4"/>
        <UniformGrid x:Name="Disks" Columns="2" Margin="-6,0,-6,0"/>
        </StackPanel>
      </Border>
      <Border x:Name="AiCard" Style="{StaticResource Card}">
        <StackPanel>
          <TextBlock x:Name="AiTitle" Text="AI usage" FontWeight="SemiBold"/>
          <DockPanel Margin="0,8,0,0"><TextBlock x:Name="Claude5Text" DockPanel.Dock="Right" FontWeight="SemiBold"/><TextBlock Text="Claude, 5 hours"/></DockPanel>
          <ProgressBar x:Name="Claude5Bar" Style="{StaticResource Meter}"/>
          <TextBlock x:Name="Claude5Reset" Foreground="#A1A1AA" FontSize="11" Margin="0,4,0,0"/>
          <DockPanel Margin="0,8,0,0"><TextBlock x:Name="Claude7Text" DockPanel.Dock="Right" FontWeight="SemiBold"/><TextBlock Text="Claude, week"/></DockPanel>
          <ProgressBar x:Name="Claude7Bar" Style="{StaticResource Meter}"/>
          <TextBlock x:Name="Claude7Reset" Foreground="#A1A1AA" FontSize="11" Margin="0,4,0,0"/>
          <DockPanel Margin="0,8,0,0"><TextBlock x:Name="Gpt5Text" DockPanel.Dock="Right" FontWeight="SemiBold"/><TextBlock Text="ChatGPT (Codex), 5 hours"/></DockPanel>
          <ProgressBar x:Name="Gpt5Bar" Style="{StaticResource Meter}"/>
          <TextBlock x:Name="Gpt5Reset" Foreground="#A1A1AA" FontSize="11" Margin="0,4,0,0"/>
          <DockPanel Margin="0,8,0,0"><TextBlock x:Name="Gpt7Text" DockPanel.Dock="Right" FontWeight="SemiBold"/><TextBlock Text="ChatGPT (Codex), week"/></DockPanel>
          <ProgressBar x:Name="Gpt7Bar" Style="{StaticResource Meter}"/>
          <TextBlock x:Name="Gpt7Reset" Foreground="#A1A1AA" FontSize="11" Margin="0,4,0,0"/>
        </StackPanel>
      </Border>
      <Button x:Name="TaskMgr" Content="Open Task Manager" Foreground="#E5E7EB" Background="#14FFFFFF" BorderThickness="0" Padding="0,7" Cursor="Hand"/>
    </StackPanel>
  </Border>
</Window>
'@
$window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $xaml))
$ui = @{}
foreach ($name in 'Close','CpuText','CpuBar','GpuText','GpuBar','GpuExtra','VramText','VramBar','RamText','RamBar','TopText','DownText','UpText','Disks','TaskMgr','Heading','AiCard','AiTitle','Claude5Text','Claude5Bar','Claude5Reset','Claude7Text','Claude7Bar','Claude7Reset','Gpt5Text','Gpt5Bar','Gpt5Reset','Gpt7Text','Gpt7Bar','Gpt7Reset') {
    $ui[$name] = $window.FindName($name)
}

if ($View -eq 'ai') {
    $window.Title = $ui.Heading.Text = 'AI usage'
    $ui.AiTitle.Visibility = 'Collapsed'
    $ui.AiCard.Margin = '0'
    foreach ($child in $ui.AiCard.Parent.Children) {
        # Keep the header row (the first child) and the usage card.
        if ($child -ne $ui.AiCard -and $child -ne $ui.AiCard.Parent.Children[0]) { $child.Visibility = 'Collapsed' }
    }
}

# Blue while relaxed, amber when busy, red when nearly full.
function Set-Meter($bar, [double]$percent) {
    $bar.Value = [math]::Max(0, [math]::Min(100, $percent))
    $colour = if ($percent -ge 90) { '#FF7B86' } elseif ($percent -ge 70) { '#FFC857' } else { '#60CDFF' }
    $bar.Foreground = [Windows.Media.BrushConverter]::new().ConvertFromString($colour)
}

function Format-Speed($bytes) {
    if ($bytes -ge 1MB) { '{0:N1} MB/s' -f ($bytes / 1MB) } else { '{0:N0} KB/s' -f ($bytes / 1KB) }
}

function Get-NetBytes {
    $down = 0L; $up = 0L
    foreach ($nic in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
        if ($nic.OperationalStatus -ne 'Up' -or $nic.NetworkInterfaceType -eq 'Loopback') { continue }
        $s = $nic.GetIPStatistics(); $down += $s.BytesReceived; $up += $s.BytesSent
    }
    , @($down, $up)
}

$counter = New-Object System.Diagnostics.PerformanceCounter 'Processor', '% Processor Time', '_Total'
[void]$counter.NextValue()
$memory = New-Object Microsoft.VisualBasic.Devices.ComputerInfo
$script:net = Get-NetBytes
$script:clock = [Diagnostics.Stopwatch]::StartNew()
$script:tick = 0

# Usage numbers cached by YASB's Claude and Codex widgets (no sign-in files read).
function Set-Usage($key, $percent, $reset, $note) {
    if ($null -eq $percent) {
        $ui["${key}Text"].Text = 'no data'; $ui["${key}Bar"].Value = 0; $ui["${key}Reset"].Text = ''
        return
    }
    $ui["${key}Text"].Text = '{0:N0}% used' -f [double]$percent
    Set-Meter $ui["${key}Bar"] ([double]$percent)
    $when = ''
    if ($reset) { $when = 'resets ' + $reset.ToLocalTime().ToString('ddd h:mm tt') }
    $ui["${key}Reset"].Text = (@($when, $note) | Where-Object { $_ }) -join ', '
}

function Update-Usage {
    $dir = Join-Path $env:LOCALAPPDATA 'YASB'
    $claude = Get-Content (Join-Path $dir 'claude_usage_cache.json') -Raw | ConvertFrom-Json
    $codex = Get-Content (Join-Path $dir 'codex_usage_widget_cache.json') -Raw | ConvertFrom-Json

    $note = if ($claude.token_expired) { 'sign-in expired' }
    $five = if ($claude.five_reset_iso) { ([datetime]$claude.five_reset_iso) }
    $week = if ($claude.seven_reset_iso) { ([datetime]$claude.seven_reset_iso) }
    Set-Usage 'Claude5' $claude.five $five $note
    Set-Usage 'Claude7' $claude.seven $week $note

    $note = if ($codex.stale) { 'out of date' }
    $epoch = [datetime]::new(1970, 1, 1, 0, 0, 0, [DateTimeKind]::Utc)
    $five = if ($codex.primary.resets_at) { $epoch.AddSeconds($codex.primary.resets_at) }
    $week = if ($codex.secondary.resets_at) { $epoch.AddSeconds($codex.secondary.resets_at) }
    Set-Usage 'Gpt5' $codex.primary.used $five $note
    Set-Usage 'Gpt7' $codex.secondary.used $week $note
}

function Update-Panel {
    if ($View -eq 'ai') { Update-Usage; return }
    $cpu = $counter.NextValue()
    $ui.CpuText.Text = '{0:N0}%' -f $cpu
    Set-Meter $ui.CpuBar $cpu

    $now = Get-NetBytes
    $seconds = [math]::Max(0.1, $script:clock.Elapsed.TotalSeconds)
    $ui.DownText.Text = Format-Speed (($now[0] - $script:net[0]) / $seconds)
    $ui.UpText.Text = Format-Speed (($now[1] - $script:net[1]) / $seconds)
    $script:net = $now; $script:clock.Restart()

    $used = $memory.TotalPhysicalMemory - $memory.AvailablePhysicalMemory
    $ui.RamText.Text = '{0:N1} / {1:N1} GB' -f ($used / 1GB), ($memory.TotalPhysicalMemory / 1GB)
    Set-Meter $ui.RamBar (100 * $used / $memory.TotalPhysicalMemory)

    $line = & "$env:SystemRoot\System32\nvidia-smi.exe" --query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw --format=csv,noheader,nounits | Select-Object -First 1
    if ($line) {
        $g = $line -split ',\s*'
        $ui.GpuText.Text = '{0}%' -f $g[0]
        Set-Meter $ui.GpuBar ([double]$g[0])
        $ui.GpuExtra.Text = '{0}{1}C   {2:N0} W' -f $g[1], [char]0x00B0, [double]$g[4]
        $ui.VramText.Text = '{0:N1} / {1:N1} GB' -f ([double]$g[2] / 1024), ([double]$g[3] / 1024)
        Set-Meter $ui.VramBar (100 * [double]$g[2] / [double]$g[3])
    }

    # Heavier readings less often.
    if ($script:tick % 5 -eq 0) {
        Update-Usage
        $top = Get-Process | Group-Object ProcessName | ForEach-Object {
            [pscustomobject]@{ Name = $_.Name; Bytes = ($_.Group | Measure-Object WorkingSet64 -Sum).Sum }
        } | Sort-Object Bytes -Descending | Select-Object -First 3
        $ui.TopText.Text = ($top | ForEach-Object { '{0}  {1:N1} GB' -f $_.Name, ($_.Bytes / 1GB) }) -join "`n"
        $ui.TopText.TextWrapping = 'Wrap'

        $ui.Disks.Children.Clear()
        foreach ($drive in [System.IO.DriveInfo]::GetDrives() | Where-Object { $_.DriveType -eq 'Fixed' -and $_.IsReady }) {
            $cell = New-Object Windows.Controls.StackPanel
            $cell.Margin = '6,4,6,2'
            $row = New-Object Windows.Controls.DockPanel
            $value = New-Object Windows.Controls.TextBlock
            $value.Text = '{0:N0} GB' -f ($drive.AvailableFreeSpace / 1GB)
            $value.FontWeight = 'SemiBold'
            [Windows.Controls.DockPanel]::SetDock($value, 'Right')
            $label = New-Object Windows.Controls.TextBlock
            $label.Text = $drive.Name.TrimEnd('\')
            $label.Foreground = $ui.CpuText.Foreground; $value.Foreground = $ui.CpuText.Foreground
            [void]$row.Children.Add($value); [void]$row.Children.Add($label)
            $bar = New-Object Windows.Controls.ProgressBar
            $bar.Style = $window.FindResource('Meter')
            Set-Meter $bar (100 * (1 - $drive.AvailableFreeSpace / $drive.TotalSize))
            [void]$cell.Children.Add($row); [void]$cell.Children.Add($bar); [void]$ui.Disks.Children.Add($cell)
        }
    }
    $script:tick++
}

# Open just under the pointer, kept inside that screen.
$script:pointer = [System.Windows.Forms.Cursor]::Position
function Set-Position {
    $handle = (New-Object Windows.Interop.WindowInteropHelper $window).Handle
    $area = [System.Windows.Forms.Screen]::FromPoint($script:pointer).WorkingArea
    foreach ($pass in 1, 2) {
        $r = New-Object PanelNative+RECT
        [void][PanelNative]::GetWindowRect($handle, [ref]$r)
        $width = $r.Right - $r.Left; $height = $r.Bottom - $r.Top
        $x = [math]::Max($area.Left + 8, [math]::Min($script:pointer.X - [int]($width / 2), $area.Right - $width - 8))
        $y = [math]::Max($area.Top + 6, [math]::Min($area.Top + 6, $area.Bottom - $height))
        [void][PanelNative]::SetWindowPos($handle, [IntPtr](-1), $x, $y, 0, 0, 0x0001)
    }
}

$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromSeconds(2)
$timer.Add_Tick({ Update-Panel })

function Show-Panel {
    $script:pointer = [System.Windows.Forms.Cursor]::Position
    $window.Opacity = 0
    $window.Show()
    Set-Position
    $window.Opacity = 1
    [void]$window.Activate()
    $script:settle = 0
    $script:tick = 0
    # Draw first with the last readings, then refresh them.
    [void]$window.Dispatcher.BeginInvoke([Windows.Threading.DispatcherPriority]::Background, [Action]{ Update-Panel })
    $timer.Start()
}
function Hide-Panel { $timer.Stop(); $window.Hide() }

$ui.Close.Add_Click({ Hide-Panel })
$ui.TaskMgr.Add_Click({ Start-Process taskmgr.exe })
$window.Add_KeyDown({ param($s, $e) if ($e.Key -eq 'Escape') { Hide-Panel } })
$window.Add_MouseLeftButtonDown({ $window.DragMove() })
$window.Add_Closing({ param($s, $e) $e.Cancel = $true; Hide-Panel })

$script:settle = 3
$watch = New-Object Windows.Threading.DispatcherTimer
$watch.Interval = [TimeSpan]::FromMilliseconds(30)
$watch.Add_Tick({
    # The size changes if the screen's scaling differs, so place it again for a moment.
    if ($script:settle -lt 8) { $script:settle++; Set-Position }
    if (Test-Path -LiteralPath $flag) {
        Remove-Item -LiteralPath $flag -Force
        if ($window.IsVisible) { Hide-Panel } else { Show-Panel }
    }
})

# Build everything once, off screen, so the first click is quick too.
$window.WindowStartupLocation = 'Manual'; $window.Left = -20000; $window.Top = -20000
$window.ShowActivated = $false
$window.Show(); Update-Panel; $window.Hide()
$window.ShowActivated = $true
$watch.Start()
[Windows.Threading.Dispatcher]::Run()
