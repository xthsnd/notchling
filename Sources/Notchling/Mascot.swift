import SwiftUI

/// Notchi — a tiny blob with an antenna. Its pose, face, colour and effects
/// mirror what the app is doing (music, Claude, Shazam, idle, sleep).
struct MascotView: View {
    var mood: Mood
    var look: MascotLook
    var size: CGFloat
    var fps: Double = 30

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / fps)) { tl in
            MascotFrame(mood: mood, tint: look.tint, size: size, accessory: look.accessory,
                        shape: look.shape, eyes: look.eyes, t: tl.date.timeIntervalSinceReferenceDate)
        }
        .frame(width: size * 1.5, height: size * 1.5)
    }
}

private struct MascotFrame: View {
    let mood: Mood
    let tint: Color
    let size: CGFloat
    let accessory: Accessory
    let shape: BodyShape
    let eyes: EyeStyle
    let t: Double

    private var bodyColor: Color { mood == .sad ? Color(red: 0.45, green: 0.55, blue: 0.78) : tint }

    private var bounce: CGFloat {
        switch mood {
        case .dancing: -abs(sin(t * .pi * 2)) * size * 0.14
        case .happy: -abs(sin(t * .pi * 3)) * size * 0.2
        case .talking: CGFloat(sin(t * 9)) * size * 0.015
        case .sleeping, .sad: CGFloat(sin(t * 1.2)) * size * 0.02 + size * 0.03
        default: CGFloat(sin(t * 2)) * size * 0.02
        }
    }

    private var tilt: Double {
        switch mood {
        case .dancing: sin(t * .pi * 2) * 10
        case .listening: sin(t * 3) * 5
        case .thinking: -7
        case .focused: sin(t * 0.8) * 2
        case .happy: sin(t * .pi * 3) * 6
        default: 0
        }
    }

    private var squash: CGFloat {
        switch mood {
        case .dancing: 1 + 0.07 * CGFloat(cos(t * .pi * 4))
        case .sleeping: 1 + 0.03 * CGFloat(sin(t * 1.2))
        default: 1 + 0.015 * CGFloat(sin(t * 2))
        }
    }

    private var blinking: Bool { fmod(t, 3.6) < 0.13 && mood != .sleeping && mood != .happy }

