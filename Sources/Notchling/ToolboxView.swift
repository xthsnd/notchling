import SwiftUI

struct ToolboxView: View {
    var model: NotchModel
    @Bindable var box: ToolboxModel
    @FocusState private var focused: Bool

    var body: some View {
        let results = box.results
        VStack(spacing: 8) {
            bar(results)
            if box.query.isEmpty {
                HStack(spacing: 10) {
                    actions.frame(width: 208)
                    middle
                    WorldClockCard(clocks: box.clocks).frame(width: 158)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            } else {
                resultList(results).transition(.opacity.combined(with: .offset(y: 6)))
            }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: box.query.isEmpty)
        .animation(.spring(response: 0.35, dampingFraction: 0.82), value: box.qrText)
        .onAppear { box.apps.refresh(); TextGrab.warmUp(); focused = true }
        .onDisappear { box.reset() }
    }

    private func bar(_ results: [QuickResult]) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "command").font(.system(size: 12, weight: .bold)).foregroundStyle(claudeCoral)
            TextField(tr("Calculate, convert, remind, open an app, ask…", "Számolj, válts át, emlékeztess, nyiss appot, kérdezz…"), text: $box.query)
                .textFieldStyle(.plain).font(.system(size: 13, weight: .medium)).focused($focused)
                .onSubmit { if results.indices.contains(box.selected) { box.run(results[box.selected]) } }
                .onKeyPress(.downArrow) { box.selected = min(box.selected + 1, max(0, results.count - 1)); return .handled }
                .onKeyPress(.upArrow) { box.selected = max(0, box.selected - 1); return .handled }
            if !box.query.isEmpty { IconButton(icon: "xmark.circle.fill", size: 11) { box.query = "" } }
            else { Text("⌃⌥K").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.35)) }
        }
        .padding(.horizontal, 12).frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(.white.opacity(0.09)))
    }

    private func resultList(_ results: [QuickResult]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { i, r in
                        Button { box.run(r) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: r.icon).font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(claudeCoral).frame(width: 22)
                                Text(r.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                Text(r.subtitle).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).lineLimit(1)
                                Spacer(minLength: 0)
                                if i == box.selected { Text(r.hint).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)) }
                            }
                            .padding(.horizontal, 10).frame(height: 32)
                            .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(i == box.selected ? 0.14 : 0)))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { if $0 { box.selected = i } }
                        .id(i)
                    }
                }
            }
            .scrollIndicators(.never)
            .onChange(of: box.selected) { proxy.scrollTo(box.selected) }
        }
        .frame(maxHeight: .infinity)
    }

    private var actions: some View {
        let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
        return VStack(spacing: 6) {
            LazyVGrid(columns: columns, spacing: 6) {
                ActionTile(icon: box.awake.isOn ? "cup.and.saucer.fill" : "cup.and.saucer", title: awakeTitle, on: box.awake.isOn) { box.toggleAwake() }
                    .contextMenu {
                        ForEach([30, 60, 120, 240], id: \.self) { m in Button(tr("For \(m) min", "\(m) percig")) { box.awake.start(minutes: Double(m)) } }
                        Button(tr("Until I turn it off", "Amíg ki nem kapcsolom")) { box.awake.start() }
                    }
                    .help(tr("Keep the Mac awake (right-click for a time limit)", "Ne aludjon el a Mac (jobb klikk: időkorlát)"))
                ActionTile(icon: "text.viewfinder", title: tr("Grab text", "Szöveg"), on: false) { box.grabText() }
                    .help(tr("Copy text from anywhere on the screen (⌃⌥T)", "Szöveg kimásolása bárhonnan a képernyőről (⌃⌥T)"))
                ActionTile(icon: "eyedropper", title: tr("Color", "Szín"), on: false) { box.pickColor() }
                    .help(tr("Pick a color from the screen", "Szín felvétele a képernyőről"))
                ActionTile(icon: "qrcode", title: tr("QR code", "QR-kód"), on: box.qrText != nil) { box.qrText == nil ? box.showQR() : (box.qrText = nil) }
                    .help(tr("QR code from the clipboard, to open a link on your phone", "QR-kód a vágólapról, hogy telefonon megnyisd"))
                ActionTile(icon: "person.crop.square", title: tr("Mirror", "Tükör"), on: box.mirror.state != .off) { box.toggleMirror() }
                    .help(tr("Quick look in the camera before a call", "Gyors pillantás a kamerába hívás előtt"))
                ActionTile(icon: "display", title: tr("Ask screen", "Képernyő"), on: false) { model.askAboutScreen() }
                    .help(tr("Ask Claude about your screen", "Kérdezd Claude-ot a képernyődről"))
            }
            waterRow
            if !box.colors.isEmpty {
                HStack(spacing: 5) {
                    ForEach(box.colors, id: \.self) { hex in
                        Button { box.copy(hex) } label: {
                            Circle().fill(Color(hex: hex) ?? .gray).overlay(Circle().stroke(.white.opacity(0.25))).frame(width: 15, height: 15)
                        }
                        .buttonStyle(.plain).help(hex)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
            }
            Spacer(minLength: 0)
        }
    }

    private var awakeTitle: String {
        if let u = box.awake.until { return "→ " + u.formatted(date: .omitted, time: .shortened) }
        return tr("Awake", "Ébren")
    }

    private var waterRow: some View {
        HStack(spacing: 5) {
            Image(systemName: "drop.fill").font(.system(size: 11)).foregroundStyle(.cyan).symbolEffect(.bounce, value: box.water.count)
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                GeometryReader { g in
                    Capsule().fill(.cyan).frame(width: g.size.width * min(1, Double(box.water.count) / Double(max(1, box.water.goal))))
                }
            }
            .frame(height: 5)
            Text("\(box.water.count)/\(box.water.goal)").font(.system(size: 10, weight: .semibold)).monospacedDigit().contentTransition(.numericText())
            IconButton(icon: "minus", size: 8) { withAnimation(.snappy) { box.water.add(-1) } }
            IconButton(icon: "plus", size: 9, help: tr("I drank a glass", "Ittam egy pohárral")) {
                withAnimation(.snappy) { box.water.add(1) }
                if box.water.count == box.water.goal { model.flash(.happy, for: 2); model.say(tr("Water goal reached!", "Megvan a napi víz!")); model.reward(2) }
            }
        }
        .padding(.horizontal, 9).frame(height: 28)
        .background(RoundedRectangle(cornerRadius: 10).fill(.white.opacity(0.06)))
    }

    @ViewBuilder private var middle: some View {
        if let text = box.qrText {
            Card(title: tr("Scan with your phone", "Olvasd be a telefonoddal"), icon: "qrcode") {
                HStack(spacing: 10) {
                    if let img = QRCode.image(text) {
                        Image(nsImage: img).interpolation(.none).resizable().scaledToFit()
                            .padding(5).background(RoundedRectangle(cornerRadius: 8).fill(.white))
                    }
                    VStack(alignment: .leading) {
                        Text(text).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6)).lineLimit(6)
                        Spacer(minLength: 0)
                        Chip(title: tr("Close", "Bezárás")) { box.qrText = nil }
                    }
                }
            }
        } else if box.mirror.state != .off {
            ZStack {
                RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.06))
                switch box.mirror.state {
                case .on: CameraPreview(session: box.mirror.session).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                case .denied: Text(tr("Allow the camera for Notchling in System Settings → Privacy & Security.", "Engedélyezd a kamerát: Rendszerbeállítások → Adatvédelem és biztonság.")).font(.system(size: 11)).multilineTextAlignment(.center).padding()
                default: Text(tr("No camera found", "Nincs kamera")).font(.system(size: 11))
                }
            }
        } else {
            VStack(spacing: 8) {
                RemindersCard(box: box)
                ScratchCard(model: model, box: box)
            }
        }
    }
}

