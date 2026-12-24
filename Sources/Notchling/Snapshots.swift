#if DEBUG
import SwiftUI

/// Development only: `NOTCHLING_SNAPSHOT=/some/dir swift run` draws the panel's states to PNG files and quits.
@MainActor
enum Snapshots {
    static func run(into dir: String) {
        Task {
            if let image = ProcessInfo.processInfo.environment["OCR_IMAGE"] {
                TextGrab.warmUp()
                while !TextGrab.isWarm { try? await Task.sleep(for: .seconds(0.5)) }
                for _ in 0..<2 {
                    let start = Date()
                    let text = await Task.detached { TextGrab.recognize(URL(fileURLWithPath: image)) }.value
                    print("OCR", Date().timeIntervalSince(start), text.replacingOccurrences(of: "\n", with: " | "))
                }
                exit(0)
            }
            let model = NotchModel()
            model.persona.sounds = false
            model.hasNotch = ProcessInfo.processInfo.environment["NOTCH"] != nil
            let size = CGSize(width: 860, height: 400)
            let window = NSWindow(contentRect: NSRect(x: -5000, y: -5000, width: size.width, height: size.height),
                                  styleMask: .borderless, backing: .buffered, defer: false)
            let host = NSHostingView(rootView: NotchRootView(model: model).background(Color(red: 0.32, green: 0.33, blue: 0.5)))
            window.contentView = host
            window.orderFrontRegardless()

            func shot(_ name: String) async {
                try? await Task.sleep(for: .seconds(1.2))
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
                host.cacheDisplay(in: host.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
            }
            let box = model.toolbox
            box.reminders.items.forEach { box.reminders.remove($0) }
            box.reminders.add("Call mom", at: Date().addingTimeInterval(1200))
            box.reminders.add("Dentist", at: Date().addingTimeInterval(90_000))
            box.scratch = "Ideas for the weekend\n– new guitar strings"
            model.pinned = true
            model.tab = .toolbox
            model.open()
            await shot("tools")
            box.query = "20% of 1250"
            await shot("math")
            box.query = "remind stretch in 20 min"
            await shot("remind")
            box.query = "100 usd in eur"
            try? await Task.sleep(for: .seconds(2))
            await shot("currency")
            box.query = "saf"
            await shot("app")
            box.query = ""
            box.showQR("https://github.com/xthsnd/notchling")
            box.toggleAwake()
            await shot("qr")
            Loc.shared.lang = .hu
            box.qrText = nil
            await shot("tools-hu")
            model.showPeek(.remind("Call mom"), seconds: 30)
            await shot("banner")
            model.close()
            await shot("peek-remind")
            model.showPeek(.water(3, 8), seconds: 30)
            await shot("peek-water")
            Loc.shared.lang = .en
            let start = Date()
            while !TextGrab.isWarm { try? await Task.sleep(for: .seconds(0.5)) }
            print("warm after", Date().timeIntervalSince(start))
            let read = TextGrab.recognize(URL(fileURLWithPath: dir).appendingPathComponent("tools.png"))
            print("OCR:", read.replacingOccurrences(of: "\n", with: " | "))
            print("wake lock held: \(box.awake.isOn)")
            NSApp.terminate(nil)
        }
    }
}
#endif
