# Notchling ✨

> *A tiny creature that moved into your MacBook's notch – and brought Claude with it.*

A smart, playful **Dynamic-Island-style notch app for macOS** with built-in **Claude AI**, live lyrics, a file shelf, focus tools – and **Notchi**, a tiny mascot that reflects everything that's going on.

English by default, Hungarian included (⚙︎ → General → Language).

## Features

**🎵 Music**
- Detects Apple Music & Spotify: title, artist, artwork, progress
- Play/pause, skip, seek, volume, copy “now playing”, ask Claude about the song
- **Live synced lyrics** ([LRCLIB](https://lrclib.net)) – centred in the top bar (or below the notch on notched Macs)
- Visualizer styles: bars, wave, dots
- Shazam button and today's listening history

**✨ Claude**
- Streaming chat in the notch, model picker (Opus 5.5 / Sonnet 5.5 / Haiku 5.5)
- Personalities (chill, hype, sarcastic, pro, poet, pirate), reply length, custom instructions
- Tools: music control, search, timers, reminders, tasks, notes, keep-awake, weather, calendar, system status, listening stats, mascot emotes
- Attach images, PDFs, text files – or **ask about your screen**
- Dictation and global hotkeys

**📥 Shelf** – drop files on the notch, drag them out, AirDrop, ask Claude; clipboard history with pins and Claude actions

**📅 Today / Focus** – weather (Open-Meteo), upcoming events, Mac stats, daily stats, pomodoro timer, task list

**🧰 Tools** (⌃⌥K / Ctrl+Alt+K)
- **Quick bar:** type and press Enter
  - `20% of 1250`, `12*(3+4)^2` – calculator
  - `5 ft in m`, `100 usd in eur` – units and currencies (ECB rates via [frankfurter.dev](https://frankfurter.dev))
  - `call mom in 20 min`, `18:30 dinner`, `tomorrow 9:00 gym` – reminders, with snooze
  - `timer 10 tea`, `todo buy milk`, `note …`, `qr …`, an app's name, a web address – or just ask Claude
- **Grab text** from anywhere on the screen, offline (macOS, Windows)
- **Keep awake**, optionally for a limited time
- **Color picker** (macOS, Windows), **QR code** from the clipboard, **camera mirror** (macOS, Windows)
- Scratchpad notes, world clock, water counter with optional nudges

**🔔 Pop-ups** – new song, charger & low battery, timer done, event in 5 minutes, break and custom reminders, Claude replies, level-ups

**🐣 Notchi** – moods mirror the app (dancing, thinking, talking, focused, sleeping…), custom name, **color** (from album art or your own), body shape, eye style, unlockable accessories 😎🎀🧢🎧🎉👑😇, XP & levels, pet it!

## Shortcuts

| Keys | Action |
|---|---|
| ⌃⌥Space | Claude chat |
| ⌃⌥N | Open / close the notch |
| ⌃⌥K | Tools / quick bar |
| ⌃⌥T | Grab text from the screen (not on Linux) |
| ⌃⌥P | Play / pause |
| Esc | Close |

## Requirements

- macOS 15+ (notched MacBooks look best; other displays get a virtual notch)
- Xcode / Swift 6 toolchain

## Download

Grab **Notchling-x.y.z-macOS.zip** from [Releases](https://github.com/xthsnd/notchling/releases/latest), unzip, and move `Notchling.app` to Applications.

The app is not notarized, so macOS blocks the first launch. Either right-click the app → **Open** → **Open**, or run:

```bash
xattr -dr com.apple.quarantine /Applications/Notchling.app
```

## Windows & Linux

A cross-platform version lives in [`desktop/`](desktop) (Tauri 2: Rust + Svelte). Instead of the notch it shows a floating **island** at the top centre of the screen, with the same Notchi, live lyrics, Claude, shelf, clipboard history, focus timer, tasks and weather.

- **Windows 10/11:** download the `.exe` (or `.msi`) installer from [Releases](https://github.com/xthsnd/notchling/releases/latest). Music works with anything that shows up in the Windows media flyout (Spotify, browsers, Media Player, …). SmartScreen may warn on first run because the installer is not code-signed: *More info → Run anyway*.
- **Linux:** `.AppImage`, `.deb` or `.rpm` from Releases. Music works with any MPRIS player. On GNOME Wayland the island can't pin itself to the top of the screen; X11 and KDE are fine.
- Shortcuts: **Ctrl+Alt+Space** Claude · **Ctrl+Alt+N** open/close · **Ctrl+Alt+K** tools · **Ctrl+Alt+P** play/pause.
- Not available there: Shazam and calendar. On Linux also no text grab, color picker or mirror.

Build it yourself:

```bash
cd desktop
npm install
npm run tauri build
```

## Build from source (macOS)

```bash
git clone https://github.com/xthsnd/notchling.git
cd notchling
./build-app.sh            # or ./build-app.sh --universal
open Notchling.app
```

Notchling lives in the notch and the menu bar (✨), with no Dock icon.

## Claude setup

Notchling uses the [Claude API](https://platform.claude.com). Either:

1. **Sign in without a key:** install the `ant` CLI and run `ant auth login` (Claude Console account), or
2. **API key:** paste it in ⚙︎ → Claude (stored in the macOS Keychain).

Usage is billed to your Claude Console account.

## Privacy

- Claude only receives what you type or attach, plus a short context line (time, current song). Screenshots are only taken when you press the button.
- Lyrics: song title/artist/album are sent to LRCLIB (can be turned off).
- Weather: only the city you enter is sent to Open-Meteo.
- Clipboard history stays in memory and skips password-manager content (can be turned off).
- Tasks, shelf, history and settings are stored locally in `UserDefaults`.

## Known limitations

- Shazam (ShazamKit) needs a build signed with an Apple Developer account; ad-hoc builds show an error.
- Only the Music and Spotify desktop apps are detected (not browser playback).
- macOS asks again for Screen Recording / Automation permissions after each ad-hoc rebuild.

## License

[MIT](LICENSE)
