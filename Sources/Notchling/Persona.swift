import AppKit
import SwiftUI

// MARK: Localization

enum AppLanguage: String, CaseIterable, Identifiable {
    case en, hu
    var id: String { rawValue }
    var label: String { self == .en ? "English" : "Magyar" }
}

@Observable @MainActor
final class Loc {
    static let shared = Loc()
    var lang: AppLanguage = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "app.language") ?? "") ?? .en {
        didSet { UserDefaults.standard.set(lang.rawValue, forKey: "app.language") }
    }
}

/// Picks the string for the current app language (English is the default).
@MainActor func tr(_ en: String, _ hu: String) -> String { Loc.shared.lang == .hu ? hu : en }

// MARK: Option types

enum Accessory: String, CaseIterable, Identifiable {
    case none, sunglasses, bow, beanie, headband, partyHat, crown, halo
    var id: String { rawValue }
    @MainActor var label: String {
        switch self {
        case .none: tr("None", "Semmi")
        case .sunglasses: tr("Sunglasses 😎", "Napszemüveg 😎")
        case .bow: tr("Bow 🎀", "Masni 🎀")
        case .beanie: tr("Beanie 🧢", "Sapka 🧢")
        case .headband: tr("Headband 🎧", "Fejpánt 🎧")
        case .partyHat: tr("Party hat 🎉", "Partisapka 🎉")
        case .crown: tr("Crown 👑", "Korona 👑")
        case .halo: tr("Halo 😇", "Glória 😇")
        }
    }
    var unlockLevel: Int {
        switch self {
        case .none, .sunglasses: 1
        case .bow: 2
        case .beanie: 3
        case .headband: 4
        case .partyHat: 5
        case .crown: 7
        case .halo: 10
        }
    }
}

enum BodyShape: String, CaseIterable, Identifiable {
    case blob, round, boxy
    var id: String { rawValue }
    var corner: CGFloat { switch self { case .blob: 0.4; case .round: 0.5; case .boxy: 0.24 } }
    var heightRatio: CGFloat { self == .round ? 0.96 : 0.9 }
    @MainActor var label: String {
        switch self {
        case .blob: tr("Blob", "Paca")
        case .round: tr("Round", "Kerek")
        case .boxy: tr("Boxy", "Kockás")
        }
    }
}

enum EyeStyle: String, CaseIterable, Identifiable {
    case classic, cute, dot
    var id: String { rawValue }
    @MainActor var label: String {
        switch self {
        case .classic: tr("Classic", "Klasszikus")
        case .cute: tr("Cute", "Cuki")
        case .dot: tr("Dots", "Pötty")
        }
    }
}

enum LyricsPosition: String, CaseIterable, Identifiable {
    case auto, top, below
    var id: String { rawValue }
    @MainActor var label: String {
        switch self {
        case .auto: tr("Auto", "Automatikus")
        case .top: tr("Top row (center)", "Felső sor (középen)")
        case .below: tr("Below the notch", "A notch alatt")
        }
    }
}

enum VisualizerStyle: String, CaseIterable, Identifiable {
    case bars, wave, dots
    var id: String { rawValue }
    @MainActor var label: String {
        switch self {
        case .bars: tr("Bars", "Oszlopok")
        case .wave: tr("Wave", "Hullám")
        case .dots: tr("Dots", "Pöttyök")
        }
    }
}

enum Personality: String, CaseIterable, Identifiable {
    case chill, hype, sarcastic, pro, poet, pirate
    var id: String { rawValue }
    @MainActor var label: String {
        switch self {
        case .chill: tr("Chill 😌", "Laza 😌")
        case .hype: tr("Hype 🔥", "Pörgős 🔥")
        case .sarcastic: tr("Sarcastic 😏", "Szarkasztikus 😏")
        case .pro: tr("Professional 💼", "Profi 💼")
        case .poet: tr("Poet 🪶", "Költő 🪶")
        case .pirate: tr("Pirate 🏴‍☠️", "Kalóz 🏴‍☠️")
        }
    }
    var prompt: String {
        switch self {
        case .chill: "Be relaxed, warm and friendly with a light touch of humor."
        case .hype: "Be high-energy and enthusiastic, like a hype-man; emojis welcome."
        case .sarcastic: "Be playfully sarcastic and witty, but never mean, and still genuinely helpful."
        case .pro: "Be concise, precise and professional; no jokes unless asked."
        case .poet: "Have a lyrical, poetic flair; occasionally rhyme, but stay clear and useful."
        case .pirate: "Talk like a friendly pirate (arr!), while staying clear and useful."
        }
    }
}

