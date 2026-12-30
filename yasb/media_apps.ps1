# The media apps installed on this PC, with their icons saved as pictures, as JSON.
# Run with Windows PowerShell (powershell.exe), where the drawing library is built in.
$ErrorActionPreference = 'SilentlyContinue'
$want = 'spotify|vlc|plex|emby|jellyfin|netflix|youtube|music|media player|screenbox|stremio|kodi|tidal|foobar|apple tv|prime video|disney|hulu|twitch|obs studio|audacity|clipchamp|davinci|^photos$'
$skip = 'uninstall|support|help|mediainfo|readme|website|^http'
$cache = "$env:LOCALAPPDATA\YASB\app-icons"
New-Item -ItemType Directory -Force $cache | Out-Null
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
}
'@
$apps = Get-StartApps | Where-Object { $_.Name -match $want -and $_.Name -notmatch $skip -and $_.AppID -notmatch '^http' } | Sort-Object Name -Unique
$list = foreach ($app in $apps) {
    $file = Join-Path $cache (($app.Name -replace '[^\w\-]', '_') + '.png')
    if (-not (Test-Path $file)) { try { [void][ShellIcon]::Save("shell:AppsFolder\$($app.AppID)", $file) } catch {} }
    [pscustomobject]@{ name = $app.Name; id = $app.AppID; icon = $(if (Test-Path $file) { 'file:///' + $file.Replace('\', '/') } else { '' }) }
}
ConvertTo-Json -Compress -InputObject @($list)
