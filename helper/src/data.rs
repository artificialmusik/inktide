//! Local readings: Windows counters, nvidia-smi, Nexus on this PC (read tools
//! only, with the token file the user created) and YASB's cached usage numbers.

use chrono::{DateTime, Local, TimeZone, Utc};
use serde_json::Value;
use std::io::{Read, Write};
use std::net::{SocketAddr, TcpStream};
use std::os::windows::process::CommandExt;
use std::path::PathBuf;
use std::process::Command;
use std::time::{Duration, Instant};
use sysinfo::{Disks, Networks, ProcessRefreshKind, ProcessesToUpdate, System};

const CREATE_NO_WINDOW: u32 = 0x0800_0000;

#[derive(Clone, Default)]
pub struct Gpu {
    pub usage: f64,
    pub temp: f64,
    pub used_mb: f64,
    pub total_mb: f64,
    pub watts: f64,
}

#[derive(Clone, Default)]
pub struct Sensors {
    pub cpu_temp: Option<String>,
    pub cpu_power: Option<String>,
    pub cooling: Vec<(String, String)>, // pumps, liquid and fans
    pub board: String,                  // motherboard temperatures
    pub cpu_c: Option<f64>,
    pub cpu_mhz: Option<f64>,
    pub liquid_c: Option<f64>,
    pub pump_rpm: Option<f64>, // the cooler's pump; None if not listed
    pub wireless: usize,       // wireless fans reporting a speed
}

#[derive(Clone)]
pub struct Limit {
    pub name: &'static str,
    pub percent: Option<f64>,
    pub note: String,
}

#[derive(Clone, Default)]
pub struct Snapshot {
    pub cpu: f64,
    pub ram_used: u64,
    pub ram_total: u64,
    pub top: Vec<(String, u64)>,
    pub down: f64,
    pub up: f64,
    pub disks: Vec<(String, u64, u64)>, // name, free, total
    pub gpu: Option<Gpu>,
    pub sensors: Option<Sensors>,
    pub sensors_note: &'static str, // why there are no Nexus readings
    pub limits: Vec<Limit>,
    pub alerts: Vec<Alert>,
}

/// Level 1 is amber, 2 is red.
pub type Alert = (u8, String);

pub struct Collector {
    sys: System,
    nets: Networks,
    last_net: Instant,
    round: u32,
    pub snap: Snapshot,
}

impl Collector {
    pub fn new() -> Self {
        let mut sys = System::new();
        sys.refresh_cpu_usage();
        Collector {
            sys,
            nets: Networks::new_with_refreshed_list(),
            last_net: Instant::now(),
            round: 0,
            snap: Snapshot::default(),
        }
    }

    pub fn reset_slow(&mut self) {
        self.round = 0;
    }

    pub fn collect(&mut self) {
        self.sys.refresh_cpu_usage();
        self.sys.refresh_memory();
        self.snap.cpu = self.sys.global_cpu_usage() as f64;
        self.snap.ram_used = self.sys.used_memory();
        self.snap.ram_total = self.sys.total_memory();

        self.nets.refresh(true);
        let secs = self.last_net.elapsed().as_secs_f64().max(0.1);
        self.last_net = Instant::now();
        // The busiest adapter, so virtual switches don't count traffic twice.
        let down = self.nets.values().map(|n| n.received()).max().unwrap_or(0);
        let up = self.nets.values().map(|n| n.transmitted()).max().unwrap_or(0);
        self.snap.down = down as f64 / secs;
        self.snap.up = up as f64 / secs;

        self.snap.gpu = read_gpu();
        match read_nexus() {
            std::result::Result::Ok(s) => {
                self.snap.sensors = Some(s);
                self.snap.sensors_note = "";
            }
            Err(note) => {
                self.snap.sensors = None;
                self.snap.sensors_note = note;
            }
        }

        if self.round % 5 == 0 {
            self.sys.refresh_processes_specifics(
                ProcessesToUpdate::All,
                true,
                ProcessRefreshKind::nothing().with_memory(),
            );
            let mut by_name = std::collections::HashMap::<String, u64>::new();
            for p in self.sys.processes().values() {
                let name = p.name().to_string_lossy().trim_end_matches(".exe").to_string();
                *by_name.entry(name).or_default() += p.memory();
            }
            let mut top: Vec<_> = by_name.into_iter().collect();
            top.sort_by(|a, b| b.1.cmp(&a.1));
            top.truncate(3);
            self.snap.top = top;

            self.snap.disks = list_disks();
            self.snap.limits = read_limits();
        }
        self.snap.alerts = check(&self.snap);
        self.round = self.round.wrapping_add(1);
    }
}

