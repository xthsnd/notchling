import AppKit
import AVFoundation
import CoreImage.CIFilterBuiltins
import IOKit.pwr_mgt
import SwiftUI
import Vision

// MARK: Reminders

@Observable @MainActor
final class ReminderModel {
    struct Item: Codable, Identifiable, Equatable {
        var id = UUID()
        var text: String
        var date: Date
    }

    private(set) var items: [Item] = Store.load("reminders", as: [Item].self) ?? [] {
        didSet { Store.save("reminders", items) }
    }
    @ObservationIgnored var onDue: (Item) -> Void = { _ in }

    @discardableResult
    func add(_ text: String, at date: Date) -> Item {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let item = Item(text: t.isEmpty ? tr("Reminder", "Emlékeztető") : t, date: date)
        items = (items + [item]).sorted { $0.date < $1.date }
        return item
    }

    func remove(_ item: Item) { items.removeAll { $0.id == item.id } }

    /// Fires one due reminder per call, so several overdue ones show up one after the other.
    func tick() {
        guard let first = items.first, first.date <= Date() else { return }
        items.removeFirst()
        onDue(first)
    }

    static func when(_ d: Date) -> String {
        let time = d.formatted(date: .omitted, time: .shortened)
        if Calendar.current.isDateInToday(d) { return time }
        if Calendar.current.isDateInTomorrow(d) { return tr("tomorrow ", "holnap ") + time }
        return d.formatted(.dateTime.month(.abbreviated).day()) + " " + time
    }
}

// MARK: Water

@Observable @MainActor
final class WaterModel {
    private struct Day: Codable { var day: String; var count: Int }
    private static var today: String { {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: Date())
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }() }

    private(set) var count = 0
    var goal = UserDefaults.standard.object(forKey: "water.goal") as? Int ?? 8 {
        didSet { UserDefaults.standard.set(goal, forKey: "water.goal") }
    }
    /// Minutes between nudges, 0 = off.
    var remindEvery = UserDefaults.standard.integer(forKey: "water.every") {
        didSet { UserDefaults.standard.set(remindEvery, forKey: "water.every"); last = Date() }
    }
    @ObservationIgnored private var last = Date()

    init() { rollover() }

    func rollover() {
        let d = Store.load("water.day", as: Day.self)
        count = d?.day == Self.today ? d?.count ?? 0 : 0
    }

    func add(_ n: Int) {
        rollover()
        count = max(0, count + n)
        Store.save("water.day", Day(day: Self.today, count: count))
        last = Date()
    }

    /// True when it is time for a nudge.
    func shouldNudge(userIdle: Bool) -> Bool {
        rollover()
        if userIdle { last = Date(); return false }
        guard remindEvery > 0, count < goal, Date().timeIntervalSince(last) > Double(remindEvery * 60) else { return false }
        last = Date()
        return true
    }
}

// MARK: Keep awake

@Observable @MainActor
final class KeepAwakeModel {
    private(set) var isOn = false
    private(set) var until: Date?
    @ObservationIgnored private var assertion: IOPMAssertionID = 0

    /// `minutes` nil = until switched off.
    @discardableResult
    func start(minutes: Double? = nil) -> Bool {
        stop()
        let ok = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                             IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                             "Notchling keep awake" as CFString, &assertion) == kIOReturnSuccess
        isOn = ok
        until = ok ? minutes.map { Date().addingTimeInterval($0 * 60) } : nil
        return ok
    }

    func stop() {
        guard isOn else { return }
        IOPMAssertionRelease(assertion)
        isOn = false
        until = nil
    }

    func tick() { if let until, until <= Date() { stop() } }
}

// MARK: World clock

@Observable @MainActor
final class WorldClockModel {
    var zones: [String] = UserDefaults.standard.stringArray(forKey: "clock.zones") ?? ["America/New_York", "Europe/London", "Asia/Tokyo"] {
        didSet { UserDefaults.standard.set(zones, forKey: "clock.zones") }
    }

