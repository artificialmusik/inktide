//! Click panels for the YASB bar. `yasb-panel system` or `yasb-panel ai`
//! toggles a panel; one background process keeps both ready.
#![windows_subsystem = "windows"]

mod cpu;
mod data;
mod layout;
mod audio;
mod overgame;
mod phone;
mod taskbar;
mod top;

use data::{Collector, Snapshot};
use std::os::windows::process::CommandExt;
use std::ptr::{null, null_mut};
use std::sync::atomic::{AtomicBool, AtomicIsize, AtomicU32, Ordering::SeqCst};
use std::sync::Mutex;
use std::time::{Duration, Instant};
use windows_sys::Win32::Foundation::*;
use windows_sys::Win32::Graphics::Dwm::*;
use windows_sys::Win32::Graphics::Gdi::*;
use windows_sys::Win32::Graphics::GdiPlus::*;
use windows_sys::Win32::System::LibraryLoader::GetModuleHandleW;
use windows_sys::Win32::System::Threading::CreateMutexW;
use windows_sys::Win32::UI::HiDpi::*;
use windows_sys::Win32::UI::Input::KeyboardAndMouse::VK_ESCAPE;
use windows_sys::Win32::UI::Shell::ShellExecuteW;
use windows_sys::Win32::UI::WindowsAndMessaging::*;

const CLASS: &str = "YasbPanel";
const TITLES: [&str; 4] = ["System", "AI usage", "Layouts", "CPU Usage"];
const CPU_VIEW: usize = 3;
/// The CPU drop-down stays open when you click elsewhere.
static PINNED: AtomicBool = AtomicBool::new(false);
/// The layout menu's place in `TITLES` and `WINDOWS`.
const MENU_VIEW: usize = 2;
const WM_TOGGLE: u32 = WM_APP;
const WM_DATA: u32 = WM_APP + 1;
const WIDTH: f32 = 340.0;

static SNAPSHOT: Mutex<Option<Snapshot>> = Mutex::new(None);
static WINDOWS: [AtomicIsize; 4] = [const { AtomicIsize::new(0) }; 4];
/// What the open menu is for: (workspace, its layout, tiling on).
static MENU: Mutex<Option<(String, String, bool)>> = Mutex::new(None);
static VISIBLE: AtomicU32 = AtomicU32::new(0);
static JUST_SHOWN: AtomicBool = AtomicBool::new(false);

fn wide(s: &str) -> Vec<u16> {
    s.encode_utf16().chain(Some(0)).collect()
}

// ---- layout ---------------------------------------------------------------

#[derive(Clone, Copy, PartialEq)]
enum Align {
    Left,
    Right,
    Center,
}

enum Item {
    Rect { x: f32, y: f32, w: f32, h: f32, r: f32, color: u32 },
    Text { x: f32, y: f32, w: f32, text: String, size: f32, bold: bool, color: u32, align: Align },
    /// A line with a soft fill under it; values run from 0 (bottom) to 1.
    Graph { x: f32, y: f32, w: f32, h: f32, values: Vec<f32>, color: u32 },
}

const BG: u32 = 0xFF0A0A0B;
const CARD: u32 = 0xFF161618;
const TRACK: u32 = 0xFF2A2A2E;
const INK: u32 = 0xFFECECEE;
const MUTED: u32 = 0xFF8E8E96;
const BLUE: u32 = 0xFFFF5C05;
const AMBER: u32 = 0xFFFFBD0D;
const RED: u32 = 0xFFFF2A1F;
const GREEN: u32 = 0xFF6CCB5F;

struct Page {
    items: Vec<Item>,
    y: f32,
}

impl Page {
    fn rect(&mut self, x: f32, y: f32, w: f32, h: f32, r: f32, color: u32) {
        self.items.push(Item::Rect { x, y, w, h, r, color });
    }
    #[allow(clippy::too_many_arguments)]
    fn text(&mut self, x: f32, y: f32, w: f32, text: impl Into<String>, size: f32, bold: bool, color: u32, align: Align) {
        self.items.push(Item::Text { x, y, w, text: text.into(), size, bold, color, align });
    }
    fn bar(&mut self, x: f32, y: f32, w: f32, percent: f64) {
        let p = percent.clamp(0.0, 100.0) as f32;
        let color = if p >= 90.0 { RED } else if p >= 70.0 { AMBER } else { BLUE };
        self.rect(x, y, w, 7.0, 3.5, TRACK);
        if p > 0.0 {
            self.rect(x, y, (w * p / 100.0).max(7.0), 7.0, 3.5, color);
        }
    }
    fn card(&mut self, fill: impl FnOnce(&mut Page)) {
        let top = self.y;
        let at = self.items.len();
        self.y += 10.0;
        fill(self);
        self.y += 8.0;
        let back = Item::Rect { x: 10.0, y: top, w: 320.0, h: self.y - top, r: 9.0, color: CARD };
        self.items.insert(at, back);
        self.y += 8.0;
    }
}

