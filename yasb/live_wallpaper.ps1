# Drives Frame (live wallpapers): opens it, or presses its own system-wide shortcuts.
param([ValidateSet('open', 'pause', 'next', 'info', 'play', 'hide', 'still', 'which')][string]$Do = 'open', [string]$Screen = '', [string]$Picture = '')   # "x,y" of one screen; empty for all
$settings = "$env:APPDATA\frame-rust\settings.json"
$running = Get-Process frame-rust -ErrorAction SilentlyContinue | Select-Object -First 1
$paused = "$env:LOCALAPPDATA\YASB\frame-paused"    # there while the bar has paused Frame

# Frame draws each screen's wallpaper in a window of its own, so a still picture is shown
# by hiding that window; Frame itself keeps running
Add-Type @'
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public static class FrameWindows {
    delegate bool Visit(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll")] static extern bool EnumWindows(Visit v, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr h, Visit v, IntPtr l);
    [DllImport("user32.dll")] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out Rect r);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int how);
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] public static extern void keybd_event(byte k, byte s, uint f, UIntPtr e);
    public static List<IntPtr> Wallpapers() { return Desktop("FrameRustWallpaperWindow"); }
    // Desktop windows whose class starts with this
    public static List<IntPtr> Desktop(string kind) {
        var found = new List<IntPtr>();
        Visit see = (h, l) => {
            var name = new StringBuilder(128); GetClassName(h, name, 128);
            if (name.ToString().StartsWith(kind) && !found.Contains(h)) found.Add(h);
            return true;
        };
        EnumWindows((h, l) => { see(h, l); EnumChildWindows(h, see, l); return true; }, IntPtr.Zero);
        return found;
    }
}
'@
# Per-monitor aware, or a screen at another scale reports scaled positions that match nothing
[void][FrameWindows]::SetProcessDpiAwarenessContext([IntPtr](-4))

function Send-Frame($key) {   # Frame's own Ctrl+Alt shortcuts
    foreach ($k in 0x11, 0x12, $key) { [FrameWindows]::keybd_event($k, 0, 0, [UIntPtr]::Zero) }
    foreach ($k in $key, 0x12, 0x11) { [FrameWindows]::keybd_event($k, 0, 2, [UIntPtr]::Zero) }
}
function Get-Wallpapers {   # the ones on the screen asked for
    foreach ($h in [FrameWindows]::Wallpapers()) {
        if ($Screen -ne '') {
            $r = New-Object FrameWindows+Rect; [void][FrameWindows]::GetWindowRect($h, [ref]$r)
            $x, $y = $Screen -split ',' | ForEach-Object { [int]$_ }
            if ([math]::Abs($r.Left - $x) -gt 100 -or [math]::Abs($r.Top - $y) -gt 100) { continue }
        }
        $h
    }
}

if ($Do -eq 'info') {
    # A still of each screen's live wallpaper: the picker shows the main screen's (or the one
    # asked about), and each screen splashes its own
    Add-Type -AssemblyName System.Windows.Forms
    $all = @()
    if (Test-Path $settings) {
        # One entry for all screens, or one per screen (\\.\DISPLAY1 and so on)
        $all = @((Get-Content $settings -Raw | ConvertFrom-Json).monitors.PSObject.Properties)
    }
    function Get-Still($own) {
        if (-not $own) { $own = @($all | Where-Object Name -eq 'default') + $all | Select-Object -First 1 }
        $path = $own.Value.wallpaper_path
        if (-not $path -or -not (Test-Path -LiteralPath $path)) { return '' }
        $folder = if (Test-Path -LiteralPath $path -PathType Container) { $path } else { Split-Path $path }
        $found = Get-ChildItem -LiteralPath $folder -File |
            Where-Object { $_.BaseName -eq 'preview' -and $_.Extension -in '.jpg', '.jpeg', '.png', '.gif' } |
            Select-Object -First 1
        if (-not $found -and $path -match '\.(jpe?g|png|gif)$') { $found = Get-Item -LiteralPath $path }
        if ($found) { $found.FullName -replace '\\', '/' } else { '' }
    }
    $screens = @{}
    foreach ($one in [System.Windows.Forms.Screen]::AllScreens) {
        $screens["$($one.Bounds.X),$($one.Bounds.Y)"] = Get-Still ($all | Where-Object Name -eq $one.DeviceName | Select-Object -First 1)
    }
    $x, $y = $(if ($Screen) { $Screen } else { '0,0' }) -split ',' | ForEach-Object { [int]$_ }
    $near = $screens.Keys | Where-Object { $p = $_ -split ','; [math]::Abs([int]$p[0] - $x) -lt 100 -and [math]::Abs([int]$p[1] - $y) -lt 100 } | Select-Object -First 1
    $still = if ($near) { $screens[$near] } else { '' }
    @{ preview = $still; screens = $screens; playing = [bool]($running -and (@(Get-Wallpapers) | Where-Object { [FrameWindows]::IsWindowVisible($_) })) } | ConvertTo-Json -Compress
    return
}

