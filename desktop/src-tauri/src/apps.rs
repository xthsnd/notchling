//! Installed apps for the quick launcher.

use serde::Serialize;
use std::path::PathBuf;
use std::sync::Mutex;

#[derive(Serialize, Clone)]
pub struct App {
    pub name: String,
    pub path: String,
}

/// The last list sent to the UI; only these entries can be launched.
#[derive(Default)]
pub struct Index(pub Mutex<Vec<App>>);

fn walk(dir: PathBuf, ext: &str, depth: u8, out: &mut Vec<PathBuf>) {
    let Ok(entries) = std::fs::read_dir(dir) else { return };
    for e in entries.flatten() {
        let p = e.path();
        if p.extension().is_some_and(|x| x.eq_ignore_ascii_case(ext)) {
            out.push(p);
        } else if depth > 0 && p.is_dir() {
            walk(p, ext, depth - 1, out);
        }
    }
}

#[cfg(not(target_os = "linux"))]
fn stem(p: &std::path::Path) -> String {
    p.file_stem().map(|s| s.to_string_lossy().to_string()).unwrap_or_default()
}

#[cfg(windows)]
fn scan() -> Vec<App> {
    let mut files = Vec::new();
    for var in ["ProgramData", "APPDATA"] {
        if let Some(base) = std::env::var_os(var) {
            walk(PathBuf::from(base).join(r"Microsoft\Windows\Start Menu\Programs"), "lnk", 4, &mut files);
        }
    }
    files
        .iter()
        .map(|p| App { name: stem(p), path: p.to_string_lossy().to_string() })
        .filter(|a| !a.name.to_lowercase().contains("uninstall"))
        .collect()
}

#[cfg(target_os = "macos")]
fn scan() -> Vec<App> {
    let mut files = Vec::new();
    for d in ["/Applications", "/System/Applications"] {
        walk(PathBuf::from(d), "app", 1, &mut files);
    }
    files.iter().map(|p| App { name: stem(p), path: p.to_string_lossy().to_string() }).collect()
}

#[cfg(target_os = "linux")]
fn scan() -> Vec<App> {
    let home = PathBuf::from(std::env::var_os("HOME").unwrap_or_default());
    let mut files = Vec::new();
    // User entries first: they override system ones with the same id.
    for d in [
        home.join(".local/share/applications"),
        home.join(".local/share/flatpak/exports/share/applications"),
        "/var/lib/flatpak/exports/share/applications".into(),
        "/var/lib/snapd/desktop/applications".into(),
        "/usr/local/share/applications".into(),
        "/usr/share/applications".into(),
    ] {
        walk(d, "desktop", 1, &mut files);
    }
    files
        .iter()
        .filter_map(|p| {
            let text = std::fs::read_to_string(p).ok()?;
            // Only the main section: later ones describe extra actions.
            let main: Vec<&str> =
                text.lines().skip_while(|l| l.trim() != "[Desktop Entry]").skip(1).take_while(|l| !l.starts_with('[')).collect();
            let get = |k: &str| main.iter().find_map(|l| l.strip_prefix(k)?.trim_start().strip_prefix('=')).map(str::trim);
            if get("NoDisplay") == Some("true") || get("Hidden") == Some("true") || get("Type") != Some("Application") {
                return None;
            }
            Some(App { name: get("Name")?.to_string(), path: p.to_string_lossy().to_string() })
        })
        .collect()
}

pub fn list(index: &Index) -> Vec<App> {
    let mut seen = std::collections::HashSet::new();
    let mut apps = scan();
    apps.retain(|a| !a.name.is_empty() && seen.insert(a.name.to_lowercase()));
    *index.0.lock().unwrap() = apps.clone();
    apps
}

/// Starts a `.desktop` entry without the AppImage's own library paths leaking into it.
#[cfg(target_os = "linux")]
pub fn launch(path: &str) -> Result<(), String> {
    let id = std::path::Path::new(path).file_name().ok_or("bad path")?;
    let mut cmd = std::process::Command::new("gtk-launch");
    cmd.arg(id);
    if std::env::var_os("APPIMAGE").is_some() {
        for v in ["LD_LIBRARY_PATH", "GTK_PATH", "GTK_EXE_PREFIX", "GTK_DATA_PREFIX", "GDK_PIXBUF_MODULE_FILE", "GIO_MODULE_DIR", "PYTHONHOME", "PYTHONPATH"] {
            cmd.env_remove(v);
        }
    }
    let mut child = cmd.spawn().map_err(|e| e.to_string())?;
    std::thread::spawn(move || child.wait());
    Ok(())
}
