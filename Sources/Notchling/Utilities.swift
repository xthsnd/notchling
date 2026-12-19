import AppKit
import Foundation
import IOKit.ps
import EventKit
import SwiftUI

// MARK: Persistence helper

enum Store {
    static func load<T: Decodable>(_ key: String, as: T.Type) -> T? {
        guard let d = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }
    static func save<T: Encodable>(_ key: String, _ value: T) {
        if let d = try? JSONEncoder().encode(value) { UserDefaults.standard.set(d, forKey: key) }
    }
}

// MARK: Timer / Pomodoro

@Observable @MainActor
final class TimerModel {
    var label = ""
    var total: Double = 0
    var endDate: Date?
    var pausedRemaining: Double?
    var completedToday = 0
    @ObservationIgnored var playSound = true
    @ObservationIgnored var onFinish: (String) -> Void = { _ in }

    var isActive: Bool { endDate != nil || pausedRemaining != nil }
    var isRunning: Bool { endDate != nil }

    func start(minutes: Double, label: String) {
        total = minutes * 60
        self.label = label.isEmpty ? tr("Focus", "Fókusz") : label
        pausedRemaining = nil
        endDate = Date().addingTimeInterval(total)
    }

    func remaining(at now: Date = Date()) -> Double {
        if let pausedRemaining { return pausedRemaining }
        guard let endDate else { return 0 }
        return max(0, endDate.timeIntervalSince(now))
    }

    func progress(at now: Date = Date()) -> Double {
        total > 0 ? 1 - remaining(at: now) / total : 0
    }

    func pause() { guard isRunning else { return }; pausedRemaining = remaining(); endDate = nil }
    func resume() { guard let p = pausedRemaining else { return }; endDate = Date().addingTimeInterval(p); pausedRemaining = nil }
    func cancel() { endDate = nil; pausedRemaining = nil }

    func extend(minutes: Double) {
        total += minutes * 60
        if let e = endDate { endDate = e.addingTimeInterval(minutes * 60) }
        if let p = pausedRemaining { pausedRemaining = p + minutes * 60 }
    }

    func tick() {
        guard let endDate, endDate <= Date() else { return }
        self.endDate = nil
        completedToday += 1
        if playSound { NSSound(named: "Glass")?.play() }
        onFinish(label)
    }

    static func format(_ s: Double) -> String {
        let i = Int(s.rounded(.up))
        return i >= 3600 ? String(format: "%d:%02d:%02d", i / 3600, i / 60 % 60, i % 60) : String(format: "%d:%02d", i / 60, i % 60)
    }
}

// MARK: Tasks (notes with checkboxes)

@Observable @MainActor
final class NotesModel {
    struct Note: Codable, Identifiable, Equatable {
        var id = UUID()
        var text: String
        var date = Date()
        var done = false

        init(text: String) { self.text = text }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
            text = try c.decode(String.self, forKey: .text)
            date = try c.decodeIfPresent(Date.self, forKey: .date) ?? Date()
            done = try c.decodeIfPresent(Bool.self, forKey: .done) ?? false
        }
    }

    var notes: [Note] = Store.load("notes", as: [Note].self) ?? [] {
        didSet { Store.save("notes", notes) }
    }
    var completedToday = 0

    var open: [Note] { notes.filter { !$0.done } }

    func add(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        notes.insert(Note(text: t), at: 0)
    }

    func toggle(_ note: Note) {
        guard let i = notes.firstIndex(where: { $0.id == note.id }) else { return }
        notes[i].done.toggle()
        if notes[i].done { completedToday += 1 }
    }

    /// Marks the first open task whose text contains `query` as done.
    func complete(matching query: String) -> Note? {
        let q = query.lowercased()
        guard let i = notes.firstIndex(where: { !$0.done && $0.text.lowercased().contains(q) }) else { return nil }
        notes[i].done = true
        completedToday += 1
        return notes[i]
    }

    func remove(_ note: Note) { notes.removeAll { $0.id == note.id } }
    func clearDone() { notes.removeAll { $0.done } }
}

// MARK: System status

