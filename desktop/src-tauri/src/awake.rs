//! Keeps the computer and its screen awake while switched on. Ends with the app.

use std::sync::Mutex;

#[derive(Default)]
pub struct Awake(Mutex<Option<imp::Guard>>);

impl Awake {
    pub fn set(&self, on: bool) -> Result<(), String> {
        let mut g = self.0.lock().unwrap();
        if !on {
            *g = None;
        } else if g.is_none() {
            *g = Some(imp::Guard::new()?);
        }
        Ok(())
    }
}

#[cfg(windows)]
mod imp {
    use std::sync::mpsc::{channel, RecvTimeoutError, Sender};
    use std::time::Duration;
    use windows::Win32::System::Power::{SetThreadExecutionState, ES_DISPLAY_REQUIRED, ES_SYSTEM_REQUIRED};

    /// Resets the idle timers twice a minute until dropped.
    pub struct Guard(#[allow(dead_code)] Sender<()>);

    impl Guard {
        pub fn new() -> Result<Self, String> {
            let (tx, rx) = channel::<()>();
            std::thread::spawn(move || loop {
                unsafe { SetThreadExecutionState(ES_SYSTEM_REQUIRED | ES_DISPLAY_REQUIRED) };
                if rx.recv_timeout(Duration::from_secs(30)) != Err(RecvTimeoutError::Timeout) {
                    break;
                }
            });
            Ok(Guard(tx))
        }
    }
}

#[cfg(target_os = "linux")]
mod imp {
    use dbus::blocking::Connection;
    use std::process::{Child, Command, Stdio};
    use std::time::Duration;

    /// Two locks: the desktop's screensaver (released when the D-Bus connection closes)
    /// and logind sleep (released when `cat` sees its stdin close, even if we crash).
    pub struct Guard {
        _screen: Option<Connection>,
        sleep: Option<Child>,
    }

    fn screen() -> Result<Connection, dbus::Error> {
        let c = Connection::new_session()?;
        {
            let p = c.with_proxy("org.freedesktop.ScreenSaver", "/org/freedesktop/ScreenSaver", Duration::from_secs(2));
            let _: (u32,) = p.method_call("org.freedesktop.ScreenSaver", "Inhibit", ("Notchling", "Keep awake"))?;
        }
        Ok(c)
    }

    impl Guard {
        pub fn new() -> Result<Self, String> {
            let screen = screen();
            let sleep = Command::new("systemd-inhibit")
                .args(["--what=idle:sleep", "--who=Notchling", "--why=Keep awake", "cat"])
                .stdin(Stdio::piped())
                .stdout(Stdio::null())
                .spawn()
                .ok();
            match (screen, sleep) {
                (Err(e), None) => Err(e.to_string()),
                (screen, sleep) => Ok(Guard { _screen: screen.ok(), sleep }),
            }
        }
    }

    impl Drop for Guard {
        fn drop(&mut self) {
            if let Some(mut c) = self.sleep.take() {
                drop(c.stdin.take());
                std::thread::spawn(move || c.wait());
            }
        }
    }
}

#[cfg(target_os = "macos")]
mod imp {
    use std::process::{Child, Command};
    pub struct Guard(Child);
    impl Guard {
        pub fn new() -> Result<Self, String> {
            let pid = std::process::id().to_string();
            Command::new("caffeinate").args(["-d", "-w", &pid]).spawn().map(Guard).map_err(|e| e.to_string())
        }
    }
    impl Drop for Guard {
        fn drop(&mut self) {
            let _ = self.0.kill();
            let _ = self.0.wait();
        }
    }
}
