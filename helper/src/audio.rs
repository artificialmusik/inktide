//! The mixer behind the bar's volume item: devices, default roles and app volumes,
//! read and changed through Windows Core Audio.
//!
//!   audio                        list everything as JSON
//!   audio volume <device> <0-100>
//!   audio mute <device>          toggles
//!   audio main <device>          default for sound (console and multimedia)
//!   audio chat <device>          default for calls (communications)
//!   audio app-volume <app> <0-100> [device]
//!   audio app-mute <app> [device]   toggles
//!
//! Each device carries the apps that have it open. An app command given a device
//! changes the app there only; without one, on every output.

use serde_json::{json, Value};
use std::collections::BTreeMap;
use windows::core::{Interface, GUID, HRESULT, PCWSTR, PWSTR};
use windows::Win32::Devices::FunctionDiscovery::PKEY_Device_FriendlyName;
use windows::Win32::Foundation::CloseHandle;
use windows::Win32::Media::Audio::Endpoints::IAudioEndpointVolume;
use windows::Win32::Media::Audio::*;
use windows::Win32::System::Com::{
    CoCreateInstance, CoInitializeEx, CoTaskMemFree, CLSCTX_ALL, COINIT_MULTITHREADED, STGM_READ,
};
use windows::Win32::System::Threading::{
    OpenProcess, QueryFullProcessImageNameW, PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION,
};
use windows_core::{interface, IUnknown, IUnknown_Vtbl};

// Windows has no public call for changing the default device. This is the interface
// the Sound control panel uses; only SetDefaultEndpoint is called, the rest hold its place.
#[interface("f8679f50-850a-41cf-9c72-430f290290c8")]
unsafe trait IPolicyConfig: IUnknown {
    fn get_mix_format(&self) -> HRESULT;
    fn get_device_format(&self) -> HRESULT;
    fn reset_device_format(&self) -> HRESULT;
    fn set_device_format(&self) -> HRESULT;
    fn get_processing_period(&self) -> HRESULT;
    fn set_processing_period(&self) -> HRESULT;
    fn get_share_mode(&self) -> HRESULT;
    fn set_share_mode(&self) -> HRESULT;
    fn get_property_value(&self) -> HRESULT;
    fn set_property_value(&self) -> HRESULT;
    fn set_default_endpoint(&self, id: PCWSTR, role: ERole) -> HRESULT;
}

const POLICY_CONFIG: GUID = GUID::from_u128(0x870af99c_171d_4f9e_af0d_e63df40c2bc9);

struct Device {
    id: String,
    name: String,
    device: IMMDevice,
}

struct Session {
    app: String,
    name: String,
    device: String,
    playing: bool,
    volume: ISimpleAudioVolume,
}

unsafe fn take(text: PWSTR) -> String {
    let out = text.to_string().unwrap_or_default();
    CoTaskMemFree(Some(text.0 as *const _));
    out
}

unsafe fn devices(all: &IMMDeviceEnumerator, flow: EDataFlow) -> windows::core::Result<Vec<Device>> {
    let found = all.EnumAudioEndpoints(flow, DEVICE_STATE_ACTIVE)?;
    let mut out = Vec::new();
    for index in 0..found.GetCount()? {
        let device = found.Item(index)?;
        let id = take(device.GetId()?);
        let name = device
            .OpenPropertyStore(STGM_READ)
            .and_then(|store| store.GetValue(&PKEY_Device_FriendlyName))
            .map(|value| value.to_string())
            .unwrap_or_else(|_| "Unnamed device".into());
        out.push(Device { id, name, device });
    }
    out.sort_by_key(|device| device.name.to_lowercase());
    Ok(out)
}

unsafe fn default_id(all: &IMMDeviceEnumerator, flow: EDataFlow, role: ERole) -> String {
    all.GetDefaultAudioEndpoint(flow, role)
        .and_then(|device| device.GetId())
        .map(|id| take(id))
        .unwrap_or_default()
}

unsafe fn endpoint(device: &Device) -> windows::core::Result<IAudioEndpointVolume> {
    device.device.Activate::<IAudioEndpointVolume>(CLSCTX_ALL, None)
}

unsafe fn program(pid: u32) -> Option<String> {
    let process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid).ok()?;
    let mut path = [0u16; 520];
    let mut length = path.len() as u32;
    let read = QueryFullProcessImageNameW(process, PROCESS_NAME_WIN32, PWSTR(path.as_mut_ptr()), &mut length);
    let _ = CloseHandle(process);
    read.ok()?;
    let full = String::from_utf16_lossy(&path[..length as usize]);
    let file = full.rsplit('\\').next()?;
    Some(file.trim_end_matches(".exe").to_string())
}

/// The apps that have any of these devices open.
unsafe fn sessions(outputs: &[Device]) -> Vec<Session> {
    let mut out = Vec::new();
    for device in outputs {
        let Ok(manager) = device.device.Activate::<IAudioSessionManager2>(CLSCTX_ALL, None) else { continue };
        let Ok(list) = manager.GetSessionEnumerator() else { continue };
        for index in 0..list.GetCount().unwrap_or(0) {
            let Ok(control) = list.GetSession(index) else { continue };
            let Ok(control) = control.cast::<IAudioSessionControl2>() else { continue };
            let Ok(state) = control.GetState() else { continue };
            if state == AudioSessionStateExpired {
                continue;
            }
            let Ok(volume) = control.cast::<ISimpleAudioVolume>() else { continue };
            let (app, name) = if control.IsSystemSoundsSession() == HRESULT(0) {
                ("system".to_string(), "System sounds".to_string())
            } else {
                let Some(file) = control.GetProcessId().ok().and_then(|pid| program(pid)) else { continue };
                // The bar's own visualizer listens to the output; it is not something to turn down
                if file.to_lowercase().starts_with("yasb") {
                    continue;
                }
                let mut letters = file.chars();
                let title = letters.next().map(|first| first.to_uppercase().collect::<String>() + letters.as_str());
                (file.to_lowercase(), title.unwrap_or_default())
            };
            out.push(Session { app, name, device: device.id.clone(), playing: state == AudioSessionStateActive, volume });
        }
    }
    out
}

