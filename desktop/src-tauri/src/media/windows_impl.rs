use super::{now_ms, MediaInfo};
use base64::Engine;
use windows::core::Result as WinResult;
use windows::Media::Control::{
    GlobalSystemMediaTransportControlsSession as Session,
    GlobalSystemMediaTransportControlsSessionManager as Manager,
    GlobalSystemMediaTransportControlsSessionPlaybackStatus as Status,
};
use windows::Storage::Streams::DataReader;

/// WinRT needs the thread initialised once.
pub fn init_thread() {
    unsafe {
        let _ = windows::Win32::System::WinRT::RoInitialize(windows::Win32::System::WinRT::RO_INIT_MULTITHREADED);
    }
}

fn session() -> WinResult<Session> {
    let manager = Manager::RequestAsync()?.get()?;
    manager.GetCurrentSession()
}

/// 100-ns ticks since 1601 → unix ms
fn filetime_to_unix_ms(ticks: i64) -> f64 {
    (ticks - 116_444_736_000_000_000) as f64 / 10_000.0
}

pub fn snapshot() -> Option<MediaInfo> {
    let s = session().ok()?;
    let props = s.TryGetMediaPropertiesAsync().ok()?.get().ok()?;
    let title = props.Title().ok()?.to_string();
    if title.is_empty() {
        return None;
    }
    let mut artist = props.Artist().map(|a| a.to_string()).unwrap_or_default();
    if artist.is_empty() {
        artist = props.AlbumArtist().map(|a| a.to_string()).unwrap_or_default();
    }
    let album = props.AlbumTitle().map(|a| a.to_string()).unwrap_or_default();
    let info = s.GetPlaybackInfo().ok()?;
    let playing = info.PlaybackStatus().ok()? == Status::Playing;
    let can_seek = info
        .Controls()
        .and_then(|c| c.IsPlaybackPositionEnabled())
        .unwrap_or(false);
    let tl = s.GetTimelineProperties().ok()?;
    let position = tl.Position().map(|t| t.Duration as f64 / 1e7).unwrap_or(0.0);
    let duration = tl.EndTime().map(|t| t.Duration as f64 / 1e7).unwrap_or(0.0);
    let sampled_at = tl
        .LastUpdatedTime()
        .map(|t| filetime_to_unix_ms(t.UniversalTime))
        .ok()
        .filter(|t| *t > 0.0)
        .unwrap_or_else(now_ms);
    let source = s.SourceAppUserModelId().map(|s| s.to_string()).unwrap_or_default();
    let source = pretty_source(&source);
    Some(MediaInfo { source, title, artist, album, playing, position, duration, sampled_at, can_seek })
}

fn pretty_source(id: &str) -> String {
    let lower = id.to_lowercase();
    for (needle, name) in [
        ("spotify", "Spotify"),
        ("chrome", "Chrome"),
        ("msedge", "Edge"),
        ("firefox", "Firefox"),
        ("zunemusic", "Media Player"),
        ("applemusic", "Apple Music"),
        ("vlc", "VLC"),
        ("tidal", "TIDAL"),
        ("deezer", "Deezer"),
    ] {
        if lower.contains(needle) {
            return name.into();
        }
    }
    id.rsplit(['\\', '!', '.']).find(|p| !p.is_empty() && *p != "exe").unwrap_or(id).to_string()
}

pub fn artwork() -> Option<String> {
    let s = session().ok()?;
    let props = s.TryGetMediaPropertiesAsync().ok()?.get().ok()?;
    let thumb = props.Thumbnail().ok()?;
    let stream = thumb.OpenReadAsync().ok()?.get().ok()?;
    let size = stream.Size().ok()? as u32;
    if size == 0 || size > 8 * 1024 * 1024 {
        return None;
    }
    let mime = stream.ContentType().map(|m| m.to_string()).unwrap_or_default();
    let reader = DataReader::CreateDataReader(&stream).ok()?;
    reader.LoadAsync(size).ok()?.get().ok()?;
    let mut buf = vec![0u8; size as usize];
    reader.ReadBytes(&mut buf).ok()?;
    let mime = if mime.starts_with("image/") { mime } else { "image/png".into() };
    Some(format!("data:{};base64,{}", mime, base64::engine::general_purpose::STANDARD.encode(buf)))
}

fn with_session<F: FnOnce(Session) -> WinResult<bool> + Send + 'static>(f: F) -> Result<(), String> {
    std::thread::spawn(move || {
        init_thread();
        let s = session().map_err(|e| e.to_string())?;
        f(s).map_err(|e| e.to_string()).map(|_| ())
    })
    .join()
    .map_err(|_| "media thread panicked".to_string())?
}

pub fn control(action: &str) -> Result<(), String> {
    let action = action.to_string();
    with_session(move |s| match action.as_str() {
        "play_pause" => s.TryTogglePlayPauseAsync()?.get(),
        "next" => s.TrySkipNextAsync()?.get(),
        "previous" => s.TrySkipPreviousAsync()?.get(),
        _ => Ok(false),
    })
}

pub fn seek(seconds: f64) -> Result<(), String> {
    with_session(move |s| s.TryChangePlaybackPositionAsync((seconds.max(0.0) * 1e7) as i64)?.get())
}
