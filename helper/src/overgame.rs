//! Brings the bar up over a full-screen game while the Start menu is open, the way the
//! taskbar does. It stays while you use it and goes back behind when you return to the game.
//!
//! It sleeps until Windows says a different window came to the front, and only looks
//! around on a timer while it is holding the bar up.

use std::cell::RefCell;
use std::io::Write;
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::ptr::{null, null_mut};
use windows_sys::Win32::Foundation::*;
use windows_sys::Win32::Graphics::Dwm::{DwmGetWindowAttribute, DWMWA_CLOAKED};
use windows_sys::Win32::Graphics::Gdi::{GetMonitorInfoW, MonitorFromWindow, MONITORINFO, MONITOR_DEFAULTTONEAREST};
use windows_sys::Win32::System::Console::{GetStdHandle, STD_ERROR_HANDLE, STD_INPUT_HANDLE, STD_OUTPUT_HANDLE};
use windows_sys::Win32::System::Diagnostics::ToolHelp::*;
use windows_sys::Win32::System::Threading::{
    CreateMutexW, OpenProcess, QueryFullProcessImageNameW, PROCESS_QUERY_LIMITED_INFORMATION,
};
use windows_sys::Win32::UI::Accessibility::{SetWinEventHook, HWINEVENTHOOK};
use windows_sys::Win32::UI::WindowsAndMessaging::*;

use crate::wide;

/// Left on a bar while it is held in front, so it can be put back even after a restart.
const MARK: &str = "yasbOverGame";
/// Values of the mark: whether the bar ignored the keyboard before it was lifted.
const PLAIN: usize = 1;
const IGNORED_FOCUS: usize = 2;
const KEEP_PLACE: u32 = SWP_NOSIZE | SWP_NOMOVE | SWP_NOACTIVATE;
const EVENT_SYSTEM_FOREGROUND: u32 = 3;

#[derive(Clone, Copy, PartialEq)]
enum Kind {
    StartMenu,
    Bar,
    Other,
}

#[derive(Default)]
struct State {
    /// Bar windows now held in front, top one first, each with the full-screen window it is over.
    raised: Vec<(HWND, HWND)>,
    fast: usize,
    log: Option<PathBuf>,
    last: String,
}

thread_local! {
    static STATE: RefCell<State> = RefCell::new(State::default());
}

// ---- what a window is -----------------------------------------------------

unsafe fn owner(h: HWND) -> String {
    let mut pid = 0;
    GetWindowThreadProcessId(h, &mut pid);
    let process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, 0, pid);
    if process.is_null() {
        return String::new();
    }
    let mut buffer = [0u16; 520];
    let mut length = buffer.len() as u32;
    let ok = QueryFullProcessImageNameW(process, 0, buffer.as_mut_ptr(), &mut length);
    CloseHandle(process);
    if ok == 0 {
        return String::new();
    }
    let path = String::from_utf16_lossy(&buffer[..length as usize]);
    let file = path.rsplit('\\').next().unwrap_or("").to_lowercase();
    file.strip_suffix(".exe").unwrap_or(&file).to_string()
}

unsafe fn class_of(h: HWND) -> String {
    let mut buffer = [0u16; 128];
    let length = GetClassNameW(h, buffer.as_mut_ptr(), buffer.len() as i32);
    String::from_utf16_lossy(&buffer[..length.max(0) as usize])
}

unsafe fn kind(h: HWND) -> Kind {
    match owner(h).as_str() {
        "yasb" => Kind::Bar,
        "startmenuexperiencehost" | "searchhost" | "searchapp" | "shellexperiencehost" | "shellhost" => Kind::StartMenu,
        _ if class_of(h) == "Shell_TrayWnd" => Kind::StartMenu,
        _ => Kind::Other,
    }
}

unsafe fn ex(h: HWND) -> u32 {
    GetWindowLongW(h, GWL_EXSTYLE) as u32
}

unsafe fn rect_of(h: HWND) -> RECT {
    let mut r: RECT = std::mem::zeroed();
    GetWindowRect(h, &mut r);
    r
}

unsafe fn screen_of(h: HWND) -> RECT {
    let mut info: MONITORINFO = std::mem::zeroed();
    info.cbSize = std::mem::size_of::<MONITORINFO>() as u32;
    GetMonitorInfoW(MonitorFromWindow(h, MONITOR_DEFAULTTONEAREST), &mut info);
    info.rcMonitor
}

/// Every top-level window, front to back.
unsafe fn windows() -> Vec<HWND> {
    unsafe extern "system" fn add(h: HWND, list: LPARAM) -> BOOL {
        (*(list as *mut Vec<HWND>)).push(h);
        1
    }
    let mut list: Vec<HWND> = Vec::new();
    EnumWindows(Some(add), &mut list as *mut _ as LPARAM);
    list
}

