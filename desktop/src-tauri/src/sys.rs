//! CPU and memory usage.

use serde::Serialize;
use std::sync::Mutex;
use sysinfo::System;

#[derive(Serialize)]
pub struct Snapshot {
    pub cpu: f32,
    pub memory: f32,
    pub uptime_minutes: u64,
}

pub struct Stats(Mutex<System>);

impl Default for Stats {
    fn default() -> Self {
        let mut s = System::new();
        s.refresh_cpu_usage();
        s.refresh_memory();
        Stats(Mutex::new(s))
    }
}

impl Stats {
    pub fn snapshot(&self) -> Snapshot {
        let mut s = self.0.lock().unwrap();
        s.refresh_cpu_usage();
        s.refresh_memory();
        let total = s.total_memory().max(1) as f32;
        Snapshot {
            cpu: s.global_cpu_usage() / 100.0,
            memory: s.used_memory() as f32 / total,
            uptime_minutes: System::uptime() / 60,
        }
    }
}
