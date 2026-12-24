import AppKit
import SwiftUI

let claudeCoral = Color(red: 0.85, green: 0.47, blue: 0.34)

struct NotchShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(topRadius, bottomRadius) }
        set { topRadius = newValue.first; bottomRadius = newValue.second }
    }

    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX + topRadius, y: r.minY + topRadius),
                       control: CGPoint(x: r.minX + topRadius, y: r.minY))
        p.addLine(to: CGPoint(x: r.minX + topRadius, y: r.maxY - bottomRadius))
        p.addQuadCurve(to: CGPoint(x: r.minX + topRadius + bottomRadius, y: r.maxY),
                       control: CGPoint(x: r.minX + topRadius, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - topRadius - bottomRadius, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.maxX - topRadius, y: r.maxY - bottomRadius),
                       control: CGPoint(x: r.maxX - topRadius, y: r.maxY))
        p.addLine(to: CGPoint(x: r.maxX - topRadius, y: r.minY + topRadius))
        p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY),
                       control: CGPoint(x: r.maxX - topRadius, y: r.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: Root

struct NotchRootView: View {
    var model: NotchModel

    var body: some View {
        let size = model.currentSize
        let expanded = model.isOpen || model.peek != nil
        let shape = NotchShape(topRadius: expanded ? 12 : 6, bottomRadius: model.isOpen ? 30 : (expanded ? 22 : 12))
        ZStack(alignment: .top) {
            shape.fill(.black)
            if model.isOpen {
                OpenContent(model: model)
                    .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .top)))
            } else {
                ClosedContent(model: model).transition(.opacity)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay {
            if model.dropTargeted {
                shape.stroke(claudeCoral, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
            }
        }
        .shadow(color: .black.opacity(expanded ? 0.55 : 0), radius: 14, y: 6)
        .onDrop(of: [.fileURL], isTargeted: Binding(get: { model.dropTargeted }, set: { model.dropTargeted = $0 })) { providers in
            if model.tab == .claude, let first = providers.first {
                return ChatDrop.handle(first, chat: model.chat)
            }
            model.tab = .shelf
            return ShelfModel.handleDrop(providers, into: model.shelf)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.colorScheme, .dark)
        .animation(.spring(response: 0.42, dampingFraction: 0.78), value: model.isOpen)
        .animation(.spring(response: 0.45, dampingFraction: 0.78), value: model.peek)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: model.showsLyricsStrip)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: model.showsLyricsInline)
        .animation(.spring(response: 0.5, dampingFraction: 0.82), value: model.lyricLine)
    }
}

enum ChatDrop {
    nonisolated static func handle(_ provider: NSItemProvider, chat: ChatModel) -> Bool {
        guard provider.canLoadObject(ofClass: URL.self) else { return false }
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            guard let url else { return }
            Task { @MainActor in chat.attach(url) }
        }
        return true
    }
}

// MARK: Closed

struct ClosedContent: View {
    var model: NotchModel

