//! Which programs are using the processor, memory and graphics card, for the
//! system pop-up's lists. Processes of one program are added together.

use serde_json::{json, Value};
use std::collections::HashMap;
use std::time::Duration;
use sysinfo::{ProcessRefreshKind, ProcessesToUpdate, System};
use windows::core::{w, PCWSTR};
use windows::Win32::System::Performance::*;

const ROWS: usize = 8;

/// (instance name, value) for every instance of a wildcard counter.
unsafe fn values(counter: PDH_HCOUNTER) -> Vec<(String, f64)> {
    let (mut size, mut count) = (0u32, 0u32);
    PdhGetFormattedCounterArrayW(counter, PDH_FMT_DOUBLE, &mut size, &mut count, None);
    if size == 0 {
        return Vec::new();
    }
    // u64 keeps the items, which hold pointers and doubles, aligned
    let mut buffer = vec![0u64; size as usize / 8 + 1];
    let items = buffer.as_mut_ptr() as *mut PDH_FMT_COUNTERVALUE_ITEM_W;
    if PdhGetFormattedCounterArrayW(counter, PDH_FMT_DOUBLE, &mut size, &mut count, Some(items)) != 0 {
        return Vec::new();
    }
    std::slice::from_raw_parts(items, count as usize)
        .iter()
        .map(|item| (item.szName.to_string().unwrap_or_default(), item.FmtValue.Anonymous.doubleValue))
        .collect()
}

unsafe fn add(query: PDH_HQUERY, path: PCWSTR) -> PDH_HCOUNTER {
    let mut counter = PDH_HCOUNTER::default();
    PdhAddEnglishCounterW(query, path, 0, &mut counter);
    counter
}

/// The process id in an instance name such as "pid_1234_luid_..._engtype_3D".
fn pid_of(instance: &str) -> Option<u32> {
    instance.strip_prefix("pid_")?.split('_').next()?.parse().ok()
}

/// Highest first, with the small change left out.
fn top(by_name: HashMap<String, (f64, u32)>, least: f64) -> Vec<Value> {
    let mut rows: Vec<_> = by_name.into_iter().filter(|(_, (value, _))| *value >= least).collect();
    rows.sort_by(|a, b| b.1 .0.total_cmp(&a.1 .0));
    rows.truncate(ROWS);
    rows.into_iter()
        .map(|(name, (value, count))| json!({ "name": name, "value": value, "count": count }))
        .collect()
}

pub fn json() -> String {
    let what = ProcessRefreshKind::nothing().with_cpu().with_memory();
    let mut system = System::new();
    system.refresh_cpu_all();
    system.refresh_memory();

    // Both kinds of usage are rates, so each needs two readings a moment apart
    let (mut engines, mut dedicated) = (Vec::new(), Vec::new());
    unsafe {
        let mut query = PDH_HQUERY::default();
        let opened = PdhOpenQueryW(PCWSTR::null(), 0, &mut query) == 0;
        let load = add(query, w!(r"\GPU Engine(*)\Utilization Percentage"));
        let memory = add(query, w!(r"\GPU Process Memory(*)\Dedicated Usage"));
        system.refresh_processes_specifics(ProcessesToUpdate::All, true, what);
        if opened {
            PdhCollectQueryData(query);
        }
        std::thread::sleep(Duration::from_millis(600));
        system.refresh_processes_specifics(ProcessesToUpdate::All, true, what);
        if opened {
            PdhCollectQueryData(query);
            engines = values(load);
            dedicated = values(memory);
            PdhCloseQuery(query);
        }
    }

    let cores = system.cpus().len().max(1) as f64;
    let mut names: HashMap<u32, String> = HashMap::new();
    let mut cpu: HashMap<String, (f64, u32)> = HashMap::new();
    let mut ram: HashMap<String, (f64, u32)> = HashMap::new();
    for (pid, process) in system.processes() {
        if pid.as_u32() == 0 {
            continue;
        }
        let full = process.name().to_string_lossy();
        let name = full.strip_suffix(".exe").unwrap_or(&full).to_string();
        names.insert(pid.as_u32(), name.clone());
        let row = cpu.entry(name.clone()).or_default();
        row.0 += process.cpu_usage() as f64 / cores;
        row.1 += 1;
        let row = ram.entry(name).or_default();
        row.0 += process.memory() as f64;
        row.1 += 1;
    }

    // As Task Manager does it: a program's load is its busiest kind of engine
    let mut per_engine: HashMap<(u32, &str), f64> = HashMap::new();
    for (instance, value) in &engines {
        if let (Some(pid), Some(kind)) = (pid_of(instance), instance.split("engtype_").nth(1)) {
            *per_engine.entry((pid, kind)).or_default() += value;
        }
    }
    let mut busiest: HashMap<u32, f64> = HashMap::new();
    for ((pid, _), value) in per_engine {
        let best = busiest.entry(pid).or_default();
        *best = best.max(value);
    }
    let mut video: HashMap<u32, f64> = HashMap::new();
    for (instance, value) in &dedicated {
        if let Some(pid) = pid_of(instance) {
            *video.entry(pid).or_default() += value;
        }
    }
    let by_name = |per_pid: HashMap<u32, f64>| {
        let mut out: HashMap<String, (f64, u32)> = HashMap::new();
        for (pid, value) in per_pid {
            if let Some(name) = names.get(&pid) {
                let row = out.entry(name.clone()).or_default();
                row.0 += value;
                row.1 += 1;
            }
        }
        out
    };

    json!({
        "cpu": top(cpu, 0.1),
        "memory": top(ram, 1.0),
        "gpu": top(by_name(busiest), 0.1),
        "vram": top(by_name(video), 20.0 * 1048576.0),
        "ramTotal": system.total_memory(),
    })
    .to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_process_id_from_a_counter_instance() {
        assert_eq!(pid_of("pid_4321_luid_0x0_0x1_phys_0_eng_0_engtype_3D"), Some(4321));
        assert_eq!(pid_of("_Total"), None);
    }

    #[test]
    fn orders_and_trims() {
        let rows = top(HashMap::from([("a".into(), (1.0, 1)), ("b".into(), (5.0, 2)), ("c".into(), (0.01, 1))]), 0.1);
        assert_eq!(rows.len(), 2);
        assert_eq!(rows[0]["name"], "b");
    }
}
