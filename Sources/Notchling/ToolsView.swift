import SwiftUI

struct ToolsView: View {
    var model: NotchModel
    @State private var page = 0

    var body: some View {
        VStack(spacing: 8) {
            Picker("", selection: $page) {
                Text(tr("Today", "Ma")).tag(0)
                Text(tr("Focus", "Fókusz")).tag(1)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 200)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .trailing) {
                Text(Date().formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
            }

            if page == 0 {
                HStack(spacing: 10) {
                    WeatherCard(model: model, weather: model.weather).frame(width: 190)
                    CalendarCard(calendar: model.calendar)
                    SystemCard(system: model.system).frame(width: 140)
                    StatsCard(model: model).frame(width: 140)
                }
            } else {
                HStack(spacing: 10) {
                    TimerCard(model: model, timer: model.timer).frame(width: 200)
                    TasksCard(model: model, notes: model.notes)
                }
            }
        }
    }
}

// MARK: Focus

struct TimerCard: View {
    var model: NotchModel
    @Bindable var timer: TimerModel
    @State private var label = ""

    var body: some View {
        Card(title: tr("Timer", "Időzítő"), icon: "timer") {
            if timer.isActive {
                TimelineView(.periodic(from: .now, by: 0.5)) { tl in
                    ZStack {
                        Circle().stroke(.white.opacity(0.12), lineWidth: 7)
                        Circle().trim(from: 0, to: timer.progress(at: tl.date))
                            .stroke(Color(red: 1, green: 0.42, blue: 0.42), style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 1) {
                            Text(TimerModel.format(timer.remaining(at: tl.date)))
                                .font(.system(size: 20, weight: .bold, design: .rounded)).monospacedDigit()
                            Text(timer.label).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.55)).lineLimit(1)
                        }
                    }
                    .frame(width: 112, height: 112)
                    .frame(maxWidth: .infinity)
                }
                HStack {
                    Spacer()
                    IconButton(icon: timer.isRunning ? "pause.fill" : "play.fill", size: 12) {
                        timer.isRunning ? timer.pause() : timer.resume()
                    }
                    IconButton(icon: "plus.circle", size: 12, help: "+5 min") { timer.extend(minutes: 5) }
                    IconButton(icon: "xmark", size: 12) { timer.cancel() }
                    Spacer()
                }
            } else {
                TextField(tr("What are you focusing on?", "Mire fókuszálsz?"), text: $label)
                    .textFieldStyle(.plain).font(.system(size: 11.5))
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.08)))
                let presets: [(String, Double)] = [("1m", 1), ("5m", 5), ("15m", 15), ("🍅 25m", 25), ("45m", 45), ("60m", 60)]
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(presets, id: \.0) { p in
                        Chip(title: p.0) { timer.start(minutes: p.1, label: label.isEmpty && p.1 == 25 ? "Pomodoro" : label) }
                    }
                }
                Spacer(minLength: 0)
                Text(timer.completedToday > 0
                     ? tr("Done today: \(timer.completedToday) 🍅", "Ma kész: \(timer.completedToday) 🍅")
                     : tr("You can also ask Claude: “start 10 minutes”", "Kérheted Claude-tól is: „indíts 10 percet”"))
                    .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.4))
            }
        }
    }
}

struct TasksCard: View {
    var model: NotchModel
    var notes: NotesModel
    @State private var draft = ""

    var body: some View {
        Card(title: tr("Tasks", "Feladatok"), icon: "checklist") {
            HStack(spacing: 4) {
                TextField(tr("Add a task…", "Új feladat…"), text: $draft)
                    .textFieldStyle(.plain).font(.system(size: 11.5))
                    .onSubmit { notes.add(draft); draft = "" }
                IconButton(icon: "plus", size: 9) { notes.add(draft); draft = "" }
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.08)))
            if notes.notes.isEmpty {
                Text(tr("Nothing yet. Claude can add tasks too.", "Még üres. Claude is tud ide írni."))
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.4))
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 5) {
                    ForEach(notes.open + notes.notes.filter(\.done)) { note in
                        TaskRow(note: note,
                                onToggle: { notes.toggle(note); if !note.done { model.reward(1); model.flash(.happy, for: 1.2) } },
                                onDelete: { notes.remove(note) })
                    }
                }
            }
            .scrollIndicators(.never)
            if notes.notes.contains(where: \.done) {
                HStack {
                    Text(tr("\(notes.open.count) open", "\(notes.open.count) nyitott")).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.4))
                    Spacer()
                    Button(tr("Clear done", "Késznek törlése")) { notes.clearDone() }
                        .buttonStyle(.plain).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(.white.opacity(0.55))
                }
            }
        }
    }
}

struct TaskRow: View {
    var note: NotesModel.Note
    var onToggle: () -> Void
    var onDelete: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: note.done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 12))
                .foregroundStyle(note.done ? .green : .white.opacity(0.5))
                .onTapGesture(perform: onToggle)
                .contentTransition(.symbolEffect(.replace))
            Text(note.text).font(.system(size: 11)).textSelection(.enabled)
                .strikethrough(note.done)
                .foregroundStyle(.white.opacity(note.done ? 0.4 : 1))
                .frame(maxWidth: .infinity, alignment: .leading)
            if hover { IconButton(icon: "trash", size: 8, action: onDelete) }
        }
        .onHover { hover = $0 }
    }
}

