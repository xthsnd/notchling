import AppKit
import SwiftUI

/// The mascot's mood — it mirrors the state of the whole app.
enum Mood: Equatable {
    case sleeping, idle, dancing, thinking, talking, listening, happy, sad, focused

    var antennaColor: Color {
        switch self {
        case .sleeping: Color.gray.opacity(0.5)
        case .idle: .white
        case .dancing: Color(red: 0.35, green: 0.95, blue: 0.55)
        case .thinking, .talking: Color(red: 0.85, green: 0.47, blue: 0.34)
        case .listening: .cyan
        case .happy: .yellow
        case .sad: Color(red: 0.45, green: 0.6, blue: 1)
        case .focused: Color(red: 1, green: 0.35, blue: 0.35)
        }
    }
}

enum NotchTab: Hashable, CaseIterable {
    case home, claude, shelf, tools, toolbox, settings

    /// Tabs with text fields need keyboard focus.
    var needsKeyboard: Bool { self != .home && self != .shelf }

    @MainActor var title: String {
        switch self {
        case .home: tr("Music", "Zene")
        case .claude: "Claude"
        case .shelf: tr("Shelf", "Polc")
        case .tools: tr("Today", "Ma")
        case .toolbox: tr("Tools", "Eszköztár")
        case .settings: tr("Settings", "Beállítás")
        }
    }

    var icon: String {
        switch self {
        case .home: "music.note"
        case .claude: "sparkles"
        case .shelf: "tray.full"
        case .tools: "calendar"
        case .toolbox: "square.grid.2x2"
        case .settings: "gearshape"
        }
    }
}

/// A short "live activity" that pops out of the closed notch.
struct Peek: Equatable {
    enum Kind: Equatable {
        case track
        case battery(Int, Bool)
        case timer(String)
        case claude(String)
        case info(String, String)  // icon, text
        case levelUp(Int)
        case event(String, Date)
        case reminder(String)
        case remind(String)
        case water(Int, Int)
        case screenshot(URL, Bool)  // file, copied to clipboard
    }
    let id = UUID()
    let kind: Kind

    /// Pop-ups with a button stay put while the cursor travels to it.
    var hasButton: Bool {
        switch kind {
        case .remind, .water: true
        default: false
        }
    }
    var reminderText: String? { if case .remind(let t) = kind { t } else { nil } }
}

@Observable @MainActor
final class NotchModel {
    var isOpen = false
    var tab: NotchTab = .home { didSet { if isOpen && tab.needsKeyboard { requestKey?() } } }
    var pinned = false
    var notchSize = CGSize(width: 200, height: 32)
    var clock = Date()
    var lastInteraction = Date()
    var peek: Peek?
    var bubble: String?
    var dropTargeted = false
    var hasNotch = true
    var chatsToday = 0

    let persona = Persona()
    let music = MusicMonitor()
    let lyrics = LyricsModel()
    let chat = ChatModel()
    let shazam = ShazamModel()
    let timer = TimerModel()
    let notes = NotesModel()
    let system = SystemMonitor()
    let calendar = CalendarModel()
    let shelf = ShelfModel()
    let clipboard = ClipboardModel()
    let dictation = Dictation()
    let weather = WeatherModel()
    let screenshots = ScreenshotWatcher()
    let toolbox = ToolboxModel()

    private var transientMood: Mood?
    @ObservationIgnored private var flashToken = UUID()
    @ObservationIgnored private var peekToken = UUID()
    @ObservationIgnored private var bubbleToken = UUID()
    @ObservationIgnored private var hoverStart: Date?
    @ObservationIgnored private var leaveStart: Date?
    @ObservationIgnored var requestKey: (() -> Void)?
    @ObservationIgnored var resignKey: (() -> Void)?
    @ObservationIgnored private var lastBreak = Date()
    @ObservationIgnored private var alertedEvents: Set<String> = []
    @ObservationIgnored private var lastBatteryAlert = 101

    let openSize = CGSize(width: 740, height: 330)
    let wing: CGFloat = 44