@Observable @MainActor
final class SystemMonitor {
    var battery: Int?
    var charging = false
    var onAC = false
    var cpu: Double = 0
    var memoryUsed: Double = 0
    var memoryTotalGB: Double = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824
    @ObservationIgnored var onPowerChange: (Int, Bool) -> Void = { _, _ in }
    @ObservationIgnored private var prevTicks: (UInt64, UInt64)?
    @ObservationIgnored private var started = false

    func update() {
        updateBattery()
        updateCPU()
        updateMemory()
    }

    private func updateBattery() {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else { return }
        for ps in list {
            guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any] else { continue }
            let cur = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let max = d[kIOPSMaxCapacityKey] as? Int ?? 100
            let level = max > 0 ? cur * 100 / max : cur
            let ac = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
            let wasAC = onAC
            battery = level
            charging = d[kIOPSIsChargingKey] as? Bool ?? false
            onAC = ac
            if started && wasAC != ac { onPowerChange(level, ac) }
            started = true
            return
        }
    }

    private func updateCPU() {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return }
        let t = info.cpu_ticks
        let busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3)
        let all = busy + UInt64(t.2)
        if let (pb, pa) = prevTicks, all > pa { cpu = Double(busy - pb) / Double(all - pa) }
        prevTicks = (busy, all)
    }

    private func updateMemory() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let r = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard r == KERN_SUCCESS else { return }
        let page = Double(vm_kernel_page_size)
        let used = (Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)) * page
        memoryUsed = used / Double(ProcessInfo.processInfo.physicalMemory)
    }

    var summary: String {
        var parts: [String] = []
        if let battery { parts.append("Battery: \(battery)%\(onAC ? (charging ? ", charging" : ", on AC") : ", on battery")") }
        parts.append("CPU: \(Int(cpu * 100))%")
        parts.append(String(format: "Memory: %.0f%% of %.0f GB", memoryUsed * 100, memoryTotalGB))
        parts.append("Time: \(Date().formatted(date: .complete, time: .shortened))")
        return parts.joined(separator: "; ")
    }
}

// MARK: Calendar

@Observable @MainActor
final class CalendarModel {
    struct Event: Identifiable {
        let id: String
        let title: String
        let start: Date
        let end: Date
        let color: Color
    }

    private let store = EKEventStore()
    var authorized = EKEventStore.authorizationStatus(for: .event) == .fullAccess
    var events: [Event] = []

    func requestAccess() async {
        let ok = (try? await store.requestFullAccessToEvents()) ?? false
        authorized = ok
        refresh()
    }

    func refresh() {
        guard authorized else { return }
        let now = Date()
        let pred = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(86_400), calendars: nil)
        events = store.events(matching: pred)
            .filter { !$0.isAllDay && $0.endDate > now }
            .sorted { $0.startDate < $1.startDate }
            .prefix(5)
            .map { Event(id: $0.eventIdentifier ?? UUID().uuidString, title: $0.title ?? "Event",
                         start: $0.startDate, end: $0.endDate,
                         color: Color(cgColor: $0.calendar?.cgColor ?? NSColor.systemBlue.cgColor)) }
    }

    var summary: String {
        guard authorized else { return "Calendar access not granted (the user can enable it in the Today tab)." }
        if events.isEmpty { return "No events in the next 24 hours." }
        return events.map { "\($0.start.formatted(date: .omitted, time: .shortened))–\($0.end.formatted(date: .omitted, time: .shortened)): \($0.title)" }
            .joined(separator: "\n")
    }
}

// MARK: Weather (Open-Meteo, no key)

@Observable @MainActor
final class WeatherModel {
    struct Day: Identifiable { let id = UUID(); let date: Date; let code: Int; let max: Double; let min: Double }

    var place: String?
    var temperature: Double?
    var feelsLike: Double?
    var wind: Double?
    var code: Int?
    var days: [Day] = []
    var error: String?
    var updated: Date?
    @ObservationIgnored private var coords: (Double, Double, String)?
    @ObservationIgnored private var coordsFor = ""