/// Does this window fill a whole screen, as a game, a film or a browser in full screen does?
unsafe fn fills(h: HWND, screen: &RECT) -> bool {
    if IsWindowVisible(h) == 0 || IsIconic(h) != 0 || ex(h) & (WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE) != 0 {
        return false;
    }
    let r = rect_of(h);
    if r.left > screen.left || r.top > screen.top || r.right < screen.right || r.bottom < screen.bottom {
        return false;
    }
    let mut cloaked = 0u32;
    DwmGetWindowAttribute(h, DWMWA_CLOAKED as u32, &mut cloaked as *mut _ as *mut _, 4);
    let class = class_of(h);
    cloaked == 0 && class != "Progman" && class != "WorkerW" && kind(h) == Kind::Other && owner(h) != "explorer"
}

// ---- lifting and putting back ---------------------------------------------

unsafe fn mark(h: HWND) -> usize {
    GetPropW(h, wide(MARK).as_ptr()) as usize
}

/// A bar never takes the keyboard when clicked. Over a game it has to: otherwise the Start
/// menu keeps it, and the drop-down that the click opened closes again at once.
unsafe fn hold(bar: HWND) {
    let style = ex(bar);
    let takes = style & WS_EX_NOACTIVATE != 0 && style & WS_EX_TRANSPARENT == 0;
    SetPropW(bar, wide(MARK).as_ptr(), (if takes { IGNORED_FOCUS } else { PLAIN }) as HANDLE);
    if takes {
        SetWindowLongW(bar, GWL_EXSTYLE, (style & !WS_EX_NOACTIVATE) as i32);
    }
}

unsafe fn let_go(bar: HWND) {
    if mark(bar) == IGNORED_FOCUS {
        SetWindowLongW(bar, GWL_EXSTYLE, (ex(bar) | WS_EX_NOACTIVATE) as i32);
    }
    SetWindowPos(bar, HWND_NOTOPMOST, 0, 0, 0, 0, KEEP_PLACE);
    RemovePropW(bar, wide(MARK).as_ptr());
}

impl State {
    fn note(&self, text: &str) {
        if let Some(path) = &self.log {
            if let Ok(mut file) = std::fs::OpenOptions::new().create(true).append(true).open(path) {
                let _ = writeln!(file, "{}  {text}", chrono::Local::now().format("%H:%M:%S%.3f"));
            }
        }
    }

    unsafe fn raise(&mut self) {
        let all = windows();
        let bars: Vec<HWND> = all
            .iter()
            .copied()
            .filter(|&h| {
                // A bar that is "always on top" by itself needs no help
                if IsWindowVisible(h) == 0 || owner(h) != "yasb" || (ex(h) & WS_EX_TOPMOST != 0 && mark(h) == 0) {
                    return false;
                }
                let (r, s) = (rect_of(h), screen_of(h));
                r.top - s.top < 40 && r.bottom - r.top <= 120 && r.right - r.left > (s.right - s.left) * 8 / 10
            })
            .collect();
        // Bottom one first, so each bar ends up above its own backdrop
        for &bar in bars.iter().rev() {
            let screen = screen_of(bar);
            let Some(cover) = all.iter().copied().find(|&h| fills(h, &screen)) else { continue };
            hold(bar);
            let done = SetWindowPos(bar, HWND_TOPMOST, 0, 0, 0, 0, KEEP_PLACE) != 0;
            self.note(&format!("raise {} over {}: {done}", bar as usize, owner(cover)));
            self.raised.insert(0, (bar, cover));
        }
        if !self.raised.is_empty() {
            self.fast = SetTimer(null_mut(), 0, 200, None);
        }
    }

    unsafe fn drop_all(&mut self) {
        // The window each cover now has directly above it
        let mut under: Vec<(HWND, HWND)> = Vec::new();
        for &(bar, cover) in &self.raised {
            let_go(bar);
            // A game that is not "always on top" needs the bar put behind it by name
            if IsWindow(cover) != 0 && ex(cover) & WS_EX_TOPMOST == 0 {
                let place = under.iter().position(|&(c, _)| c == cover);
                SetWindowPos(bar, place.map_or(cover, |i| under[i].1), 0, 0, 0, 0, KEEP_PLACE);
                match place {
                    Some(i) => under[i].1 = bar,
                    None => under.push((cover, bar)),
                }
            }
        }
        self.note(&format!("drop {}", self.raised.len()));
        self.raised.clear();
        KillTimer(null_mut(), self.fast);
    }

