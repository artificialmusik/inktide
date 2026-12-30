//! Live CPU readings for the bar item and its drop-down: load from Windows,
//! temperature, clock and power from Nexus, with a short history for the graphs.
use std::path::PathBuf;
use std::sync::Mutex;
use std::time::{Duration, SystemTime};

use sysinfo::System;

const HISTORY: usize = 60;
const EVERY: Duration = Duration::from_secs(2);

#[derive(Clone, Default)]
pub struct Cpu {
    pub load: f64,
    pub temp: Option<f64>,
    pub mhz: Option<f64>,
    pub watts: Option<String>,
    pub cores: (usize, usize), // physical, logical
    pub load_history: Vec<f32>,
    pub temp_history: Vec<f32>,
}

static NOW: Mutex<Option<Cpu>> = Mutex::new(None);

pub fn current() -> Cpu {
    NOW.lock().unwrap().clone().unwrap_or_default()
}

fn cache_path() -> Option<PathBuf> {
    Some(PathBuf::from(std::env::var_os("LOCALAPPDATA")?).join("YASB").join("cpu-now.json"))
}

fn keep(history: &mut Vec<f32>, value: f64) {
    history.push(value as f32);
    if history.len() > HISTORY {
        history.remove(0);
    }
}

/// Sample for as long as the background process runs; `changed` redraws an open drop-down.
pub fn watch(changed: impl Fn()) {
    let mut sys = System::new();
    sys.refresh_cpu_usage();
    let mut now = Cpu {
        cores: (sys.physical_core_count().unwrap_or(0), 0),
        ..Cpu::default()
    };
    std::thread::sleep(Duration::from_millis(300));
    loop {
        sys.refresh_cpu_usage();
        now.cores.1 = sys.cpus().len();
        now.load = sys.global_cpu_usage() as f64;
        let sensors = crate::data::read_nexus().ok();
        now.temp = sensors.as_ref().and_then(|s| s.cpu_c);
        now.mhz = sensors.as_ref().and_then(|s| s.cpu_mhz);
        now.watts = sensors.as_ref().and_then(|s| s.cpu_power.clone());
        keep(&mut now.load_history, now.load);
        if let Some(t) = now.temp {
            keep(&mut now.temp_history, t);
        }
        *NOW.lock().unwrap() = Some(now.clone());
        if let Some(path) = cache_path() {
            let _ = std::fs::write(path, serde_json::json!({ "load": now.load, "temp": now.temp }).to_string());
        }
        changed();
        std::thread::sleep(EVERY);
    }
}

/// True when the background process has not written readings lately.
pub fn stale() -> bool {
    cache_path()
        .and_then(|p| std::fs::metadata(p).ok())
        .and_then(|m| m.modified().ok())
        .and_then(|t| SystemTime::now().duration_since(t).ok())
        .map_or(true, |age| age > Duration::from_secs(10))
}

fn bar_json(load: Option<f64>, temp: Option<f64>) -> String {
    let load = load.map_or("--".to_string(), |v| format!("{v:.0}%"));
    let temp = match temp {
        Some(t) if t >= 92.0 => format!("<font color='#ff7b86'>{t:.0}\u{00B0}C</font>"),
        Some(t) if t >= 85.0 => format!("<font color='#ffc857'>{t:.0}\u{00B0}C</font>"),
        Some(t) => format!("{t:.0}\u{00B0}C"),
        None => "--\u{00B0}C".to_string(),
    };
    crate::data::ascii(&serde_json::json!({ "load": load, "temp": temp }).to_string())
}

/// One reading of the CPU sensors as JSON, for YASB 3's CPU popup.
pub fn sensors_json() -> String {
    let s = crate::data::read_nexus().ok();
    let json = serde_json::json!({
        "temp": s.as_ref().and_then(|s| s.cpu_c),
        "mhz": s.as_ref().and_then(|s| s.cpu_mhz),
        "watts": s.as_ref().and_then(|s| s.cpu_power.clone()),
    });
    crate::data::ascii(&json.to_string())
}

/// What the bar item shows: the same numbers the drop-down is showing.
pub fn bar_text() -> String {
    let saved = cache_path()
        .filter(|_| !stale())
        .and_then(|p| std::fs::read(p).ok())
        .and_then(|b| serde_json::from_slice::<serde_json::Value>(&b).ok())
        .unwrap_or_default();
    bar_json(saved["load"].as_f64(), saved["temp"].as_f64())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn colors_only_a_hot_cpu() {
        assert!(bar_json(Some(18.4), Some(47.0)).contains(r#""temp":"47\u00b0C""#));
        assert!(bar_json(Some(99.0), Some(93.0)).contains("ff7b86"));
        assert!(bar_json(None, None).contains(r#""load":"--""#));
    }

    #[test]
    fn history_stays_short() {
        let mut h = Vec::new();
        for i in 0..100 {
            keep(&mut h, i as f64);
        }
        assert_eq!((h.len(), h[0]), (HISTORY, 40.0));
    }
}
