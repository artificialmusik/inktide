# The icons you can edit: media apps, system tools, bar shortcuts and the logo menu.
# Your choices are kept in shortcuts.json beside this file; a set you never edited shows the defaults.
# Run with Windows PowerShell (powershell.exe), where the drawing library is built in.
#   -Do get                        every set, as JSON
#   -Do save  -Group x -Data ...   keep one set (base64 of its JSON list)
#   -Do reset -Group x             back to the default
#   -Do apps                       the installed apps, to add from
#   -Do add   -Data ...            turn a pasted website, folder or program into an icon
#   -Do look  -Data ...            app logos in the theme colour ("matching") or their own ("original")
param([ValidateSet('get', 'save', 'reset', 'apps', 'add', 'look')][string]$Do = 'get',
    [ValidateSet('media', 'system', 'bar', 'menu')][string]$Group = 'media', [string]$Data = '')
$ErrorActionPreference = 'SilentlyContinue'
$utf8 = New-Object Text.UTF8Encoding $false
$file = "$PSScriptRoot\shortcuts.json"
$cache = "$env:LOCALAPPDATA\YASB\app-icons"

# Plain ASCII out, so symbols survive whatever the console's code page is
function Out-Plain($value) {
    $json = ConvertTo-Json -InputObject $value -Depth 6 -Compress
    [regex]::Replace($json, '[^\x00-\x7F]', { param($m) '\u{0:x4}' -f [int][char]$m.Value })
}
function From-Base64([string]$text) { $utf8.GetString([Convert]::FromBase64String($text)) }