    static let choices = [
        "Pacific/Honolulu", "America/Los_Angeles", "America/Denver", "America/Chicago", "America/New_York", "America/Sao_Paulo",
        "Europe/London", "Europe/Lisbon", "Europe/Paris", "Europe/Berlin", "Europe/Budapest", "Europe/Athens", "Europe/Istanbul",
        "Europe/Kyiv", "Africa/Cairo", "Africa/Johannesburg", "Asia/Dubai", "Asia/Kolkata", "Asia/Bangkok", "Asia/Singapore",
        "Asia/Shanghai", "Asia/Seoul", "Asia/Tokyo", "Australia/Sydney", "Pacific/Auckland",
    ]
    static func city(_ id: String) -> String {
        (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: "_", with: " ")
    }
}

// MARK: Currency rates (European Central Bank via frankfurter.dev, no key)

@MainActor
final class RatesModel {
    private struct Saved: Codable { var rates: [String: Double]; var date: String; var fetched: Date }
    private struct Response: Decodable { let date: String; let rates: [String: Double] }
    private var saved = Store.load("fx", as: Saved.self)

    func convert(_ amount: Double, _ from: String, _ to: String) async -> (value: Double, date: String)? {
        if saved == nil || Date().timeIntervalSince(saved!.fetched) > 6 * 3600 { await refresh() }
        guard let s = saved, let a = from == "EUR" ? 1 : s.rates[from], let b = to == "EUR" ? 1 : s.rates[to] else { return nil }
        return (amount / a * b, s.date)
    }

    private func refresh() async {
        var req = URLRequest(url: URL(string: "https://api.frankfurter.dev/v1/latest?base=EUR")!)
        req.timeoutInterval = 8
        guard let (data, resp) = try? await URLSession.shared.data(for: req), (resp as? HTTPURLResponse)?.statusCode == 200,
              let r = try? JSONDecoder().decode(Response.self, from: data) else { return }
        saved = Saved(rates: r.rates, date: r.date, fetched: Date())
        Store.save("fx", saved!)
    }
}

// MARK: Apps

@MainActor
final class AppIndex {
    struct App { let name: String; let url: URL }
    private var apps: [App] = []
    private var loaded = Date.distantPast

    func refresh() {
        guard Date().timeIntervalSince(loaded) > 120 else { return }
        loaded = Date()
        Task {
            apps = await Task.detached(priority: .utility) {
                let fm = FileManager.default
                let dirs = ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
                            "/System/Library/CoreServices/Applications", NSHomeDirectory() + "/Applications"]
                var seen = Set<String>()
                var out = [App(name: "Finder", url: URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app"))]
                for dir in dirs {
                    for f in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where f.hasSuffix(".app") {
                        let url = URL(fileURLWithPath: dir).appendingPathComponent(f)
                        let name = String(f.dropLast(4))
                        if seen.insert(name).inserted { out.append(App(name: name, url: url)) }
                    }
                }
                return out
            }.value
        }
    }

    func search(_ q: String, limit: Int = 3) -> [App] {
        let q = q.lowercased().trimmingCharacters(in: .whitespaces)
        guard q.count >= 2 else { return [] }
        func score(_ name: String) -> Int? {
            let n = name.lowercased()
            if n == q { return 0 }
            if n.hasPrefix(q) { return 1 }
            if n.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { $0.hasPrefix(q) }) { return 2 }
            return n.contains(q) && q.count >= 3 ? 3 : nil
        }
        var hits: [(score: Int, app: App)] = []
        for a in apps { if let s = score(a.name) { hits.append((s, a)) } }
        hits.sort { a, b in a.score != b.score ? a.score < b.score : a.app.name.count < b.app.name.count }
        return hits.prefix(limit).map { $0.app }
    }
}

// MARK: Text from screen, QR

enum TextGrab {
    enum Outcome { case text(String), empty, cancelled, denied }

    /// Lets the user drag a rectangle (system crosshair) and reads the text in it, entirely on device.
    /// `onRead` runs once the picture is taken and the reading starts.
    static func run(onRead: @escaping @MainActor () -> Void) async -> Outcome {
        await warmUp()
        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            return .denied
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("notchling-ocr-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        return await Task.detached(priority: .userInitiated) { () -> Outcome in
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = ["-i", "-x", file.path]
            do { try p.run() } catch { return .cancelled }
            p.waitUntilExit()
            guard FileManager.default.fileExists(atPath: file.path) else { return .cancelled }
            await onRead()
            let text = recognize(file)
            return text.isEmpty ? .empty : .text(text)
        }.value
    }