fn speed(bytes: f64) -> String {
    if bytes >= 1048576.0 {
        format!("{:.1} MB/s", bytes / 1048576.0)
    } else {
        format!("{:.0} KB/s", bytes / 1024.0)
    }
}

fn gb(bytes: u64) -> f64 {
    bytes as f64 / 1073741824.0
}

/// A small heading that names a section.
fn section(p: &mut Page, title: &str) {
    p.text(24.0, p.y - 2.0, 292.0, title, 11.0, true, MUTED, Align::Left);
    p.y += 20.0;
}

/// Name on the left, reading on the right: the one row style used everywhere.
fn row(p: &mut Page, name: &str, value: &str) {
    p.text(24.0, p.y, 292.0, name, 13.0, false, MUTED, Align::Left);
    p.text(24.0, p.y, 292.0, value, 13.0, true, INK, Align::Right);
    p.y += 20.0;
}

/// Half-width block for a processor: temperature and load large, side by side.
/// `limits` are the amber and red temperatures, the same as the warnings.
fn tile(p: &mut Page, x: f32, title: &str, temp: Option<f64>, limits: (f64, f64), percent: Option<f64>, watts: &str) {
    p.rect(x, p.y, 156.0, 108.0, 9.0, CARD);
    p.text(x + 14.0, p.y + 10.0, 128.0, title, 11.0, true, MUTED, Align::Left);
    p.text(x + 14.0, p.y + 10.0, 128.0, watts, 11.0, false, MUTED, Align::Right);
    let color = match temp {
        Some(t) if t >= limits.1 => RED,
        Some(t) if t >= limits.0 => AMBER,
        _ => INK,
    };
    let degrees = temp.map_or("--".to_string(), |t| format!("{t:.0}\u{00B0}"));
    let load = percent.map_or("--".to_string(), |v| format!("{v:.0}%"));
    p.text(x + 12.0, p.y + 28.0, 70.0, degrees, 28.0, true, color, Align::Left);
    p.text(x + 72.0, p.y + 28.0, 72.0, load, 28.0, true, INK, Align::Right);
    p.text(x + 14.0, p.y + 66.0, 70.0, "temp", 11.0, false, MUTED, Align::Left);
    p.text(x + 72.0, p.y + 66.0, 70.0, "load", 11.0, false, MUTED, Align::Right);
    p.bar(x + 14.0, p.y + 87.0, 128.0, percent.unwrap_or(0.0));
}

fn system_page(p: &mut Page, s: &Snapshot) {
    let (status, color) = match s.alerts.iter().map(|a| a.0).max() {
        None => ("All good".to_string(), GREEN),
        Some(level) => {
            let n = s.alerts.len();
            let word = if n == 1 { "warning" } else { "warnings" };
            (format!("{n} {word}"), if level >= 2 { RED } else { AMBER })
        }
    };
    p.text(120.0, 17.0, 166.0, status, 12.0, true, color, Align::Right);

    if !s.alerts.is_empty() {
        p.card(|p| {
            for (level, text) in &s.alerts {
                let color = if *level >= 2 { RED } else { AMBER };
                p.text(24.0, p.y, 292.0, text.clone(), 13.0, true, color, Align::Left);
                p.y += 20.0;
            }
        });
    }

    let cpu_temp = s.sensors.as_ref().and_then(|l| l.cpu_c);
    let cpu_watts = s.sensors.as_ref().and_then(|l| l.cpu_power.clone()).unwrap_or_default();
    let gpu_watts = s.gpu.as_ref().map_or(String::new(), |g| format!("{:.0} W", g.watts));
    let gpu = s.gpu.as_ref();
    tile(p, 10.0, "CPU", cpu_temp, (85.0, 92.0), Some(s.cpu), &cpu_watts);
    tile(p, 174.0, "GPU", gpu.map(|g| g.temp), (83.0, 90.0), gpu.map(|g| g.usage), &gpu_watts);
    p.y += 116.0;

    p.card(|p| {
        section(p, "MEMORY");
        let text = format!("{:.1} / {:.1} GB", gb(s.ram_used), gb(s.ram_total));
        row(p, "System", &text);
        p.bar(24.0, p.y + 1.0, 292.0, 100.0 * s.ram_used as f64 / s.ram_total.max(1) as f64);
        p.y += 14.0;
        if let Some(g) = &s.gpu {
            let text = format!("{:.1} / {:.1} GB", g.used_mb / 1024.0, g.total_mb / 1024.0);
            row(p, "Video", &text);
            p.bar(24.0, p.y + 1.0, 292.0, 100.0 * g.used_mb / g.total_mb.max(1.0));
            p.y += 16.0;
        }
        p.rect(24.0, p.y + 2.0, 292.0, 1.0, 0.5, TRACK);
        p.y += 8.0;
        for (name, bytes) in &s.top {
            row(p, name, &format!("{:.1} GB", gb(*bytes)));
        }
    });

    p.card(|p| {
        section(p, "COOLING");
        match &s.sensors {
            Some(l) => {
                for (name, value) in &l.cooling {
                    row(p, name, value);
                }
                if !l.board.is_empty() {
                    row(p, "Board", &l.board);
                }
            }
            None => row(p, s.sensors_note, ""),
        }
    });

    p.card(|p| {
        section(p, "STORAGE  \u{00B7}  FREE");
        for pair in s.disks.chunks(2) {
            for (i, (name, free, total)) in pair.iter().enumerate() {
                let x = 24.0 + i as f32 * 154.0;
                p.text(x, p.y, 138.0, name.clone(), 13.0, false, MUTED, Align::Left);
                p.text(x, p.y, 138.0, format!("{:.0} GB", gb(*free)), 13.0, true, INK, Align::Right);
                p.bar(x, p.y + 21.0, 138.0, 100.0 * (1.0 - *free as f64 / *total as f64));
            }
            p.y += 36.0;
        }
    });

    p.card(|p| {
        section(p, "NETWORK");
        p.text(24.0, p.y, 138.0, "\u{2193} Down", 13.0, false, MUTED, Align::Left);
        p.text(24.0, p.y, 138.0, speed(s.down), 13.0, true, INK, Align::Right);
        p.text(178.0, p.y, 138.0, "\u{2191} Up", 13.0, false, MUTED, Align::Left);
        p.text(178.0, p.y, 138.0, speed(s.up), 13.0, true, INK, Align::Right);
        p.y += 20.0;
    });
}

