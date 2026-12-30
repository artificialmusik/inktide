//! Reads and steps Astur's tiling layout over its local GlazeWM-style server.
use std::io::{Read, Write};
use std::net::TcpStream;
use std::time::Duration;

use serde_json::Value;

/// Send one message to Astur and return its reply.
fn ask(message: &str) -> Option<Value> {
    let address = "127.0.0.1:6123".parse().ok()?;
    let mut s = TcpStream::connect_timeout(&address, Duration::from_millis(400)).ok()?;
    s.set_read_timeout(Some(Duration::from_millis(600))).ok()?;
    s.write_all(
        b"GET / HTTP/1.1\r\nHost: 127.0.0.1:6123\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n\
          Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n",
    )
    .ok()?;
    let mut head = Vec::new();
    let mut byte = [0u8; 1];
    while !head.ends_with(b"\r\n\r\n") && head.len() < 4096 {
        s.read_exact(&mut byte).ok()?;
        head.push(byte[0]);
    }
    if !head.starts_with(b"HTTP/1.1 101") || message.len() > 125 {
        return None;
    }
    // A short masked text frame; an all-zero mask leaves the text unchanged.
    let mut frame = vec![0x81, 0x80 | message.len() as u8, 0, 0, 0, 0];
    frame.extend_from_slice(message.as_bytes());
    s.write_all(&frame).ok()?;
    serde_json::from_slice(&read_text(&mut s)?).ok()
}

/// One unfragmented text frame from the server.
fn read_text(s: &mut impl Read) -> Option<Vec<u8>> {
    let mut h = [0u8; 2];
    s.read_exact(&mut h).ok()?;
    if h[0] != 0x81 {
        return None;
    }
    let len = match h[1] & 0x7F {
        126 => {
            let mut b = [0u8; 2];
            s.read_exact(&mut b).ok()?;
            u16::from_be_bytes(b) as u64
        }
        127 => {
            let mut b = [0u8; 8];
            s.read_exact(&mut b).ok()?;
            u64::from_be_bytes(b)
        }
        n => n as u64,
    };
    if len > 1 << 20 {
        return None;
    }
    let mut body = vec![0; len as usize];
    s.read_exact(&mut body).ok()?;
    Some(body)
}

/// The shown workspace of the primary or side monitor: (name, layout, tiling on).
fn shown(reply: &Value, side: bool) -> Option<(String, String, bool)> {
    let monitor = reply["data"]["monitors"]
        .as_array()?
        .iter()
        .find(|m| (m["x"].as_i64() == Some(0) && m["y"].as_i64() == Some(0)) != side)?;
    let workspace = monitor["children"]
        .as_array()?
        .iter()
        .find(|w| w["isDisplayed"].as_bool() == Some(true))?;
    Some((
        workspace["name"].as_str()?.to_string(),
        workspace["layout"].as_str()?.to_string(),
        monitor["tiling"].as_bool().unwrap_or(true),
    ))
}

/// A Material Design icon (Nerd Font) that pictures the arrangement.
fn icon(layout: &str) -> char {
    match layout {
        "dwindle" => '\u{f0574}',            // uneven tiles
        "master" => '\u{f06fd}',             // one side pane
        "columns" => '\u{f056d}',            // columns
        "rows" => '\u{f0729}',               // stacked rows
        "grid" => '\u{f0570}',               // grid
        "monocle" => '\u{f0293}',            // full screen
        "scrolling" => '\u{f056c}',          // sideways carousel
        "scrolling vertical" => '\u{f056f}', // up and down carousel
        "mosaic" => '\u{f056e}',             // mixed tiles
        "floating" => '\u{f05b2}',           // loose windows
        "tiling off" => '\u{f02c2}',         // grid crossed out
        _ => '\u{f0319}',                    // no connection
    }
}

/// Every layout Astur has, in the order its own cycle uses.
pub const ALL: [&str; 10] = [
    "dwindle", "master", "columns", "rows", "grid", "monocle", "scrolling", "scrolling_vertical", "mosaic", "floating",
];

/// The shown workspace of a screen, for the layout menu.
pub fn state(side: bool) -> Option<(String, String, bool)> {
    ask("query monitors").and_then(|r| shown(&r, side))
}

/// Set one workspace's layout. Both names are checked before they are sent.
pub fn set(workspace: &str, layout: &str) {
    if ALL.contains(&layout) && workspace.chars().all(|c| c.is_ascii_alphanumeric() || c == '-') {
        ask(&format!("command layout {layout} --workspace {workspace}"));
    }
}

/// What the bar widget shows.
pub fn text(side: bool) -> String {
    let layout = match ask("query monitors").and_then(|r| shown(&r, side)) {
        Some((_, _, false)) => "tiling off".to_string(),
        Some((_, layout, true)) => layout.replace('_', " "),
        None => "Astur offline".to_string(),
    };
    serde_json::json!({ "icon": icon(&layout), "layout": layout }).to_string()
}

/// Move that monitor's shown workspace to the next or previous layout.
pub fn step(side: bool, direction: &str) {
    if let Some((name, _, _)) = ask("query monitors").and_then(|r| shown(&r, side)) {
        // Names come from Astur; per-monitor ones are like "m65537-w1".
        if name.chars().all(|c| c.is_ascii_alphanumeric() || c == '-') {
            ask(&format!("command layout {direction} --workspace {name}"));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn picks_the_shown_workspace_of_each_monitor() {
        let reply: Value = serde_json::from_str(
            r#"{"data":{"monitors":[
                {"x":-1440,"y":-198,"tiling":true,"children":[{"name":"a","isDisplayed":true,"layout":"rows"}]},
                {"x":0,"y":0,"tiling":false,"children":[
                    {"name":"b","isDisplayed":false,"layout":"grid"},
                    {"name":"c","isDisplayed":true,"layout":"dwindle"}]}]}}"#,
        )
        .unwrap();
        assert_eq!(shown(&reply, true), Some(("a".into(), "rows".into(), true)));
        assert_eq!(shown(&reply, false), Some(("c".into(), "dwindle".into(), false)));
    }

    #[test]
    fn reads_a_long_frame() {
        let mut frame = vec![0x81, 126, 0, 200];
        frame.extend(vec![b'x'; 200]);
        assert_eq!(read_text(&mut frame.as_slice()).map(|b| b.len()), Some(200));
    }
}
