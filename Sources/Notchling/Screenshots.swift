import AppKit
import Foundation

/// Watches the macOS screenshot folder; every new screenshot (⌘⇧3, ⌘⇧4, ⌘⇧5…)
/// is reported once, so it can be copied to the clipboard automatically.
@MainActor
final class ScreenshotWatcher {
    var onScreenshot: (URL) -> Void = { _ in }

    private(set) var folder: URL?
    private var source: DispatchSourceFileSystemObject?
    private var seen: Set<String> = []
    private var started = Date()

    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "heic", "tiff", "tif", "gif", "pdf"]

    /// The folder macOS saves screenshots to (⌘⇧5 → Options), Desktop by default.
    static func screenshotFolder() -> URL {
        if let loc = UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location"), !loc.isEmpty {
            let path = (loc as NSString).expandingTildeInPath
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue {
                return URL(fileURLWithPath: path, isDirectory: true)
            }
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop", isDirectory: true)
    }

    func start() {
        let target = Self.screenshotFolder()
        guard target != folder || source == nil else { return }
        stop()
        folder = target
        started = Date()
        let fd = open(target.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: .main)
        src.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.scheduleScan() }
        }
        src.setCancelHandler { close(fd) }
        src.resume()
        source = src
    }

    func stop() {
        source?.cancel()
        source = nil
    }

    /// Re-targets the watcher if the screenshot location was changed.
    func refreshLocation() {
        if Self.screenshotFolder() != folder { start() }
    }

    private func scheduleScan() {
        // macOS writes a temporary file first, then renames it; give it a moment.
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            scan()
        }
    }

    private func scan() {
        guard let folder else { return }
        let keys: [URLResourceKey] = [.creationDateKey, .isRegularFileKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys,
                                                                         options: [.skipsHiddenFiles]) else { return }
        let now = Date()
        for url in files where Self.imageExtensions.contains(url.pathExtension.lowercased()) {
            guard !seen.contains(url.path),
                  let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true,
                  let created = values.creationDate,
                  created >= started.addingTimeInterval(-1),
                  now.timeIntervalSince(created) < 60,
                  Self.isScreenshot(url) else { continue }
            seen.insert(url.path)
            onScreenshot(url)
        }
    }

    /// macOS tags screenshots with the kMDItemIsScreenCapture extended attribute.
    static func isScreenshot(_ url: URL) -> Bool {
        getxattr(url.path, "com.apple.metadata:kMDItemIsScreenCapture", nil, 0, 0, 0) > 0
    }

    /// Puts the image on the clipboard (PNG + TIFF), like ⌃⌘⇧3 would.
    @discardableResult
    static func copyToClipboard(_ url: URL) -> Bool {
        guard let image = NSImage(contentsOf: url) else { return false }
        let item = NSPasteboardItem()
        if url.pathExtension.lowercased() == "png", let data = try? Data(contentsOf: url) {
            item.setData(data, forType: .png)
        } else if let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) {
            item.setData(png, forType: .png)
        }
        if let tiff = image.tiffRepresentation { item.setData(tiff, forType: .tiff) }
        let pb = NSPasteboard.general
        pb.clearContents()
        return pb.writeObjects([item])
    }
}