/// One card per service, each with its two limits.
fn ai_page(p: &mut Page, s: &Snapshot) {
    for (title, limits) in ["CLAUDE", "CHATGPT (CODEX)"].iter().zip(s.limits.chunks(2)) {
        p.card(|p| {
            section(p, title);
            for l in limits {
                let value = l.percent.map_or("no data".to_string(), |v| format!("{v:.0}% used"));
                let name = if l.name.ends_with("week") { "Week" } else { "5 hours" };
                row(p, name, &value);
                p.bar(24.0, p.y + 1.0, 292.0, l.percent.unwrap_or(0.0));
                p.y += 12.0;
                p.text(24.0, p.y, 292.0, l.note.clone(), 11.0, false, MUTED, Align::Left);
                p.y += 20.0;
            }
        });
    }
}

/// Where menu entry `i` sits: two columns of five.
fn menu_cell(i: usize) -> (f32, f32) {
    (10.0 + (i % 2) as f32 * 164.0, 50.0 + (i / 2) as f32 * 52.0)
}

fn menu_hit(x: f32, y: f32) -> Option<usize> {
    (0..layout::ALL.len()).find(|&i| {
        let (cx, cy) = menu_cell(i);
        x >= cx && x < cx + 156.0 && y >= cy && y < cy + 44.0
    })
}

/// A small picture of an arrangement, as rectangles in a 36 x 26 box.
fn picture(name: &str) -> &'static [(f32, f32, f32, f32)] {
    match name {
        "dwindle" => &[(0.0, 0.0, 17.0, 26.0), (19.0, 0.0, 17.0, 12.0), (19.0, 14.0, 8.0, 12.0), (29.0, 14.0, 7.0, 12.0)],
        "master" => &[(0.0, 0.0, 22.0, 26.0), (24.0, 0.0, 12.0, 7.0), (24.0, 9.5, 12.0, 7.0), (24.0, 19.0, 12.0, 7.0)],
        "columns" => &[(0.0, 0.0, 10.5, 26.0), (12.75, 0.0, 10.5, 26.0), (25.5, 0.0, 10.5, 26.0)],
        "rows" => &[(0.0, 0.0, 36.0, 7.0), (0.0, 9.5, 36.0, 7.0), (0.0, 19.0, 36.0, 7.0)],
        "grid" => &[(0.0, 0.0, 17.0, 12.0), (19.0, 0.0, 17.0, 12.0), (0.0, 14.0, 17.0, 12.0), (19.0, 14.0, 17.0, 12.0)],
        "monocle" => &[(0.0, 0.0, 36.0, 26.0)],
        "scrolling" => &[(0.0, 4.0, 5.0, 18.0), (7.0, 0.0, 22.0, 26.0), (31.0, 4.0, 5.0, 18.0)],
        "scrolling_vertical" => &[(4.0, 0.0, 28.0, 4.0), (0.0, 6.0, 36.0, 14.0), (4.0, 22.0, 28.0, 4.0)],
        "mosaic" => &[(0.0, 0.0, 21.0, 15.0), (23.0, 0.0, 13.0, 9.0), (23.0, 11.0, 13.0, 15.0), (0.0, 17.0, 21.0, 9.0)],
        _ => &[(0.0, 0.0, 22.0, 17.0), (13.0, 8.0, 23.0, 18.0)],
    }
}

