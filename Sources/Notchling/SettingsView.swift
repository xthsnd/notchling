import AppKit
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    var model: NotchModel
    @Bindable var persona: Persona
    @State private var section = 0

    private var sections: [(String, String)] {
        [("face.smiling", tr("Notchi", "Notchi")), ("sparkles", "Claude"), ("music.note", tr("Music", "Zene")),
         ("bell", tr("Alerts", "Értesítések")), ("gearshape", tr("General", "Általános"))]
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(sections.indices, id: \.self) { i in
                    Button { section = i } label: {
                        Label(sections[i].1, systemImage: sections[i].0)
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8).fill(.white.opacity(section == i ? 0.15 : 0)))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("Notchling 4.0").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.3)).padding(.leading, 10)
            }
            .frame(width: 128)

            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    switch section {
                    case 0: NotchiSettings(model: model, persona: persona)
                    case 1: ClaudeSettings(persona: persona)
                    case 2: MusicSettings(model: model, persona: persona)
                    case 3: AlertSettings(persona: persona, water: model.toolbox.water)
                    default: GeneralSettings(model: model, persona: persona)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 6)
            }
            .scrollIndicators(.never)
        }
        .toggleStyle(.switch)
        .controlSize(.small)
        .font(.system(size: 11))
    }
}

private struct Row<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    var body: some View {
        HStack {
            Text(title).foregroundStyle(.white.opacity(0.75))
            Spacer()
            content
        }
    }
}

private struct NotchiSettings: View {
    var model: NotchModel
    @Bindable var persona: Persona

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 4) {
                MascotView(mood: model.mood, look: model.look, size: 64)
                    .onTapGesture { model.pet() }
                Text("Lvl \(persona.level)").font(.system(size: 10, weight: .bold, design: .rounded))
                ProgressView(value: persona.levelProgress).tint(model.look.tint).frame(width: 70)
                Text("\(persona.xp) XP · \(persona.pets) \(tr("pets", "simi"))").font(.system(size: 9)).foregroundStyle(.white.opacity(0.5))
            }
            .frame(width: 100)

            VStack(alignment: .leading, spacing: 9) {
                Row(title: tr("Name", "Név")) {
                    TextField("Notchi", text: $persona.name).textFieldStyle(.roundedBorder).frame(width: 160)
                }
                Row(title: tr("Color", "Szín")) {
                    Toggle(tr("From album art", "Borítóból"), isOn: $persona.colorFromAlbum)
                }
                HStack(spacing: 6) {
                    ForEach(Persona.colorPresets, id: \.self) { hex in
                        Circle().fill(Color(hex: hex) ?? .gray)
                            .frame(width: 18, height: 18)
                            .overlay(Circle().stroke(.white, lineWidth: !persona.colorFromAlbum && persona.colorHex == hex ? 2 : 0))
                            .onTapGesture { persona.colorHex = hex; persona.colorFromAlbum = false }
                    }
                    ColorPicker("", selection: Binding(get: { persona.customColor },
                                                       set: { persona.colorHex = $0.hex; persona.colorFromAlbum = false }),
                                supportsOpacity: false)
                        .labelsHidden()
                }
                Row(title: tr("Body", "Test")) {
                    Picker("", selection: $persona.shape) {
                        ForEach(BodyShape.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 200)
                }
                Row(title: tr("Eyes", "Szem")) {
                    Picker("", selection: $persona.eyes) {
                        ForEach(EyeStyle.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 200)
                }
                Row(title: tr("Accessory", "Kiegészítő")) {
                    Picker("", selection: $persona.accessory) {
                        ForEach(Accessory.allCases) { a in
                            Text(persona.level >= a.unlockLevel ? a.label : "🔒 \(a.label) (Lvl \(a.unlockLevel))")
                                .tag(a)
                                .selectionDisabled(persona.level < a.unlockLevel)
                        }
                    }
                    .labelsHidden().frame(width: 200)
                }
                Text(tr("Earn XP by petting, chatting, Shazam, finished timers and tasks.",
                        "XP jár simiért, chatért, Shazamért, befejezett időzítőkért és feladatokért."))
                    .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.4))
            }
        }
    }
}

