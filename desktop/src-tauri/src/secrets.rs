//! API key in the OS credential store (Keychain / Credential Manager / Secret Service).

const SERVICE: &str = "app.notchling.desktop";
const ACCOUNT: &str = "anthropic-api-key";

fn entry() -> Result<keyring::Entry, String> {
    keyring::Entry::new(SERVICE, ACCOUNT).map_err(|e| e.to_string())
}

pub fn get() -> Option<String> {
    entry().ok()?.get_password().ok().filter(|s| !s.is_empty())
}

pub fn set(value: &str) -> Result<(), String> {
    entry()?.set_password(value.trim()).map_err(|e| e.to_string())
}

pub fn delete() -> Result<(), String> {
    match entry()?.delete_credential() {
        Ok(()) | Err(keyring::Error::NoEntry) => Ok(()),
        Err(e) => Err(e.to_string()),
    }
}

/// Runs `ant auth print-credentials --access-token` (the token never touches disk here).
pub fn ant_token() -> Option<String> {
    let mut candidates: Vec<String> = vec!["ant".into()];
    if let Some(home) = std::env::var_os("HOME").or_else(|| std::env::var_os("USERPROFILE")) {
        let home = std::path::PathBuf::from(home);
        candidates.push(home.join("go/bin/ant").to_string_lossy().into());
        candidates.push(home.join(".local/bin/ant").to_string_lossy().into());
    }
    candidates.push("/opt/homebrew/bin/ant".into());
    candidates.push("/usr/local/bin/ant".into());
    for bin in candidates {
        let mut cmd = std::process::Command::new(&bin);
        cmd.args(["auth", "print-credentials", "--access-token"]);
        #[cfg(windows)]
        {
            use std::os::windows::process::CommandExt;
            cmd.creation_flags(0x0800_0000); // CREATE_NO_WINDOW
        }
        if let Ok(out) = cmd.output() {
            if out.status.success() {
                let token = String::from_utf8_lossy(&out.stdout).trim().to_string();
                if !token.is_empty() && !token.contains(' ') {
                    return Some(token);
                }
            }
        }
    }
    None
}