fn layouts_page(p: &mut Page) {
    let menu = MENU.lock().unwrap().clone();
    let current = menu.as_ref().map_or("", |m| m.1.as_str());
    for (i, name) in layout::ALL.iter().enumerate() {
        let (x, y) = menu_cell(i);
        let chosen = *name == current;
        p.rect(x, y, 156.0, 44.0, 8.0, if chosen { TRACK } else { CARD });
        for (n, (rx, ry, rw, rh)) in picture(name).iter().enumerate() {
            // The two floating windows overlap, so the front one is lighter.
            let front = *name == "floating" && n == 1;
            let color = if chosen { BLUE } else if front { INK } else { MUTED };
            p.rect(x + 10.0 + rx, y + 9.0 + ry, *rw, *rh, 2.0, color);
        }
        let label = if *name == "scrolling_vertical" { "scroll vert." } else { name };
        p.text(x + 55.0, y + 13.0, 98.0, label, 13.0, chosen, if chosen { INK } else { MUTED }, Align::Left);
    }
    p.y = menu_cell(layout::ALL.len()).1;
    let note = match menu {
        None => Some("Astur isn't answering."),
        Some((_, _, false)) => Some("Tiling is off. Press Win+T to turn it on."),
        _ => None,
    };
    if let Some(note) = note {
        p.text(18.0, p.y, 300.0, note, 12.0, false, AMBER, Align::Left);
        p.y += 24.0;
    }
}

/// One reading in the two-column grid: small name, large value.
fn stat(p: &mut Page, x: f32, name: &str, value: String, color: u32, align: Align) {
    p.text(x, p.y, 150.0, name, 11.0, false, MUTED, align);
    p.text(x, p.y + 15.0, 150.0, value, 15.0, true, color, align);
}

fn graph(p: &mut Page, title: &str, values: Vec<f32>, color: u32) {
    p.text(18.0, p.y, 300.0, title, 11.0, true, MUTED, Align::Left);
    p.items.push(Item::Graph { x: 18.0, y: p.y + 20.0, w: 304.0, h: 52.0, values, color });
    p.y += 82.0;
}

fn cpu_page(p: &mut Page) {
    let c = cpu::current();
    p.text(232.0, 16.0, 56.0, if PINNED.load(SeqCst) { "Pinned" } else { "Pin" }, 12.0, false, if PINNED.load(SeqCst) { BLUE } else { MUTED }, Align::Right);
    graph(p, "Utilization", c.load_history.iter().map(|v| v / 100.0).collect(), BLUE);
    // 30 to 100 degrees covers idle to throttling.
    graph(p, "Temperature", c.temp_history.iter().map(|v| (v - 30.0) / 70.0).collect(), AMBER);
    let heat = match c.temp {
        Some(t) if t >= 92.0 => RED,
        Some(t) if t >= 85.0 => AMBER,
        _ => INK,
    };
    let none = || "--".to_string();
    stat(p, 18.0, "Usage", format!("{:.0}%", c.load), INK, Align::Left);
    stat(p, 172.0, "Frequency", c.mhz.map_or_else(none, |v| format!("{v:.0} MHz")), INK, Align::Right);
    p.y += 44.0;
    stat(p, 18.0, "Temperature", c.temp.map_or_else(none, |t| format!("{t:.0}\u{00B0}C")), heat, Align::Left);
    stat(p, 172.0, "Power draw", c.watts.clone().unwrap_or_else(none), INK, Align::Right);
    p.y += 44.0;
    stat(p, 18.0, "Cores (P / L)", format!("{} / {}", c.cores.0, c.cores.1), INK, Align::Left);
    p.y += 46.0;
}

fn on_pin(view: usize, x: f32, y: f32) -> bool {
    view == CPU_VIEW && (236.0..292.0).contains(&x) && y <= 44.0
}

/// Returns the drawing list, the panel height, and the Task Manager button's top.
fn layout(view: usize, s: &Snapshot) -> (Vec<Item>, f32, Option<f32>) {
    let mut p = Page { items: Vec::new(), y: 50.0 };
    p.text(18.0, 13.0, 200.0, TITLES[view], 18.0, true, INK, Align::Left);
    p.text(298.0, 13.0, 28.0, "\u{2715}", 15.0, false, MUTED, Align::Center);

    let mut button = None;
    if view == 0 {
        system_page(&mut p, s);
        button = Some(p.y);
        p.rect(10.0, p.y, 320.0, 34.0, 8.0, CARD);
        p.text(10.0, p.y + 8.0, 320.0, "Open Task Manager", 13.0, false, INK, Align::Center);
        p.y += 42.0;
    } else if view == CPU_VIEW {
        cpu_page(&mut p);
    } else if view == MENU_VIEW {
        layouts_page(&mut p);
    } else {
        ai_page(&mut p, s);
    }
    (p.items, p.y + 2.0, button)
}