    var body: some View {
        ZStack {
            if mood == .listening { listeningRings }

            HStack(spacing: size * 0.26) { foot; foot }
                .offset(y: size * 0.46)

            ZStack {
                antenna.offset(y: -size * 0.45)
                RoundedRectangle(cornerRadius: size * shape.corner, style: .continuous)
                    .fill(LinearGradient(colors: [bodyColor.mix(with: .white, by: 0.35), bodyColor],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: size, height: size * shape.heightRatio)
                    .overlay(alignment: .topLeading) {
                        Ellipse().fill(.white.opacity(0.35))
                            .frame(width: size * 0.22, height: size * 0.12)
                            .rotationEffect(.degrees(-25))
                            .offset(x: size * 0.16, y: size * 0.1)
                    }
                face
                if mood == .dancing && accessory != .beanie && accessory != .headband { headphones }
                accessoryView
            }
            .scaleEffect(x: 2 - squash, y: squash, anchor: .bottom)
            .rotationEffect(.degrees(tilt), anchor: .bottom)
            .offset(y: bounce)

            effects
        }
    }

    // MARK: Parts

    private var foot: some View {
        Capsule().fill(bodyColor.mix(with: .black, by: 0.25))
            .frame(width: size * 0.2, height: size * 0.1)
    }

    private var antenna: some View {
        let wiggle = sin(t * (mood == .dancing ? 2 * .pi * 2 : 3)) * (mood == .dancing ? 22 : 10)
        let glow = mood == .thinking || mood == .talking ? 0.6 + 0.4 * abs(sin(t * 5)) : 1
        return VStack(spacing: 0) {
            Circle().fill(mood.antennaColor)
                .frame(width: size * 0.13, height: size * 0.13)
                .shadow(color: mood.antennaColor.opacity(glow), radius: size * 0.08)
                .opacity(glow)
            Capsule().fill(bodyColor.mix(with: .black, by: 0.2))
                .frame(width: size * 0.035, height: size * 0.16)
        }
        .rotationEffect(.degrees(wiggle), anchor: .bottom)
        .offset(y: -size * 0.06)
    }

    private var pupilOffset: CGSize {
        let w = size * 0.2
        switch mood {
        case .thinking: return CGSize(width: w * 0.16, height: -w * 0.22)
        case .focused: return CGSize(width: 0, height: w * 0.12)
        case .dancing: return CGSize(width: CGFloat(sin(t * .pi * 2)) * w * 0.14, height: 0)
        case .sad: return CGSize(width: 0, height: w * 0.18)
        case .idle: return CGSize(width: CGFloat(sin(t * 0.6)) * w * 0.16, height: 0)
        default: return .zero
        }
    }

    @ViewBuilder private var eye: some View {
        let w = size * 0.2, h = size * 0.25
        switch mood {
        case .sleeping:
            Smile(frown: false).stroke(.black.opacity(0.75), style: StrokeStyle(lineWidth: size * 0.04, lineCap: .round))
                .frame(width: w, height: h * 0.25)
        case .happy:
            Smile(frown: true).stroke(.black.opacity(0.85), style: StrokeStyle(lineWidth: size * 0.045, lineCap: .round))
                .frame(width: w, height: h * 0.35)
        default:
            let lid = mood == .focused ? 0.62 : (mood == .sad ? 0.78 : 1)
            switch eyes {
            case .dot:
                Ellipse().fill(.black.opacity(0.85))
                    .frame(width: w * 0.5, height: h * 0.6)
                    .overlay(Circle().fill(.white).frame(width: w * 0.14, height: w * 0.14).offset(x: w * 0.08, y: -h * 0.1))
                    .offset(x: pupilOffset.width * 0.6, y: pupilOffset.height * 0.6)
                    .frame(width: w, height: h)
                    .scaleEffect(y: blinking ? 0.1 : lid)
            case .classic, .cute:
                let cute = eyes == .cute
                let pupil = (mood == .listening ? w * 0.62 : w * 0.52) * (cute ? 1.25 : 1)
                ZStack {
                    Ellipse().fill(.white)
                    Circle().fill(.black).frame(width: pupil, height: pupil).offset(pupilOffset)
                    Circle().fill(.white).frame(width: w * (cute ? 0.26 : 0.17), height: w * (cute ? 0.26 : 0.17))
                        .offset(x: pupilOffset.width + w * 0.1, y: pupilOffset.height - w * 0.12)
                    if cute {
                        Circle().fill(.white.opacity(0.8)).frame(width: w * 0.1, height: w * 0.1)
                            .offset(x: pupilOffset.width - w * 0.1, y: pupilOffset.height + w * 0.12)
                    }
                }
                .frame(width: w * (cute ? 1.12 : 1), height: h * (cute ? 1.1 : 1))
                .scaleEffect(y: blinking ? 0.1 : lid)
            }
        }
    }

    @ViewBuilder private var mouth: some View {
        let dark = Color(red: 0.25, green: 0.05, blue: 0.08)
        switch mood {
        case .idle:
            Smile(frown: false).stroke(dark, style: StrokeStyle(lineWidth: size * 0.04, lineCap: .round))
                .frame(width: size * 0.16, height: size * 0.05)
        case .dancing, .happy:
            OpenMouth().fill(dark).frame(width: size * 0.22, height: size * 0.12)
        case .talking:
            Ellipse().fill(dark)
                .frame(width: size * 0.14, height: size * (0.03 + 0.09 * CGFloat(abs(sin(t * 13)))))
        case .thinking:
            Capsule().fill(dark).frame(width: size * 0.09, height: size * 0.03).offset(x: size * 0.05)
        case .sleeping:
            Circle().stroke(dark, lineWidth: size * 0.03).frame(width: size * 0.06, height: size * 0.06)
        case .listening:
            Ellipse().fill(dark).frame(width: size * 0.08, height: size * 0.1)
        case .focused:
            Capsule().fill(dark).frame(width: size * 0.12, height: size * 0.03)
        case .sad:
            Smile(frown: true).stroke(dark, style: StrokeStyle(lineWidth: size * 0.04, lineCap: .round))
                .frame(width: size * 0.16, height: size * 0.05)
        }
    }

    private var face: some View {
        VStack(spacing: size * 0.06) {
            HStack(spacing: size * 0.14) { eye; eye }
            ZStack {
                HStack(spacing: size * 0.42) {
                    Circle().fill(Color.pink.opacity(0.45))
                    Circle().fill(Color.pink.opacity(0.45))
                }
                .frame(width: size * 0.68, height: size * 0.1)
                .offset(y: -size * 0.03)
                mouth
            }
        }
        .offset(y: size * 0.02)
    }

    private var headphones: some View {
        ZStack {
            Circle().trim(from: 0.5, to: 1.0)
                .stroke(Color(white: 0.15), style: StrokeStyle(lineWidth: size * 0.07, lineCap: .round))
                .frame(width: size * 1.1, height: size * 1.1)
                .offset(y: size * 0.02)
            HStack(spacing: size * 0.98) {
                RoundedRectangle(cornerRadius: size * 0.06).fill(Color(white: 0.12))
                    .frame(width: size * 0.15, height: size * 0.3)
                RoundedRectangle(cornerRadius: size * 0.06).fill(Color(white: 0.12))
                    .frame(width: size * 0.15, height: size * 0.3)
            }
            .offset(y: size * 0.04)
        }
    }

    // MARK: Accessories

    @ViewBuilder private var accessoryView: some View {
        switch accessory {
        case .none: EmptyView()
        case .sunglasses:
            HStack(spacing: size * 0.04) {
                lens; Capsule().fill(.black).frame(width: size * 0.08, height: size * 0.03); lens
            }
            .offset(y: -size * 0.075)
        case .partyHat:
            ZStack(alignment: .top) {
                Triangle()
                    .fill(LinearGradient(colors: [.pink, .purple], startPoint: .top, endPoint: .bottom))
                    .frame(width: size * 0.32, height: size * 0.4)
                    .overlay(Triangle().stroke(.yellow.opacity(0.8), style: StrokeStyle(lineWidth: size * 0.02, dash: [size * 0.04])))
                Circle().fill(.yellow).frame(width: size * 0.1, height: size * 0.1).offset(y: -size * 0.04)
            }
            .rotationEffect(.degrees(18))
            .offset(x: size * 0.26, y: -size * 0.56)
        case .crown:
            Crown()
                .fill(LinearGradient(colors: [.yellow, .orange], startPoint: .top, endPoint: .bottom))
                .overlay(Crown().stroke(.orange.mix(with: .black, by: 0.3), lineWidth: size * 0.015))
                .frame(width: size * 0.38, height: size * 0.22)
                .rotationEffect(.degrees(14))
                .offset(x: size * 0.24, y: -size * 0.48)
        case .bow:
            HStack(spacing: -size * 0.02) {
                Triangle().fill(Color.pink).frame(width: size * 0.16, height: size * 0.16).rotationEffect(.degrees(-90))
                Circle().fill(Color.pink.mix(with: .red, by: 0.3)).frame(width: size * 0.08, height: size * 0.08)
                Triangle().fill(Color.pink).frame(width: size * 0.16, height: size * 0.16).rotationEffect(.degrees(90))
            }
            .rotationEffect(.degrees(-15))
            .offset(x: -size * 0.28, y: -size * 0.38)
        case .beanie:
            ZStack(alignment: .bottom) {
                Ellipse().trim(from: 0.5, to: 1)
                    .fill(Color(red: 0.2, green: 0.5, blue: 0.95))
                    .frame(width: size * 0.9, height: size * 0.62)
                Capsule().fill(Color(red: 0.15, green: 0.38, blue: 0.8))
                    .frame(width: size * 0.92, height: size * 0.12)
                    .offset(y: size * 0.31)
            }
            .offset(y: -size * 0.6)
        case .headband:
            ZStack {
                Circle().trim(from: 0.5, to: 1.0)
                    .stroke(Color(red: 0.95, green: 0.3, blue: 0.5), style: StrokeStyle(lineWidth: size * 0.06, lineCap: .round))
                    .frame(width: size * 1.06, height: size * 1.06)
                HStack(spacing: size * 0.96) {
                    Circle().fill(Color(red: 0.95, green: 0.3, blue: 0.5)).frame(width: size * 0.2, height: size * 0.2)
                    Circle().fill(Color(red: 0.95, green: 0.3, blue: 0.5)).frame(width: size * 0.2, height: size * 0.2)
                }
            }
            .offset(y: size * 0.04)
        case .halo:
            Ellipse()
                .stroke(Color.yellow, lineWidth: size * 0.045)
                .shadow(color: .yellow, radius: size * 0.08)
                .frame(width: size * 0.55, height: size * 0.14)
                .offset(x: size * 0.2, y: -size * 0.66 + CGFloat(sin(t * 2)) * size * 0.03)
        }
    }

    private var lens: some View {
        RoundedRectangle(cornerRadius: size * 0.06, style: .continuous)
            .fill(LinearGradient(colors: [Color(white: 0.25), .black], startPoint: .top, endPoint: .bottom))
            .overlay(alignment: .topLeading) {
                Capsule().fill(.white.opacity(0.5)).frame(width: size * 0.07, height: size * 0.025)
                    .rotationEffect(.degrees(-20)).offset(x: size * 0.03, y: size * 0.03)
            }
            .frame(width: size * 0.25, height: size * 0.17)
    }

    // MARK: Effects

    private func phase(_ i: Int, speed: Double) -> Double { fmod(t * speed + Double(i) / 3, 1) }

    @ViewBuilder private var effects: some View {
        switch mood {
        case .sleeping:
            ForEach(0..<3, id: \.self) { i in
                let p = phase(i, speed: 0.4)
                Text("z").font(.system(size: size * 0.22 * (0.6 + p), weight: .heavy, design: .rounded))
                    .foregroundStyle(.white.opacity(0.85 * (1 - p)))
                    .offset(x: size * 0.45 + p * size * 0.3, y: -size * 0.4 - p * size * 0.45)
            }
        case .dancing:
            ForEach(0..<3, id: \.self) { i in
                let p = phase(i, speed: 0.5)
                Text(i == 1 ? "♫" : "♪").font(.system(size: size * 0.24, weight: .bold))
                    .foregroundStyle(tint.mix(with: .white, by: 0.3).opacity(1 - p))
                    .offset(x: (i == 1 ? -1 : 1) * (size * 0.6 + p * size * 0.2), y: -size * 0.2 - p * size * 0.5)
            }
        case .thinking:
            HStack(spacing: size * 0.06) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(.white.opacity(Int(t * 3) % 4 > i ? 0.9 : 0.2))
                        .frame(width: size * 0.09, height: size * 0.09)
                }
            }
            .offset(x: size * 0.55, y: -size * 0.62)
        case .happy:
            ForEach(0..<4, id: \.self) { i in
                let a = Double(i) * .pi / 2 + t * 1.5
                Image(systemName: "sparkle")
                    .font(.system(size: size * 0.18))
                    .foregroundStyle(.yellow)
                    .opacity(0.5 + 0.5 * abs(sin(t * 4 + Double(i))))
                    .offset(x: cos(a) * size * 0.72, y: sin(a) * size * 0.55 - size * 0.1)
            }
        case .focused:
            let p = fmod(t * 0.35, 1)
            Image(systemName: "timer").font(.system(size: size * 0.18, weight: .bold))
                .foregroundStyle(Color(red: 1, green: 0.4, blue: 0.4).opacity(0.5 + 0.5 * (1 - p)))
                .offset(x: size * 0.62, y: -size * 0.5)
        case .sad:
            let p = fmod(t * 0.7, 1)
            Image(systemName: "drop.fill").font(.system(size: size * 0.1))
                .foregroundStyle(Color(red: 0.5, green: 0.75, blue: 1).opacity(1 - p))
                .offset(x: -size * 0.17, y: size * 0.05 + p * size * 0.3)
        default:
            EmptyView()
        }
    }

    private var listeningRings: some View {
        ForEach(0..<3, id: \.self) { i in
            let p = phase(i, speed: 0.8)
            Circle().stroke(Color.cyan.opacity(0.8 * (1 - p)), lineWidth: size * 0.03)
                .frame(width: size * (0.9 + p * 0.9), height: size * (0.9 + p * 0.9))
        }
    }
}

struct Smile: Shape {
    var frown: Bool
    func path(in r: CGRect) -> Path {
        var p = Path()
        if frown {
            p.move(to: CGPoint(x: r.minX, y: r.maxY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.maxY), control: CGPoint(x: r.midX, y: r.minY - r.height))
        } else {
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: r.minY), control: CGPoint(x: r.midX, y: r.maxY + r.height))
        }
        return p
    }
}

struct OpenMouth: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY), control: CGPoint(x: r.midX, y: r.maxY + r.height))
        p.closeSubpath()
        return p
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

struct Crown: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.minY + r.height * 0.2))
        p.addLine(to: CGPoint(x: r.minX + r.width * 0.25, y: r.minY + r.height * 0.55))
        p.addLine(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - r.width * 0.25, y: r.minY + r.height * 0.55))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + r.height * 0.2))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}
