//! Now-playing information and controls, per platform:
//! Windows: System Media Transport Controls (any app that shows in the volume flyout).
//! Linux:   MPRIS over D-Bus (Spotify, browsers, VLC, Rhythmbox, …).
//! macOS:   Spotify / Music via AppleScript (for development; the native app is better).

use serde::Serialize;

#[derive(Serialize, Clone, Debug, PartialEq)]
pub struct MediaInfo {
    pub source: String,
    pub title: String,
    pub artist: String,
    pub album: String,
    pub playing: bool,
    /// seconds
    pub position: f64,
    /// seconds, 0 if unknown
    pub duration: f64,
    /// unix ms when `position` was sampled
    pub sampled_at: f64,
    pub can_seek: bool,
}

pub fn now_ms() -> f64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as f64)
        .unwrap_or(0.0)
}

#[cfg(windows)]
mod windows_impl;
#[cfg(windows)]
pub use windows_impl::*;

#[cfg(target_os = "linux")]
mod linux;
#[cfg(target_os = "linux")]
pub use linux::*;

#[cfg(target_os = "macos")]
mod macos;
#[cfg(target_os = "macos")]
pub use macos::*;
