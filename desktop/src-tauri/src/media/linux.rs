use super::{now_ms, MediaInfo};
use base64::Engine;
use mpris::{PlaybackStatus, Player, PlayerFinder};
use std::time::Duration;

pub fn init_thread() {}

fn player() -> Option<Player> {
    PlayerFinder::new().ok()?.find_active().ok()
}

pub fn snapshot() -> Option<MediaInfo> {
    let p = player()?;
    let md = p.get_metadata().ok()?;
    let title = md.title()?.to_string();
    if title.is_empty() {
        return None;
    }
    let artist = md.artists().map(|a| a.join(", ")).unwrap_or_default();
    let album = md.album_name().unwrap_or("").to_string();
    let duration = md.length().map(|d| d.as_secs_f64()).unwrap_or(0.0);
    let playing = matches!(p.get_playback_status(), Ok(PlaybackStatus::Playing));
    let position = p.get_position().map(|d| d.as_secs_f64()).unwrap_or(0.0);
    let can_seek = p.can_seek().unwrap_or(false);
    Some(MediaInfo {
        source: p.identity().to_string(),
        title,
        artist,
        album,
        playing,
        position,
        duration,
        sampled_at: now_ms(),
        can_seek,
    })
}

pub fn artwork() -> Option<String> {
    let p = player()?;
    let md = p.get_metadata().ok()?;
    let url = md.art_url()?.to_string();
    if let Some(path) = url.strip_prefix("file://") {
        let path = percent_decode(path);
        let bytes = std::fs::read(&path).ok()?;
        if bytes.len() > 8 * 1024 * 1024 {
            return None;
        }
        let mime = if path.to_lowercase().ends_with(".png") { "image/png" } else { "image/jpeg" };
        return Some(format!("data:{};base64,{}", mime, base64::engine::general_purpose::STANDARD.encode(bytes)));
    }
    if url.starts_with("https://") || url.starts_with("http://") {
        return Some(url);
    }
    None
}

fn percent_decode(s: &str) -> String {
    let bytes = s.as_bytes();
    let mut out = Vec::with_capacity(bytes.len());
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'%' && i + 2 < bytes.len() {
            if let Ok(b) = u8::from_str_radix(&s[i + 1..i + 3], 16) {
                out.push(b);
                i += 3;
                continue;
            }
        }
        out.push(bytes[i]);
        i += 1;
    }
    String::from_utf8_lossy(&out).into_owned()
}

pub fn control(action: &str) -> Result<(), String> {
    let p = player().ok_or("no player")?;
    let r = match action {
        "play_pause" => p.play_pause(),
        "next" => p.next(),
        "previous" => p.previous(),
        _ => return Ok(()),
    };
    r.map_err(|e| e.to_string())
}

pub fn seek(seconds: f64) -> Result<(), String> {
    let p = player().ok_or("no player")?;
    let md = p.get_metadata().map_err(|e| e.to_string())?;
    let id = md.track_id().ok_or("no track id")?;
    p.set_position(id, &Duration::from_secs_f64(seconds.max(0.0))).map_err(|e| e.to_string())
}
