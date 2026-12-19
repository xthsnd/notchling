import AppKit
import SwiftUI

struct MascotColumn: View {
    var model: NotchModel
    var size: CGFloat = 70

    var body: some View {
        VStack(spacing: 3) {
            MascotView(mood: model.mood, look: model.look, size: size)
                .contentShape(Rectangle())
                .onTapGesture { model.pet() }
                .help(tr("Pet me!", "Simogass meg!"))
                .overlay(alignment: .top) {
                    if let b = model.bubble {
                        SpeechBubble(text: b)
                            .offset(y: -size * 0.42)
                            .transition(.scale(scale: 0.6, anchor: .bottom).combined(with: .opacity))
                    }
                }
            Text(model.persona.displayName)
                .font(.system(size: 11.5, weight: .heavy, design: .rounded))
            HStack(spacing: 4) {
                Text("Lvl \(model.persona.level)").font(.system(size: 9, weight: .bold, design: .rounded))
                ProgressView(value: model.persona.levelProgress)
                    .progressViewStyle(.linear).tint(model.look.tint)
                    .frame(width: 44)
            }
            .foregroundStyle(.white.opacity(0.6))
            Text(model.mood.caption(model.persona.displayName))
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.5))
                .lineLimit(1)
                .contentTransition(.opacity)
        }
    }
}

struct HomeView: View {
    var model: NotchModel

    var body: some View {
        HStack(spacing: 18) {
            MascotColumn(model: model).frame(width: 124)
            NowPlayingCard(model: model, music: model.music)
                .frame(maxWidth: .infinity, alignment: .leading)
            ShazamPanel(model: model).frame(width: 116)
        }
    }
}

struct NowPlayingCard: View {
    var model: NotchModel
    var music: MusicMonitor

    var body: some View {
        if let track = music.track {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 14) {
                    artwork
                    VStack(alignment: .leading, spacing: 5) {
                        Text(track.title).font(.system(size: 14.5, weight: .bold)).lineLimit(1)
                        Text(track.artist).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65)).lineLimit(1)
                        Label(track.source.rawValue, systemImage: track.source == .spotify ? "antenna.radiowaves.left.and.right" : "music.note")
                            .font(.system(size: 9.5, weight: .medium)).foregroundStyle(.white.opacity(0.4))
                        ProgressRow(music: music, duration: track.duration)
                        HStack(spacing: 6) {
                            IconButton(icon: "backward.fill", size: 13) { music.previous() }
                            IconButton(icon: music.isPlaying ? "pause.fill" : "play.fill", size: 17) { music.playPause() }
                            IconButton(icon: "forward.fill", size: 13) { music.next() }
                            Spacer(minLength: 4)
                            VolumeControl(music: music)
                            IconButton(icon: "sparkles", size: 10, help: tr("Ask Claude about this song", "Kérdezd Claude-ot a dalról")) {
                                model.tab = .claude
                                model.chat.send(tr("Tell me something interesting about \"\(track.title)\" by \(track.artist)!",
                                                   "Mesélj valami érdekeset a(z) \"\(track.title)\" – \(track.artist) dalról!"))
                            }
                            IconButton(icon: "square.and.arrow.up", size: 10, help: tr("Copy “now playing”", "„Most szól” másolása")) {
                                let pb = NSPasteboard.general
                                pb.clearContents()
                                pb.setString("🎧 \(track.title) – \(track.artist)", forType: .string)
                                model.say(tr("Copied! 📋", "Kimásolva! 📋"), seconds: 1.5)
                            }
                        }
                    }
                }
                LyricsPanel(model: model)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "music.note.list").font(.system(size: 26)).foregroundStyle(.white.opacity(0.4))
                Text(tr("It's quiet…", "Csend van…")).font(.system(size: 14, weight: .bold))
                Text(tr("Play something in Music or Spotify and \(model.persona.displayName) starts dancing – with live lyrics!",
                        "Indíts el valamit a Zene appban vagy a Spotify-ban, és \(model.persona.displayName) táncolni kezd – élő dalszöveggel!"))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                    .fixedSize(horizontal: false, vertical: true)
                if !music.history.isEmpty {
                    Text(tr("\(music.history.count) songs so far today.", "Ma eddig \(music.history.count) dal szólt."))
                        .font(.system(size: 10.5, weight: .medium)).foregroundStyle(.white.opacity(0.4))
                }
            }
        }
    }

    private var artwork: some View {
        ZStack {
            if let img = music.artwork {
                Image(nsImage: img).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [music.tint, music.tint.mix(with: .black, by: 0.5)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "music.note").font(.system(size: 30)).foregroundStyle(.white.opacity(0.8))
            }
        }
        .frame(width: 104, height: 104)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: music.tint.opacity(0.5), radius: 16)
        .scaleEffect(music.isPlaying ? 1 : 0.92)
        .animation(.spring(response: 0.4, dampingFraction: 0.7), value: music.isPlaying)
        .onTapGesture { music.activateApp() }
        .help(tr("Open player", "Lejátszó megnyitása"))
    }
}