fn list_disks() -> Vec<(String, u64, u64)> {
    let mut disks: Vec<_> = Disks::new_with_refreshed_list()
        .iter()
        .filter(|d| !d.is_removable() && d.total_space() > 0)
        .map(|d| {
            let name = d.mount_point().to_string_lossy().trim_end_matches('\\').to_string();
            (name, d.available_space(), d.total_space())
        })
        .collect();
    disks.sort();
    disks.dedup();
    disks
}

/// What has been seen before, so that something going missing is noticed.
#[derive(Clone, Copy, Default, PartialEq, Debug)]
pub struct Expected {
    pub wireless: usize,
    pub pump: bool,
}

fn learn(s: &Sensors) -> Expected {
    let Some(path) = std::env::var_os("LOCALAPPDATA").map(|d| PathBuf::from(d).join("YASB").join("panel-expected.json")) else {
        return Expected::default();
    };
    let saved = cache("panel-expected.json");
    let old = Expected {
        wireless: saved["wireless"].as_u64().unwrap_or(0) as usize,
        pump: saved["pump"].as_bool().unwrap_or(false),
    };
    let new = Expected { wireless: old.wireless.max(s.wireless), pump: old.pump || s.pump_rpm.is_some() };
    if new != old {
        let _ = std::fs::write(path, format!(r#"{{"wireless":{},"pump":{}}}"#, new.wireless, new.pump));
    }
    new
}

fn alerts(sensors: Option<&Sensors>, expected: Expected, gpu_c: Option<f64>, disks: &[(String, u64, u64)]) -> Vec<Alert> {
    let mut out: Vec<Alert> = Vec::new();
    let mut hot = |what: &str, value: Option<f64>, amber: f64, red: f64| {
        if let Some(v) = value.filter(|v| *v >= amber) {
            out.push((if v >= red { 2 } else { 1 }, format!("{what} is {v:.0}\u{00B0}C")));
        }
    };
    hot("CPU", sensors.and_then(|s| s.cpu_c), 85.0, 92.0);
    hot("GPU", gpu_c, 83.0, 90.0);
    hot("Liquid", sensors.and_then(|s| s.liquid_c), 45.0, 55.0);
    // Without Nexus there is nothing to say about fans; don't raise a false alarm.
    if let Some(s) = sensors {
        if expected.pump && s.pump_rpm.unwrap_or(0.0) <= 0.0 {
            out.push((2, "Pump is not reporting".to_string()));
        }
        if s.wireless < expected.wireless {
            out.push((1, format!("{} of {} wireless fans reporting", s.wireless, expected.wireless)));
        }
    }
    for (name, free, _) in disks {
        let gb = *free as f64 / 1073741824.0;
        if gb < 25.0 {
            out.push((if gb < 10.0 { 2 } else { 1 }, format!("{name} has {gb:.0} GB free")));
        }
    }
    out.sort_by(|a, b| b.0.cmp(&a.0));
    out
}

fn check(s: &Snapshot) -> Vec<Alert> {
    let expected = s.sensors.as_ref().map(learn).unwrap_or_default();
    alerts(s.sensors.as_ref(), expected, s.gpu.as_ref().map(|g| g.temp), &s.disks)
}

/// One-off check for the bar icon, as ASCII JSON.
pub fn status() -> String {
    let snap = Snapshot {
        sensors: read_nexus().ok(),
        gpu: read_gpu(),
        disks: list_disks(),
        ..Snapshot::default()
    };
    let found = check(&snap);
    let level = found.iter().map(|a| a.0).max().unwrap_or(0);
    let text: Vec<&str> = found.iter().map(|a| a.1.as_str()).collect();
    ascii(&serde_json::json!({ "level": level, "alerts": text }).to_string())
}

/// Everything the bar's system overview needs from Nexus, plus warnings.
/// Usage figures come from YASB itself; the GPU temperature warning is there too.
pub fn overview() -> String {
    let read = read_nexus();
    let expected = read.as_ref().ok().map(learn).unwrap_or_default();
    let found = alerts(read.as_ref().ok(), expected, None, &list_disks());
    let text: Vec<&str> = found.iter().map(|a| a.1.as_str()).collect();
    let s = read.as_ref().ok();
    ascii(&serde_json::json!({
        "note": read.as_ref().err(),
        "temp": s.and_then(|s| s.cpu_c),
        "mhz": s.and_then(|s| s.cpu_mhz),
        "watts": s.and_then(|s| s.cpu_power.clone()),
        "liquid": s.and_then(|s| s.liquid_c),
        "cooling": s.map(|s| s.cooling.clone()).unwrap_or_default(),
        "board": s.map(|s| s.board.clone()).unwrap_or_default(),
        "level": found.iter().map(|a| a.0).max().unwrap_or(0),
        "alerts": text,
    })
    .to_string())
}

pub(crate) fn ascii(json: &str) -> String {
    let mut out = String::new();
    for c in json.chars() {
        if c.is_ascii() {
            out.push(c);
        } else {
            for unit in c.encode_utf16(&mut [0; 2]) {
                out.push_str(&format!("\\u{unit:04x}"));
            }
        }
    }
    out
}

fn read_gpu() -> Option<Gpu> {
    let exe = PathBuf::from(std::env::var_os("SystemRoot")?).join("System32\\nvidia-smi.exe");
    let out = Command::new(exe)
        .args([
            "--query-gpu=utilization.gpu,temperature.gpu,memory.used,memory.total,power.draw",
            "--format=csv,noheader,nounits",
        ])
        .creation_flags(CREATE_NO_WINDOW)
        .output()
        .ok()?;
    let text = String::from_utf8_lossy(&out.stdout);
    let v: Vec<f64> = text.lines().next()?.split(',').map(|s| s.trim().parse().unwrap_or(0.0)).collect();
    if v.len() < 5 {
        return None;
    }
    Some(Gpu { usage: v[0], temp: v[1], used_mb: v[2], total_mb: v[3], watts: v[4] })
}

// The only two Nexus tools this program ever calls. Both just read.
const COOLING: &str = "get_cooling_state";
const CPU_SENSORS: &str = "get_sensors";

/// The token the user saved. Never written, logged or shown.
fn token() -> Option<String> {
    let path = PathBuf::from(std::env::var_os("LOCALAPPDATA")?).join("YASB").join("nexus-token.txt");
    let text = std::fs::read_to_string(path).ok()?;
    let token = text.trim_start_matches('\u{feff}').trim();
    // Visible characters only, so it can't add lines to the request.
    (!token.is_empty() && token.chars().all(|c| c.is_ascii_graphic())).then(|| token.to_string())
}

/// Calls one read tool on Nexus, on this PC only.
fn call(token: &str, tool: &str, arguments: &str) -> Result<Value, &'static str> {
    const DOWN: &str = "Nexus isn't answering.";
    let addr = SocketAddr::from(([127, 0, 0, 1], 9420));
    let mut stream = TcpStream::connect_timeout(&addr, Duration::from_millis(200)).map_err(|_| DOWN)?;
    stream.set_read_timeout(Some(Duration::from_millis(1500))).map_err(|_| DOWN)?;
    let body = format!(
        r#"{{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{{"name":"{tool}","arguments":{arguments}}}}}"#
    );
    let request = format!(
        "POST /mcp HTTP/1.0\r\nHost: 127.0.0.1:9420\r\nAuthorization: Bearer {token}\r\n\
         Content-Type: application/json\r\nAccept: application/json\r\n\
         Content-Length: {}\r\nConnection: close\r\n\r\n{body}",
        body.len()
    );
    stream.write_all(request.as_bytes()).map_err(|_| DOWN)?;
    let mut buf = Vec::new();
    stream.take(8 << 20).read_to_end(&mut buf).map_err(|_| DOWN)?;
    parse_reply(&buf)
}

fn parse_reply(buf: &[u8]) -> Result<Value, &'static str> {
    const BAD: &str = "Nexus sent an unexpected reply.";
    let head = String::from_utf8_lossy(&buf[..buf.len().min(64)]);
    match head.split_whitespace().nth(1) {
        Some("200") => {}
        Some("401") => return Err("Nexus didn't accept the token."),
        _ => return Err(BAD),
    }
    let start = buf.windows(4).position(|w| w == b"\r\n\r\n").ok_or(BAD)? + 4;
    let reply: Value = serde_json::from_slice(&buf[start..]).map_err(|_| BAD)?;
    let result = &reply["result"];
    if result["isError"].as_bool() == Some(true) || !reply["error"].is_null() {
        return Err("Nexus refused. Is telemetry access on?");
    }
    let text = result["content"][0]["text"].as_str().ok_or(BAD)?;
    serde_json::from_str(text).map_err(|_| BAD)
}