    /// macOS loads the recognition model once per app launch, which can take up to a minute or two;
    /// every read after that is instant. So load it in the background when it is likely to be needed.
    @MainActor static private(set) var isWarm = false
    @MainActor private static var warming = false
    @MainActor static func warmUp() {
        guard !warming else { return }
        warming = true
        let image = NSImage(size: NSSize(width: 240, height: 60), flipped: false) { r in
            NSColor.white.setFill(); r.fill()
            ("Notchling" as NSString).draw(at: NSPoint(x: 20, y: 12), withAttributes: [.font: NSFont.systemFont(ofSize: 30), .foregroundColor: NSColor.black])
            return true
        }
        guard let data = image.tiffRepresentation else { return }
        Task {
            _ = await Task.detached(priority: .utility) { recognize(VNImageRequestHandler(data: data)) }.value
            isWarm = true
        }
    }

    static func recognize(_ url: URL) -> String {
        // The simpler built-in recognizer needs no model, so it still works if the accurate one can't load.
        let text = recognize(VNImageRequestHandler(url: url))
        return text.isEmpty ? recognize(VNImageRequestHandler(url: url), level: .fast) : text
    }

    private static func recognize(_ handler: VNImageRequestHandler, level: VNRequestTextRecognitionLevel = .accurate) -> String {
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = level
        req.usesLanguageCorrection = false  // it strips accents from languages it does not know well
        req.automaticallyDetectsLanguage = true
        do { try handler.perform([req]) } catch { NSLog("Notchling text recognition: %@", "\(error)") }
        return (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}

enum QRCode {
    static func image(_ text: String) -> NSImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }
}

// MARK: Mirror (camera preview, nothing is recorded)

@Observable @MainActor
final class MirrorModel {
    enum State { case off, on, denied, noCamera }
    private(set) var state: State = .off
    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let queue = DispatchQueue(label: "notchling.mirror")

    func start() {
        Task {
            guard await AVCaptureDevice.requestAccess(for: .video) else { state = .denied; return }
            if session.inputs.isEmpty {
                guard let cam = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: cam),
                      session.canAddInput(input) else { state = .noCamera; return }
                session.addInput(input)
            }
            state = .on
            nonisolated(unsafe) let s = session
            queue.async { s.startRunning() }
        }
    }

    func stop() {
        guard state != .off else { return }
        state = .off
        nonisolated(unsafe) let s = session
        queue.async { if s.isRunning { s.stopRunning() } }
    }
}

struct CameraPreview: NSViewRepresentable {
    var session: AVCaptureSession
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        if let c = layer.connection, c.isVideoMirroringSupported {
            c.automaticallyAdjustsVideoMirroring = false
            c.isVideoMirrored = true
        }
        v.layer = layer
        v.wantsLayer = true
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

// MARK: Quick bar

struct QuickResult: Identifiable {
    let id: String
    let icon: String
    let title: String
    let subtitle: String
    var hint = "↩"
    let run: @MainActor () -> Void
}

/// State and actions of the Toolbox tab.
@Observable @MainActor
final class ToolboxModel {
    var query = "" { didSet { if query != oldValue { selected = 0; updateCurrency() } } }
    var selected = 0
    var qrText: String?
    var scratch = UserDefaults.standard.string(forKey: "scratchpad") ?? "" {
        didSet { UserDefaults.standard.set(scratch, forKey: "scratchpad") }
    }
    private(set) var colors = UserDefaults.standard.stringArray(forKey: "colors") ?? []
    private(set) var currency: (query: String, title: String, plain: String, date: String)?

    let reminders = ReminderModel()
    let water = WaterModel()
    let awake = KeepAwakeModel()
    let clocks = WorldClockModel()
    let mirror = MirrorModel()
    @ObservationIgnored let rates = RatesModel()
    @ObservationIgnored let apps = AppIndex()
    @ObservationIgnored weak var app: NotchModel?
    @ObservationIgnored private var currencyTask: Task<Void, Never>?

    var busy: Bool { !query.isEmpty || mirror.state != .off || qrText != nil }
    private var hu: Bool { Loc.shared.lang == .hu }

    func reset() {
        query = ""
        qrText = nil
        mirror.stop()
    }

    func addScratch(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        scratch = scratch.isEmpty ? t : scratch + "\n" + t
    }