    var body: some View {
        let h = model.notchSize.height
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                MascotView(mood: model.mood, look: model.look, size: h * 0.46, fps: 20)
                    .offset(x: 4, y: 1)
                    .frame(width: model.wing, height: h)
                if model.showsLyricsInline {
                    InlineLyric(model: model)
                        .frame(maxWidth: .infinity)
                        .transition(.opacity)
                } else {
                    Spacer(minLength: 0)
                }
                rightWing(h).frame(width: model.wing, height: h).offset(x: -4)
            }
            .frame(height: h)
            if let peek = model.peek {
                PeekView(model: model, peek: peek)
                    .frame(maxHeight: .infinity)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            } else if model.showsLyricsStrip {
                LyricStrip(model: model)
                    .frame(maxHeight: .infinity)
                    .transition(.opacity)
            }
        }
        .frame(width: model.closedSize.width, height: model.closedSize.height)
    }

    @ViewBuilder private func rightWing(_ h: CGFloat) -> some View {
        if model.chat.isStreaming {
            Image(systemName: "sparkles").font(.system(size: h * 0.4))
                .foregroundStyle(claudeCoral)
                .symbolEffect(.pulse)
        } else if model.shazam.isListening || model.dictation.isRecording {
            Image(systemName: "waveform").font(.system(size: h * 0.4))
                .foregroundStyle(.cyan)
                .symbolEffect(.variableColor.iterative)
        } else if model.timer.isActive {
            TimelineView(.periodic(from: .now, by: 1)) { tl in
                Text(TimerModel.format(model.timer.remaining(at: tl.date)))
                    .font(.system(size: 10, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(model.timer.isRunning ? Color(red: 1, green: 0.45, blue: 0.45) : .white.opacity(0.5))
                    .minimumScaleFactor(0.6)
            }
        } else if model.music.isPlaying {
            Visualizer(tint: model.look.tint, playing: true, style: model.persona.visualizer).frame(width: h * 0.55, height: h * 0.45)
        } else if let art = model.music.artwork {
            Image(nsImage: art).resizable().scaledToFill()
                .frame(width: h * 0.55, height: h * 0.55)
                .clipShape(RoundedRectangle(cornerRadius: 4))
                .opacity(0.7)
        } else if let b = model.system.battery, b <= 20, !model.system.onAC {
            Image(systemName: "battery.25percent").font(.system(size: h * 0.38)).foregroundStyle(.red)
        }
    }
}

/// Current lyric line, centred in the top row.
struct InlineLyric: View {
    var model: NotchModel

    var body: some View {
        let line = model.lyricLine ?? "♪"
        MarqueeText(text: line, start: model.lyricLineStart,
                    color: model.look.tint.mix(with: .white, by: 0.45))
            .padding(.horizontal, 4)
            .id(line)
            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
            .animation(.easeOut(duration: 0.3), value: line)
    }
}

struct LyricStrip: View {
    var model: NotchModel

    var body: some View {
        let line = model.lyricLine ?? "♪"
        MarqueeText(text: line, start: model.lyricLineStart,
                    color: model.look.tint.mix(with: .white, by: 0.45))
            .padding(.horizontal, 22)
            .id(line)
            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
            .animation(.easeOut(duration: 0.3), value: line)
            .padding(.bottom, 5)
    }
}

/// One line of text: centred when it fits, otherwise it scrolls once so the whole line is readable.
struct MarqueeText: View {
    var text: String
    var start: Date
    var color: Color

    var body: some View {
        GeometryReader { geo in
            let full = NotchModel.lyricWidth(text)
            let overflow = max(0, full - geo.size.width)
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: overflow == 0)) { tl in
                let t = tl.date.timeIntervalSince(start)
                let shift = overflow == 0 ? 0 : min(overflow, max(0, (t - 0.9) * 42))
                Text(text)
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .fixedSize()
                    .offset(x: -shift)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: overflow == 0 ? .center : .leading)
            }
            .mask {
                if overflow > 0 {
                    LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.06),
                                           .init(color: .black, location: 0.94), .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                } else {
                    Color.black
                }
            }
        }
        .clipped()
    }
}

struct PeekView: View {
    var model: NotchModel
    var peek: Peek