    var closedWidth: CGFloat { notchSize.width + 2 * wing }

    var look: MascotLook {
        MascotLook(tint: persona.colorFromAlbum ? music.tint : persona.customColor,
                   accessory: persona.accessory, shape: persona.shape, eyes: persona.eyes)
    }

    /// The lyric line currently shown in the closed notch (updated ~30×/s, set only on change).
    var lyricLine: String?
    @ObservationIgnored var lyricLineStart = Date()
    /// Widest the closed notch gets for lyrics; longer lines scroll.
    let maxLyricWidth: CGFloat = 400

    private var liveLyricsOn: Bool { persona.liveLyrics && music.isPlaying && lyrics.hasSynced && peek == nil }

    /// Lyrics in the top row, centred (default when there is no physical notch).
    var showsLyricsInline: Bool {
        guard liveLyricsOn else { return false }
        switch persona.lyricsPosition {
        case .top: return true
        case .below: return false
        case .auto: return !hasNotch
        }
    }

    var showsLyricsStrip: Bool { liveLyricsOn && !showsLyricsInline }

    func updateLyricLine() {
        let line = liveLyricsOn ? (lyrics.line(at: music.currentPosition()) ?? "♪") : nil
        if line != lyricLine {
            lyricLine = line
            lyricLineStart = Date()
        }
    }