// ---- drawing --------------------------------------------------------------

unsafe fn draw(g: *mut GpGraphics, items: &[Item]) {
    let family_name = wide("Segoe UI");
    let mut family = null_mut();
    GdipCreateFontFamilyFromName(family_name.as_ptr(), null_mut(), &mut family);
    for item in items {
        match item {
            Item::Rect { x, y, w, h, r, color } => {
                let (mut brush, mut path) = (null_mut(), null_mut());
                GdipCreateSolidFill(*color, &mut brush);
                GdipCreatePath(FillModeAlternate, &mut path);
                let d = r * 2.0;
                GdipAddPathArc(path, *x, *y, d, d, 180.0, 90.0);
                GdipAddPathArc(path, x + w - d, *y, d, d, 270.0, 90.0);
                GdipAddPathArc(path, x + w - d, y + h - d, d, d, 0.0, 90.0);
                GdipAddPathArc(path, *x, y + h - d, d, d, 90.0, 90.0);
                GdipClosePathFigure(path);
                GdipFillPath(g, brush as *mut GpBrush, path);
                GdipDeletePath(path);
                GdipDeleteBrush(brush as *mut GpBrush);
            }
            Item::Graph { x, y, w, h, values, color } => {
                if values.len() < 2 {
                    continue;
                }
                let step = w / 59.0;
                // Newest reading at the right edge, older ones to its left.
                let left = x + w - step * (values.len() - 1) as f32;
                let mut line: Vec<PointF> = values
                    .iter()
                    .enumerate()
                    .map(|(i, v)| PointF { X: left + step * i as f32, Y: y + h - v.clamp(0.02, 1.0) * h })
                    .collect();
                let (mut pen, mut brush) = (null_mut(), null_mut());
                GdipCreatePen1(*color, 1.6, UnitWorld, &mut pen);
                GdipDrawLines(g, pen, line.as_ptr(), line.len() as i32);
                line.push(PointF { X: x + w, Y: y + h });
                line.push(PointF { X: left, Y: y + h });
                GdipCreateSolidFill((*color & 0x00FF_FFFF) | 0x2E00_0000, &mut brush);
                GdipFillPolygon(g, brush as *mut GpBrush, line.as_ptr(), line.len() as i32, FillModeAlternate);
                GdipDeleteBrush(brush as *mut GpBrush);
                GdipDeletePen(pen);
            }
            Item::Text { x, y, w, text, size, bold, color, align } => {
                let (mut brush, mut font, mut format) = (null_mut(), null_mut(), null_mut());
                GdipCreateSolidFill(*color, &mut brush);
                let style = if *bold { FontStyleBold } else { FontStyleRegular };
                GdipCreateFont(family, *size, style, UnitPixel, &mut font);
                GdipCreateStringFormat(StringFormatFlagsNoWrap, 0, &mut format);
                GdipSetStringFormatTrimming(format, StringTrimmingEllipsisCharacter);
                let a = match align {
                    Align::Left => StringAlignmentNear,
                    Align::Right => StringAlignmentFar,
                    Align::Center => StringAlignmentCenter,
                };
                GdipSetStringFormatAlign(format, a);
                let rect = RectF { X: *x, Y: *y, Width: *w, Height: size * 1.7 };
                let text = wide(text);
                GdipDrawString(g, text.as_ptr(), -1, font, &rect, format, brush as *mut GpBrush);
                GdipDeleteStringFormat(format);
                GdipDeleteFont(font);
                GdipDeleteBrush(brush as *mut GpBrush);
            }
        }
    }
    GdipDeleteFontFamily(family);
}

fn current() -> Snapshot {
    SNAPSHOT.lock().unwrap().clone().unwrap_or_default()
}

unsafe fn paint(hwnd: HWND, view: usize) {
    let mut ps: PAINTSTRUCT = std::mem::zeroed();
    let dc = BeginPaint(hwnd, &mut ps);
    let mut rc: RECT = std::mem::zeroed();
    GetClientRect(hwnd, &mut rc);
    let mem = CreateCompatibleDC(dc);
    let bitmap = CreateCompatibleBitmap(dc, rc.right, rc.bottom);
    let old = SelectObject(mem, bitmap);
    let mut g = null_mut();
    GdipCreateFromHDC(mem, &mut g);
    GdipSetSmoothingMode(g, SmoothingModeAntiAlias);
    GdipSetTextRenderingHint(g, TextRenderingHintAntiAliasGridFit);
    GdipGraphicsClear(g, BG);
    let scale = rc.right as f32 / WIDTH;
    GdipScaleWorldTransform(g, scale, scale, MatrixOrderPrepend);
    let (items, _, _) = layout(view, &current());
    draw(g, &items);
    GdipDeleteGraphics(g);
    BitBlt(dc, 0, 0, rc.right, rc.bottom, mem, 0, 0, SRCCOPY);
    SelectObject(mem, old);
    DeleteObject(bitmap);
    DeleteDC(mem);
    EndPaint(hwnd, &ps);
}

