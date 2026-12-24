//! Notchling for Windows & Linux (and macOS for development).
//! The window is a transparent strip at the top-centre of the screen. A small
//! "island" inside it is drawn by the web UI; everything outside the island is
//! click-through, decided by polling the cursor against the island's rectangle.

mod apps;
mod awake;
mod media;
#[cfg(windows)]
mod ocr;
mod secrets;
mod sys;

use std::sync::Mutex;
use std::time::Duration;

use base64::Engine;
use serde::Serialize;
use tauri::menu::{Menu, MenuItem, PredefinedMenuItem};
use tauri::tray::TrayIconBuilder;
use tauri::{AppHandle, Emitter, Manager, PhysicalPosition};
use tauri_plugin_clipboard_manager::ClipboardExt;
use tauri_plugin_global_shortcut::{Code, GlobalShortcutExt, Modifiers, Shortcut, ShortcutState};
use tauri_plugin_opener::OpenerExt;

#[derive(Default, Clone, Copy)]
struct Rect {
    x: f64,
    y: f64,
    w: f64,
    h: f64,
}

#[derive(Default)]
struct Shared {
    hit: Mutex<Rect>,
    last_clipboard: Mutex<String>,
}

// ---------- commands ----------

/// The island's rectangle in CSS pixels, relative to the window.
#[tauri::command]
fn set_hit_rect(state: tauri::State<Shared>, x: f64, y: f64, w: f64, h: f64) {
    *state.hit.lock().unwrap() = Rect { x, y, w, h };
}

#[tauri::command]
fn focus_window(app: AppHandle) {
    if let Some(w) = app.get_webview_window("main") {
        let _ = w.set_ignore_cursor_events(false);
        let _ = w.set_focus();
    }
}

#[tauri::command]
fn media_control(action: String) -> Result<(), String> {
    media::control(&action)
}

#[tauri::command]
fn media_seek(seconds: f64) -> Result<(), String> {
    media::seek(seconds)
}

#[tauri::command]
fn secret_get() -> Option<String> {
    secrets::get()
}

#[tauri::command]
fn secret_set(value: String) -> Result<(), String> {
    secrets::set(&value)
}

#[tauri::command]
fn secret_delete() -> Result<(), String> {
    secrets::delete()
}

/// A short-lived access token from `ant auth login`, if the CLI is installed and signed in.
#[tauri::command]
async fn ant_token() -> Option<String> {
    secrets::ant_token()
}

#[tauri::command]
fn system_stats(state: tauri::State<sys::Stats>) -> sys::Snapshot {
    state.snapshot()
}

#[derive(Serialize)]
struct FileData {
    name: String,
    mime: String,
    size: u64,
    base64: Option<String>,
}

/// Reads a dropped file for Claude (max 20 MB) or just describes it.
#[tauri::command]
fn read_file(path: String, with_data: bool) -> Result<FileData, String> {
    let p = std::path::Path::new(&path);
    let meta = std::fs::metadata(p).map_err(|e| e.to_string())?;
    let name = p.file_name().map(|n| n.to_string_lossy().to_string()).unwrap_or_default();
    let ext = p.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default();
    let mime = match ext.as_str() {
        "png" => "image/png",
        "jpg" | "jpeg" => "image/jpeg",
        "gif" => "image/gif",
        "webp" => "image/webp",
        "pdf" => "application/pdf",
        "txt" | "md" | "csv" | "json" | "js" | "ts" | "py" | "rs" | "swift" | "html" | "css" | "xml" | "yaml"
        | "yml" | "toml" | "log" | "c" | "cpp" | "h" | "java" | "kt" | "go" | "rb" | "sh" => "text/plain",
        _ => "application/octet-stream",
    }
    .to_string();
    let base64 = if with_data && meta.len() <= 20 * 1024 * 1024 && meta.is_file() {
        let bytes = std::fs::read(p).map_err(|e| e.to_string())?;
        Some(base64::engine::general_purpose::STANDARD.encode(bytes))
    } else {
        None
    };
    Ok(FileData { name, mime, size: meta.len(), base64 })
}