private struct ClaudeSettings: View {
    @Bindable var persona: Persona
    @State private var keyDraft = ""
    @State private var status = "…"

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Row(title: tr("Access", "Hozzáférés")) {
                Text(status).foregroundStyle(.white.opacity(0.6))
            }
            HStack {
                SecureField(tr("API key (sk-ant-…)", "API kulcs (sk-ant-…)"), text: $keyDraft).textFieldStyle(.roundedBorder)
                Button(tr("Save", "Mentés")) { Keychain.save(keyDraft.trimmingCharacters(in: .whitespacesAndNewlines)); keyDraft = ""; refresh() }
                    .disabled(keyDraft.isEmpty)
                Button(tr("Remove", "Törlés")) { Keychain.delete(); refresh() }
            }
            Text(tr("No key? Run `ant auth login` once in Terminal (Claude Console account). Keys are stored in the macOS Keychain.",
                    "Nincs kulcsod? Futtasd egyszer terminálban: `ant auth login` (Claude Console fiók). A kulcs a Kulcstartóba kerül."))
                .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45))
            Row(title: tr("Model", "Modell")) {
                Picker("", selection: $persona.model) {
                    ForEach(ClaudeModelChoice.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden().frame(width: 230)
            }
            Row(title: tr("Personality", "Személyiség")) {
                Picker("", selection: $persona.personality) {
                    ForEach(Personality.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden().frame(width: 230)
            }
            Row(title: tr("Reply length", "Válaszhossz")) {
                Picker("", selection: $persona.replyLength) {
                    ForEach(ReplyLength.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 230)
            }
            Text(tr("Custom instructions", "Egyéni utasítások")).foregroundStyle(.white.opacity(0.75))
            TextField(tr("e.g. Call me Captain. I like jazz.", "pl. Szólíts Kapitánynak. Szeretem a jazzt."),
                      text: $persona.customInstructions, axis: .vertical)
                .textFieldStyle(.roundedBorder).lineLimit(2...3)
        }
        .onAppear(perform: refresh)
    }

    private func refresh() {
        Task { status = await ClaudeAuth.resolve()?.label ?? tr("not set up", "nincs beállítva") }
    }
}

private struct MusicSettings: View {
    var model: NotchModel
    @Bindable var persona: Persona

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Toggle(tr("Lyrics (LRCLIB)", "Dalszövegek (LRCLIB)"), isOn: Binding(get: { model.lyrics.enabled },
                                                                         set: { model.lyrics.enabled = $0; if $0 { model.lyrics.load(model.music.track) } }))
            Toggle(tr("Live lyrics in the closed notch", "Élő dalszöveg a zárt notch-ban"), isOn: $persona.liveLyrics)
            Row(title: tr("Lyrics position", "Dalszöveg helye")) {
                Picker("", selection: $persona.lyricsPosition) {
                    ForEach(LyricsPosition.allCases) { Text($0.label).tag($0) }
                }
                .labelsHidden().frame(width: 190)
            }
            Text(model.hasNotch
                 ? tr("Auto puts lyrics below the notch, since the camera covers the middle.", "Automatikusan a notch alá kerül, mert középen a kamera van.")
                 : tr("Auto puts lyrics in the middle of the top bar.", "Automatikusan a felső sáv közepére kerül."))
                .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45))
            Row(title: tr("Visualizer", "Vizualizáló")) {
                Picker("", selection: $persona.visualizer) {
                    ForEach(VisualizerStyle.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 190)
            }
            Toggle(tr("Pop-up on new song", "Felugró ablak új dalnál"), isOn: $persona.peekOnTrackChange)
            Toggle(tr("Notchi comments on songs", "Notchi kommentálja a dalokat"), isOn: $persona.reactions)
        }
    }
}