// ---- window ---------------------------------------------------------------

/// Sizes the window for the screen under `at` and centres it below that point.
unsafe fn place(hwnd: HWND, view: usize, at: POINT) {
    let monitor = MonitorFromPoint(at, MONITOR_DEFAULTTONEAREST);
    let mut info: MONITORINFO = std::mem::zeroed();
    info.cbSize = std::mem::size_of::<MONITORINFO>() as u32;
    GetMonitorInfoW(monitor, &mut info);
    let (mut dx, mut dy) = (96u32, 96u32);
    GetDpiForMonitor(monitor, MDT_EFFECTIVE_DPI, &mut dx, &mut dy);
    let area = info.rcWork;
    let (_, height, _) = layout(view, &current());
    // Shrink to fit if the screen is shorter than the panel.
    let scale = (dx as f32 / 96.0).min((area.bottom - area.top - 16) as f32 / height);
    let (w, h) = ((WIDTH * scale).round() as i32, (height * scale).round() as i32);
    let x = (at.x - w / 2).min(area.right - w - 8).max(area.left + 8);
    SetWindowPos(hwnd, HWND_TOPMOST, x, area.top + 6, w, h, SWP_NOACTIVATE);
}

unsafe fn hide(hwnd: HWND, view: usize) {
    ShowWindow(hwnd, SW_HIDE);
    VISIBLE.fetch_and(!(1 << view), SeqCst);
}

/// Where a mouse message landed, in the layout's units.
unsafe fn logical(hwnd: HWND, x: i32, y: i32) -> (f32, f32) {
    let mut rc: RECT = std::mem::zeroed();
    GetClientRect(hwnd, &mut rc);
    let scale = rc.right.max(1) as f32 / WIDTH;
    (x as f32 / scale, y as f32 / scale)
}

fn on_close(x: f32, y: f32) -> bool {
    x >= 294.0 && y <= 44.0
}

fn on_button(view: usize, y: f32) -> bool {
    layout(view, &current()).2.is_some_and(|top| y >= top && y <= top + 34.0)
}

fn point(l: LPARAM) -> (i32, i32) {
    ((l & 0xFFFF) as i16 as i32, ((l >> 16) & 0xFFFF) as i16 as i32)
}

unsafe extern "system" fn wndproc(hwnd: HWND, msg: u32, wparam: WPARAM, lparam: LPARAM) -> LRESULT {
    let view = GetWindowLongPtrW(hwnd, GWLP_USERDATA) as usize;
    match msg {
        WM_TOGGLE => {
            if IsWindowVisible(hwnd) != 0 {
                hide(hwnd, view);
            } else {
                let (x, y) = point(lparam);
                if view == MENU_VIEW {
                    *MENU.lock().unwrap() = layout::state(wparam != 0);
                }
                place(hwnd, view, POINT { x, y });
                VISIBLE.fetch_or(1 << view, SeqCst);
                JUST_SHOWN.store(true, SeqCst);
                ShowWindow(hwnd, SW_SHOW);
                SetForegroundWindow(hwnd);
                UpdateWindow(hwnd);
            }
            0
        }
        WM_DATA => {
            if IsWindowVisible(hwnd) != 0 {
                // Rows can appear or vanish, so keep the height in step.
                let mut rc: RECT = std::mem::zeroed();
                GetWindowRect(hwnd, &mut rc);
                let (_, height, _) = layout(view, &current());
                let h = (height * (rc.right - rc.left) as f32 / WIDTH).round() as i32;
                if h != rc.bottom - rc.top {
                    SetWindowPos(hwnd, null_mut(), 0, 0, rc.right - rc.left, h, SWP_NOMOVE | SWP_NOZORDER | SWP_NOACTIVATE);
                }
                InvalidateRect(hwnd, null(), 0);
            }
            0
        }
        WM_PAINT => {
            paint(hwnd, view);
            0
        }
        WM_ERASEBKGND => 1,
        WM_DPICHANGED => 0,
        WM_NCHITTEST => {
            // Drag from anywhere except the close and Task Manager buttons.
            let (x, y) = point(lparam);
            let mut p = POINT { x, y };
            ScreenToClient(hwnd, &mut p);
            let (lx, ly) = logical(hwnd, p.x, p.y);
            if on_close(lx, ly) || on_pin(view, lx, ly) || on_button(view, ly) || (view == MENU_VIEW && menu_hit(lx, ly).is_some()) {
                HTCLIENT as LRESULT
            } else {
                HTCAPTION as LRESULT
            }
        }
        WM_NCLBUTTONDBLCLK => 0,
        // A menu goes away when you click somewhere else.
        WM_ACTIVATE
            if (view == MENU_VIEW || (view == CPU_VIEW && !PINNED.load(SeqCst))) && (wparam & 0xFFFF) as u32 == WA_INACTIVE =>
        {
            hide(hwnd, view);
            0
        }
        WM_LBUTTONUP => {
            let (x, y) = point(lparam);
            let (lx, ly) = logical(hwnd, x, y);
            if on_close(lx, ly) {
                PINNED.store(false, SeqCst);
                hide(hwnd, view);
            } else if on_pin(view, lx, ly) {
                PINNED.fetch_xor(true, SeqCst);
                InvalidateRect(hwnd, null(), 0);
            } else if let Some(i) = menu_hit(lx, ly).filter(|_| view == MENU_VIEW) {
                if let Some((workspace, _, _)) = MENU.lock().unwrap().clone() {
                    layout::set(&workspace, layout::ALL[i]);
                }
                hide(hwnd, view);
            } else if on_button(view, ly) {
                let (verb, file) = (wide("open"), wide("taskmgr.exe"));
                ShellExecuteW(null_mut(), verb.as_ptr(), file.as_ptr(), null(), null(), SW_SHOWNORMAL);
            }
            0
        }
        WM_KEYDOWN if wparam == VK_ESCAPE as usize => {
            hide(hwnd, view);
            0
        }
        WM_CLOSE => {
            hide(hwnd, view);
            0
        }
        _ => DefWindowProcW(hwnd, msg, wparam, lparam),
    }
}