#[tauri::command]
fn open_path(app: AppHandle, path: String) -> Result<(), String> {
    app.opener().open_path(path, None::<&str>).map_err(|e| e.to_string())
}

#[tauri::command]
fn reveal_path(app: AppHandle, path: String) -> Result<(), String> {
    app.opener().reveal_item_in_dir(path).map_err(|e| e.to_string())
}

#[tauri::command]
fn open_url(app: AppHandle, url: String) -> Result<(), String> {
    if !(url.starts_with("https://") || url.starts_with("http://")) {
        return Err("only http(s) links".into());
    }
    app.opener().open_url(url, None::<&str>).map_err(|e| e.to_string())
}

#[tauri::command]
fn copy_text(app: AppHandle, state: tauri::State<Shared>, text: String) -> Result<(), String> {
    *state.last_clipboard.lock().unwrap() = text.clone();
    app.clipboard().write_text(text).map_err(|e| e.to_string())
}

#[tauri::command]
fn clipboard_text(app: AppHandle) -> Option<String> {
    app.clipboard().read_text().ok()
}

#[tauri::command]
fn platform() -> &'static str {
    std::env::consts::OS
}

#[tauri::command]
fn keep_awake(state: tauri::State<awake::Awake>, on: bool) -> Result<(), String> {
    state.set(on)
}

#[tauri::command(async)]
fn list_apps(index: tauri::State<apps::Index>) -> Vec<apps::App> {
    apps::list(&index)
}

/// Starts an app from the last `list_apps` result (never an arbitrary path).
#[tauri::command(async)]
fn launch_app(app: AppHandle, index: tauri::State<apps::Index>, path: String) -> Result<(), String> {
    if !index.0.lock().unwrap().iter().any(|a| a.path == path) {
        return Err("unknown app".into());
    }
    #[cfg(target_os = "linux")]
    {
        let _ = app;
        apps::launch(&path)
    }
    #[cfg(not(target_os = "linux"))]
    app.opener().open_path(path, None::<&str>).map_err(|e| e.to_string())
}

/// Lets the user select part of the screen and returns the text in it (Windows only).
/// `None` = cancelled.
#[tauri::command(async)]
fn grab_text(app: AppHandle) -> Result<Option<String>, String> {
    #[cfg(windows)]
    {
        if !ocr::snip()? {
            return Ok(None);
        }
        // Something other than an image was copied meanwhile: treat it as cancelled.
        let Ok(img) = app.clipboard().read_image() else { return Ok(None) };
        ocr::recognize(img.rgba(), img.width(), img.height()).map(Some).map_err(|e| e.to_string())
    }
    #[cfg(not(windows))]
    {
        let _ = app;
        Err("not available on this system".into())
    }
}

#[tauri::command]
fn quit(app: AppHandle) {
    app.exit(0);
}

// ---------- background loops ----------

fn place_window(app: &AppHandle) {
    let Some(win) = app.get_webview_window("main") else { return };
    let monitor = win.primary_monitor().ok().flatten().or_else(|| win.current_monitor().ok().flatten());
    if let (Some(m), Ok(size)) = (monitor, win.outer_size()) {
        let x = m.position().x + (m.size().width as i32 - size.width as i32) / 2;
        let _ = win.set_position(PhysicalPosition::new(x, m.position().y));
    }
    let _ = win.set_ignore_cursor_events(true);
    let _ = win.show();
}

