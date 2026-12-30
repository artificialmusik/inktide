//! Keeps the Windows taskbar gone while the flag file exists.
//!
//!   taskbar hide    hide it now and keep it hidden
//!   taskbar show    put it back as it was
//!
//! Windows reserves screen space for a taskbar even when its window is hidden, so
//! auto-hide is switched on underneath to free that space. The window itself stays
//! hidden, so nothing slides up at the screen edge.

use std::path::PathBuf;
use std::ptr::null;
use std::time::Duration;
use windows_sys::Win32::UI::Shell::{SHAppBarMessage, ABM_GETSTATE, ABM_SETSTATE, ABS_ALWAYSONTOP, ABS_AUTOHIDE, APPBARDATA};
use windows_sys::Win32::Graphics::Gdi::{GetMonitorInfoW, MonitorFromWindow, MONITORINFO, MONITOR_DEFAULTTONEAREST};
use windows_sys::Win32::UI::WindowsAndMessaging::{
    FindWindowExW, GetWindowRect, IsWindowVisible, SetWindowPos, ShowWindow, SWP_NOACTIVATE, SWP_NOSIZE, SWP_NOZORDER,
    SW_HIDE, SW_SHOWNA,
};

fn flag() -> PathBuf {
    let base = std::env::var_os("LOCALAPPDATA").unwrap_or_default();
    PathBuf::from(base).join("YASB").join("hide-taskbar")
}

pub fn wanted() -> bool {
    flag().exists()
}

/// Run `visit` on the taskbar of every screen.
unsafe fn each(mut visit: impl FnMut(windows_sys::Win32::Foundation::HWND)) {
    for class in ["Shell_TrayWnd", "Shell_SecondaryTrayWnd"] {
        let name: Vec<u16> = class.encode_utf16().chain([0]).collect();
        let mut window = std::ptr::null_mut();
        loop {
            window = FindWindowExW(std::ptr::null_mut(), window, name.as_ptr(), null());
            if window.is_null() {
                break;
            }
            visit(window);
        }
    }
}

unsafe fn state(message: u32, value: u32) -> u32 {
    let mut data: APPBARDATA = std::mem::zeroed();
    data.cbSize = std::mem::size_of::<APPBARDATA>() as u32;
    data.lParam = value as isize;
    SHAppBarMessage(message, &mut data) as u32
}

unsafe fn apply() {
    if state(ABM_GETSTATE, 0) & ABS_AUTOHIDE == 0 {
        state(ABM_SETSTATE, ABS_AUTOHIDE);
    }
    each(|window| {
        if IsWindowVisible(window) != 0 {
            ShowWindow(window, SW_HIDE);
        }
    });
}

/// Explorer brings the taskbar back on its own at times (a restart, the Start menu),
/// so the background process looks again several times a second.
pub fn watch() {
    let mut pass = 0u32;
    loop {
        if wanted() {
            unsafe {
                if pass % 8 == 0 {
                    apply();
                }
                lower_start_menu();
            }
        }
        pass = pass.wrapping_add(1);
        // Short, so the Start menu is moved before the eye catches it
        std::thread::sleep(Duration::from_millis(30));
    }
}

/// Start and its search still end a taskbar's height above the screen's edge. Their
/// windows can be moved, so bring the bottom of each down to the edge.
unsafe fn lower_start_menu() {
    let class: Vec<u16> = "Windows.UI.Core.CoreWindow".encode_utf16().chain([0]).collect();
    for title in ["Start", "Search"] {
        let title: Vec<u16> = title.encode_utf16().chain([0]).collect();
        let window = FindWindowExW(std::ptr::null_mut(), std::ptr::null_mut(), class.as_ptr(), title.as_ptr());
        if window.is_null() || IsWindowVisible(window) == 0 {
            continue;
        }
        let mut rect = std::mem::zeroed();
        let mut screen: MONITORINFO = std::mem::zeroed();
        screen.cbSize = std::mem::size_of::<MONITORINFO>() as u32;
        if GetWindowRect(window, &mut rect) == 0
            || GetMonitorInfoW(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST), &mut screen) == 0
        {
            continue;
        }
        // Only a gap the size of a taskbar: anything else is not ours to move
        let gap = screen.rcMonitor.bottom - rect.bottom;
        if gap > 0 && gap <= 120 {
            SetWindowPos(window, std::ptr::null_mut(), rect.left, rect.top + gap, 0, 0, SWP_NOSIZE | SWP_NOZORDER | SWP_NOACTIVATE);
        }
    }
}

pub fn hide() -> std::io::Result<()> {
    let path = flag();
    if let Some(folder) = path.parent() {
        std::fs::create_dir_all(folder)?;
    }
    std::fs::write(path, "Delete with: yasb-panel.exe taskbar show\r\n")?;
    unsafe { apply() };
    Ok(())
}

pub fn show() {
    let _ = std::fs::remove_file(flag());
    unsafe {
        // The watcher may be halfway through a pass
        std::thread::sleep(Duration::from_millis(400));
        state(ABM_SETSTATE, ABS_ALWAYSONTOP);
        each(|window| {
            ShowWindow(window, SW_SHOWNA);
        });
    }
}