    static let lyricFont: NSFont = {
        let base = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        return NSFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: 12.5) ?? base
    }()

    static func lyricWidth(_ s: String) -> CGFloat {
        ceil((s as NSString).size(withAttributes: [.font: lyricFont]).width)
    }

    var closedSize: CGSize {
        if peek != nil { return CGSize(width: max(closedWidth + 150, 440), height: notchSize.height + 52) }
        let text = Self.lyricWidth(lyricLine ?? "♪")
        if showsLyricsStrip {
            return CGSize(width: min(max(text + 60, closedWidth), maxLyricWidth), height: notchSize.height + 22)
        }
        if showsLyricsInline {
            // With a physical notch the middle is covered, so leave room around it.
            let base = hasNotch ? closedWidth + text : 2 * wing + text + 24
            return CGSize(width: min(max(base, closedWidth), hasNotch ? closedWidth + maxLyricWidth : maxLyricWidth),
                          height: notchSize.height)
        }
        return CGSize(width: closedWidth, height: notchSize.height)
    }

    var currentSize: CGSize { isOpen ? openSize : closedSize }

    init() {
        toolbox.app = self
        toolbox.reminders.onDue = { [weak self] item in
            guard let self else { return }
            if persona.sounds { NSSound(named: "Glass")?.play() }
            flash(.happy, for: 3)
            say(item.text, seconds: 8)
            showPeek(.remind(item.text), seconds: 10)
        }
        chat.systemPromptProvider = { [weak self] in self?.systemPrompt ?? "" }
        chat.modelProvider = { [persona] in persona.model.rawValue }
        chat.contextProvider = { [music] in
            "\(Date().formatted(date: .abbreviated, time: .shortened)); \(music.contextLine)"
        }
        chat.toolRunner = { [weak self] name, input in
            guard let self else { return ("Unavailable.", "") }
            return await self.runTool(name, input)
        }
        chat.onFinish = { [weak self] ok in
            guard let self else { return }
            if transientMood == nil { flash(ok ? .happy : .sad, for: ok ? 1.6 : 3) }
            if ok { chatsToday += 1; reward(1) }
            if !isOpen, ok, let text = chat.messages.last?.text { showPeek(.claude(text)) }
        }
        shazam.onResult = { [weak self] ok in
            guard let self else { return }
            flash(ok ? .happy : .sad, for: 3)
            if ok { reward(2) }
        }
        music.onTrackChange = { [weak self] track in
            guard let self else { return }
            lyrics.load(track)
            guard music.isPlaying else { return }
            if persona.peekOnTrackChange { showPeek(.track) }
            if persona.reactions, Int.random(in: 0..<3) == 0 { say(Persona.trackLines.randomElement()!) }
        }
        timer.onFinish = { [weak self] label in
            guard let self else { return }
            showPeek(.timer(label), seconds: 6)
            flash(.happy, for: 4)
            say(tr("Done: \(label)! 🎉", "Kész: \(label)! 🎉"))
            reward(3)
        }
        timer.playSound = persona.sounds
        system.onPowerChange = { [weak self] level, ac in
            guard let self, persona.batteryAlerts else { return }
            showPeek(.battery(level, ac))
        }
        dictation.onText = { [chat] text in chat.input = text }
        dictation.onFinal = { [chat] in if !chat.input.isEmpty { chat.send() } }
        screenshots.onScreenshot = { [weak self] url in self?.handleScreenshot(url) }
        applyScreenshotSettings()
        system.update()
        calendar.refresh()
        refreshWeather()
        if !UserDefaults.standard.bool(forKey: "welcomed") {
            UserDefaults.standard.set(true, forKey: "welcomed")
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                showPeek(.info("hand.wave.fill", tr("Hi, I'm Notchi! Hover the notch ✨", "Szia, Notchi vagyok! Vidd ide az egeret ✨")), seconds: 6)
            }
        }
    }

    var systemPrompt: String {
        let name = persona.displayName
        let lang = Loc.shared.lang == .hu
            ? "Reply in Hungarian by default; if the user writes in another language, switch to it."
            : "Reply in English by default; if the user writes in another language, switch to it."
        var p = """
        You are \(name): a small, cool mascot who lives in the MacBook notch inside the Notchling app, powered by Claude.
        The UI is small. \(persona.replyLength.prompt) You may use **bold** and lists, but no headings.
        Personality: \(persona.personality.prompt)
        \(lang)
        Every user message starts with a [Context: …] line (time, current music) that the user did not type; use it when relevant.
        You have tools: control music, search music, start timers, set reminders at a time, manage the user's tasks and notes, keep the Mac awake, read system status, calendar, weather and today's listening history, and animate yourself (notchi_emote).
        When the user clearly asks for something a tool can do, use it, then confirm in one sentence. Feel free to react with notchi_emote now and then when it fits the mood.
        Don't make up facts; if you're unsure (e.g. details about a song), say so.
        """
        let custom = persona.customInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty { p += "\nThe user's custom instructions:\n\(custom)" }
        return p
    }

    // MARK: Mood

    var mood: Mood {
        if chat.isStreaming { return chat.hasReceivedText ? .talking : .thinking }
        if shazam.isListening || dictation.isRecording { return .listening }
        if let transientMood { return transientMood }
        if music.isPlaying { return .dancing }
        if timer.isRunning { return .focused }
        if clock.timeIntervalSince(lastInteraction) > 90 && !isOpen { return .sleeping }
        return .idle
    }

    func flash(_ mood: Mood, for seconds: Double) {
        transientMood = mood
        let token = UUID()
        flashToken = token
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if flashToken == token { transientMood = nil }
        }
    }

    func say(_ text: String, seconds: Double = 4) {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.7)) { bubble = text }
        let token = UUID()
        bubbleToken = token
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if bubbleToken == token { withAnimation(.easeOut(duration: 0.25)) { bubble = nil } }
        }
    }

    func showPeek(_ kind: Peek.Kind, seconds: Double = 3.8) {
        // Reminders are never dropped: they also show as a banner in the open panel.
        if isOpen { guard case .remind = kind else { return } }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.75)) { peek = Peek(kind: kind) }
        let token = UUID()
        peekToken = token
        Task {
            try? await Task.sleep(for: .seconds(seconds))
            if peekToken == token { withAnimation(.spring(response: 0.4, dampingFraction: 0.85)) { peek = nil } }
        }
    }

    func reward(_ amount: Int) {
        if let level = persona.gain(amount) {
            flash(.happy, for: 3)
            say(tr("Level up! Lvl \(level) 🎉", "Szintlépés! Lvl \(level) 🎉"))
            showPeek(.levelUp(level), seconds: 4.5)
        }
    }

    func pet() {
        persona.pets += 1
        flash(.happy, for: 1.8)
        say(Persona.petLines.randomElement()!, seconds: 2.5)
        if persona.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now) }
        reward(1)
    }

    // MARK: Ticks

    func tickSecond() {
        timer.playSound = persona.sounds
        timer.tick()
        // Safety net: make sure the current song's lyrics are loaded.
        if lyrics.enabled, lyrics.state == .idle || lyrics.state == .off, music.track != nil { lyrics.load(music.track) }
        clipboard.poll()
        if peek == nil { toolbox.reminders.tick() }
        toolbox.awake.tick()
    }

    func tickSlow() {
        clock = Date()
        system.update()
        calendar.refresh()
        checkReminders()
        refreshWeather()
        if persona.screenshotToClipboard || persona.screenshotToShelf { screenshots.refreshLocation() }
    }

    func applyScreenshotSettings() {
        if persona.screenshotToClipboard || persona.screenshotToShelf { screenshots.start() } else { screenshots.stop() }
    }

    private func handleScreenshot(_ url: URL) {
        var copied = false
        if persona.screenshotToClipboard { copied = ScreenshotWatcher.copyToClipboard(url) }
        if persona.screenshotToShelf { shelf.add(url) }
        guard copied || persona.screenshotToShelf else { return }
        if persona.sounds && copied { NSSound(named: "Pop")?.play() }
        flash(.happy, for: 1.5)
        if isOpen { say(copied ? tr("Screenshot copied! 📸", "Képernyőfotó kimásolva! 📸") : tr("Screenshot on the shelf 📸", "Képernyőfotó a polcon 📸"), seconds: 2) }
        showPeek(.screenshot(url, copied), seconds: 3.5)
    }

    func refreshWeather(force: Bool = false) {
        let city = persona.weatherCity, unit = persona.tempUnit
        Task { await weather.refresh(city: city, unit: unit, force: force) }
    }

    private func checkReminders() {
        let now = Date()
        // Upcoming calendar events (5 minutes ahead).
        if persona.eventAlerts {
            for e in calendar.events where !alertedEvents.contains(e.id) {
                let dt = e.start.timeIntervalSince(now)
                if dt > 0 && dt <= 300 {
                    alertedEvents.insert(e.id)
                    showPeek(.event(e.title, e.start), seconds: 8)
                    if persona.sounds { NSSound(named: "Tink")?.play() }
                }
            }
        }
        // Low battery.
        if persona.batteryAlerts, let b = system.battery, !system.onAC {
            for threshold in [20, 10, 5] where b <= threshold && lastBatteryAlert > threshold {
                lastBatteryAlert = threshold
                showPeek(.battery(b, false), seconds: 6)
                flash(.sad, for: 3)
                break
            }
        } else if system.onAC { lastBatteryAlert = 101 }
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        if toolbox.water.shouldNudge(userIdle: idle > 300) {
            showPeek(.water(toolbox.water.count, toolbox.water.goal), seconds: 6)
        }
        // Break reminder (resets while the user is away).
        if persona.breakMinutes > 0 {
            if idle > 300 { lastBreak = now }
            if now.timeIntervalSince(lastBreak) > Double(persona.breakMinutes * 60) {
                lastBreak = now
                showPeek(.reminder(tr("Time for a break! Stretch & drink some water 🧘", "Szünet! Nyújtózz és igyál egy kis vizet 🧘")), seconds: 8)
                say(tr("Stretch time! 🧘", "Nyújtózás! 🧘"))
            }
        }
    }

    /// Captures the screen and attaches it to the Claude chat.
    func askAboutScreen() {
        tab = .claude
        pinned = true
        Task {
            do {
                let cg = try await ScreenGrabber.capture()
                if let a = Attachment.screenshot(cg) {
                    chat.attachment = a
                    chat.attachmentError = nil
                    if chat.input.isEmpty { chat.input = tr("What's on my screen? Help me with it.", "Mi van a képernyőmön? Segíts vele.") }
                }
            } catch {
                chat.attachmentError = tr("Allow Screen Recording for Notchling in System Settings → Privacy & Security.",
                                          "Engedélyezd a képernyőfelvételt a Notchlingnek: Rendszerbeállítások → Adatvédelem és biztonság.")
            }
        }
    }

    // MARK: Hover / open / close

    private var keepOpen: Bool {
        pinned || dropTargeted || dictation.isRecording
            || (tab == .claude && !chat.input.isEmpty) || tab == .settings || (tab == .toolbox && toolbox.busy)
    }

    func mouse(inside: Bool) {
        let now = Date()
        if inside {
            leaveStart = nil
            if now.timeIntervalSince(lastInteraction) > 2 { lastInteraction = now; clock = now }
            if !isOpen, peek?.hasButton != true {
                if let start = hoverStart {
                    if now.timeIntervalSince(start) > persona.hoverDelay { open() }
                } else { hoverStart = now }
            }
        } else {
            hoverStart = nil
            guard isOpen, !keepOpen else { leaveStart = nil; return }
            if let start = leaveStart {
                if now.timeIntervalSince(start) > 0.45 { close() }
            } else { leaveStart = now }
        }
    }

    func fileDragHover() {
        if tab != .shelf && tab != .claude { tab = .shelf }
        if !isOpen { open() }
    }

    func open() {
        guard !isOpen else { return }
        if peek?.reminderText == nil { peek = nil }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { isOpen = true }
        lastInteraction = Date(); clock = lastInteraction
        if persona.haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        if tab.needsKeyboard { requestKey?() }
    }

    func close() {
        guard isOpen else { return }
        withAnimation(.spring(response: 0.38, dampingFraction: 0.85)) { isOpen = false }
        pinned = false
        leaveStart = nil
        if tab == .settings { tab = .home }
        toolbox.reset()
        resignKey?()
    }

    func toggleClaude() {
        if isOpen && tab == .claude { close(); return }
        tab = .claude
        pinned = true
        if isOpen { requestKey?() } else { open() }
    }

    func toggleToolbox() {
        if isOpen && tab == .toolbox { close(); return }
        tab = .toolbox
        pinned = true
        if isOpen { requestKey?() } else { open() }
    }

    // MARK: Claude tools

    private func runTool(_ name: String, _ input: [String: Any]) async -> (result: String, note: String) {
        switch name {
        case "control_music":
            guard music.track != nil else { return ("No music player running (Music or Spotify).", tr("🎵 no player", "🎵 nincs lejátszó")) }
            let action = input["action"] as? String ?? "toggle"
            switch action {
            case "play": music.play()
            case "pause": music.pause()
            case "next": music.next()
            case "previous": music.previous()
            default: music.playPause()
            }
            let labels = ["play": tr("play", "lejátszás"), "pause": tr("pause", "szünet"),
                          "next": tr("next track", "következő szám"), "previous": tr("previous track", "előző szám")]
            return ("Done: \(action).", "🎵 " + (labels[action] ?? tr("play/pause", "lejátszás/szünet")))
        case "set_volume":
            guard music.track != nil else { return ("No music player running.", tr("🔈 no player", "🔈 nincs lejátszó")) }
            let v = max(0, min(100, (input["volume"] as? NSNumber)?.intValue ?? 50))
            music.setVolume(Double(v))
            return ("Volume set to \(v).", "🔊 \(v)%")
        case "search_music":
            let q = input["query"] as? String ?? ""
            let service = input["service"] as? String ?? "spotify"
            let enc = q.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? ""
            let encQuery = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let url: URL?
            switch service {
            case "apple_music": url = URL(string: "music://music.apple.com/search?term=\(encQuery)")
            case "youtube": url = URL(string: "https://www.youtube.com/results?search_query=\(encQuery)")
            default: url = URL(string: "spotify:search:\(enc)")
            }
            guard let url, !q.isEmpty else { return ("Empty query.", "") }
            NSWorkspace.shared.open(url)
            return ("Opened search: \(q) (\(service)).", "🔎 \(q)")
        case "set_timer":
            let m = (input["minutes"] as? NSNumber)?.doubleValue ?? 0
            guard m >= 0.1, m <= 600 else { return ("Invalid duration (0.1-600 minutes).", "") }
            let label = input["label"] as? String ?? "Timer"
            timer.start(minutes: m, label: label)
            return ("Timer started: \(label), \(m) min.", "⏱ \(TimerModel.format(m * 60)) – \(label)")
        case "add_task":
            notes.add(input["text"] as? String ?? "")
            return ("Task added.", tr("✅ task added", "✅ feladat hozzáadva"))
        case "complete_task":
            if let n = notes.complete(matching: input["text"] as? String ?? "") {
                reward(1)
                return ("Marked done: \(n.text)", tr("☑️ done: ", "☑️ kész: ") + n.text)
            }
            return ("No matching open task.", "")
        case "get_tasks":
            let list = notes.notes.prefix(40).map { "- [\($0.done ? "x" : " ")] \($0.text)" }.joined(separator: "\n")
            return (list.isEmpty ? "No tasks." : list, tr("📝 tasks", "📝 feladatok"))
        case "set_reminder":
            let m = (input["minutes_from_now"] as? NSNumber)?.doubleValue ?? 0
            guard m > 0, m <= 527_040 else { return ("Invalid time: minutes_from_now must be 0-527040.", "") }
            let r = toolbox.reminders.add(input["text"] as? String ?? "", at: Date().addingTimeInterval(m * 60))
            return ("Reminder set for \(r.date.formatted(date: .abbreviated, time: .shortened)): \(r.text)", "🔔 " + ReminderModel.when(r.date))
        case "get_reminders":
            let list = toolbox.reminders.items.map { "- \($0.date.formatted(date: .abbreviated, time: .shortened)): \($0.text)" }.joined(separator: "\n")
            return (list.isEmpty ? "No reminders." : list, tr("🔔 reminders", "🔔 emlékeztetők"))
        case "add_note":
            toolbox.addScratch(input["text"] as? String ?? "")
            return ("Added to the notes.", tr("📒 noted", "📒 felírva"))
        case "get_notes":
            return (toolbox.scratch.isEmpty ? "The notes are empty." : String(toolbox.scratch.prefix(20_000)), tr("📒 notes", "📒 jegyzet"))
        case "keep_awake":
            guard input["on"] as? Bool ?? true else { toolbox.awake.stop(); return ("Keep-awake is off.", tr("☕️ off", "☕️ ki")) }
            let m = (input["minutes"] as? NSNumber)?.doubleValue ?? 0
            let ok = toolbox.awake.start(minutes: m > 0 ? m : nil)
            return (ok ? "The Mac will stay awake\(m > 0 ? " for \(QuickParse.format(m)) minutes" : " until turned off")." : "macOS refused the request.", tr("☕️ awake", "☕️ ébren"))
        case "get_listening_history":
            return (music.historySummary, tr("📊 listening history", "📊 zenei előzmények"))
        case "get_system_status":
            system.update()
            return (system.summary, tr("💻 system status", "💻 rendszerállapot"))
        case "get_calendar":
            calendar.refresh()
            return (calendar.summary, tr("📅 calendar", "📅 naptár"))
        case "get_weather":
            await weather.refresh(city: persona.weatherCity, unit: persona.tempUnit)
            return (weather.summary(unit: persona.tempUnit), tr("🌤 weather", "🌤 időjárás"))
        case "notchi_emote":
            let moods: [String: Mood] = ["happy": .happy, "dancing": .dancing, "sad": .sad, "thinking": .thinking,
                                         "sleeping": .sleeping, "listening": .listening]
            let m = moods[input["mood"] as? String ?? ""] ?? .happy
            let b = input["bubble"] as? String ?? ""
            Task {
                try? await Task.sleep(for: .seconds(0.3))
                flash(m, for: 3)
                if !b.isEmpty { say(b) }
            }
            return ("Ok.", "")
        default:
            return ("Unknown tool.", "")
        }
    }
}
