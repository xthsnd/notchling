import Foundation

/// Synced lyrics from LRCLIB (free, no key). Only the track title, artist,
/// album and duration are sent, and only when lyrics are enabled.
@Observable @MainActor
final class LyricsModel {
    struct Line: Equatable { let time: Double; let text: String }
    enum State: Equatable { case off, idle, loading, synced, plain, none }

    var lines: [Line] = []
    var plain: String?
    var state: State = .idle
    var enabled = UserDefaults.standard.object(forKey: "lyrics.enabled") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "lyrics.enabled")
            if !enabled { lines = []; plain = nil; state = .off; key = "" }
        }
    }
    @ObservationIgnored private var key = ""

    var hasSynced: Bool { state == .synced && !lines.isEmpty }

    func index(at position: Double) -> Int? {
        guard hasSynced else { return nil }
        return lines.lastIndex { $0.time <= position + 0.25 }
    }

    func line(at position: Double, offset: Int = 0) -> String? {
        guard let i = index(at: position) else { return hasSynced ? (offset == 1 ? lines.first?.text : nil) : nil }
        let j = i + offset
        return lines.indices.contains(j) ? lines[j].text : nil
    }

    func load(_ track: Track?) {
        guard enabled else { state = .off; return }
        guard let track, !track.title.isEmpty else { lines = []; plain = nil; state = .idle; key = ""; return }
        let k = "\(track.title)|\(track.artist)"
        guard k != key || state == .idle else { return }
        key = k
        lines = []; plain = nil; state = .loading
        Task {
            let result = await Self.fetch(track)
            guard key == k else { return }
            if let synced = result.synced, !synced.isEmpty {
                lines = synced; state = .synced
            } else if let p = result.plain, !p.isEmpty {
                plain = p; state = .plain
            } else {
                state = .none
            }
        }
    }

    private static func fetch(_ t: Track) async -> (synced: [Line]?, plain: String?) {
        var c = URLComponents(string: "https://lrclib.net/api/get")!
        c.queryItems = [
            .init(name: "track_name", value: t.title), .init(name: "artist_name", value: t.artist),
            .init(name: "album_name", value: t.album), .init(name: "duration", value: String(Int(t.duration))),
        ]
        if let obj = await json(c.url!) as? [String: Any] { return parse(obj) }
        var s = URLComponents(string: "https://lrclib.net/api/search")!
        s.queryItems = [.init(name: "track_name", value: t.title), .init(name: "artist_name", value: t.artist)]
        if let arr = await json(s.url!) as? [[String: Any]],
           let best = arr.first(where: { ($0["syncedLyrics"] as? String)?.isEmpty == false }) ?? arr.first {
            return parse(best)
        }
        return (nil, nil)
    }

    private static func json(_ url: URL) async -> Any? {
        var req = URLRequest(url: url)
        req.setValue("Notchling/2.0", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 10
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    private static func parse(_ obj: [String: Any]) -> (synced: [Line]?, plain: String?) {
        let plain = obj["plainLyrics"] as? String
        guard let lrc = obj["syncedLyrics"] as? String else { return (nil, plain) }
        var out: [Line] = []
        for raw in lrc.split(separator: "\n") {
            var rest = Substring(raw)
            var times: [Double] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let stamp = rest[rest.index(after: rest.startIndex)..<close]
                let parts = stamp.split(separator: ":")
                if parts.count == 2, let m = Double(parts[0]), let sec = Double(parts[1]) { times.append(m * 60 + sec) }
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            for t in times { out.append(Line(time: t, text: text.isEmpty ? "♪" : text)) }
        }
        return (out.sorted { $0.time < $1.time }, plain)
    }
}
