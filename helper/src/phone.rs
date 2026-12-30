//! Battery and storage of a connected Android phone, read through the adb server
//! that is already running. Talks its protocol directly, so it never starts or
//! replaces a server (two adb versions on one PC kill each other's).
use std::io::{Read, Write};
use std::net::{SocketAddr, TcpStream};
use std::time::Duration;

fn connect() -> Option<TcpStream> {
    let stream = TcpStream::connect_timeout(&SocketAddr::from(([127, 0, 0, 1], 5037)), Duration::from_millis(200)).ok()?;
    stream.set_read_timeout(Some(Duration::from_secs(3))).ok()?;
    Some(stream)
}

fn send(stream: &mut TcpStream, request: &str) -> Option<()> {
    stream.write_all(format!("{:04x}{request}", request.len()).as_bytes()).ok()?;
    let mut status = [0u8; 4];
    stream.read_exact(&mut status).ok()?;
    (&status == b"OKAY").then_some(())
}

/// (serial, state) of each device the server knows.
fn devices(list: &str) -> Vec<(String, String)> {
    list.lines()
        .filter_map(|line| {
            let mut words = line.split_whitespace();
            Some((words.next()?.to_string(), words.next()?.to_string()))
        })
        .collect()
}

fn report(text: &str) -> serde_json::Value {
    let field = |name: &str| {
        text.lines().find_map(|l| l.trim().strip_prefix(name)).map(str::trim).map(str::to_string)
    };
    let number = |name: &str| field(name).and_then(|v| v.parse::<f64>().ok());
    let health = match number("health:").unwrap_or(1.0) as u32 {
        2 => "good",
        3 => "overheating",
        4 => "dead",
        5 => "over voltage",
        7 => "cold",
        _ => "unknown",
    };
    // df's line for /data: filesystem, 1K blocks, used, available, ...
    let disk: Vec<f64> = text
        .lines()
        .find(|l| l.split_whitespace().last().is_some_and(|m| m.starts_with("/data")))
        .map(|l| l.split_whitespace().skip(1).take(3).filter_map(|v| v.parse().ok()).collect())
        .unwrap_or_default();
    let model = text.lines().rev().find_map(|l| l.strip_prefix("model=")).unwrap_or("Android phone").trim();
    serde_json::json!({
        "state": "ok",
        "model": model,
        "level": number("level:").unwrap_or(0.0),
        "charging": matches!(number("status:").map(|v| v as u32), Some(2 | 5)),
        "temp": number("temperature:").unwrap_or(0.0) / 10.0,
        "health": health,
        "total": disk.first().map_or(0.0, |v| v * 1024.0),
        "free": disk.get(2).map_or(0.0, |v| v * 1024.0),
    })
}

fn read() -> serde_json::Value {
    let state = |s: &str| serde_json::json!({ "state": s });
    let Some(mut server) = connect() else { return state("noserver") };
    let mut list = String::new();
    if send(&mut server, "host:devices").is_none() || server.read_to_string(&mut list).is_err() {
        return state("noserver");
    }
    // The reply starts with its own four-digit length.
    let found = devices(list.get(4..).unwrap_or(""));
    let Some((serial, _)) = found.iter().find(|d| d.1 == "device") else {
        return state(if found.iter().any(|d| d.1 == "unauthorized") { "unauthorized" } else { "none" });
    };
    let text = connect().and_then(|mut s| {
        send(&mut s, &format!("host:transport:{serial}"))?;
        send(&mut s, "shell:dumpsys battery; df -k /data; echo model=$(getprop ro.product.model)")?;
        let mut out = String::new();
        s.take(64 << 10).read_to_string(&mut out).ok()?;
        Some(out)
    });
    text.map_or_else(|| state("none"), |t| report(&t))
}

pub fn json() -> String {
    crate::data::ascii(&read().to_string())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_battery_and_storage() {
        let r = report("  status: 2\n  health: 2\n  level: 81\n  temperature: 315\nFilesystem 1K-blocks Used Available Use% Mounted on\n/dev/block/dm-5 1000 600 400 60% /data\nmodel=moto g\n");
        assert_eq!((r["level"].as_f64(), r["temp"].as_f64(), r["health"].as_str()), (Some(81.0), Some(31.5), Some("good")));
        assert_eq!((r["charging"].as_bool(), r["free"].as_f64(), r["model"].as_str()), (Some(true), Some(409600.0), Some("moto g")));
        assert_eq!(devices("abc device\nxyz unauthorized\n").len(), 2);
    }
}