    var body: some View {
        HStack(spacing: 10) {
            leading
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12.5, weight: .bold)).lineLimit(1)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
            }
            Spacer(minLength: 0)
            trailing
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .foregroundStyle(.white)
    }

    private var title: String {
        let name = model.persona.displayName
        switch peek.kind {
        case .track: return model.music.track?.title ?? tr("Music", "Zene")
        case .battery(let l, let ac):
            if ac { return tr("Charger connected", "Töltő csatlakoztatva") }
            return l <= 20 ? tr("Low battery · \(l)%", "Alacsony töltöttség · \(l)%") : tr("On battery · \(l)%", "Akkumulátorról megy · \(l)%")
        case .timer(let label): return tr("Time's up: \(label)", "Lejárt: \(label)")
        case .claude: return tr("\(name) replied", "\(name) válaszolt")
        case .info(_, let t): return t
        case .levelUp: return tr("\(name) leveled up!", "\(name) szintet lépett!")
        case .event(let title, _): return title
        case .reminder(let t), .remind(let t): return t
        case .water: return tr("Time for a glass of water", "Ideje inni egy pohár vizet")
        case .screenshot(_, let copied):
            return copied ? tr("Screenshot copied to clipboard", "Képernyőfotó a vágólapon") : tr("Screenshot saved to the Shelf", "Képernyőfotó a polcon")
        }
    }

    private var subtitle: String {
        switch peek.kind {
        case .track: return [model.music.track?.artist, model.music.track?.album].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        case .battery(let l, let ac): return ac ? tr("\(l)% · charging", "\(l)% · töltődik") : tr("Plug in soon", "Érdemes bedugni")
        case .timer: return tr("Nice work! Take a short break. ☕️", "Szép munka! Tarts egy kis szünetet. ☕️")
        case .claude(let text): return text.replacingOccurrences(of: "\n", with: " ")
        case .info: return ""
        case .levelUp(let l): return tr("Lvl \(l) – check out new accessories in ⚙︎", "Lvl \(l) – nézd meg az új kiegészítőket ⚙︎")
        case .event(_, let start): return tr("Starts at \(start.formatted(date: .omitted, time: .shortened))", "Kezdés: \(start.formatted(date: .omitted, time: .shortened))")
        case .remind: return tr("Reminder", "Emlékeztető")
        case .water(let n, let goal): return tr("\(n) of \(goal) glasses today", "Ma \(n) / \(goal) pohár")
        case .reminder: return tr("Your eyes and back will thank you", "A szemed és a hátad hálás lesz")
        case .screenshot(let url, let copied):
            return copied ? tr("Paste it anywhere with ⌘V", "Bárhová beillesztheted: ⌘V") : url.lastPathComponent
        }
    }

    @ViewBuilder private var leading: some View {
        switch peek.kind {
        case .track:
            Group {
                if let art = model.music.artwork {
                    Image(nsImage: art).resizable().scaledToFill()
                } else {
                    model.music.tint.overlay(Image(systemName: "music.note"))
                }
            }
            .frame(width: 34, height: 34)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        case .battery(let l, let ac):
            Image(systemName: ac ? "battery.100percent.bolt" : "battery.75percent")
                .font(.system(size: 22)).foregroundStyle(ac ? .green : (l <= 20 ? .red : .white))
                .symbolEffect(.bounce, value: peek.id)
        case .timer:
            Image(systemName: "alarm.fill").font(.system(size: 20)).foregroundStyle(.orange)
                .symbolEffect(.bounce, options: .repeating, value: peek.id)
        case .claude:
            Image(systemName: "sparkles").font(.system(size: 20)).foregroundStyle(claudeCoral)
        case .info(let icon, _):
            Image(systemName: icon).font(.system(size: 20))
        case .levelUp:
            Image(systemName: "star.fill").font(.system(size: 20)).foregroundStyle(.yellow)
                .symbolEffect(.bounce, options: .repeating, value: peek.id)
        case .event:
            Image(systemName: "calendar.badge.clock").font(.system(size: 20)).foregroundStyle(.blue)
                .symbolEffect(.bounce, value: peek.id)
        case .reminder:
            Image(systemName: "figure.cooldown").font(.system(size: 20)).foregroundStyle(.mint)
        case .remind:
            Image(systemName: "bell.fill").font(.system(size: 20)).foregroundStyle(.yellow)
                .symbolEffect(.bounce, options: .repeating, value: peek.id)
        case .water:
            Image(systemName: "drop.fill").font(.system(size: 20)).foregroundStyle(.cyan)
                .symbolEffect(.bounce, value: peek.id)
        case .screenshot(let url, _):
            ScreenshotThumb(url: url)
        }
    }

    @ViewBuilder private var trailing: some View {
        if case .track = peek.kind {
            Visualizer(tint: model.look.tint, playing: model.music.isPlaying, style: model.persona.visualizer).frame(width: 22, height: 16)
        } else if case .water = peek.kind {
            Chip(title: tr("Done", "Megittam")) { model.toolbox.water.add(1); withAnimation { model.peek = nil } }
        } else if case .remind(let text) = peek.kind {
            ReminderButtons(model: model, text: text)
        }
    }
}

struct Visualizer: View {
    var tint: Color
    var playing: Bool
    var style: VisualizerStyle = .bars

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !playing)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                switch style {
                case .bars:
                    HStack(alignment: .center, spacing: geo.size.width * 0.12) {
                        ForEach(0..<4, id: \.self) { i in
                            Capsule().fill(tint).frame(height: geo.size.height * level(i, t))
                        }
                    }
                    .frame(maxHeight: .infinity)
                case .dots:
                    HStack(spacing: geo.size.width * 0.08) {
                        ForEach(0..<4, id: \.self) { i in
                            let v = level(i, t)
                            Circle().fill(tint.opacity(0.4 + 0.6 * v))
                                .frame(width: geo.size.width * 0.18, height: geo.size.width * 0.18)
                                .scaleEffect(0.6 + 0.6 * v)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .wave:
                    Path { p in
                        let w = geo.size.width, h = geo.size.height
                        for x in stride(from: 0, through: w, by: 1) {
                            let amp = playing ? 0.35 + 0.15 * sin(t * 3) : 0.05
                            let y = h / 2 + sin(x / w * .pi * 3 + t * 8) * h * amp
                            if x == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                        }
                    }
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
        }
    }

    private func level(_ i: Int, _ t: Double) -> Double {
        let f = [5.1, 7.3, 6.2, 8.7][i]
        return playing ? 0.3 + 0.7 * abs(sin(t * f + Double(i) * 1.3) * cos(t * f * 0.37)) : 0.2
    }
}