fn percent(level: f32) -> u32 {
    (level * 100.0).round() as u32
}

fn level(text: Option<&String>) -> Option<f32> {
    text?.parse::<f32>().ok().map(|value| value.clamp(0.0, 100.0) / 100.0)
}

/// One row per app on a device, those making or taking sound first.
unsafe fn apps_on(all: &[Session], device: &str) -> Vec<Value> {
    let mut apps: BTreeMap<&str, (&str, f32, bool, bool)> = BTreeMap::new();
    for session in all.iter().filter(|s| s.device == device) {
        let volume = session.volume.GetMasterVolume().unwrap_or(0.0);
        let muted = session.volume.GetMute().map_or(false, |m| m.as_bool());
        let app = apps.entry(&session.app).or_insert((&session.name, volume, muted, false));
        app.3 |= session.playing;
    }
    let mut rows: Vec<_> = apps.into_iter().collect();
    rows.sort_by_key(|(_, app)| (!app.3, app.0.to_lowercase()));
    rows.into_iter()
        .map(|(key, (name, volume, muted, playing))| {
            json!({ "key": key, "name": name, "volume": percent(volume), "muted": muted, "playing": playing })
        })
        .collect()
}

unsafe fn describe(all: &IMMDeviceEnumerator, list: &[Device], flow: EDataFlow) -> Vec<Value> {
    let main = default_id(all, flow, eMultimedia);
    let chat = default_id(all, flow, eCommunications);
    let open = sessions(list);
    list.iter()
        .map(|device| {
            let control = endpoint(device).ok();
            let volume = control.as_ref().and_then(|c| c.GetMasterVolumeLevelScalar().ok()).unwrap_or(0.0);
            let muted = control.as_ref().and_then(|c| c.GetMute().ok()).map_or(false, |m| m.as_bool());
            json!({ "id": device.id, "name": device.name, "volume": percent(volume), "muted": muted,
                    "main": device.id == main, "chat": device.id == chat, "apps": apps_on(&open, &device.id) })
        })
        .collect()
}

unsafe fn run(args: &[String]) -> Result<Value, String> {
    let fail = |error: windows::core::Error| error.message();
    CoInitializeEx(None, COINIT_MULTITHREADED).ok().map_err(fail)?;
    let all: IMMDeviceEnumerator = CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL).map_err(fail)?;
    let outputs = devices(&all, eRender).map_err(fail)?;
    let inputs = devices(&all, eCapture).map_err(fail)?;
    let target = args.get(1);
    let device = || {
        let id = target.ok_or("no device given")?;
        outputs.iter().chain(&inputs).find(|d| &d.id == id).ok_or("no such device".to_string())
    };

    match args.first().map(String::as_str) {
        None => {
            return Ok(json!({ "outputs": describe(&all, &outputs, eRender),
                              "inputs": describe(&all, &inputs, eCapture) }));
        }
        Some("volume") => {
            let value = level(args.get(2)).ok_or("no level given")?;
            let control = endpoint(device()?).map_err(fail)?;
            control.SetMasterVolumeLevelScalar(value, std::ptr::null()).map_err(fail)?;
            if value > 0.0 {
                control.SetMute(false, std::ptr::null()).map_err(fail)?;
            }
        }
        Some("mute") => {
            let control = endpoint(device()?).map_err(fail)?;
            let muted = control.GetMute().map_err(fail)?.as_bool();
            control.SetMute(!muted, std::ptr::null()).map_err(fail)?;
        }
        Some(role @ ("main" | "chat")) => {
            let chosen = device()?;
            let id: Vec<u16> = chosen.id.encode_utf16().chain([0]).collect();
            let policy: IPolicyConfig = CoCreateInstance(&POLICY_CONFIG, None, CLSCTX_ALL).map_err(fail)?;
            let roles: &[ERole] = if role == "main" { &[eConsole, eMultimedia] } else { &[eCommunications] };
            for role in roles {
                policy.set_default_endpoint(PCWSTR(id.as_ptr()), *role).ok().map_err(fail)?;
            }
        }
        Some(command @ ("app-volume" | "app-mute")) => {
            let key = target.ok_or("no app given")?;
            let on = args.get(if command == "app-volume" { 3 } else { 2 });
            let open = match on {
                Some(id) if inputs.iter().any(|d| &d.id == id) => sessions(&inputs),
                _ => sessions(&outputs),
            };
            let found: Vec<Session> = open
                .into_iter()
                .filter(|s| &s.app == key && on.map_or(true, |id| &s.device == id))
                .collect();
            let first = found.first().ok_or("that app has no sound open")?;
            if command == "app-volume" {
                let value = level(args.get(2)).ok_or("no level given")?;
                for session in &found {
                    session.volume.SetMasterVolume(value, std::ptr::null()).map_err(fail)?;
                }
            } else {
                let muted = !first.volume.GetMute().map_err(fail)?.as_bool();
                for session in &found {
                    session.volume.SetMute(muted, std::ptr::null()).map_err(fail)?;
                }
            }
        }
        Some(_) => return Err("unknown command".into()),
    }
    Ok(json!({ "ok": true }))
}

pub fn command(args: &[String]) -> String {
    unsafe { run(args) }.unwrap_or_else(|error| json!({ "error": error })).to_string()
}