private struct AlertSettings: View {
    @Bindable var persona: Persona
    @Bindable var water: WaterModel

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Toggle(tr("Calendar: 5 minutes before events", "Naptár: 5 perccel esemény előtt"), isOn: $persona.eventAlerts)
            Toggle(tr("Battery & charger alerts", "Akku és töltő értesítések"), isOn: $persona.batteryAlerts)
            Row(title: tr("Break reminder", "Szünet-emlékeztető")) {
                Picker("", selection: $persona.breakMinutes) {
                    Text(tr("Off", "Ki")).tag(0)
                    Text("30 min").tag(30)
                    Text("45 min").tag(45)
                    Text("60 min").tag(60)
                    Text("90 min").tag(90)
                }
                .labelsHidden().frame(width: 120)
            }
            Row(title: tr("Water reminder", "Vízivás-emlékeztető")) {
                Stepper(tr("\(water.goal) glasses", "\(water.goal) pohár"), value: $water.goal, in: 1...20)
                Picker("", selection: $water.remindEvery) {
                    Text(tr("Off", "Ki")).tag(0)
                    ForEach([30, 60, 90, 120], id: \.self) { Text("\($0) min").tag($0) }
                }
                .labelsHidden().frame(width: 120)
            }
            Toggle(tr("Sounds", "Hangok"), isOn: $persona.sounds)
            Toggle(tr("Haptic feedback", "Haptikus visszajelzés"), isOn: $persona.haptics)
        }
    }
}

private struct GeneralSettings: View {
    var model: NotchModel
    @Bindable var persona: Persona
    @Bindable var loc = Loc.shared
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var cityDraft = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Row(title: tr("Language", "Nyelv")) {
                Picker("", selection: $loc.lang) {
                    ForEach(AppLanguage.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 170)
            }
            Row(title: tr("Weather city", "Időjárás városa")) {
                TextField(tr("e.g. Budapest", "pl. Budapest"), text: $cityDraft)
                    .textFieldStyle(.roundedBorder).frame(width: 130)
                    .onSubmit { persona.weatherCity = cityDraft; model.refreshWeather(force: true) }
                Picker("", selection: $persona.tempUnit) {
                    ForEach(TempUnit.allCases) { Text($0.symbol).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().frame(width: 70)
                .onChange(of: persona.tempUnit) { model.refreshWeather(force: true) }
            }
            Row(title: tr("Open on hover after", "Megnyitás hover után")) {
                Slider(value: $persona.hoverDelay, in: 0...1).frame(width: 130)
                Text(String(format: "%.1fs", persona.hoverDelay)).monospacedDigit().frame(width: 32)
            }
            Toggle(tr("Clipboard history", "Vágólap-előzmények"), isOn: Binding(get: { model.clipboard.enabled }, set: { model.clipboard.enabled = $0 }))
            Toggle(tr("Copy new screenshots to clipboard (⌘⇧3, ⌘⇧4, ⌘⇧5)", "Új képernyőfotók a vágólapra (⌘⇧3, ⌘⇧4, ⌘⇧5)"), isOn: $persona.screenshotToClipboard)
                .onChange(of: persona.screenshotToClipboard) { model.applyScreenshotSettings() }
            Toggle(tr("Also put screenshots on the Shelf", "Képernyőfotók a polcra is"), isOn: $persona.screenshotToShelf)
                .onChange(of: persona.screenshotToShelf) { model.applyScreenshotSettings() }
            Text(tr("Watching: ", "Figyelt mappa: ") + (model.screenshots.folder?.path.replacingOccurrences(of: NSHomeDirectory(), with: "~") ?? "–"))
                .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45))
            Toggle(tr("Launch at login", "Indítás bejelentkezéskor"), isOn: $launchAtLogin)
                .onChange(of: launchAtLogin) { _, on in
                    do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                    catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                }
            Text(tr("Shortcuts: ⌃⌥Space Claude · ⌃⌥N open/close notch · ⌃⌥K tools · ⌃⌥T grab text · ⌃⌥P play/pause · Esc close",
                    "Gyorsbillentyűk: ⌃⌥Space Claude · ⌃⌥N notch nyit/zár · ⌃⌥K eszköztár · ⌃⌥T szöveg kimásolása · ⌃⌥P lejátszás/szünet · Esc bezár"))
                .font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.45))
            HStack {
                Button(tr("Reset Notchi's XP", "Notchi XP nullázása")) { persona.xp = 0 }
                Spacer()
                Button(tr("Quit Notchling", "Kilépés")) { NSApp.terminate(nil) }
            }
        }
        .onAppear { cityDraft = persona.weatherCity }
    }
}