    func refresh(city: String, unit: TempUnit, force: Bool = false) async {
        let c = city.trimmingCharacters(in: .whitespaces)
        guard !c.isEmpty else { place = nil; temperature = nil; days = []; return }
        if !force, let updated, Date().timeIntervalSince(updated) < 900, coordsFor == c { return }
        error = nil
        if coordsFor != c || coords == nil {
            var g = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
            g.queryItems = [.init(name: "name", value: c), .init(name: "count", value: "1")]
            guard let obj = await Self.json(g.url!) as? [String: Any],
                  let r = (obj["results"] as? [[String: Any]])?.first,
                  let lat = r["latitude"] as? Double, let lon = r["longitude"] as? Double else {
                error = tr("City not found", "Nem találom a várost"); return
            }
            coords = (lat, lon, [r["name"] as? String, r["country_code"] as? String].compactMap { $0 }.joined(separator: ", "))
            coordsFor = c
        }
        guard let (lat, lon, name) = coords else { return }
        var f = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        f.queryItems = [
            .init(name: "latitude", value: String(lat)), .init(name: "longitude", value: String(lon)),
            .init(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m"),
            .init(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min"),
            .init(name: "timezone", value: "auto"), .init(name: "forecast_days", value: "4"),
            .init(name: "temperature_unit", value: unit == .celsius ? "celsius" : "fahrenheit"),
        ]
        guard let obj = await Self.json(f.url!) as? [String: Any], let cur = obj["current"] as? [String: Any] else {
            error = tr("Weather unavailable", "Az időjárás nem elérhető"); return
        }
        place = name
        temperature = cur["temperature_2m"] as? Double
        feelsLike = cur["apparent_temperature"] as? Double
        wind = cur["wind_speed_10m"] as? Double
        code = cur["weather_code"] as? Int
        if let daily = obj["daily"] as? [String: Any],
           let times = daily["time"] as? [String], let codes = daily["weather_code"] as? [Int],
           let maxs = daily["temperature_2m_max"] as? [Double], let mins = daily["temperature_2m_min"] as? [Double] {
            let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"
            days = times.indices.compactMap { i in
                guard i < codes.count, i < maxs.count, i < mins.count, let dt = fmt.date(from: times[i]) else { return nil }
                return Day(date: dt, code: codes[i], max: maxs[i], min: mins[i])
            }
        }
        updated = Date()
    }

    private static func json(_ url: URL) async -> Any? {
        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    static func symbol(_ code: Int?) -> String {
        switch code ?? -1 {
        case 0: "sun.max.fill"
        case 1, 2: "cloud.sun.fill"
        case 3: "cloud.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 61...67, 80...82: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "questionmark"
        }
    }

    @MainActor static func describe(_ code: Int?) -> String {
        switch code ?? -1 {
        case 0: tr("Clear", "Derült")
        case 1, 2: tr("Partly cloudy", "Részben felhős")
        case 3: tr("Overcast", "Borult")
        case 45, 48: tr("Fog", "Köd")
        case 51...57: tr("Drizzle", "Szitálás")
        case 61...67, 80...82: tr("Rain", "Eső")
        case 71...77, 85, 86: tr("Snow", "Havazás")
        case 95...99: tr("Thunderstorm", "Zivatar")
        default: "–"
        }
    }

    func summary(unit: TempUnit) -> String {
        guard let place, let temperature else { return "Weather not set up (the user can set a city in Settings)." }
        var s = "\(place): \(Int(temperature.rounded()))\(unit.symbol), code \(code ?? -1), feels like \(Int((feelsLike ?? temperature).rounded()))\(unit.symbol), wind \(Int(wind ?? 0)) km/h."
        for d in days { s += "\n\(d.date.formatted(.dateTime.weekday(.wide))): \(Int(d.min.rounded()))–\(Int(d.max.rounded()))\(unit.symbol), code \(d.code)" }
        return s + "\n(WMO weather codes: 0 clear, 1-3 clouds, 45/48 fog, 5x drizzle, 6x/8x rain, 7x snow, 9x thunder)"
    }
}