# What a screen shows: Frame's live wallpaper, or else the Windows picture for that screen
if ($Do -eq 'which') {
    $x, $y = $Screen -split ',' | ForEach-Object { [int]$_ }
    Add-Type @'
using System; using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential)] public struct ScreenRect { public int Left, Top, Right, Bottom; }
[ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IDesktopWallpaper {
    void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitor, [MarshalAs(UnmanagedType.LPWStr)] string picture);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitor);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetMonitorDevicePathAt(uint index);
    uint GetMonitorDevicePathCount();
    ScreenRect GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitor);
}
public static class ScreenPaper {
    public static string Get(int x, int y) {
        var desk = (IDesktopWallpaper)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")));
        for (uint i = 0; i < desk.GetMonitorDevicePathCount(); i++) {
            var id = desk.GetMonitorDevicePathAt(i);
            ScreenRect r;
            try { r = desk.GetMonitorRECT(id); } catch (COMException) { continue; }
            if (Math.Abs(r.Left - x) <= 100 && Math.Abs(r.Top - y) <= 100) return desk.GetWallpaper(id);
        }
        return "";
    }
    public static bool Set(int x, int y, string picture) {
        var desk = (IDesktopWallpaper)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")));
        for (uint i = 0; i < desk.GetMonitorDevicePathCount(); i++) {
            var id = desk.GetMonitorDevicePathAt(i);
            ScreenRect r;
            try { r = desk.GetMonitorRECT(id); } catch (COMException) { continue; }   // unplugged screens
            if (Math.Abs(r.Left - x) > 100 || Math.Abs(r.Top - y) > 100) continue;
            desk.SetWallpaper(id, picture);
            return true;
        }
        return false;
    }
}
'@
    $live = [bool]($running -and (@(Get-Wallpapers) | Where-Object { [FrameWindows]::IsWindowVisible($_) }))
    @{ live = $live; picture = [ScreenPaper]::Get($x, $y) } | ConvertTo-Json -Compress
    return
}

# A still picture on one screen only: Windows' own per-screen wallpaper, matched by position
if ($Do -eq 'still') {
    Add-Type @'
using System; using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential)] public struct ScreenRect { public int Left, Top, Right, Bottom; }
[ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IDesktopWallpaper {
    void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitor, [MarshalAs(UnmanagedType.LPWStr)] string picture);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitor);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetMonitorDevicePathAt(uint index);
    uint GetMonitorDevicePathCount();
    ScreenRect GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitor);
}
public static class ScreenPaper {
    public static string Get(int x, int y) {
        var desk = (IDesktopWallpaper)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")));
        for (uint i = 0; i < desk.GetMonitorDevicePathCount(); i++) {
            var id = desk.GetMonitorDevicePathAt(i);
            ScreenRect r;
            try { r = desk.GetMonitorRECT(id); } catch (COMException) { continue; }
            if (Math.Abs(r.Left - x) <= 100 && Math.Abs(r.Top - y) <= 100) return desk.GetWallpaper(id);
        }
        return "";
    }
    public static bool Set(int x, int y, string picture) {
        var desk = (IDesktopWallpaper)Activator.CreateInstance(Type.GetTypeFromCLSID(new Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")));
        for (uint i = 0; i < desk.GetMonitorDevicePathCount(); i++) {
            var id = desk.GetMonitorDevicePathAt(i);
            ScreenRect r;
            try { r = desk.GetMonitorRECT(id); } catch (COMException) { continue; }   // unplugged screens
            if (Math.Abs(r.Left - x) > 100 || Math.Abs(r.Top - y) > 100) continue;
            desk.SetWallpaper(id, picture);
            return true;
        }
        return false;
    }
}
'@
    if ($running) { foreach ($h in Get-Wallpapers) { [void][FrameWindows]::ShowWindow($h, 0) } }
    $x, $y = $Screen -split ',' | ForEach-Object { [int]$_ }
    if (-not [ScreenPaper]::Set($x, $y, ($Picture -replace '/', '\'))) { Write-Error "no screen at $Screen"; exit 1 }
    # YASB leaves its transition layer on the desktop, still painted with the last picture
    foreach ($h in [FrameWindows]::Desktop('YasbWallpaperTransition')) { [void][FrameWindows]::ShowWindow($h, 0) }
    if ($running -and -not ([FrameWindows]::Wallpapers() | Where-Object { [FrameWindows]::IsWindowVisible($_) }) -and -not (Test-Path $paused)) {
        Send-Frame 0x50; New-Item -ItemType File $paused | Out-Null
    }
    return
}

# A still picture was chosen for a screen: hide Frame there, and rest it if nothing is showing
if ($Do -eq 'hide') {
    if (-not $running) { return }
    foreach ($h in Get-Wallpapers) { [void][FrameWindows]::ShowWindow($h, 0) }
    $showing = [FrameWindows]::Wallpapers() | Where-Object { [FrameWindows]::IsWindowVisible($_) }
    if (-not $showing -and -not (Test-Path $paused)) { Send-Frame 0x50; New-Item -ItemType File $paused | Out-Null }
    return
}
if ($Do -eq 'play' -and $running) {
    foreach ($h in Get-Wallpapers) { [void][FrameWindows]::ShowWindow($h, 8) }
    if (Test-Path $paused) { Send-Frame 0x50; Remove-Item $paused }
    return
}
if (-not $running) { Remove-Item $paused -ErrorAction SilentlyContinue }

if ($Do -in 'open', 'play' -or -not $running) {
    # Where it is: the copy already running, else the usual places
    $exe = @($running.Path, "$env:LOCALAPPDATA\Programs\frame-rust\frame-rust.exe",
        "$env:ProgramFiles\frame-rust\frame-rust.exe", "$env:USERPROFILE\frame-rust\frame-rust.exe",
        "$env:USERPROFILE\Downloads\frame-rust\frame-rust.exe") | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if ($exe -and $Do -eq 'play') { Start-Process $exe -ArgumentList '--minimized' }
    elseif ($exe) { Start-Process $exe }
    else { Start-Process 'https://github.com/aliumutidiz/frame-rust/releases/latest' }
    return
}

if ($Do -eq 'pause') { Send-Frame 0x50 } else { Send-Frame 0x4E }   # Ctrl+Alt+P, Ctrl+Alt+N