    /// `happened` is the window Windows says just came to the front; it may already have moved on.
    unsafe fn look(&mut self, happened: HWND) {
        let front = GetForegroundWindow();
        let now = if front.is_null() { Kind::Other } else { kind(front) };
        if self.log.is_some() && !front.is_null() {
            let text = format!("{} {}", owner(front), class_of(front));
            if text != self.last {
                self.note(&format!("front: {text}"));
                self.last = text;
            }
        }
        if self.raised.is_empty() {
            if now == Kind::StartMenu || (!happened.is_null() && kind(happened) == Kind::StartMenu) {
                self.raise();
            }
            return;
        }
        let covering = self.raised.iter().any(|&(_, c)| IsWindow(c) != 0 && IsWindowVisible(c) != 0 && IsIconic(c) == 0);
        if covering {
            if front.is_null() || now != Kind::Other {
                return;
            }
            // Only going back into the game (or another full-screen window) sends the bar back.
            // Windows flashes helper windows of its own around the Start menu; those do not count.
            if !self.raised.iter().any(|&(_, c)| c == front) && !fills(front, &screen_of(front)) {
                return;
            }
            // Still pointing at the bar: leave it until the pointer moves away
            let mut p = POINT { x: 0, y: 0 };
            GetCursorPos(&mut p);
            if owner(WindowFromPoint(p)) == "yasb" {
                return;
            }
        }
        self.drop_all();
    }
}

/// Moving another program's window can deliver the next event before this one is done;
/// that one is skipped, and the timer catches up.
unsafe fn look(happened: HWND) {
    STATE.with(|state| {
        if let Ok(mut state) = state.try_borrow_mut() {
            state.look(happened);
        }
    });
}

unsafe extern "system" fn on_foreground(_: HWINEVENTHOOK, _: u32, h: HWND, _: i32, _: i32, _: u32, _: u32) {
    look(h);
}

// ---- process --------------------------------------------------------------

unsafe fn bar_running() -> bool {
    let snapshot = CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
    if snapshot == INVALID_HANDLE_VALUE {
        return true;
    }
    let mut entry: PROCESSENTRY32W = std::mem::zeroed();
    entry.dwSize = std::mem::size_of::<PROCESSENTRY32W>() as u32;
    let mut found = false;
    let mut more = Process32FirstW(snapshot, &mut entry);
    while more != 0 && !found {
        let end = entry.szExeFile.iter().position(|&c| c == 0).unwrap_or(0);
        found = String::from_utf16_lossy(&entry.szExeFile[..end]).eq_ignore_ascii_case("yasb.exe");
        more = Process32NextW(snapshot, &mut entry);
    }
    CloseHandle(snapshot);
    found
}

/// Starts the watcher in the background and returns. The bar asks for this when it loads.
pub unsafe fn start() {
    const DETACHED_PROCESS: u32 = 0x8;
    // The watcher must not keep the bar's pipes open
    for which in [STD_INPUT_HANDLE, STD_OUTPUT_HANDLE, STD_ERROR_HANDLE] {
        SetHandleInformation(GetStdHandle(which), HANDLE_FLAG_INHERIT, 0);
    }
    if let Ok(exe) = std::env::current_exe() {
        let _ = Command::new(exe.with_file_name("yasb-panel.exe"))
            .args(["over-game", "--watch"])
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .creation_flags(DETACHED_PROCESS)
            .spawn();
    }
}

/// Watches until the bar has been gone for half a minute.
pub unsafe fn run(log: Option<PathBuf>) {
    let name = wide("Local\\yasb-over-game");
    let mutex = CreateMutexW(null(), 0, name.as_ptr());
    if mutex.is_null() || GetLastError() == ERROR_ALREADY_EXISTS {
        return;
    }
    STATE.with(|state| state.borrow_mut().log = log);
    SetWinEventHook(EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND, null_mut(), Some(on_foreground), 0, 0, 0);
    SetTimer(null_mut(), 0, 5000, None);
    STATE.with(|state| state.borrow().note("watching"));
    // A watcher that was ended while holding a bar in front would have left it stuck there
    for h in windows() {
        if mark(h) != 0 {
            let_go(h);
        }
    }
    let mut missing = 0;
    let mut msg: MSG = std::mem::zeroed();
    while GetMessageW(&mut msg, null_mut(), 0, 0) > 0 {
        if msg.message != WM_TIMER {
            DispatchMessageW(&msg);
        } else if STATE.with(|s| msg.wParam == s.borrow().fast && !s.borrow().raised.is_empty()) {
            look(null_mut());
        } else {
            missing = if bar_running() { 0 } else { missing + 1 };
            if missing >= 6 {
                break;
            }
        }
    }
    STATE.with(|state| {
        let mut state = state.borrow_mut();
        if !state.raised.is_empty() {
            state.drop_all();
        }
    });
}
