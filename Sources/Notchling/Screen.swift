import AppKit
import ScreenCaptureKit

/// Captures the main display (without Notchling itself) for "Ask about my screen".
enum ScreenGrabber {
    static func capture() async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == CGMainDisplayID() }) ?? content.displays.first else {
            throw NSError(domain: "Notchling", code: 1)
        }
        let me = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: me, exceptingWindows: [])
        let config = SCStreamConfiguration()
        let scale = min(1, 1800 / CGFloat(max(display.width, display.height)))
        config.width = Int(CGFloat(display.width) * 2 * scale)
        config.height = Int(CGFloat(display.height) * 2 * scale)
        config.showsCursor = false
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }
}