/// Makes the window click-through except over the island, and reports hover.
/// Polls fast only while the cursor is near the island; far away it idles at 8 Hz.
fn hover_loop(app: AppHandle) {
    std::thread::spawn(move || {
        let mut last: Option<bool> = None;
        let mut tracking = true;
        // Window position and DPI rarely change: refresh them about once a second, not every tick.
        let mut geom: Option<(f64, f64, f64)> = None;
        let mut geom_age = 0u32;
        let mut near = true;
        loop {
            std::thread::sleep(Duration::from_millis(if near { 33 } else { 120 }));
            let Some(win) = app.get_webview_window("main") else { continue };
            geom_age += 1;
            if geom.is_none() || geom_age > 25 {
                geom_age = 0;
                if let (Ok(pos), Ok(scale)) = (win.outer_position(), win.scale_factor()) {
                    geom = Some((pos.x as f64, pos.y as f64, scale));
                }
            }
            let (Ok(cursor), Some((wx, wy, scale))) = (app.cursor_position(), geom) else {
                // No global cursor (e.g. some Wayland sessions): keep the window interactive
                // and let the web UI use normal mouse events.
                if tracking {
                    tracking = false;
                    let _ = win.set_ignore_cursor_events(false);
                    let _ = app.emit("tracking", false);
                }
                std::thread::sleep(Duration::from_millis(500));
                continue;
            };
            let rect = *app.state::<Shared>().hit.lock().unwrap();
            let lx = (cursor.x - wx) / scale;
            let ly = (cursor.y - wy) / scale;
            let inside = lx >= rect.x && lx <= rect.x + rect.w && ly >= rect.y - 2.0 && ly <= rect.y + rect.h;
            near = inside || (lx > rect.x - 160.0 && lx < rect.x + rect.w + 160.0 && ly < rect.y + rect.h + 140.0);
            if last != Some(inside) {
                let _ = win.set_ignore_cursor_events(!inside);
                let _ = app.emit("hover", inside);
                last = Some(inside);
            }
        }
    });
}

/// Sends media state to the UI only when something actually changed. The UI moves the
/// progress bar on its own from `sampled_at`, so steady playback costs no IPC at all.
fn media_loop(app: AppHandle) {
    std::thread::spawn(move || {
        media::init_thread();
        let mut last_key = String::new();
        let mut last_sent: Option<media::MediaInfo> = None;
        let mut quiet = 0u32;
        loop {
            let info = media::snapshot();
            let key = info.as_ref().map(|i| format!("{}|{}|{}", i.title, i.artist, i.album)).unwrap_or_default();
            let changed = match (&info, &last_sent) {
                (None, None) => false,
                (Some(a), Some(b)) => {
                    let expected = b.position + if b.playing { (a.sampled_at - b.sampled_at) / 1000.0 } else { 0.0 };
                    a.playing != b.playing
                        || a.title != b.title
                        || a.artist != b.artist
                        || (a.duration - b.duration).abs() > 0.5
                        || (a.position - expected).abs() > 1.5
                        || a.source != b.source
                }
                _ => true,
            };
            quiet += 1;
            if changed || quiet >= 15 {
                quiet = 0;
                let _ = app.emit("media", &info);
                last_sent = info.clone();
            }
            if key != last_key {
                last_key = key;
                if info.is_some() {
                    let _ = app.emit("media-art", media::artwork());
                }
            }
            // Nothing playing: check less often.
            let idle = info.as_ref().map_or(true, |i| !i.playing);
            std::thread::sleep(Duration::from_millis(if idle { 2000 } else { 1000 }));
        }
    });
}

fn clipboard_loop(app: AppHandle) {
    std::thread::spawn(move || loop {
        std::thread::sleep(Duration::from_millis(1000));
        let Ok(text) = app.clipboard().read_text() else { continue };
        if text.trim().is_empty() || text.len() > 200_000 {
            continue;
        }
        let state = app.state::<Shared>();
        let mut last = state.last_clipboard.lock().unwrap();
        if *last != text {
            *last = text.clone();
            drop(last);
            let _ = app.emit("clipboard", text);
        }
    });
}

