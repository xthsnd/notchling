import AppKit
import SwiftUI

struct ShelfView: View {
    var model: NotchModel

    var body: some View {
        HStack(spacing: 14) {
            Card(title: tr("File shelf", "Fájlpolc"), icon: "tray.full") {
                if model.shelf.items.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "arrow.down.doc").font(.system(size: 26))
                            .symbolEffect(.bounce, value: model.dropTargeted)
                        Text(tr("Drop files on the notch!", "Húzz ide fájlokat a notch-ra!")).font(.system(size: 12, weight: .semibold))
                        Text(tr("They wait here until you drag them out, AirDrop them, or show them to Claude.",
                                "Itt várnak, amíg kihúzod őket, AirDrop-olod, vagy megmutatod Claude-nak."))
                            .font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.5)).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12).strokeBorder(.white.opacity(model.dropTargeted ? 0.6 : 0.15),
                                                                              style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(model.shelf.items) { ShelfTile(model: model, item: $0) }
                        }
                    }
                    .scrollIndicators(.never)
                    .frame(maxHeight: .infinity)
                    HStack {
                        Text(tr("\(model.shelf.items.count) files · drag them where you need", "\(model.shelf.items.count) fájl · húzd ki, ahová kell"))
                            .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                        Spacer()
                        Button(tr("Clear shelf", "Polc ürítése")) { model.shelf.clear() }.buttonStyle(.plain)
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            Card(title: tr("Clipboard", "Vágólap"), icon: "doc.on.clipboard") {
                if !model.clipboard.enabled {
                    Text(tr("Clipboard history is off (⚙︎).", "A vágólap-előzmények ki vannak kapcsolva (⚙︎).")).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                } else if model.clipboard.clips.isEmpty {
                    Text(tr("Copy something (⌘C) and it shows up here. Password-manager content is skipped.",
                            "Másolj valamit (⌘C), és itt megjelenik. Jelszókezelők tartalmát kihagyom."))
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(model.clipboard.sorted) { ClipRow(model: model, clip: $0) }
                        }
                    }
                    .scrollIndicators(.never)
                }
            }
            .frame(width: 290)
        }
    }
}

struct ShelfTile: View {
    var model: NotchModel
    var item: ShelfModel.Item
    @State private var hover = false

    var body: some View {
        VStack(spacing: 5) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                .resizable().frame(width: 48, height: 48)
                .shadow(radius: hover ? 6 : 0)
            Text(item.name).font(.system(size: 9.5, weight: .medium)).lineLimit(2).multilineTextAlignment(.center)
                .frame(width: 76)
            HStack(spacing: 0) {
                IconButton(icon: "sparkles", size: 9, help: tr("Ask Claude", "Kérdezd Claude-ot")) {
                    model.chat.attach(item.url)
                    model.tab = .claude
                }
                IconButton(icon: "airplayaudio", size: 9, help: "AirDrop") { model.shelf.airDrop(item) }
                IconButton(icon: "folder", size: 9, help: tr("Show in Finder", "Mutasd a Finderben")) { model.shelf.reveal(item) }
                IconButton(icon: "xmark", size: 9, help: tr("Remove", "Levétel")) { model.shelf.remove(item) }
            }
            .opacity(hover ? 1 : 0.35)
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(hover ? 0.08 : 0)))
        .onHover { hover = $0 }
        .onTapGesture(count: 2) { model.shelf.open(item) }
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .help(item.path)
    }
}

struct ClipRow: View {
    var model: NotchModel
    var clip: ClipboardModel.Clip
    @State private var hover = false
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            if clip.pinned { Image(systemName: "pin.fill").font(.system(size: 8)).foregroundStyle(claudeCoral).padding(.top, 2) }
            Text(clip.text.replacingOccurrences(of: "\n", with: " "))
                .font(.system(size: 10.5)).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            if hover {
                IconButton(icon: copied ? "checkmark" : "doc.on.doc", size: 9, help: tr("Copy", "Másolás")) {
                    model.clipboard.copy(clip); copied = true
                }
                IconButton(icon: clip.pinned ? "pin.slash" : "pin", size: 9, help: tr("Pin", "Rögzítés")) { model.clipboard.togglePin(clip) }
                Menu {
                    Button(tr("Summarize", "Foglald össze")) { ask(tr("Summarize briefly:", "Foglald össze röviden:")) }
                    Button(tr("Translate to English", "Fordítsd le angolra")) { ask("Translate to English:") }
                    Button(tr("Translate to Hungarian", "Fordítsd le magyarra")) { ask("Translate to Hungarian:") }
                    Button(tr("Fix grammar", "Javítsd ki a hibákat")) { ask(tr("Fix spelling and grammar, return only the corrected text:", "Javítsd ki a helyesírási és nyelvtani hibákat, csak a javított szöveget add vissza:")) }
                    Button(tr("Explain", "Magyarázd el")) { ask(tr("Explain simply:", "Magyarázd el egyszerűen:")) }
                    Button(tr("Make it a task", "Legyen belőle feladat")) { model.notes.add(clip.text); model.say(tr("Added to tasks ✅", "Feladatokhoz adva ✅"), seconds: 1.5) }
                } label: {
                    Image(systemName: "sparkles").font(.system(size: 9, weight: .semibold)).foregroundStyle(claudeCoral)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                IconButton(icon: "xmark", size: 8) { model.clipboard.remove(clip) }
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(hover ? 0.1 : 0.05)))
        .onHover { hover = $0; if !$0 { copied = false } }
    }

    private func ask(_ instruction: String) {
        model.tab = .claude
        model.chat.send("\(instruction)\n\n\(clip.text)")
    }
}
