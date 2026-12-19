import AppKit
import Foundation
import UniformTypeIdentifiers

/// Files parked in the notch: drop in, drag out, AirDrop, ask Claude.
@Observable @MainActor
final class ShelfModel {
    struct Item: Codable, Identifiable, Equatable {
        var id = UUID()
        var path: String
        var url: URL { URL(fileURLWithPath: path) }
        var name: String { url.lastPathComponent }
    }

    var items: [Item] = (Store.load("shelf", as: [Item].self) ?? [])
        .filter { FileManager.default.fileExists(atPath: $0.path) } {
        didSet { Store.save("shelf", items) }
    }

    func add(_ url: URL) {
        guard url.isFileURL, !items.contains(where: { $0.path == url.path }) else { return }
        items.insert(Item(path: url.path), at: 0)
        if items.count > 30 { items.removeLast(items.count - 30) }
    }

    func remove(_ item: Item) { items.removeAll { $0.id == item.id } }
    func clear() { items = [] }

    func open(_ item: Item) { NSWorkspace.shared.open(item.url) }
    func reveal(_ item: Item) { NSWorkspace.shared.activateFileViewerSelecting([item.url]) }
    func airDrop(_ item: Item) { NSSharingService(named: .sendViaAirDrop)?.perform(withItems: [item.url]) }

    /// Loads dropped file URLs off the main actor, then adds them.
    nonisolated static func handleDrop(_ providers: [NSItemProvider], into shelf: ShelfModel) -> Bool {
        var accepted = false
        for p in providers where p.canLoadObject(ofClass: URL.self) {
            accepted = true
            _ = p.loadObject(ofClass: URL.self) { url, _ in
                guard let url else { return }
                Task { @MainActor in shelf.add(url) }
            }
        }
        return accepted
    }
}

/// Text clipboard history (memory only, skips password-manager content).
@Observable @MainActor
final class ClipboardModel {
    struct Clip: Identifiable, Equatable {
        let id = UUID()
        let text: String
        let date = Date()
        var pinned = false
    }

    var sorted: [Clip] { clips.filter(\.pinned) + clips.filter { !$0.pinned } }

    func togglePin(_ clip: Clip) {
        guard let i = clips.firstIndex(where: { $0.id == clip.id }) else { return }
        clips[i].pinned.toggle()
    }

    var clips: [Clip] = []
    var enabled = UserDefaults.standard.object(forKey: "clipboard.enabled") as? Bool ?? true {
        didSet { UserDefaults.standard.set(enabled, forKey: "clipboard.enabled"); if !enabled { clips = [] } }
    }
    @ObservationIgnored private var lastCount = NSPasteboard.general.changeCount

    private static let skipTypes: Set<String> = [
        "org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType", "com.agilebits.onepassword",
    ]

    func poll() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastCount else { return }
        lastCount = pb.changeCount
        guard enabled else { return }
        let types = Set((pb.types ?? []).map(\.rawValue))
        guard types.isDisjoint(with: Self.skipTypes),
              let s = pb.string(forType: .string) else { return }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.count < 20_000 else { return }
        let wasPinned = clips.first { $0.text == t }?.pinned ?? false
        clips.removeAll { $0.text == t }
        clips.insert(Clip(text: t, pinned: wasPinned), at: 0)
        if clips.count > 40, let i = clips.lastIndex(where: { !$0.pinned }) { clips.remove(at: i) }
    }

    func copy(_ clip: Clip) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(clip.text, forType: .string)
        lastCount = pb.changeCount
        clips.removeAll { $0.id == clip.id }
        clips.insert(Clip(text: clip.text, pinned: clip.pinned), at: 0)
    }

    func remove(_ clip: Clip) { clips.removeAll { $0.id == clip.id } }
}