private struct ActionTile: View {
    var icon: String
    var title: String
    var on: Bool
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).symbolRenderingMode(.monochrome).font(.system(size: 15, weight: .semibold)).frame(height: 18)
                Text(title).font(.system(size: 9.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .foregroundStyle(on ? claudeCoral : .white.opacity(0.85))
            .frame(maxWidth: .infinity).frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(on ? claudeCoral.opacity(0.18) : .white.opacity(hover ? 0.13 : 0.06)))
            .scaleEffect(hover ? 1.03 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.snappy(duration: 0.18)) { hover = h } }
    }
}

private struct RemindersCard: View {
    @Bindable var box: ToolboxModel

    var body: some View {
        Card(title: tr("Reminders", "Emlékeztetők"), icon: "bell") {
            if box.reminders.items.isEmpty {
                Text(tr("Type above: “call mom in 20 min” or “18:30 dinner”", "Írd be fent: „hívni anyát 20 perc múlva” vagy „18:30 vacsora”"))
                    .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.4))
            }
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(box.reminders.items) { r in
                        HStack(spacing: 6) {
                            Text(ReminderModel.when(r.date)).font(.system(size: 10, weight: .bold)).monospacedDigit().foregroundStyle(claudeCoral)
                            Text(r.text).font(.system(size: 11)).lineLimit(1)
                            Spacer(minLength: 0)
                            IconButton(icon: "xmark", size: 7) { withAnimation(.snappy) { box.reminders.remove(r) } }
                        }
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }
}