// ---- process --------------------------------------------------------------

fn collect_loop() {
    let mut collector = Collector::new();
    let mut last: Option<Instant> = None;
    loop {
        let shown = JUST_SHOWN.swap(false, SeqCst);
        let due = VISIBLE.load(SeqCst) & 0b11 != 0 && last.map_or(true, |t| t.elapsed() >= Duration::from_millis(1500));
        if last.is_none() || shown || due {
            if shown {
                collector.reset_slow();
            }
            collector.collect();
            last = Some(Instant::now());
            *SNAPSHOT.lock().unwrap() = Some(collector.snap.clone());
            for w in &WINDOWS {
                let hwnd = w.load(SeqCst) as HWND;
                unsafe { PostMessageW(hwnd, WM_DATA, 0, 0) };
            }
        }
        std::thread::sleep(Duration::from_millis(50));
    }
}

unsafe fn daemon() {
    let name = wide("YasbPanelDaemon");
    let mutex = CreateMutexW(null(), 0, name.as_ptr());
    if mutex.is_null() || GetLastError() == ERROR_ALREADY_EXISTS {
        return;
    }
    let mut token = 0usize;
    let input = GdiplusStartupInput {
        GdiplusVersion: 1,
        DebugEventCallback: 0,
        SuppressBackgroundThread: 0,
        SuppressExternalCodecs: 0,
    };
    GdiplusStartup(&mut token, &input, null_mut());

    let class = wide(CLASS);
    let instance = GetModuleHandleW(null());
    let mut wc: WNDCLASSW = std::mem::zeroed();
    wc.style = CS_DROPSHADOW;
    wc.lpfnWndProc = Some(wndproc);
    wc.hInstance = instance;
    wc.hCursor = LoadCursorW(null_mut(), IDC_ARROW);
    wc.lpszClassName = class.as_ptr();
    RegisterClassW(&wc);

    // Collect once before the windows exist to be found, so the first open has data.
    std::thread::spawn(collect_loop);
    std::thread::spawn(taskbar::watch);
    std::thread::spawn(|| {
        cpu::watch(|| {
            let hwnd = WINDOWS[CPU_VIEW].load(SeqCst) as HWND;
            if !hwnd.is_null() {
                unsafe { PostMessageW(hwnd, WM_DATA, 0, 0) };
            }
        })
    });
    while SNAPSHOT.lock().unwrap().is_none() {
        std::thread::sleep(Duration::from_millis(20));
    }

    for (view, title) in TITLES.iter().enumerate() {
        let title = wide(title);
        let hwnd = CreateWindowExW(
            WS_EX_TOOLWINDOW | WS_EX_TOPMOST,
            class.as_ptr(),
            title.as_ptr(),
            WS_POPUP,
            0,
            0,
            WIDTH as i32,
            200,
            null_mut(),
            null_mut(),
            instance,
            null(),
        );
        SetWindowLongPtrW(hwnd, GWLP_USERDATA, view as isize);
        let corner = DWMWCP_ROUND;
        DwmSetWindowAttribute(hwnd, DWMWA_WINDOW_CORNER_PREFERENCE as u32, &corner as *const _ as *const _, 4);
        // Neutral edge (DWMWA_BORDER_COLOR, written as 0x00BBGGRR), to match the bar.
        let edge: u32 = 0x002E_2C2C;
        DwmSetWindowAttribute(hwnd, 34, &edge as *const _ as *const _, 4);
        WINDOWS[view].store(hwnd as isize, SeqCst);
    }

    let mut msg: MSG = std::mem::zeroed();
    while GetMessageW(&mut msg, null_mut(), 0, 0) > 0 {
        TranslateMessage(&msg);
        DispatchMessageW(&msg);
    }
}

