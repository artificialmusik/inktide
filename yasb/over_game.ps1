# Brings the bar up over a full-screen game while the Start menu is open, the way the
# taskbar does. It stays while you use it, and goes back behind when you return to the game.
#   -Start  launches the watcher in the background and returns (the island does this)
#   -Log    writes what it sees to this file, for troubleshooting
param([switch]$Start, [string]$Log)

if ($Start) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo 'powershell.exe'
    $psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
    # Started through the shell so it keeps none of the bar's pipes open
    $psi.UseShellExecute = $true
    $psi.WindowStyle = 'Hidden'
    [void][System.Diagnostics.Process]::Start($psi)
    return
}

# One watcher is enough, however many bars ask for it
$first = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\yasb-over-game', [ref]$first)
if (-not $first) { return }

Add-Type @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

public static class OverGame {
    delegate void WinEvent(IntPtr hook, uint ev, IntPtr h, int obj, int child, uint thread, uint time);
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [StructLayout(LayoutKind.Sequential)] struct Rect { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct Point { public int X, Y; }
    [StructLayout(LayoutKind.Sequential)] struct Msg { public IntPtr hwnd; public uint message; public IntPtr wParam, lParam; public uint time; public Point pt; }
    [StructLayout(LayoutKind.Sequential)] struct MonitorInfo { public int size; public Rect monitor, work; public uint flags; }

    [DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr mod, WinEvent proc, uint pid, uint tid, uint flags);
    [DllImport("user32.dll")] static extern int GetMessage(out Msg m, IntPtr h, uint min, uint max);
    [DllImport("user32.dll")] static extern IntPtr DispatchMessage(ref Msg m);
    [DllImport("user32.dll")] static extern IntPtr SetTimer(IntPtr h, IntPtr id, uint ms, IntPtr proc);
    [DllImport("user32.dll")] static extern bool KillTimer(IntPtr h, IntPtr id);
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc e, IntPtr l);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int index);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int index, int value);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out Rect r);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out Point p);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point p);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref MonitorInfo info);
    [DllImport("user32.dll")] static extern bool SetProcessDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern bool SetProp(IntPtr h, string name, IntPtr data);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr GetProp(IntPtr h, string name);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern IntPtr RemoveProp(IntPtr h, string name);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int value, int size);

    const int StartMenu = 1, Bar = 2, Other = 0;
    const int ExTopmost = 0x8, ExClickThrough = 0x20, ExTool = 0x80, ExNoActivate = 0x08000000;
    const uint KeepPlace = 0x1 | 0x2 | 0x10;   // no size, no move, no activate
    const string Mark = "yasbOverGame";        // left on a bar while it is held in front

    // Bar windows now held in front, top one first, with the full-screen window each is over
    static readonly List<KeyValuePair<IntPtr, IntPtr>> raised = new List<KeyValuePair<IntPtr, IntPtr>>();
    static WinEvent onForeground;
    static IntPtr fast;
    static string log;

    static void Note(string text) {
        if (log != null) File.AppendAllText(log, DateTime.Now.ToString("HH:mm:ss.fff") + "  " + text + "\r\n");
    }

    static string Owner(IntPtr h) {
        uint pid; GetWindowThreadProcessId(h, out pid);
        try { using (var p = Process.GetProcessById((int)pid)) return p.ProcessName.ToLowerInvariant(); }
        catch { return ""; }
    }

    static string Class(IntPtr h) {
        var s = new StringBuilder(128); GetClassName(h, s, 128); return s.ToString();
    }

    static int Kind(IntPtr h) {
        var name = Owner(h);
        if (name == "yasb") return Bar;
        if (name == "startmenuexperiencehost" || name == "searchhost" || name == "searchapp" ||
            name == "shellexperiencehost" || name == "shellhost" || Class(h) == "Shell_TrayWnd") return StartMenu;
        return Other;
    }

    static Rect Screen(IntPtr h) {
        var info = new MonitorInfo(); info.size = Marshal.SizeOf(typeof(MonitorInfo));
        GetMonitorInfo(MonitorFromWindow(h, 2), ref info);
        return info.monitor;
    }

    // Does this window fill a whole screen, as a game, a film or a browser in full screen does?
    static bool Fills(IntPtr h, Rect screen) {
        if (!IsWindowVisible(h) || IsIconic(h)) return false;
        if ((GetWindowLong(h, -20) & (ExClickThrough | ExTool | ExNoActivate)) != 0) return false;
        Rect r; GetWindowRect(h, out r);
        if (r.L > screen.L || r.T > screen.T || r.R < screen.R || r.B < screen.B) return false;
        int cloaked; DwmGetWindowAttribute(h, 14, out cloaked, 4);
        var kind = Class(h);
        return cloaked == 0 && kind != "Progman" && kind != "WorkerW" && Kind(h) == Other && Owner(h) != "explorer";
    }

    static IntPtr Cover(Rect screen) {
        var found = IntPtr.Zero;
        EnumWindows((h, l) => {
            if (!Fills(h, screen)) return true;
            found = h;
            return false;
        }, IntPtr.Zero);
        return found;
    }

    // A bar never takes the keyboard when clicked. Over a game it has to: otherwise the Start menu
    // keeps it, and the drop-down that the click opened closes again at once.
    static void Hold(IntPtr bar) {
        var ex = GetWindowLong(bar, -20);
        var takes = (ex & ExNoActivate) != 0 && (ex & ExClickThrough) == 0;
        SetProp(bar, Mark, new IntPtr(takes ? 2 : 1));
        if (takes) SetWindowLong(bar, -20, ex & ~ExNoActivate);
    }

    static void LetGo(IntPtr bar) {
        if (GetProp(bar, Mark) == new IntPtr(2)) SetWindowLong(bar, -20, GetWindowLong(bar, -20) | ExNoActivate);
        SetWindowPos(bar, new IntPtr(-2), 0, 0, 0, 0, KeepPlace);
        RemoveProp(bar, Mark);
    }

    static void Raise() {
        var bars = new List<IntPtr>();
        EnumWindows((h, l) => {
            if (!IsWindowVisible(h) || Owner(h) != "yasb") return true;
            // A bar that is "always on top" by itself needs no help
            if ((GetWindowLong(h, -20) & ExTopmost) != 0 && GetProp(h, Mark) == IntPtr.Zero) return true;
            Rect r; GetWindowRect(h, out r);
            var s = Screen(h);
            if (r.T - s.T < 40 && r.B - r.T <= 120 && r.R - r.L > (s.R - s.L) * 8 / 10) bars.Add(h);
            return true;
        }, IntPtr.Zero);
        // Bottom one first, so each bar ends up above its own backdrop
        for (var i = bars.Count - 1; i >= 0; i--) {
            var cover = Cover(Screen(bars[i]));
            if (cover == IntPtr.Zero) continue;
            var done = SetWindowPos(bars[i], new IntPtr(-1), 0, 0, 0, 0, KeepPlace);
            Hold(bars[i]);
            Note("raise " + bars[i] + " over " + Owner(cover) + ": " + done);
            raised.Insert(0, new KeyValuePair<IntPtr, IntPtr>(bars[i], cover));
        }
        if (raised.Count > 0) fast = SetTimer(IntPtr.Zero, IntPtr.Zero, 200, IntPtr.Zero);
    }

    static void Drop() {
        var under = new Dictionary<IntPtr, IntPtr>();
        foreach (var pair in raised) {
            LetGo(pair.Key);
            // A game that is not "always on top" needs the bar put behind it by name
            if (IsWindow(pair.Value) && (GetWindowLong(pair.Value, -20) & ExTopmost) == 0) {
                IntPtr after;
                if (!under.TryGetValue(pair.Value, out after)) after = pair.Value;
                SetWindowPos(pair.Key, after, 0, 0, 0, 0, KeepPlace);
                under[pair.Value] = pair.Key;
            }
        }
        Note("drop " + raised.Count);
        raised.Clear();
        KillTimer(IntPtr.Zero, fast);
    }

    static string last = "";

    // A watcher that was ended while holding a bar in front would leave it stuck there
    static void Release() {
        EnumWindows((h, l) => {
            if (GetProp(h, Mark) == IntPtr.Zero) return true;
            LetGo(h);
            Note("released " + h);
            return true;
        }, IntPtr.Zero);
    }

    // event: the window Windows says just came to the front (it may already have moved on)
    static void Look(IntPtr happened) {
        var front = GetForegroundWindow();
        var kind = front == IntPtr.Zero ? Other : Kind(front);
        if (log != null && front != IntPtr.Zero) {
            var now = Owner(front) + " " + Class(front);
            if (now != last) { last = now; Note("front: " + now); }
        }
        if (raised.Count == 0) {
            if (kind == StartMenu || (happened != IntPtr.Zero && Kind(happened) == StartMenu)) Raise();
            return;
        }
        var covering = raised.Exists(pair => IsWindow(pair.Value) && IsWindowVisible(pair.Value) && !IsIconic(pair.Value));
        if (covering) {
            if (front == IntPtr.Zero || kind != Other) return;
            // Only going back into the game (or another full-screen window) sends the bar back.
            // Windows flashes helper windows of its own around the Start menu; those do not count.
            if (!raised.Exists(pair => pair.Value == front) && !Fills(front, Screen(front))) return;
            // Still pointing at the bar: leave it until the pointer moves away
            Point p; GetCursorPos(out p);
            if (Owner(WindowFromPoint(p)) == "yasb") return;
        }
        Drop();
    }

    public static void Run(string logFile) {
        log = string.IsNullOrEmpty(logFile) ? null : logFile;
        SetProcessDpiAwarenessContext(new IntPtr(-4));
        onForeground = (hook, ev, h, obj, child, thread, time) => Look(h);
        SetWinEventHook(3, 3, IntPtr.Zero, onForeground, 0, 0, 0);
        SetTimer(IntPtr.Zero, IntPtr.Zero, 5000, IntPtr.Zero);
        Note("watching");
        Release();
        var missing = 0;
        Msg m;
        while (GetMessage(out m, IntPtr.Zero, 0, 0) > 0) {
            if (m.message == 0x113) {          // a timer
                if (m.wParam == fast && raised.Count > 0) { Look(IntPtr.Zero); continue; }
                // Leave when the bar has been gone for a while
                var yasb = Process.GetProcessesByName("yasb");
                missing = yasb.Length > 0 ? 0 : missing + 1;
                foreach (var p in yasb) p.Dispose();
                if (missing >= 6) break;
                continue;
            }
            DispatchMessage(ref m);
        }
        if (raised.Count > 0) Drop();
    }
}
'@

[OverGame]::Run($Log)
