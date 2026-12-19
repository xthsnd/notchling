import AppKit
import SwiftUI

enum MusicSource: String {
    case music = "Apple Music"
    case spotify = "Spotify"

    var bundleID: String { self == .music ? "com.apple.Music" : "com.spotify.client" }
    var appName: String { self == .music ? "Music" : "Spotify" }
    var isRunning: Bool {
        NSWorkspace.shared.runningApplications.contains { $0.bundleIdentifier == bundleID }
    }
}

struct Track: Equatable {
    var title: String
    var artist: String
    var album: String
    var duration: Double
    var source: MusicSource
}

enum AppleScript {
    private static let queue = DispatchQueue(label: "app.notchlinglescript")

    static func run(_ source: String) async -> (string: String?, data: Data?) {
        await withCheckedContinuation { cont in
            queue.async {
                var error: NSDictionary?
                let result = NSAppleScript(source: source)?.executeAndReturnError(&error)
                if error != nil { cont.resume(returning: (nil, nil)); return }
                cont.resume(returning: (result?.stringValue, result?.data))
            }
        }
    }

    static func number(_ s: String?) -> Double? {
        guard let s else { return nil }
        return Double(s.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces))
    }
}

/// Watches Apple Music and Spotify through their distributed notifications
/// (no permission needed); AppleScript is used for artwork, position and controls.
@Observable @MainActor
final class MusicMonitor {
    static let defaultTint = Color(red: 0.85, green: 0.47, blue: 0.34)

    var track: Track?
    var isPlaying = false
    var artwork: NSImage?
    var tint: Color = MusicMonitor.defaultTint
    var position: Double = 0
    var positionDate = Date()
    var volume: Double = 50
    var history: [Played] = (Store.load("history", as: [Played].self) ?? []).filter { Calendar.current.isDateInToday($0.date) } {
        didSet { Store.save("history", history) }
    }
    @ObservationIgnored private var artKey = ""
    @ObservationIgnored var onTrackChange: (Track) -> Void = { _ in }

    struct Played: Codable, Identifiable, Equatable {
        var id = UUID()
        var title: String
        var artist: String
        var date = Date()
    }

    init() {
        let dnc = DistributedNotificationCenter.default()
        dnc.addObserver(forName: .init("com.apple.Music.playerInfo"), object: nil, queue: .main) { [weak self] n in
            let info = n.userInfo ?? [:]
            MainActor.assumeIsolated { self?.handle(info: info, source: .music) }
        }
        dnc.addObserver(forName: .init("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main) { [weak self] n in
            let info = n.userInfo ?? [:]
            MainActor.assumeIsolated { self?.handle(info: info, source: .spotify) }
        }
        Task { await refreshFromRunningApps() }
    }

    var contextLine: String {
        guard let t = track else { return "No music playing." }
        return "\(isPlaying ? "Now playing" : "Paused"): \"\(t.title)\" by \(t.artist) (album: \(t.album)), via \(t.source.rawValue)."
    }

    func currentPosition(at date: Date = Date()) -> Double {
        guard isPlaying else { return position }
        let p = position + date.timeIntervalSince(positionDate)
        if let d = track?.duration, d > 0 { return min(p, d) }
        return p
    }

    // MARK: Notifications

    private func handle(info: [AnyHashable: Any], source: MusicSource) {
        let state = info["Player State"] as? String ?? ""
        if state == "Stopped" {
            if track?.source == source { track = nil; isPlaying = false; artwork = nil; tint = Self.defaultTint; artKey = "" }
            return
        }
        let playing = state == "Playing"
        // Don't let a paused app hijack the display while another one plays.
        if !playing, let t = track, t.source != source, isPlaying { return }

        let durationKey = source == .music ? "Total Time" : "Duration"
        let durationMs = (info[durationKey] as? NSNumber)?.doubleValue ?? 0
        let new = Track(title: info["Name"] as? String ?? "Unknown",
                        artist: info["Artist"] as? String ?? "",
                        album: info["Album"] as? String ?? "",
                        duration: durationMs / 1000,
                        source: source)
        let changed = new.title != track?.title || new.artist != track?.artist
        track = new
        isPlaying = playing
        if changed { trackChanged(new) }
        if let pos = (info["Playback Position"] as? NSNumber)?.doubleValue {
            position = pos; positionDate = Date()
        } else {
            if changed { position = 0; positionDate = Date() }
            Task { await fetchPosition(source) }
        }
        fetchArtworkIfNeeded(new)
    }

    private func refreshFromRunningApps() async {
        for source in [MusicSource.spotify, .music] where source.isRunning {
            let script = """
            tell application "\(source.appName)"
                if player state is stopped then return "stopped"
                set t to current track
                return (player state as text) & "|#|" & (name of t) & "|#|" & (artist of t) & "|#|" & (album of t) & "|#|" & ((duration of t) as text) & "|#|" & ((player position) as text)
            end tell
            """
            guard let out = await AppleScript.run(script).string, out != "stopped" else { continue }
            let p = out.components(separatedBy: "|#|")
            guard p.count == 6 else { continue }
            var duration = AppleScript.number(p[4]) ?? 0
            if source == .spotify { duration /= 1000 }
            let playing = p[0].lowercased().contains("play")
            if track != nil && isPlaying && !playing { continue }
            track = Track(title: p[1], artist: p[2], album: p[3], duration: duration, source: source)
            isPlaying = playing
            position = AppleScript.number(p[5]) ?? 0
            positionDate = Date()
            fetchArtworkIfNeeded(track!)
            Task { await fetchVolume(source) }
            onTrackChange(track!)
            if playing { break }
        }
    }

    private func fetchPosition(_ source: MusicSource) async {
        guard source.isRunning,
              let pos = AppleScript.number(await AppleScript.run("tell application \"\(source.appName)\" to get player position").string)
        else { return }
        position = pos; positionDate = Date()
    }

    private func fetchArtworkIfNeeded(_ t: Track) {
        let key = "\(t.source.rawValue)|\(t.title)|\(t.artist)|\(t.album)"
        guard key != artKey else { return }
        artKey = key
        Task {
            var image: NSImage?
            switch t.source {
            case .spotify:
                if let s = await AppleScript.run("tell application \"Spotify\" to get artwork url of current track").string,
                   let url = URL(string: s),
                   let (data, _) = try? await URLSession.shared.data(from: url) {
                    image = NSImage(data: data)
                }
            case .music:
                if let data = await AppleScript.run("tell application \"Music\" to get raw data of artwork 1 of current track").data {
                    image = NSImage(data: data)
                }
            }
            guard artKey == key else { return }
            withAnimation(.easeInOut(duration: 0.6)) {
                artwork = image
                tint = image.flatMap(Self.vibrantAverage).map(Color.init(nsColor:)) ?? Self.defaultTint
            }
        }
    }

    private static func vibrantAverage(_ image: NSImage) -> NSColor? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        var px = [UInt8](repeating: 0, count: 4)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .medium
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return true
        }
        guard ok else { return nil }
        let c = NSColor(deviceRed: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return NSColor(hue: h, saturation: max(s, 0.45), brightness: max(b, 0.8), alpha: 1)
    }