fn parse_sensors(cooling: &Value, cpu: &Value) -> Sensors {
    let empty = Vec::new();
    let temps = cooling["temperatureSources"].as_array().unwrap_or(&empty);
    let degrees = |v: f64| format!("{v:.0}\u{00B0}C");
    let in_category = |c: &'static str| temps.iter().filter(move |t| t["category"] == c);
    let cpu_temp = ["Tctl", "Package"]
        .iter()
        .find_map(|w| in_category("CPU").find(|t| t["name"].as_str().is_some_and(|n| n.contains(w))))
        .or_else(|| in_category("CPU").next())
        .and_then(|t| t["value"].as_f64());
    let (cpu_c, cpu_temp) = (cpu_temp, cpu_temp.map(degrees));
    let liquid_c = in_category("Cooler").filter_map(|t| t["value"].as_f64()).reduce(f64::max);
    let fans = cooling["fanChannels"].as_array().unwrap_or(&empty);
    let pump_rpm = fans.iter().find(|f| f["kind"] == "Pump" && f["isAio"] == true).and_then(|f| f["rpm"].as_f64());
    let wireless = fans
        .iter()
        .filter(|f| f["deviceId"].as_str().is_some_and(|d| d.starts_with("lianli-wireless")) && f["rpm"].as_f64().unwrap_or(0.0) > 0.0)
        .count();
    let cpu_power = cpu["sensors"]
        .as_array()
        .unwrap_or(&empty)
        .iter()
        .find(|s| s["type"] == "Power" && s["name"] == "Package")
        .and_then(|s| s["value"].as_f64())
        .map(|w| format!("{w:.0} W"));

    // Pumps one per line, then liquid, then identical fan units as one line.
    let mut rows = Vec::new();
    let mut groups: Vec<(String, Vec<f64>)> = Vec::new();
    for fan in cooling["fanChannels"].as_array().unwrap_or(&empty) {
        let rpm = fan["rpm"].as_f64().unwrap_or(0.0);
        if rpm <= 0.0 {
            continue;
        }
        let name = fan["name"].as_str().unwrap_or("Fan");
        if fan["kind"] == "Pump" {
            rows.push((name.to_string(), format!("{rpm:.0} RPM")));
            continue;
        }
        let group = if fan["isGpu"] == true {
            "GPU fans"
        } else if fan["deviceId"].is_string() {
            fan["deviceName"].as_str().unwrap_or(name)
        } else {
            name
        };
        match groups.iter_mut().find(|g| g.0 == group) {
            Some(g) => g.1.push(rpm),
            None => groups.push((group.to_string(), vec![rpm])),
        }
    }
    for t in in_category("Cooler") {
        if let Some(v) = t["value"].as_f64() {
            rows.push((t["name"].as_str().unwrap_or("Liquid").to_string(), degrees(v)));
        }
    }
    for (name, speeds) in groups {
        let low = speeds.iter().copied().fold(f64::MAX, f64::min);
        let high = speeds.iter().copied().fold(0.0, f64::max);
        if speeds.len() == 1 {
            rows.push((name, format!("{low:.0} RPM")));
        } else {
            rows.push((format!("{name} \u{00D7}{}", speeds.len()), format!("{low:.0}\u{2013}{high:.0} RPM")));
        }
    }

    let board: Vec<String> = [("VRM MOS", "VRM"), ("PCH", "Chipset")]
        .iter()
        .filter_map(|(name, label)| {
            let t = in_category("Motherboard").find(|t| t["name"] == *name)?;
            Some(format!("{label} {}", degrees(t["value"].as_f64()?)))
        })
        .collect();
    Sensors {
        cpu_mhz: None, cpu_temp, cpu_power, cooling: rows, board: board.join("   "), cpu_c, liquid_c, pump_rpm, wireless }
}