// MARK: Open

struct ReminderButtons: View {
    var model: NotchModel
    var text: String

    var body: some View {
        Chip(title: tr("+10 min", "+10 perc")) {
            model.toolbox.remind(text, at: Date().addingTimeInterval(600))
            withAnimation { model.peek = nil }
        }
        IconButton(icon: "checkmark", size: 11, help: tr("Dismiss", "Rendben")) { withAnimation { model.peek = nil } }
    }
}

struct OpenContent: View {
    @Bindable var model: NotchModel

    private let leftTabs: [NotchTab] = [.home, .claude, .shelf, .tools, .toolbox]

    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: model.notchSize.height)
            Group {
                switch model.tab {
                case .home: HomeView(model: model)
                case .claude: ChatView(model: model, chat: model.chat)
                case .shelf: ShelfView(model: model)
                case .tools: ToolsView(model: model)
                case .toolbox: ToolboxView(model: model, box: model.toolbox)
                case .settings: SettingsView(model: model, persona: model.persona)
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 10)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: model.openSize.width, height: model.openSize.height)
        .foregroundStyle(.white)
        .overlay(alignment: .bottom) {
            if let text = model.peek?.reminderText {
                HStack(spacing: 10) {
                    Image(systemName: "bell.fill").foregroundStyle(.yellow)
                    Text(text).font(.system(size: 12.5, weight: .bold)).lineLimit(1)
                    Spacer(minLength: 0)
                    ReminderButtons(model: model, text: text)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .frame(width: 420)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: 0.17)).shadow(radius: 10))
                .foregroundStyle(.white)
                .padding(.bottom, 14)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var header: some View {
        HStack(spacing: 2) {
            ForEach(leftTabs, id: \.self) { t in
                TabPill(tab: t, selected: model.tab == t) { withAnimation(.snappy) { model.tab = t } }
            }
            Spacer(minLength: model.notchSize.width + 12)
            if model.toolbox.awake.isOn {
                IconButton(icon: "cup.and.saucer.fill", active: true, help: tr("Keeping awake – click to stop", "Ébren tartás – kattints a leállításhoz")) { model.toolbox.awake.stop() }
            }
            if model.timer.isActive {
                TimelineView(.periodic(from: .now, by: 1)) { tl in
                    Label(TimerModel.format(model.timer.remaining(at: tl.date)), systemImage: "timer")
                        .font(.system(size: 10.5, weight: .semibold)).monospacedDigit()
                        .foregroundStyle(Color(red: 1, green: 0.5, blue: 0.5))
                }
                .onTapGesture { model.tab = .tools }
            }
            IconButton(icon: model.pinned ? "pin.fill" : "pin", active: model.pinned, help: tr("Keep open", "Nyitva tartás")) {
                model.pinned.toggle()
            }
            IconButton(icon: "gearshape", active: model.tab == .settings, help: tr("Settings", "Beállítások")) {
                model.tab = model.tab == .settings ? .home : .settings
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 4)
    }
}

struct TabPill: View {
    var tab: NotchTab
    var selected: Bool
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: tab.icon).symbolRenderingMode(.monochrome)
                if selected { Text(tab.title).lineLimit(1) }
            }
            .font(.system(size: 11.5, weight: .semibold))
            .padding(.horizontal, selected ? 10 : 8).padding(.vertical, 4)
            .background(Capsule().fill(.white.opacity(selected ? 0.18 : (hover ? 0.08 : 0))))
            .foregroundStyle(selected ? .white : .white.opacity(0.6))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(tab.title)
    }
}

struct IconButton: View {
    var icon: String
    var active = false
    var size: CGFloat = 12
    var help = ""
    var tint: Color = claudeCoral
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .frame(width: size * 2.2, height: size * 2.2)
                .background(Circle().fill(.white.opacity(hover || active ? 0.14 : 0)))
                .foregroundStyle(active ? tint : .white.opacity(0.85))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help)
    }
}

struct Card<Content: View>: View {
    var title: String
    var icon: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.white.opacity(0.7))
            content
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.06)))
    }
}

struct SpeechBubble: View {
    var text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .foregroundStyle(.black)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(Capsule().fill(.white))
            .fixedSize()
    }
}

struct ScreenshotThumb: View {
    var url: URL
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Color.white.opacity(0.1).overlay(Image(systemName: "camera.viewfinder"))
            }
        }
        .frame(width: 48, height: 34)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(.white.opacity(0.3), lineWidth: 1))
        .task { image = NSImage(contentsOf: url) }
    }
}