struct VolumeControl: View {
    var music: MusicMonitor
    @State private var expanded = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: music.volume < 1 ? "speaker.slash.fill" : (music.volume < 50 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"))
                .font(.system(size: 10.5))
                .foregroundStyle(.white.opacity(0.7))
                .onTapGesture { withAnimation(.snappy) { expanded.toggle() } }
            if expanded {
                Slider(value: Binding(get: { music.volume }, set: { music.setVolume($0) }), in: 0...100)
                    .controlSize(.mini)
                    .tint(music.tint)
                    .frame(width: 80)
                    .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .leading)))
            }
        }
    }
}

struct ProgressRow: View {
    var music: MusicMonitor
    var duration: Double
    @State private var hover = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { tl in
            let pos = music.currentPosition(at: tl.date)
            let frac = duration > 0 ? min(max(pos / duration, 0), 1) : 0
            HStack(spacing: 6) {
                Text(Self.fmt(pos)).monospacedDigit()
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.15))
                        Capsule().fill(music.tint).frame(width: g.size.width * frac)
                    }
                    .frame(height: hover ? 6 : 4)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { loc in
                        guard duration > 0 else { return }
                        music.seek(to: Double(loc.x / g.size.width) * duration)
                    }
                    .onHover { h in withAnimation(.snappy) { hover = h } }
                }
                .frame(height: 10)
                Text(Self.fmt(duration)).monospacedDigit()
            }
            .font(.system(size: 9.5))
            .foregroundStyle(.white.opacity(0.5))
        }
        .frame(height: 12)
    }

    static func fmt(_ s: Double) -> String {
        guard s.isFinite, s > 0 else { return "0:00" }
        let i = Int(s)
        return String(format: "%d:%02d", i / 60, i % 60)
    }
}

struct LyricsPanel: View {
    var model: NotchModel

    var body: some View {
        let lyrics = model.lyrics
        Group {
            switch lyrics.state {
            case .synced:
                TimelineView(.periodic(from: .now, by: 0.25)) { tl in
                    let pos = model.music.currentPosition(at: tl.date)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(lyrics.line(at: pos) ?? "♪ ♪ ♪")
                            .font(.system(size: 13.5, weight: .bold, design: .rounded))
                            .foregroundStyle(model.look.tint.mix(with: .white, by: 0.4))
                            .id(lyrics.index(at: pos) ?? -1)
                            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                        Text(lyrics.line(at: pos, offset: 1) ?? " ")
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.35))
                    }
                    .lineLimit(1)
                    .animation(.easeOut(duration: 0.3), value: lyrics.index(at: pos))
                }
            case .plain:
                Text((lyrics.plain ?? "").split(separator: "\n").prefix(2).joined(separator: " / "))
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.45)).lineLimit(2)
            case .loading:
                Label(tr("Finding lyrics…", "Dalszöveg keresése…"), systemImage: "text.quote").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.35))
            case .none:
                Label(tr("No lyrics for this one", "Ehhez nincs dalszöveg"), systemImage: "text.quote").font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.3))
            case .off, .idle:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ShazamPanel: View {
    var model: NotchModel
    private var shazam: ShazamModel { model.shazam }

    var body: some View {
        VStack(spacing: 7) {
            Button { shazam.toggle() } label: {
                ZStack {
                    Circle()
                        .fill(shazam.isListening
                              ? AnyShapeStyle(LinearGradient(colors: [.cyan, .blue], startPoint: .top, endPoint: .bottom))
                              : AnyShapeStyle(Color.white.opacity(0.1)))
                        .frame(width: 52, height: 52)
                    Image(systemName: "shazam.logo.fill")
                        .font(.system(size: 26))
                        .symbolEffect(.pulse, isActive: shazam.isListening)
                }
            }
            .buttonStyle(.plain)
            .help(tr("What's playing around me?", "Mi szól körülöttem?"))

            status
                .font(.system(size: 10.5))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private var status: some View {
        switch shazam.state {
        case .idle:
            Text(tr("What's this song?", "Mi szól?")).foregroundStyle(.white.opacity(0.6))
        case .listening:
            Text(tr("Listening…", "Hallgatózom…")).foregroundStyle(.cyan)
        case .found(let song):
            VStack(spacing: 3) {
                Text(song.title).font(.system(size: 11, weight: .bold)).lineLimit(1)
                Text(song.artist).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
                HStack(spacing: 4) {
                    IconButton(icon: "sparkles", size: 10, help: tr("Ask Claude", "Kérdezd Claude-ot")) {
                        model.tab = .claude
                        model.chat.send(tr("Tell me briefly about \"\(song.title)\" by \(song.artist)!", "Mesélj röviden a(z) \"\(song.title)\" – \(song.artist) dalról!"))
                    }
                    if let url = song.appleMusicURL {
                        IconButton(icon: "arrow.up.right.square", size: 10, help: tr("Open in Apple Music", "Megnyitás az Apple Musicban")) {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        case .notFound:
            Text(tr("Couldn't recognize it", "Ezt most nem ismertem fel")).foregroundStyle(.white.opacity(0.6))
        case .failed(let msg):
            Text(msg).foregroundStyle(.orange.opacity(0.9)).lineLimit(3)
        }
    }
}