    private func trackChanged(_ t: Track) {
        if isPlaying && history.first.map({ $0.title != t.title || $0.artist != t.artist }) ?? true {
            history.removeAll { !Calendar.current.isDateInToday($0.date) }
            history.insert(Played(title: t.title, artist: t.artist), at: 0)
            if history.count > 200 { history.removeLast() }
        }
        Task { await fetchVolume(t.source) }
        onTrackChange(t)
    }

    private func fetchVolume(_ source: MusicSource) async {
        guard source.isRunning,
              let v = AppleScript.number(await AppleScript.run("tell application \"\(source.appName)\" to get sound volume").string)
        else { return }
        volume = v
    }

    var historySummary: String {
        guard !history.isEmpty else { return "No music played today yet." }
        var counts: [String: Int] = [:]
        for h in history { counts[h.artist, default: 0] += 1 }
        let top = counts.sorted { $0.value > $1.value }.prefix(3).map { "\($0.key) (\($0.value))" }.joined(separator: ", ")
        let list = history.prefix(25).map { "\($0.date.formatted(date: .omitted, time: .shortened)) \($0.title) – \($0.artist)" }.joined(separator: "\n")
        return "\(history.count) songs today. Top artists: \(top).\n\(list)"
    }

    // MARK: Controls

    func seek(to seconds: Double) {
        guard let s = track?.source else { return }
        position = max(0, seconds); positionDate = Date()
        Task { _ = await AppleScript.run("tell application \"\(s.appName)\" to set player position to \(Int(seconds))") }
    }

    func setVolume(_ v: Double) {
        guard let s = track?.source else { return }
        volume = v
        Task { _ = await AppleScript.run("tell application \"\(s.appName)\" to set sound volume to \(Int(v))") }
    }

    func play() { if !isPlaying { playPause() } }
    func pause() { if isPlaying { playPause() } }

    func activateApp() {
        guard let s = track?.source,
              let app = NSRunningApplication.runningApplications(withBundleIdentifier: s.bundleID).first else { return }
        app.activate()
    }

    func playPause() {
        guard let s = track?.source else { return }
        position = currentPosition(); positionDate = Date()
        isPlaying.toggle()
        Task { _ = await AppleScript.run("tell application \"\(s.appName)\" to playpause") }
    }

    func next() { command("next track") }
    func previous() { command("previous track") }

    private func command(_ cmd: String) {
        guard let s = track?.source else { return }
        Task { _ = await AppleScript.run("tell application \"\(s.appName)\" to \(cmd)") }
    }
}