enum ReplyLength: String, CaseIterable, Identifiable {
    case short, normal, detailed
    var id: String { rawValue }
    @MainActor var label: String {
        switch self {
        case .short: tr("Short", "Rövid")
        case .normal: tr("Normal", "Normál")
        case .detailed: tr("Detailed", "Részletes")
        }
    }
    var prompt: String {
        switch self {
        case .short: "Keep replies very short: 1–2 sentences unless a list is clearly needed."
        case .normal: "Keep replies compact: usually 1–4 sentences or a short list."
        case .detailed: "You may give fuller, more detailed answers when useful, but stay well organized."
        }
    }
}

enum ClaudeModelChoice: String, CaseIterable, Identifiable {
    case opus = "claude-opus-5-5"
    case sonnet = "claude-sonnet-5-5"
    case haiku = "claude-haiku-5-5"
    var id: String { rawValue }
    @MainActor var label: String {
        switch self {
        case .opus: tr("Opus 5.5 – smartest", "Opus 5.5 – a legokosabb")
        case .sonnet: tr("Sonnet 5.5 – balanced", "Sonnet 5.5 – kiegyensúlyozott")
        case .haiku: tr("Haiku 5.5 – fastest", "Haiku 5.5 – a leggyorsabb")
        }
    }
}

enum TempUnit: String, CaseIterable, Identifiable {
    case celsius, fahrenheit
    var id: String { rawValue }
    var symbol: String { self == .celsius ? "°C" : "°F" }
}

// MARK: Color helpers

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }

    var hex: String {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return "#D97857" }
        return String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }
}

struct MascotLook: Equatable {
    var tint: Color
    var accessory: Accessory
    var shape: BodyShape
    var eyes: EyeStyle
}

// MARK: Persona + preferences

/// Notchi's identity + progression, and all app preferences.
@Observable @MainActor
final class Persona {
    @ObservationIgnored private let d = UserDefaults.standard

    static let colorPresets: [String] = ["#D97857", "#FF6B9A", "#A78BFA", "#60A5FA", "#34D399", "#FACC15", "#FB923C", "#94A3B8"]
    static let xpPerLevel = 20

    // Notchi
    var name: String { didSet { d.set(name, forKey: "persona.name") } }
    var accessory: Accessory { didSet { d.set(accessory.rawValue, forKey: "persona.accessory") } }
    var shape: BodyShape { didSet { d.set(shape.rawValue, forKey: "persona.shape") } }
    var eyes: EyeStyle { didSet { d.set(eyes.rawValue, forKey: "persona.eyes") } }
    /// When true Notchi takes the album-art colour, otherwise `colorHex`.
    var colorFromAlbum: Bool { didSet { d.set(colorFromAlbum, forKey: "persona.colorFromAlbum") } }
    var colorHex: String { didSet { d.set(colorHex, forKey: "persona.color") } }
    var xp: Int { didSet { d.set(xp, forKey: "persona.xp") } }
    var pets: Int { didSet { d.set(pets, forKey: "persona.pets") } }

    // Music
    var liveLyrics: Bool { didSet { d.set(liveLyrics, forKey: "pref.liveLyrics") } }
    var lyricsPosition: LyricsPosition { didSet { d.set(lyricsPosition.rawValue, forKey: "pref.lyricsPosition") } }
    var visualizer: VisualizerStyle { didSet { d.set(visualizer.rawValue, forKey: "pref.visualizer") } }

    // Notifications
    var peekOnTrackChange: Bool { didSet { d.set(peekOnTrackChange, forKey: "pref.peekTrack") } }
    var reactions: Bool { didSet { d.set(reactions, forKey: "pref.reactions") } }
    var breakMinutes: Int { didSet { d.set(breakMinutes, forKey: "pref.breakMinutes") } }
    var eventAlerts: Bool { didSet { d.set(eventAlerts, forKey: "pref.eventAlerts") } }
    var batteryAlerts: Bool { didSet { d.set(batteryAlerts, forKey: "pref.batteryAlerts") } }

    // Screenshots
    var screenshotToClipboard: Bool { didSet { d.set(screenshotToClipboard, forKey: "shot.clipboard") } }
    var screenshotToShelf: Bool { didSet { d.set(screenshotToShelf, forKey: "shot.shelf") } }

    // Behaviour
    var hoverDelay: Double { didSet { d.set(hoverDelay, forKey: "pref.hoverDelay") } }
    var haptics: Bool { didSet { d.set(haptics, forKey: "pref.haptics") } }
    var sounds: Bool { didSet { d.set(sounds, forKey: "pref.sounds") } }

    // Claude
    var model: ClaudeModelChoice { didSet { d.set(model.rawValue, forKey: "claude.model") } }
    var personality: Personality { didSet { d.set(personality.rawValue, forKey: "claude.personality") } }
    var replyLength: ReplyLength { didSet { d.set(replyLength.rawValue, forKey: "claude.length") } }
    var customInstructions: String { didSet { d.set(customInstructions, forKey: "claude.custom") } }

    // Weather
    var weatherCity: String { didSet { d.set(weatherCity, forKey: "weather.city") } }
    var tempUnit: TempUnit { didSet { d.set(tempUnit.rawValue, forKey: "weather.unit") } }