fn setup_tray(app: &AppHandle) -> tauri::Result<()> {
    let open = MenuItem::with_id(app, "open", "Open Notchling  (Ctrl+Alt+N)", true, None::<&str>)?;
    let claude = MenuItem::with_id(app, "claude", "Claude chat  (Ctrl+Alt+Space)", true, None::<&str>)?;
    let tools = MenuItem::with_id(app, "tools", "Tools  (Ctrl+Alt+K)", true, None::<&str>)?;
    let today = MenuItem::with_id(app, "today", "Today", true, None::<&str>)?;
    let settings = MenuItem::with_id(app, "settings", "Settings…", true, None::<&str>)?;
    let quit = MenuItem::with_id(app, "quit", "Quit", true, None::<&str>)?;
    let sep = PredefinedMenuItem::separator(app)?;
    let menu = Menu::with_items(app, &[&open, &claude, &tools, &today, &settings, &sep, &quit])?;
    let mut tray = TrayIconBuilder::with_id("main").tooltip("Notchling").menu(&menu).show_menu_on_left_click(true);
    if let Some(icon) = app.default_window_icon() {
        tray = tray.icon(icon.clone());
    }
    tray.on_menu_event(|app, event| match event.id().as_ref() {
        "quit" => app.exit(0),
        id => {
            focus_window(app.clone());
            let _ = app.emit("tray", id.to_string());
        }
    })
    .build(app)?;
    Ok(())
}

pub fn run() {
    let shortcuts = [
        (Shortcut::new(Some(Modifiers::CONTROL | Modifiers::ALT), Code::Space), "claude"),
        (Shortcut::new(Some(Modifiers::CONTROL | Modifiers::ALT), Code::KeyN), "toggle"),
        (Shortcut::new(Some(Modifiers::CONTROL | Modifiers::ALT), Code::KeyP), "playpause"),
        (Shortcut::new(Some(Modifiers::CONTROL | Modifiers::ALT), Code::KeyK), "tools"),
        #[cfg(windows)] // on many Linux desktops this opens the terminal
        (Shortcut::new(Some(Modifiers::CONTROL | Modifiers::ALT), Code::KeyT), "grab"),
    ];
    let handler_shortcuts = shortcuts;

    tauri::Builder::default()
        .plugin(tauri_plugin_clipboard_manager::init())
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_autostart::init(tauri_plugin_autostart::MacosLauncher::LaunchAgent, None))
        .plugin(
            tauri_plugin_global_shortcut::Builder::new()
                .with_handler(move |app, shortcut, event| {
                    if event.state() != ShortcutState::Pressed {
                        return;
                    }
                    if let Some((_, name)) = handler_shortcuts.iter().find(|(s, _)| s == shortcut) {
                        if *name == "playpause" {
                            let _ = media::control("play_pause");
                        } else if *name != "grab" {
                            focus_window(app.clone());
                        }
                        let _ = app.emit("hotkey", name.to_string());
                    }
                })
                .build(),
        )
        .manage(Shared::default())
        .manage(sys::Stats::default())
        .manage(apps::Index::default())
        .manage(awake::Awake::default())
        .invoke_handler(tauri::generate_handler![
            set_hit_rect,
            focus_window,
            media_control,
            media_seek,
            secret_get,
            secret_set,
            secret_delete,
            ant_token,
            system_stats,
            read_file,
            open_path,
            reveal_path,
            open_url,
            copy_text,
            clipboard_text,
            platform,
            keep_awake,
            list_apps,
            launch_app,
            grab_text,
            quit
        ])
        .setup(move |app| {
            #[cfg(target_os = "macos")]
            app.set_activation_policy(tauri::ActivationPolicy::Accessory);
            let handle = app.handle().clone();
            for (s, _) in shortcuts.iter() {
                let _ = handle.global_shortcut().register(*s);
            }
            if let Err(e) = setup_tray(&handle) {
                eprintln!("tray: {e}");
            }
            place_window(&handle);
            hover_loop(handle.clone());
            media_loop(handle.clone());
            clipboard_loop(handle);
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("error while running Notchling");
}