pub(crate) fn read_nexus() -> Result<Sensors, &'static str> {
    let token = token().ok_or("Add your Nexus token file for fans.")?;
    let cooling = call(&token, COOLING, "{}")?;
    let cpu = call(&token, CPU_SENSORS, r#"{"device":"cpu"}"#)?;
    let mut sensors = parse_sensors(&cooling, &cpu);
    sensors.cpu_mhz = cpu["sensors"]
        .as_array()
        .and_then(|list| list.iter().find(|s| s["name"] == "Cores (Average)"))
        .and_then(|s| s["value"].as_f64());
    Ok(sensors)
}

fn cache(name: &str) -> Value {
    std::env::var_os("LOCALAPPDATA")
        .and_then(|d| std::fs::read(PathBuf::from(d).join("YASB").join(name)).ok())
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or(Value::Null)
}

fn resets(at: Option<DateTime<Utc>>, extra: &str) -> String {
    let when = at.map(|t| format!("resets {}", t.with_timezone(&Local).format("%a %-I:%M %p")));
    match (when, extra.is_empty()) {
        (Some(w), true) => w,
        (Some(w), false) => format!("{w}, {extra}"),
        (None, _) => extra.to_string(),
    }
}

fn read_limits() -> Vec<Limit> {
    let claude = cache("claude_usage_cache.json");
    let codex = cache("codex_usage_widget_cache.json");
    let iso = |v: &Value| v.as_str().and_then(|s| DateTime::parse_from_rfc3339(s).ok()).map(|t| t.with_timezone(&Utc));
    let epoch = |v: &Value| v.as_f64().and_then(|s| Utc.timestamp_opt(s as i64, 0).single());
    let expired = if claude["token_expired"].as_bool() == Some(true) { "sign-in expired" } else { "" };
    let stale = if codex["stale"].as_bool() == Some(true) { "out of date" } else { "" };
    let limit = |name, percent: &Value, at, extra| Limit { name, percent: percent.as_f64(), note: resets(at, extra) };
    vec![
        limit("Claude, 5 hours", &claude["five"], iso(&claude["five_reset_iso"]), expired),
        limit("Claude, week", &claude["seven"], iso(&claude["seven_reset_iso"]), expired),
        limit("ChatGPT (Codex), 5 hours", &codex["primary"]["used"], epoch(&codex["primary"]["resets_at"]), stale),
        limit("ChatGPT (Codex), week", &codex["secondary"]["used"], epoch(&codex["secondary"]["resets_at"]), stale),
    ]
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn summarises_nexus_cooling() {
        let cooling: Value = serde_json::from_str(
            r#"{"fanChannels":[
                {"name":"Wireless Fan 1","rpm":878,"kind":"Fan","deviceId":"a","deviceName":"Lian Li Wireless Fan"},
                {"name":"Wireless Fan 1","rpm":1156,"kind":"Fan","deviceId":"b","deviceName":"Lian Li Wireless Fan"},
                {"name":"HydroShift II Pump","rpm":2501,"kind":"Pump","deviceId":"c"},
                {"name":"System Fan #3","rpm":869,"kind":"Fan","deviceId":null},
                {"name":"CPU Fan","rpm":0,"kind":"Fan"}],
              "temperatureSources":[
                {"name":"PCH","category":"Motherboard","value":54},
                {"name":"VRM MOS","category":"Motherboard","value":36},
                {"name":"CCD1 (Tdie)","category":"CPU","value":46.9},
                {"name":"Core (Tctl/Tdie)","category":"CPU","value":51.9},
                {"name":"Liquid","category":"Cooler","value":31}]}"#,
        )
        .unwrap();
        let cpu: Value = serde_json::from_str(r#"{"sensors":[{"type":"Power","name":"Package","value":66.8}]}"#).unwrap();
        let s = parse_sensors(&cooling, &cpu);
        assert_eq!(s.cpu_temp.as_deref(), Some("52\u{00B0}C"));
        assert_eq!(s.cpu_power.as_deref(), Some("67 W"));
        assert_eq!(s.board, "VRM 36\u{00B0}C   Chipset 54\u{00B0}C");
        let rows: Vec<String> = s.cooling.iter().map(|(n, v)| format!("{n}={v}")).collect();
        assert_eq!(
            rows,
            [
                "HydroShift II Pump=2501 RPM",
                "Liquid=31\u{00B0}C",
                "Lian Li Wireless Fan \u{00D7}2=878\u{2013}1156 RPM",
                "System Fan #3=869 RPM"
            ]
        );
    }

    #[test]
    fn warns_only_when_something_is_wrong() {
        let gb = 1073741824u64;
        let fine = Sensors { cpu_c: Some(70.0), liquid_c: Some(31.0), pump_rpm: Some(2500.0), wireless: 7, ..Sensors::default() };
        let expected = Expected { wireless: 7, pump: true };
        let roomy = [("C:".to_string(), 77 * gb, 1862 * gb)];
        assert!(alerts(Some(&fine), expected, Some(60.0), &roomy).is_empty());
        // Nexus unreachable: no fan alarm.
        assert!(alerts(None, expected, Some(60.0), &roomy).is_empty());

        let bad = Sensors { cpu_c: Some(86.0), pump_rpm: Some(0.0), wireless: 0, ..fine.clone() };
        let found = alerts(Some(&bad), expected, Some(91.0), &[("D:".to_string(), 8 * gb, 100 * gb)]);
        let text: Vec<String> = found.iter().map(|(l, t)| format!("{l} {t}")).collect();
        assert_eq!(
            text,
            [
                "2 GPU is 91\u{00B0}C",
                "2 Pump is not reporting",
                "2 D: has 8 GB free",
                "1 CPU is 86\u{00B0}C",
                "1 0 of 7 wireless fans reporting"
            ]
        );
    }

    #[test]
    fn keeps_status_ascii() {
        assert_eq!(ascii("91\u{00B0}C"), "91\\u00b0C");
    }

    #[test]
    fn explains_refusals() {
        assert_eq!(parse_reply(b"HTTP/1.1 401 Unauthorized\r\n\r\n").unwrap_err(), "Nexus didn't accept the token.");
        let off = b"HTTP/1.1 200 OK\r\n\r\n{\"result\":{\"isError\":true,\"content\":[]}}";
        assert!(parse_reply(off).unwrap_err().contains("refused"));
        let good = b"HTTP/1.1 200 OK\r\n\r\n{\"result\":{\"content\":[{\"type\":\"text\",\"text\":\"{\\\"a\\\":1}\"}]}}";
        assert_eq!(parse_reply(good).unwrap()["a"], 1);
    }
}