function Use-Drawing {
    if (-not ('ShellIcon' -as [type])) {
        Add-Type -AssemblyName System.Drawing
        Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Imaging; using System.Runtime.InteropServices;
public static class ShellIcon {
  [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface Factory { [PreserveSig] int GetImage(SIZE size, int flags, out IntPtr bitmap); }
  [StructLayout(LayoutKind.Sequential)] struct SIZE { public int cx, cy; }
  [StructLayout(LayoutKind.Sequential)] struct BITMAP { public int type, width, height, stride; public short planes, bits; public IntPtr data; }
  [DllImport("shell32.dll", CharSet=CharSet.Unicode, PreserveSig=false)] static extern void SHCreateItemFromParsingName(string path, IntPtr bind, [MarshalAs(UnmanagedType.LPStruct)] Guid id, out Factory item);
  [DllImport("gdi32.dll")] static extern int GetObject(IntPtr h, int size, out BITMAP b);
  [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);
  public static bool Save(string path, string file) {
    Factory f; SHCreateItemFromParsingName(path, IntPtr.Zero, new Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), out f);
    IntPtr h; if (f.GetImage(new SIZE{cx=96,cy=96}, 0x4, out h) != 0) return false;
    BITMAP b; GetObject(h, Marshal.SizeOf(typeof(BITMAP)), out b);
    using (var picture = new Bitmap(b.width, b.height, b.stride, PixelFormat.Format32bppPArgb, b.data)) picture.Save(file, ImageFormat.Png);
    DeleteObject(h); return true;
  }
  // A grey copy of a logo, lightest part white, that the bar tints to the theme colour
  public static void Tone(string from, string to) {
    using (var art = new Bitmap(from)) using (var grey = new Bitmap(art.Width, art.Height, PixelFormat.Format32bppArgb)) {
      int lo = 255, hi = 0, solid = 0, left = art.Width, right = 0, top = art.Height, bottom = 0;
      for (int y = 0; y < art.Height; y++) for (int x = 0; x < art.Width; x++) {
        Color c = art.GetPixel(x, y); if (c.A < 40) continue;
        solid++; left = Math.Min(left, x); right = Math.Max(right, x); top = Math.Min(top, y); bottom = Math.Max(bottom, y);
        int l = (c.R * 54 + c.G * 183 + c.B * 19) >> 8; if (l < lo) lo = l; if (l > hi) hi = l;
      }
      // A bare shape can be bright all over; a solid tile needs a dim background for its mark to show
      int box = Math.Max(1, (right - left + 1) * (bottom - top + 1));
      int floor = (box - solid) * 100 > box * 18 ? 165 : 85;
      for (int y = 0; y < art.Height; y++) for (int x = 0; x < art.Width; x++) {
        Color c = art.GetPixel(x, y); int l = (c.R * 54 + c.G * 183 + c.B * 19) >> 8;
        int v = hi - lo < 32 ? 255 : floor + Math.Max(0, Math.Min(l, hi) - lo) * (255 - floor) / (hi - lo);
        grey.SetPixel(x, y, Color.FromArgb(c.A, v, v, v));
      }
      grey.Save(to, ImageFormat.Png);
    }
  }
}
'@
    }
}
function Get-Tone([string]$icon) {
    if (-not $icon) { return '' }
    $from = ([Uri]$icon).LocalPath
    $to = $from -replace '\.png$', '.match.png'
    if (-not (Test-Path -LiteralPath $to)) {
        if (-not (Test-Path -LiteralPath $from)) { return '' }
        Use-Drawing
        [ShellIcon]::Tone($from, $to)
    }
    if (Test-Path -LiteralPath $to) { 'file:///' + $to.Replace('\', '/') } else { '' }
}
function Get-Icon([string]$source, [string]$name) {
    $png = Join-Path $cache (($name -replace '[^\w\-]', '_') + '.png')
    if (Test-Path $png) { return 'file:///' + $png.Replace('\', '/') }   # already drawn: nothing to compile
    Use-Drawing
    New-Item -ItemType Directory -Force $cache | Out-Null
    try { [void][ShellIcon]::Save($source, $png) } catch {}
    if (Test-Path $png) { 'file:///' + $png.Replace('\', '/') } else { '' }
}

$script:installed = $null
function Get-Installed {
    if ($null -eq $script:installed) {
        $script:installed = @(Get-StartApps | Where-Object { $_.Name -notmatch 'uninstall|readme|release notes|^help|website' -and $_.AppID -notmatch '^http' } | Sort-Object Name -Unique)
    }
    $script:installed
}
function New-AppItem($app) {
    @{ name = $app.Name; run = @('explorer.exe', "shell:AppsFolder\$($app.AppID)"); icon = (Get-Icon "shell:AppsFolder\$($app.AppID)" $app.Name); glyph = '' }
}
function New-Item_([string]$name, [string[]]$run, [int]$glyph = 0, [string]$text = '') {
    @{ name = $name; run = $run; icon = ''; glyph = $(if ($glyph) { [string][char]$glyph } else { '' }); text = $text }
}
function Start-Open([string]$target) { @('cmd.exe', '/c', 'start', '', $target) }

function Get-Default([string]$set) {
    switch ($set) {
        'media' {
            $want = 'spotify|vlc|plex|emby|jellyfin|netflix|youtube|music|media player|screenbox|stremio|kodi|tidal|foobar|apple tv|prime video|disney|hulu|twitch|obs studio|audacity|clipchamp|davinci|^photos$'
            Get-Installed | Where-Object { $_.Name -match $want -and $_.Name -notmatch 'mediainfo|support' } | ForEach-Object { New-AppItem $_ }
        }
        'system' {
            New-Item_ 'Nexus' @('explorer.exe', 'shell:AppsFolder\HelloNexus.Nexus') 0xe9f5
            New-Item_ 'Task Manager' (Start-Open 'taskmgr.exe') 0xe9d9
            New-Item_ 'Resources' (Start-Open 'resmon.exe') 0xe9d2
            New-Item_ 'Devices' (Start-Open 'devmgmt.msc') 0xe772
            New-Item_ 'Disk Cleanup' (Start-Open 'cleanmgr.exe') 0xeda2
            New-Item_ 'Startup apps' @('explorer.exe', 'ms-settings:startupapps') 0xe7b5
            New-Item_ 'Installed apps' @('explorer.exe', 'ms-settings:appsfeatures') 0xe71d
            New-Item_ 'Settings' @('explorer.exe', 'ms-settings:') 0xe713
            New-Item_ 'Terminal' (Start-Open 'wt.exe') 0xe756
        }
        'bar' {
            Get-Installed | Where-Object { $_.AppID -in 'ai.opencode.desktop', 'com.t3tools.t3code' } | ForEach-Object { New-AppItem $_ }
        }
        'menu' {
            New-Item_ 'About this PC' (Start-Open 'ms-settings:about') 0xe946
            New-Item_ 'System settings' (Start-Open 'ms-settings:') 0xe713
            New-Item_ 'Task Manager' @('taskmgr.exe') 0xe9d9
            New-Item_ 'User home' @('explorer.exe', '%USERPROFILE%') 0xe80f
            New-Item_ 'Downloads' @('explorer.exe', '%USERPROFILE%\Downloads') 0xe896
            New-Item_ 'Documents' @('explorer.exe', '%USERPROFILE%\Documents') 0xe8a5
            New-Item_ 'Pictures' @('explorer.exe', '%USERPROFILE%\Pictures') 0xe8b9
            New-Item_ 'Lock' @('rundll32.exe', 'user32.dll,LockWorkStation') 0xe72e
        }
    }
}

function Read-Store {
    $store = @{}
    if (Test-Path $file) {
        $saved = [IO.File]::ReadAllText($file) | ConvertFrom-Json
        foreach ($p in $saved.PSObject.Properties) { $store[$p.Name] = @($p.Value) }
    }
    $store
}
function Write-Store($store) { [IO.File]::WriteAllText($file, (ConvertTo-Json -InputObject $store -Depth 6), $utf8) }

function Get-All {
    $store = Read-Store
    $all = @{ edited = @($store.Keys); matched = -not ($store['look'] -contains 'original') }
    foreach ($set in 'media', 'system', 'bar', 'menu') {
        $items = if ($store.ContainsKey($set)) { @($store[$set]) } else { @(Get-Default $set) }
        $all[$set] = @(foreach ($i in $items) {
                if (-not $i.name) { continue }
                $picture = [string]$i.icon
                # Logos live in a cache: draw again if it was cleared, or this file came from another PC
                if ($picture -and -not (Test-Path -LiteralPath ([Uri]$picture).LocalPath)) {
                    $picture = [string](Get-Icon ([Environment]::ExpandEnvironmentVariables([string]@($i.run)[-1])) ([string]$i.name))
                }
                @{ name = [string]$i.name; glyph = [string]$i.glyph; icon = $picture; text = [string]$i.text; nerd = [bool]$i.nerd; tone = [string](Get-Tone $picture)
                    run = [string[]]@($i.run | ForEach-Object { [Environment]::ExpandEnvironmentVariables([string]$_) }) }
            })
    }
    $all
}

switch ($Do) {
    'save' {
        $store = Read-Store
        $list = From-Base64 $Data | ConvertFrom-Json
        $store[$Group] = @($list | ForEach-Object { $_ })
        Write-Store $store
        Out-Plain (Get-All)
    }
    'reset' {
        $store = Read-Store
        $store.Remove($Group)
        Write-Store $store
        Out-Plain (Get-All)
    }
    'look' {
        $store = Read-Store
        $store['look'] = @([string](From-Base64 $Data | ConvertFrom-Json))
        Write-Store $store
        Out-Plain (Get-All)
    }
    'apps' { Out-Plain @(Get-Installed | ForEach-Object { New-AppItem $_ }) }
    'add' {
        $text = (From-Base64 $Data).Trim().Trim('"')
        if (-not $text) { Out-Plain $null; break }
        $item = if ($text -match '^(https?://|www\.)') {
            $url = if ($text -like 'www.*') { "https://$text" } else { $text }
            New-Item_ (([Uri]$url).Host -replace '^www\.', '') @('rundll32.exe', 'url.dll,FileProtocolHandler', $url) 0xe774
        } elseif ($text -match '^(shell:|ms-settings:)') {
            New-Item_ (($text -split '[:\\!]')[-1]) @('explorer.exe', $text) 0xe71d
        } elseif (Test-Path -LiteralPath ([Environment]::ExpandEnvironmentVariables($text))) {
            $path = [Environment]::ExpandEnvironmentVariables($text)
            $made = New-Item_ ([IO.Path]::GetFileNameWithoutExtension($path.TrimEnd('\'))) @('explorer.exe', $path) 0xe8b7
            if (-not $made.name) { $made.name = $path }
            $made.icon = Get-Icon $path $made.name
            $made
        } else {
            New-Item_ $text (Start-Open $text) 0xe756
        }
        Out-Plain $item
    }
    default { Out-Plain (Get-All) }
}
