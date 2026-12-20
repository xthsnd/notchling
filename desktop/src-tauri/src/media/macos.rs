use super::{now_ms, MediaInfo};

pub fn init_thread() {}

fn osascript(script: &str) -> Option<String> {
    let out = std::process::Command::new("osascript").args(["-e", script]).output().ok()?;
    out.status.success().then(|| String::from_utf8_lossy(&out.stdout).trim().to_string())
}

const SEP: &str = "|#|";

fn query(app: &str) -> Option<MediaInfo> {
    let (dur, art) = if app == "Spotify" {
        ("(duration of current track) / 1000", "artwork url of current track")
    } else {
        ("duration of current track", "\"\"")
    };
    let script = format!(
        "if application \"{app}\" is running then
            tell application \"{app}\"
                if player state is stopped then return \"stopped\"
                set s to \"paused\"
                if player state is playing then set s to \"playing\"
                return s & \"{SEP}\" & (name of current track) & \"{SEP}\" & (artist of current track) & \"{SEP}\" & (album of current track) & \"{SEP}\" & ({dur}) & \"{SEP}\" & (player position) & \"{SEP}\" & ({art})
            end tell
        end if
        return \"stopped\""
    );
    let out = osascript(&script)?;
    let parts: Vec<&str> = out.split(SEP).collect();
    if parts.len() < 7 {
        return None;
    }
    let num = |s: &str| s.replace(',', ".").trim().parse::<f64>().unwrap_or(0.0);
    Some(MediaInfo {
        source: app.into(),
        playing: parts[0] == "playing",
        title: parts[1].into(),
        artist: parts[2].into(),
        album: parts[3].into(),
        duration: num(parts[4]),
        position: num(parts[5]),
        sampled_at: now_ms(),
        can_seek: true,
    })
}

fn current() -> Option<(MediaInfo, &'static str)> {
    let mut paused = None;
    for app in ["Spotify", "Music"] {
        if let Some(i) = query(app) {
            if i.playing {
                return Some((i, app));
            }
            paused.get_or_insert((i, app));
        }
    }
    paused
}

pub fn snapshot() -> Option<MediaInfo> {
    current().map(|c| c.0)
}

pub fn artwork() -> Option<String> {
    let (_, app) = current()?;
    if app != "Spotify" {
        return None;
    }
    let url = osascript("tell application \"Spotify\" to return artwork url of current track")?;
    url.starts_with("https://").then_some(url)
}

pub fn control(action: &str) -> Result<(), String> {
    let app = current().map(|c| c.1).unwrap_or("Spotify");
    let verb = match action {
        "play_pause" => "playpause",
        "next" => "next track",
        "previous" => "previous track",
        _ => return Ok(()),
    };
    osascript(&format!("tell application \"{app}\" to {verb}")).map(|_| ()).ok_or("failed".into())
}

pub fn seek(seconds: f64) -> Result<(), String> {
    let app = current().map(|c| c.1).ok_or("no player")?;
    osascript(&format!("tell application \"{app}\" to set player position to {}", seconds.max(0.0) as i64))
        .map(|_| ())
        .ok_or("failed".into())
}