private struct ScratchCard: View {
    var model: NotchModel
    @Bindable var box: ToolboxModel

    var body: some View {
        Card(title: tr("Notes", "Jegyzet"), icon: "note.text") {
            TextEditor(text: $box.scratch)
                .font(.system(size: 11)).scrollContentBackground(.hidden).scrollIndicators(.never)
                .padding(.horizontal, -5)
        }
        .overlay(alignment: .topTrailing) {
            if !box.scratch.isEmpty {
                HStack(spacing: 0) {
                    IconButton(icon: "sparkles", size: 9, help: tr("Tidy up with Claude", "Rendezd Claude-dal")) {
                        let t = box.scratch
                        model.tab = .claude
                        model.chat.send(tr("Tidy up these notes into a clear, short list and point out anything I should do:", "Rendezd ezt a jegyzetet áttekinthető, rövid listába, és emeld ki, mi a teendőm:") + "\n\n" + t)
                    }
                    IconButton(icon: "doc.on.doc", size: 9, help: tr("Copy", "Másolás")) { box.copy(box.scratch) }
                }
                .padding(6)
            }
        }
    }
}

private struct WorldClockCard: View {
    var clocks: WorldClockModel

    var body: some View {
        Card(title: tr("World clock", "Világóra"), icon: "globe") {
            TimelineView(.everyMinute) { tl in
                ScrollView {
                    VStack(spacing: 7) {
                        ForEach(clocks.zones, id: \.self) { id in
                            if let tz = TimeZone(identifier: id) { row(id, tz, tl.date) }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
        .overlay(alignment: .topTrailing) {
            Menu {
                ForEach(WorldClockModel.choices.filter { !clocks.zones.contains($0) }, id: \.self) { id in
                    Button(WorldClockModel.city(id)) { clocks.zones.append(id) }
                }
            } label: { Image(systemName: "plus").font(.system(size: 10, weight: .bold)) }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().padding(11)
        }
    }

    private func row(_ id: String, _ tz: TimeZone, _ now: Date) -> some View {
        var style = Date.FormatStyle(date: .omitted, time: .shortened)
        style.timeZone = tz
        let diff = Double(tz.secondsFromGMT(for: now) - TimeZone.current.secondsFromGMT(for: now)) / 3600
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 0) {
                Text(WorldClockModel.city(id)).font(.system(size: 10.5, weight: .semibold)).lineLimit(1)
                Text((diff >= 0 ? "+" : "") + QuickParse.format(diff) + tr(" h", " ó")).font(.system(size: 9)).foregroundStyle(.white.opacity(0.45))
            }
            Spacer(minLength: 0)
            Text(now.formatted(style)).font(.system(size: 12, weight: .bold, design: .rounded)).monospacedDigit()
        }
        .contextMenu { Button(tr("Remove", "Eltávolítás")) { clocks.zones.removeAll { $0 == id } } }
    }
}