    init() {
        let d = UserDefaults.standard
        func bool(_ k: String, _ def: Bool) -> Bool { d.object(forKey: k) as? Bool ?? def }
        name = d.string(forKey: "persona.name") ?? "Notchi"
        accessory = Accessory(rawValue: d.string(forKey: "persona.accessory") ?? "") ?? .none
        shape = BodyShape(rawValue: d.string(forKey: "persona.shape") ?? "") ?? .blob
        eyes = EyeStyle(rawValue: d.string(forKey: "persona.eyes") ?? "") ?? .classic
        colorFromAlbum = bool("persona.colorFromAlbum", true)
        colorHex = d.string(forKey: "persona.color") ?? "#D97857"
        xp = d.integer(forKey: "persona.xp")
        pets = d.integer(forKey: "persona.pets")
        liveLyrics = bool("pref.liveLyrics", true)
        lyricsPosition = LyricsPosition(rawValue: d.string(forKey: "pref.lyricsPosition") ?? "") ?? .auto
        visualizer = VisualizerStyle(rawValue: d.string(forKey: "pref.visualizer") ?? "") ?? .bars
        peekOnTrackChange = bool("pref.peekTrack", true)
        reactions = bool("pref.reactions", true)
        breakMinutes = d.object(forKey: "pref.breakMinutes") as? Int ?? 0
        eventAlerts = bool("pref.eventAlerts", true)
        batteryAlerts = bool("pref.batteryAlerts", true)
        screenshotToClipboard = bool("shot.clipboard", true)
        screenshotToShelf = bool("shot.shelf", true)
        hoverDelay = d.object(forKey: "pref.hoverDelay") as? Double ?? 0.12
        haptics = bool("pref.haptics", true)
        sounds = bool("pref.sounds", true)
        model = ClaudeModelChoice(rawValue: d.string(forKey: "claude.model") ?? "") ?? .opus
        personality = Personality(rawValue: d.string(forKey: "claude.personality") ?? "") ?? .chill
        replyLength = ReplyLength(rawValue: d.string(forKey: "claude.length") ?? "") ?? .normal
        customInstructions = d.string(forKey: "claude.custom") ?? ""
        weatherCity = d.string(forKey: "weather.city") ?? ""
        tempUnit = TempUnit(rawValue: d.string(forKey: "weather.unit") ?? "") ?? .celsius
    }

    var displayName: String { name.trimmingCharacters(in: .whitespaces).isEmpty ? "Notchi" : name }
    var level: Int { xp / Self.xpPerLevel + 1 }
    var levelProgress: Double { Double(xp % Self.xpPerLevel) / Double(Self.xpPerLevel) }
    var customColor: Color { Color(hex: colorHex) ?? Color(red: 0.85, green: 0.47, blue: 0.34) }

    /// Returns a newly reached level, if any.
    @discardableResult
    func gain(_ amount: Int = 1) -> Int? {
        let before = level
        xp += amount
        return level > before ? level : nil
    }

    static var petLines: [String] {
        [tr("Hehe, that tickles!", "Hihi, ez csiklandoz!"), tr("More, more!", "Még, még!"),
         tr("Love you, boss! 💛", "Szeretlek, gazdi! 💛"), tr("Beep-boop… purr.", "Bip-bup… dorombol."),
         tr("You're my favorite human.", "Ma te vagy a kedvencem."), tr("High five! ✋", "Pacsi! ✋"),
         tr("Not the hair!", "Ne a frizurám!"), tr("Energy: 100%", "Energiaszint: 100%")]
    }

    static var trackLines: [String] {
        [tr("This slaps! 🔥", "Ez nagyon szól! 🔥"), tr("Certified banger.", "Na, ez egy banger."),
         tr("Turn it up!", "Hangosabbat!"), tr("Gotta dance to this.", "Erre táncolni kell."),
         tr("Great taste.", "Jó ízlésed van."), tr("I know this one!", "Ezt ismerem!"),
         tr("Earworm alert…", "Fülbemászó…")]
    }
}

extension Mood {
    @MainActor func caption(_ name: String) -> String {
        switch self {
        case .sleeping: tr("\(name) is sleeping… zzz", "\(name) alszik… zzz")
        case .idle: tr("\(name) is chilling", "\(name) figyel")
        case .dancing: tr("\(name) is dancing", "\(name) táncol")
        case .thinking: tr("\(name) is thinking…", "\(name) gondolkodik…")
        case .talking: tr("\(name) is talking", "\(name) mesél")
        case .listening: tr("\(name) is listening", "\(name) hallgatózik")
        case .happy: tr("\(name) is happy!", "\(name) örül!")
        case .sad: tr("\(name) is sad", "\(name) szomorú")
        case .focused: tr("\(name) is focused", "\(name) fókuszál")
        }
    }
}