// MARK: Today

struct WeatherCard: View {
    var model: NotchModel
    var weather: WeatherModel

    var body: some View {
        Card(title: tr("Weather", "Időjárás"), icon: "cloud.sun") {
            if model.persona.weatherCity.isEmpty {
                Text(tr("Set your city in ⚙︎ Settings to see the weather.", "Állítsd be a városod a ⚙︎ beállításokban."))
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5))
                Chip(title: tr("Open settings", "Beállítások")) { model.tab = .settings }
            } else if let t = weather.temperature {
                HStack(spacing: 10) {
                    Image(systemName: WeatherModel.symbol(weather.code))
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 30))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("\(Int(t.rounded()))\(model.persona.tempUnit.symbol)").font(.system(size: 24, weight: .bold, design: .rounded))
                        Text(WeatherModel.describe(weather.code)).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.6))
                    }
                }
                Text(weather.place ?? "").font(.system(size: 10)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
                HStack(spacing: 8) {
                    ForEach(weather.days.dropFirst().prefix(3)) { d in
                        VStack(spacing: 2) {
                            Text(d.date.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: 9.5, weight: .semibold))
                            Image(systemName: WeatherModel.symbol(d.code)).symbolRenderingMode(.multicolor).font(.system(size: 13))
                            Text("\(Int(d.max.rounded()))°/\(Int(d.min.rounded()))°").font(.system(size: 9)).foregroundStyle(.white.opacity(0.6))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } else if let e = weather.error {
                Text(e).font(.system(size: 10.5)).foregroundStyle(.orange)
            } else {
                ProgressView().controlSize(.small)
            }
        }
    }
}

struct SystemCard: View {
    var system: SystemMonitor

    var body: some View {
        Card(title: "Mac", icon: "laptopcomputer") {
            if let b = system.battery {
                meter(icon: system.onAC ? "battery.100percent.bolt" : "battery.75percent", label: tr("Battery", "Akku"), value: Double(b) / 100,
                      text: "\(b)%", color: b <= 20 && !system.onAC ? .red : .green)
            }
            meter(icon: "cpu", label: "CPU", value: system.cpu, text: "\(Int(system.cpu * 100))%", color: .orange)
            meter(icon: "memorychip", label: "RAM", value: system.memoryUsed, text: "\(Int(system.memoryUsed * 100))%", color: .purple)
        }
    }

    private func meter(icon: String, label: String, value: Double, text: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Label(label, systemImage: icon).font(.system(size: 10))
                Spacer()
                Text(text).font(.system(size: 10, weight: .bold)).monospacedDigit()
            }
            .foregroundStyle(.white.opacity(0.75))
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.1))
                    Capsule().fill(color.gradient).frame(width: g.size.width * min(max(value, 0), 1))
                }
            }
            .frame(height: 5)
            .animation(.easeInOut, value: value)
        }
    }
}

struct StatsCard: View {
    var model: NotchModel

    var body: some View {
        Card(title: tr("Stats", "Statisztika"), icon: "chart.bar.fill") {
            stat("music.note", tr("Songs", "Dalok"), model.music.history.count)
            stat("timer", tr("Focus", "Fókusz"), model.timer.completedToday)
            stat("checkmark.circle", tr("Tasks done", "Kész feladat"), model.notes.completedToday)
            stat("sparkles", tr("Chats", "Chatek"), model.chatsToday)
            stat("hand.thumbsup", tr("Pets (all)", "Simik (össz.)"), model.persona.pets)
        }
    }

    private func stat(_ icon: String, _ label: String, _ value: Int) -> some View {
        HStack {
            Label(label, systemImage: icon).font(.system(size: 10)).foregroundStyle(.white.opacity(0.7))
            Spacer()
            Text("\(value)").font(.system(size: 11, weight: .bold, design: .rounded)).monospacedDigit()
        }
    }
}

struct CalendarCard: View {
    var calendar: CalendarModel

    var body: some View {
        Card(title: tr("Up next", "Következik"), icon: "calendar") {
            if !calendar.authorized {
                Text(tr("Want me to see your calendar?", "Lássam a naptáradat?")).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5))
                Chip(title: tr("Allow calendar", "Naptár engedélyezése")) { Task { await calendar.requestAccess() } }
            } else if calendar.events.isEmpty {
                Text(tr("You're free for the next 24 hours. 🎉", "Szabad vagy a következő 24 órában. 🎉"))
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.55))
            } else {
                ForEach(calendar.events.prefix(4)) { e in
                    HStack(spacing: 6) {
                        Capsule().fill(e.color).frame(width: 3, height: 24)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(e.title).font(.system(size: 10.5, weight: .semibold)).lineLimit(1)
                            Text("\(e.start.formatted(date: .omitted, time: .shortened)) – \(e.end.formatted(date: .omitted, time: .shortened))")
                                .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.5))
                        }
                    }
                }
            }
        }
    }
}
