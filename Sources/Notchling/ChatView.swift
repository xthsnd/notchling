import AppKit
import SwiftUI

struct ChatView: View {
    var model: NotchModel
    @Bindable var chat: ChatModel
    @FocusState private var focused: Bool

    private var chips: [(String, String)] {
        [
            (tr("🎵 What's this song?", "🎵 Mi ez a dal?"), tr("Tell me something interesting about the song that's playing!", "Mesélj valami érdekeset arról a dalról, ami most szól!")),
            (tr("✨ Similar songs", "✨ Hasonlók"), tr("Recommend 5 songs similar to what's playing, one line each, and open the first on Spotify.", "Ajánlj 5 hasonló dalt ahhoz, ami most szól, egy-egy mondattal, és nyisd meg az elsőt Spotify-on.")),
            (tr("🍅 Pomodoro", "🍅 Pomodoro"), tr("Start a 25-minute focus timer and give me a motivating line!", "Indíts egy 25 perces fókusz időzítőt, és dobj egy motiváló mondatot!")),
            (tr("📅 My day", "📅 Mai terv"), tr("Check my calendar, tasks and the weather, and summarize my day.", "Nézd meg a naptáramat, a feladataimat és az időjárást, és foglald össze a napomat.")),
            (tr("📊 My stats", "📊 Statisztika"), tr("What did I listen to today? Give me a fun summary!", "Mit hallgattam ma? Adj egy vicces összefoglalót!")),
            (tr("🔋 My Mac?", "🔋 Gépem?"), tr("How's my Mac doing? (battery, CPU, memory)", "Hogy van a gépem? (akku, CPU, memória)")),
        ]
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(spacing: 8) {
                if chat.messages.isEmpty {
                    emptyState.frame(maxHeight: .infinity)
                } else {
                    messages
                }
                if let a = chat.attachment {
                    HStack(spacing: 6) {
                        Image(systemName: a.icon)
                        Text(a.name).lineLimit(1)
                        IconButton(icon: "xmark", size: 8) { chat.attachment = nil }
                    }
                    .font(.system(size: 10.5, weight: .medium))
                    .padding(.leading, 10).padding(.vertical, 2)
                    .background(Capsule().fill(claudeCoral.opacity(0.25)))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let e = chat.attachmentError ?? model.dictation.error {
                    Text(e).font(.system(size: 10)).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
                }
                inputBar
            }
        }
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { focused = true } }
    }

    private var messages: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(chat.messages) {
                        Bubble(message: $0, streaming: chat.isStreaming && $0.id == chat.messages.last?.id)
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
            }
            .scrollIndicators(.never)
            .onChange(of: chat.messages.last?.text) { proxy.scrollTo("bottom", anchor: .bottom) }
            .onChange(of: chat.messages.count) { proxy.scrollTo("bottom", anchor: .bottom) }
            .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    private var emptyState: some View {
        HStack(spacing: 18) {
            MascotColumn(model: model, size: 58).frame(width: 116)
            VStack(alignment: .leading, spacing: 8) {
                Text(tr("Hey! I'm \(model.persona.displayName), with Claude in my head. I control music, run timers, manage tasks, check the weather, and look at files or your screen – just drop them here!",
                        "Szia! \(model.persona.displayName) vagyok, Claude-dal a fejemben. Zenét vezérlek, időzítek, feladatokat kezelek, megnézem az időjárást, és fájlokat vagy a képernyődet is – csak húzd ide őket!"))
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize(horizontal: false, vertical: true)
                ChipGrid(chips: chips) { chat.send($0) }
            }
        }
    }

    private var inputBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles").foregroundStyle(claudeCoral)
            TextField(model.dictation.isRecording ? tr("Listening…", "Hallgatlak…") : tr("Ask me anything, or ask me to do something…", "Kérdezz bármit, vagy kérj tőlem valamit…"), text: $chat.input)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .focused($focused)
                .onSubmit { chat.send() }
            IconButton(icon: model.dictation.isRecording ? "mic.fill" : "mic", active: model.dictation.isRecording,
                       size: 11, help: tr("Dictate", "Diktálás"), tint: .cyan) { model.dictation.toggle() }
            IconButton(icon: "macwindow", size: 11, help: tr("Ask about my screen", "Kérdezz a képernyőmről")) { model.askAboutScreen() }
            IconButton(icon: "paperclip", size: 11, help: tr("Attach file", "Fájl csatolása")) { pickFile() }
            if chat.isStreaming {
                IconButton(icon: "stop.fill", size: 11, help: tr("Stop", "Leállítás")) { chat.stop() }
            } else {
                if !chat.messages.isEmpty {
                    IconButton(icon: "trash", size: 11, help: tr("Clear chat", "Beszélgetés törlése")) { chat.clear() }
                }
                IconButton(icon: "arrow.up", active: !chat.input.isEmpty || chat.attachment != nil, size: 11, help: tr("Send", "Küldés")) { chat.send() }
            }
        }
        .padding(.leading, 12).padding(.trailing, 6).padding(.vertical, 5)
        .background(Capsule().fill(.white.opacity(0.08)))
        .overlay(Capsule().stroke(model.dictation.isRecording ? Color.cyan.opacity(0.6) : .white.opacity(focused ? 0.18 : 0.06)))
    }

    private func pickFile() {
        model.pinned = true
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.level = .popUpMenu
        if panel.runModal() == .OK, let url = panel.url { chat.attach(url) }
    }
}

struct ChipGrid: View {
    var chips: [(String, String)]
    var action: (String) -> Void

    var body: some View {
        let rows = stride(from: 0, to: chips.count, by: 3).map { Array(chips[$0..<min($0 + 3, chips.count)]) }
        VStack(alignment: .leading, spacing: 6) {
            ForEach(0..<rows.count, id: \.self) { r in
                HStack(spacing: 6) {
                    ForEach(rows[r], id: \.0) { chip in
                        Chip(title: chip.0) { action(chip.1) }
                    }
                }
            }
        }
    }
}

struct Chip: View {
    var title: String
    var action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title).font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(.white.opacity(hover ? 0.18 : 0.1)))
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct Bubble: View {
    var message: ChatMessage
    var streaming: Bool

    var body: some View {
        HStack {
            if message.role == .user { Spacer(minLength: 60) }
            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                if let a = message.attachmentName {
                    Label(a, systemImage: "paperclip").font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.6))
                }
                if !message.toolNotes.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(Array(message.toolNotes.enumerated()), id: \.offset) { _, n in
                            Text(n).font(.system(size: 9.5, weight: .semibold))
                                .padding(.horizontal, 7).padding(.vertical, 2)
                                .background(Capsule().fill(claudeCoral.opacity(0.22)))
                        }
                    }
                }
                Group {
                    if message.text.isEmpty && streaming {
                        TypingDots()
                    } else if !message.text.isEmpty {
                        Text(Self.markdown(message.text)).textSelection(.enabled)
                    }
                }
                .font(.system(size: 12))
                .padding(.horizontal, 11).padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(background))
                .foregroundStyle(message.isError ? .orange : .white)
            }
            if message.role == .assistant { Spacer(minLength: 40) }
        }
    }

    private var background: Color {
        if message.isError { return .orange.opacity(0.12) }
        return message.role == .user ? claudeCoral.opacity(0.85) : .white.opacity(0.08)
    }

    static func markdown(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

struct TypingDots: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 0.15)) { tl in
            let step = Int(tl.date.timeIntervalSinceReferenceDate * 4) % 4
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(.white.opacity(step > i ? 0.9 : 0.25)).frame(width: 6, height: 6)
                }
            }
            .padding(.vertical, 4)
        }
    }
}