fn spawn_daemon() {
    const DETACHED_PROCESS: u32 = 0x8;
    if let std::result::Result::Ok(mut exe) = std::env::current_exe() {
        // The checks run from a copy under another name; the background process is this one
        let main = exe.with_file_name("yasb-panel.exe");
        if main.exists() {
            exe = main;
        }
        let _ = std::process::Command::new(exe).arg("--daemon").creation_flags(DETACHED_PROCESS).spawn();
    }
}

unsafe fn find(view: usize) -> HWND {
    let (class, title) = (wide(CLASS), wide(TITLES[view]));
    FindWindowW(class.as_ptr(), title.as_ptr())
}

unsafe fn toggle(view: usize, side: bool) {
    let mut at = POINT { x: 0, y: 0 };
    GetCursorPos(&mut at);
    let mut hwnd = find(view);
    if hwnd.is_null() {
        spawn_daemon();
        let started = Instant::now();
        while hwnd.is_null() && started.elapsed() < Duration::from_secs(5) {
            std::thread::sleep(Duration::from_millis(20));
            hwnd = find(view);
        }
        std::thread::sleep(Duration::from_millis(50));
    }
    if hwnd.is_null() {
        return;
    }
    let mut pid = 0;
    GetWindowThreadProcessId(hwnd, &mut pid);
    AllowSetForegroundWindow(pid);
    let packed = ((at.y as u16 as u32) << 16) | at.x as u16 as u32;
    PostMessageW(hwnd, WM_TOGGLE, side as WPARAM, packed as LPARAM);
}

fn main() {
    unsafe {
        SetProcessDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
        match std::env::args().nth(1).as_deref() {
            Some("system") => toggle(0, false),
            Some("ai") => toggle(1, false),
            Some("layout-menu") => toggle(MENU_VIEW, std::env::args().nth(2).as_deref() == Some("side")),
            // Warnings for the bar icon, printed to the script that asked.
            Some("status") => println!("{}", data::status()),
            // The bar asks for this every few seconds, which also keeps the taskbar's keeper running.
            Some("overview") => {
                if taskbar::wanted() && find(0).is_null() {
                    spawn_daemon();
                }
                println!("{}", data::overview());
            }
            Some("taskbar") => match std::env::args().nth(2).as_deref() {
                Some("hide") => {
                    let _ = taskbar::hide();
                    if find(0).is_null() {
                        spawn_daemon();
                    }
                }
                Some("show") => taskbar::show(),
                _ => {}
            },
            Some("phone") => println!("{}", phone::json()),
            Some("top") => println!("{}", top::json()),
            // The bar starts changes without listening for the answer, so a closed pipe is not an error.
            Some("audio") => {
                let answer = audio::command(&std::env::args().skip(2).collect::<Vec<_>>());
                let _ = std::io::Write::write_all(&mut std::io::stdout(), answer.as_bytes());
            }
            // The CPU item on the bar, and its drop-down.
            Some("cpu") => toggle(CPU_VIEW, false),
            Some("cpu-sensors") => println!("{}", cpu::sensors_json()),
            // Whether a full-screen game, app or presentation is in front, so the edge panel stays out of its way.
            Some("fullscreen") => {
                let mut state = 0;
                let ok = unsafe { windows_sys::Win32::UI::Shell::SHQueryUserNotificationState(&mut state) } == 0;
                println!("{{\"fullscreen\":{}}}", ok && matches!(state, 2..=4));
            }
            Some("cpu-bar") => {
                if cpu::stale() && find(0).is_null() {
                    spawn_daemon();
                }
                println!("{}", cpu::bar_text());
            }
            // A pick from the bar's layout drop-down.
            Some("layout-set") => {
                let side = std::env::args().nth(2).as_deref() == Some("side");
                if let (Some((workspace, _, _)), Some(name)) = (layout::state(side), std::env::args().nth(3)) {
                    layout::set(&workspace, &name);
                }
            }
            // Tiling layout for the bar: show it, or step it on a click.
            Some(command @ ("layout" | "layout-next" | "layout-previous")) => {
                let side = std::env::args().nth(2).as_deref() == Some("side");
                match command {
                    "layout" => println!("{}", layout::text(side)),
                    "layout-next" => layout::step(side, "next"),
                    _ => layout::step(side, "previous"),
                }
            }
            // Lifts the bar over a full-screen game while the Start menu is open.
            Some("over-game") => match std::env::args().nth(2).as_deref() {
                Some("--watch") => overgame::run(std::env::args_os().nth(3).map(Into::into)),
                _ => overgame::start(),
            },
            // Start in the background only.
            Some("--daemon") => daemon(),
            Some("--start") => {
                if find(0).is_null() {
                    spawn_daemon();
                }
            }
            _ => {}
        }
    }
}