    func copy(_ text: String, say message: String? = nil) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        app?.say(message ?? tr("Copied!", "Kimásolva!"), seconds: 1.5)
    }

    // MARK: Actions

    func pickColor() {
        app?.close()
        NSColorSampler().show { [weak self] color in
            let rgb = color?.usingColorSpace(.sRGB)
            let hex = rgb.map { String(format: "#%02X%02X%02X", Int(($0.redComponent * 255).rounded()), Int(($0.greenComponent * 255).rounded()), Int(($0.blueComponent * 255).rounded())) }
            Task { @MainActor in
                guard let self, let hex else { return }
                self.colors = Array(([hex] + self.colors.filter { $0 != hex }).prefix(8))
                UserDefaults.standard.set(self.colors, forKey: "colors")
                self.copy(hex)
                self.app?.showPeek(.info("eyedropper", tr("\(hex) copied", "\(hex) kimásolva")))
            }
        }
    }

    func grabText() {
        app?.close()
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            let outcome = await TextGrab.run { [weak self] in
                guard !TextGrab.isWarm else { return }
                self?.app?.showPeek(.info("text.viewfinder", tr("Reading… the first time can take a minute", "Olvasom… az első alkalom eltarthat egy percig")), seconds: 150)
            }
            switch outcome {
            case .text(let t):
                copy(t)
                app?.showPeek(.info("text.viewfinder", tr("Copied: ", "Kimásolva: ") + t.replacingOccurrences(of: "\n", with: " ")), seconds: 5)
                app?.reward(1)
            case .empty: app?.showPeek(.info("text.viewfinder", tr("No text found there", "Ott nem találtam szöveget")))
            case .denied: app?.showPeek(.info("lock.shield", tr("Allow Screen Recording in System Settings, then try again", "Engedélyezd a képernyőfelvételt a Rendszerbeállításokban")), seconds: 6)
            case .cancelled: break
            }
        }
    }

    func toggleAwake() {
        if awake.isOn { awake.stop() } else if awake.start() { app?.say(tr("I'll keep the screen on", "Ébren tartom a gépet"), seconds: 2) }
    }

    func showQR(_ text: String? = nil) {
        let t = (text ?? NSPasteboard.general.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, t.utf8.count <= 1200 else {
            app?.say(t.isEmpty ? tr("Copy a link first", "Előbb másolj ki egy linket") : tr("Too long for a QR code", "Ez túl hosszú QR-kódnak"), seconds: 2.5)
            return
        }
        mirror.stop()
        qrText = t
    }

    func toggleMirror() {
        qrText = nil
        if mirror.state == .off { mirror.start() } else { mirror.stop() }
    }

    func remind(_ text: String, at date: Date) {
        let item = reminders.add(text, at: date)
        app?.say(tr("I'll remind you: ", "Szólok: ") + ReminderModel.when(item.date), seconds: 2.5)
    }

    // MARK: Results

    private func updateCurrency() {
        currencyTask?.cancel()
        let q = query
        guard let c = QuickParse.currency(q, home: hu ? "HUF" : "USD", decimalComma: hu) else { currency = nil; return }
        currencyTask = Task {
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled, let r = await rates.convert(c.amount, c.from, c.to), !Task.isCancelled else { return }
            let plain = QuickParse.format((r.value * 100).rounded() / 100)
            currency = (q, "\(plain) \(c.to)", plain, r.date)
        }
    }

    func run(_ r: QuickResult) {
        r.run()
        selected = 0
    }

    var results: [QuickResult] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, let app else { return [] }
        var out: [QuickResult] = []
        func done(_ f: @escaping @MainActor () -> Void) -> @MainActor () -> Void { { [weak self] in f(); self?.query = "" } }

        if let v = QuickParse.math(q, decimalComma: hu) {
            let s = QuickParse.format(v)
            out.append(QuickResult(id: "math", icon: "equal.circle.fill", title: s, subtitle: tr("Copy result", "Eredmény másolása"), run: done { self.copy(s) }))
        }
        if let c = QuickParse.unit(q, decimalComma: hu) {
            let s = QuickParse.format(c.result)
            out.append(QuickResult(id: "unit", icon: "ruler.fill", title: "\(s) \(c.to)",
                                   subtitle: "\(QuickParse.format(c.value)) \(c.from)", run: done { self.copy(s) }))
        }
        if let c = currency, c.query == query {
            out.append(QuickResult(id: "fx", icon: "banknote.fill", title: c.title,
                                   subtitle: tr("ECB reference rate, \(c.date)", "EKB középárfolyam, \(c.date)"), run: done { self.copy(c.plain) }))
        }
        if let (cmd, rest) = QuickParse.command(q) {
            switch cmd {
            case .timer:
                let t = QuickParse.time(rest) ?? QuickParse.time(rest.replacingOccurrences(of: #"^(\d+)"#, with: "$1m", options: .regularExpression))
                if let t, case let mins = t.date.timeIntervalSinceNow / 60, mins <= 600 {
                    out.append(QuickResult(id: "timer", icon: "timer", title: tr("Start timer: ", "Időzítő: ") + TimerModel.format((mins * 60).rounded()),
                                           subtitle: t.rest, run: done { app.timer.start(minutes: mins, label: t.rest) }))
                } else {
                    out.append(QuickResult(id: "timer", icon: "timer", title: tr("Timer", "Időzítő"), subtitle: tr("e.g. timer 10 tea", "pl. időzítő 10 tea"), hint: "", run: {}))
                }
            case .remind:
                if let t = QuickParse.time(rest) {
                    out.append(QuickResult(id: "remind", icon: "bell.fill", title: t.rest.isEmpty ? tr("Reminder", "Emlékeztető") : t.rest,
                                           subtitle: ReminderModel.when(t.date), run: done { self.remind(t.rest, at: t.date) }))
                } else {
                    out.append(QuickResult(id: "remind", icon: "bell.fill", title: tr("When?", "Mikor?"),
                                           subtitle: tr("e.g. remind call mom in 20 min · 18:30 · tomorrow 9:00", "pl. emlékeztess hívni anyát 20 perc múlva · 18:30 · holnap 9:00"), hint: "", run: {}))
                }
            case .task where !rest.isEmpty:
                out.append(QuickResult(id: "task", icon: "checklist", title: rest, subtitle: tr("Add task", "Új feladat"), run: done { app.notes.add(rest); app.say(tr("Added to tasks", "Feladatokhoz adva"), seconds: 1.5) }))
            case .note where !rest.isEmpty:
                out.append(QuickResult(id: "note", icon: "note.text", title: rest, subtitle: tr("Add to notes", "Jegyzethez adás"), run: done { self.addScratch(rest); app.say(tr("Noted", "Felírtam"), seconds: 1.5) }))
            case .qr where !rest.isEmpty:
                out.append(QuickResult(id: "qr", icon: "qrcode", title: rest, subtitle: tr("Show QR code", "QR-kód mutatása"), run: done { self.showQR(rest) }))
            default: break
            }
        } else if let t = QuickParse.time(q), !t.rest.isEmpty {
            out.append(QuickResult(id: "remind", icon: "bell.fill", title: t.rest, subtitle: tr("Remind me ", "Emlékeztető: ") + ReminderModel.when(t.date),
                                   run: done { self.remind(t.rest, at: t.date) }))
        }
        if let url = QuickParse.link(q) {
            out.append(QuickResult(id: "url", icon: "globe", title: q, subtitle: tr("Open in browser", "Megnyitás böngészőben"), run: done { NSWorkspace.shared.open(url); app.close() }))
        }
        for a in apps.search(q) {
            out.append(QuickResult(id: "app-" + a.url.path, icon: "app.fill", title: a.name, subtitle: tr("Open app", "App megnyitása"), run: done { NSWorkspace.shared.open(a.url); app.close() }))
        }
        out.append(QuickResult(id: "claude", icon: "sparkles", title: q, subtitle: tr("Ask Claude", "Kérdezd Claude-ot"), run: done { app.tab = .claude; app.chat.send(q) }))
        out.append(QuickResult(id: "web", icon: "magnifyingglass", title: q, subtitle: tr("Search the web", "Keresés a weben"), run: done {
            var c = URLComponents(string: "https://www.google.com/search")!
            c.queryItems = [URLQueryItem(name: "q", value: q)]
            if let u = c.url { NSWorkspace.shared.open(u) }
            app.close()
        }))
        return out
    }
}
