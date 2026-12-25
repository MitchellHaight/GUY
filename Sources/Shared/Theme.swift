import CoreText
import SwiftUI

extension Color {
    init(_ h: UInt32, _ a: Double = 1) { self.init(.sRGB, red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, opacity: a) }
}

/// Each theme is its own world: who GUY is, what he's made of, how he talks on the page and how things move.
enum Theme: String, CaseIterable, Identifiable {
    case big, fight, eye, ink, glass
    var id: String { rawValue }
    var title: String { switch self { case .big: "Big Guy"; case .fight: "Fight Night"; case .eye: "Magic Eye"; case .ink: "Ink"; case .glass: "Glass" } }
    var blurb: String {
        switch self {
        case .big: "A soft felt creature who watches you work."
        case .fight: "Your cornerman, printed on a boxing poster."
        case .eye: "A glowing valve from an old British radio. The light closes as he talks."
        case .ink: "A drop of ink with a mind of its own, on quiet paper."
        case .glass: "The first one, close to Clatt."
        }
    }
    /// Light worlds need dark system controls, and the other way round.
    var light: Bool { self == .big || self == .fight || self == .ink }
}

enum Look {
    static var theme: Theme = Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .big
    static func bar(_ on: Bool) -> Color { theme == .fight ? (on ? ember : ink) : on ? cyan : cyan.opacity(0.42) }
    /// Borrow another theme for a moment, to draw a preview of it.
    static func with<R>(_ t: Theme, _ f: () -> R) -> R { let was = theme; theme = t; defer { theme = was }; return f() }
    private static func c(_ big: UInt32, _ fight: UInt32, _ eye: UInt32, _ ink: UInt32, _ glass: UInt32, _ a: Double = 1) -> Color {
        switch theme { case .big: Color(big, a); case .fight: Color(fight, a); case .eye: Color(eye, a); case .ink: Color(ink, a); case .glass: Color(glass, a) }
    }
    static var ink: Color { c(0x10254A, 0x1B1033, 0xFBEBCB, 0x141E38, 0xF6FCFA) }
    static var soft: Color { ink.opacity(theme.light ? 0.86 : 0.82) }
    static var faint: Color { ink.opacity(theme.light ? 0.74 : 0.66) }
    static var line: Color { ink.opacity(theme == .fight ? 0.9 : theme.light ? 0.22 : 0.2) }
    /// The thing to press, and good news.
    static var cyan: Color { c(0x0A49C4, 0x1A1FA8, 0x86F5B4, 0x24478F, 0x86E6F5) }
    /// Effort, now, careful.
    static var amber: Color { c(0x8A3F00, 0x7A1450, 0xFFC25E, 0x7A4B00, 0xFFBE6B) }
    /// When he's pushing.
    static var ember: Color { c(0xB42300, 0xA80022, 0xFF8E70, 0xB5281A, 0xFF8A66) }

    private static let base: CTFontDescriptor? = {
        guard let u = Bundle.main.url(forResource: "Urbanist", withExtension: "woff2") ?? dev("Urbanist.woff2"), let d = try? Data(contentsOf: u) else { return nil }
        return (CTFontManagerCreateFontDescriptorsFromData(d as CFData) as? [CTFontDescriptor])?.first
    }()
    /// Running from the source folder, without the app bundle around it.
    static func dev(_ n: String) -> URL? {
        let u = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources/\(n)").standardizedFileURL
        return FileManager.default.fileExists(atPath: u.path) ? u : nil
    }
    /// Sizes and weights are written for Urbanist; each theme answers with its own type. Under 350 means display.
    static func font(_ s: CGFloat, _ w: CGFloat = 500) -> Font {
        let show = w < 350
        switch theme {
        case .big: return .system(size: show ? s * 0.98 : s * 0.97, weight: show ? .heavy : w >= 600 ? .bold : .semibold, design: .rounded)
        case .fight: return .custom(show ? "Futura-CondensedExtraBold" : w >= 600 ? "AvenirNextCondensed-Heavy" : "AvenirNextCondensed-DemiBold", fixedSize: show ? s * 1.12 : s * 1.1)
        case .eye: return .custom(show ? "GillSans" : w >= 550 ? "GillSans-SemiBold" : "GillSans", fixedSize: show ? s * 1.08 : s * 1.1)
        case .ink: return .custom(show ? "HiraMinProN-W3" : w >= 600 ? "HiraMinProN-W6" : "HiraMaruProN-W4", fixedSize: show ? s * 0.96 : s * 0.9)
        case .glass:
            guard let b = base else { return .system(size: s, weight: show ? .light : .medium) }
            return Font(CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithVariation(b, 2003265652 as CFNumber, w), s, nil))
        }
    }
}
extension View {
    func type(_ s: CGFloat, _ w: CGFloat = 500, _ c: Color = Look.ink) -> some View { font(Look.font(s, w)).foregroundStyle(c).padding(.vertical, Look.theme == .ink ? 1.5 : 0) }   // Hiragino sits tight; give it air
}

// MARK: The parts every theme makes its own way

/// A brush stroke: uneven, fat in the middle of its travel, dry at the end.
struct Brush: Shape {
    var seed: Double = 1
    func path(in r: CGRect) -> Path {
        var p = Path(); let n = 26
        func e(_ i: Int, _ up: Bool) -> CGPoint {
            let x = Double(i) / Double(n), k = pow(sin(.pi * min(1, x * 1.06 + 0.05)), 0.45), j = sin(x * 19 + seed) * 0.13 + sin(x * 47 + seed * 3) * 0.08 * x
            return CGPoint(x: r.minX + x * r.width, y: r.midY + (up ? -1 : 1) * r.height / 2 * max(0.1, k * (1 - x * 0.45) + j) + sin(x * 3 + seed) * r.height * 0.15)
        }
        p.move(to: e(0, true)); for i in 1...n { p.addLine(to: e(i, true)) }; for i in (0...n).reversed() { p.addLine(to: e(i, false)) }; p.closeSubpath(); return p
    }
}
struct Hair: View {
    var color = Look.cyan
    var body: some View {
        switch Look.theme {
        case .big: Capsule().fill(Look.ink.opacity(0.10)).frame(height: 4)
        case .fight: VStack(spacing: 2) { Rectangle().fill(Look.ink).frame(height: 3); Rectangle().fill(Look.ink).frame(height: 1) }
        case .eye: VStack(spacing: 0) { Rectangle().fill(.black.opacity(0.45)).frame(height: 1); Rectangle().fill(Look.ink.opacity(0.22)).frame(height: 1) }
        case .ink: Brush(seed: 4).fill(Look.ink.opacity(0.5)).frame(height: 2.2)
        case .glass: LinearGradient(colors: [color.opacity(0.8), Look.line, Look.line.opacity(0.3)], startPoint: .leading, endPoint: .trailing).frame(height: 0.8)
        }
    }
}
/// The line under something you type into.
struct Underline: View {
    var on: Bool
    var body: some View {
        switch Look.theme {
        case .big: Capsule().fill(on ? Look.cyan : Look.ink.opacity(0.25)).frame(height: 3)
        case .fight: Rectangle().fill(on ? Look.ember : Look.ink).frame(height: on ? 3 : 2)
        case .eye: Rectangle().fill(on ? Look.cyan : Look.ink.opacity(0.4)).frame(height: 1).shadow(color: on ? Look.cyan : .clear, radius: 4)
        case .ink: Brush(seed: 9).fill(on ? Look.ember : Look.ink.opacity(0.6)).frame(height: on ? 3 : 2)
        case .glass: Rectangle().fill(on ? Look.cyan : Look.line).frame(height: 1)
        }
    }
}
/// The main button.
struct GlassButton: ButtonStyle {
    var tint = Look.ink
    func makeBody(configuration c: Configuration) -> some View {
        let down = c.isPressed, main = tint != Look.ink
        return Group {
            switch Look.theme {
            case .big:   // a chunky key that really goes down
                c.label.type(14.5, 650, main ? .white : Look.ink).padding(.horizontal, 17).frame(minHeight: 34)
                    .background(Capsule().fill(main ? tint : .white)).offset(y: down ? 3 : 0)
                    .background(Capsule().fill((main ? tint : Look.ink).opacity(main ? 1 : 0.28)).overlay(Capsule().fill(.black.opacity(main ? 0.35 : 0))).offset(y: 4))
                    .padding(.bottom, 4)
            case .fight:
                c.label.type(15.5, 650, main ? Color(0xFFD63A) : Look.ink).padding(.horizontal, 15).frame(minHeight: 32)
                    .background(Rectangle().fill(main ? Look.ink : .clear)).overlay(Rectangle().strokeBorder(Look.ink, lineWidth: 2.5)).offset(x: down ? 2 : 0, y: down ? 2 : 0)
            case .eye:   // a bakelite push button with a lit legend
                c.label.type(14, 550, main ? tint : Look.ink).shadow(color: main ? tint.opacity(0.7) : .clear, radius: 5).padding(.horizontal, 16).frame(minHeight: 32)
                    .background(RoundedRectangle(cornerRadius: 6).fill(LinearGradient(colors: down ? [Color(0x1C0709), Color(0x34100F)] : [Color(0x6E2A25), Color(0x3A1213)], startPoint: .top, endPoint: .bottom)))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(LinearGradient(colors: [.white.opacity(down ? 0.05 : 0.35), .black.opacity(0.6)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            case .ink:   // the seal
                c.label.type(14, 650, main ? Color(0xF4F7F3) : Look.ink).padding(.horizontal, 14).frame(minHeight: 32)
                    .background(RoundedRectangle(cornerRadius: 4).fill(main ? Look.ember : .clear)).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(main ? Look.ember : Look.ink.opacity(0.75), lineWidth: 1.2)).opacity(down ? 0.75 : 1).rotationEffect(.degrees(main ? -0.8 : 0))
            case .glass:
                c.label.type(14, 550, tint).padding(.horizontal, 15).frame(minHeight: 32)
                    .background(Capsule().fill(.white.opacity(down ? 0.2 : 0.07))).overlay(Capsule().strokeBorder(tint.opacity(0.85), lineWidth: 1.1)).overlay(Capsule().inset(by: 2.5).strokeBorder(tint.opacity(0.2), lineWidth: 0.8)).scaleEffect(down ? 0.97 : 1)
            }
        }.contentShape(Rectangle()).animation(.easeOut(duration: 0.1), value: down)
    }
}
struct WordButton: ButtonStyle {
    var color = Look.soft
    func makeBody(configuration c: Configuration) -> some View { c.label.type(14, 600, color).padding(.vertical, 7).padding(.horizontal, 3).contentShape(Rectangle()).opacity(c.isPressed ? 0.6 : 1) }
}
/// The mark beside a task.
struct Tick: View {
    var done = false, hot = false
    var body: some View {
        let edge = hot ? Look.ember : Look.soft
        ZStack {
            switch Look.theme {
            case .big: Circle().fill(.white).overlay(Circle().strokeBorder(hot ? Look.ember : Look.ink.opacity(0.55), lineWidth: 2.4)); if done { Circle().fill(Look.cyan).padding(4) }
            case .fight: Rectangle().strokeBorder(hot ? Look.ember : Look.ink, lineWidth: hot ? 4 : 2.4); if done { Path { p in p.move(to: .init(x: 3, y: 3)); p.addLine(to: .init(x: 14, y: 14)); p.move(to: .init(x: 14, y: 3)); p.addLine(to: .init(x: 3, y: 14)) }.stroke(Look.ink, lineWidth: 3) }
            case .eye: Circle().fill(.black.opacity(0.55)).overlay(Circle().strokeBorder(Color(0xC79A58), lineWidth: 1.6)); Circle().fill(done ? Look.cyan : hot ? Look.ember : Look.ink.opacity(0.14)).padding(4.5).shadow(color: done ? Look.cyan : hot ? Look.ember : .clear, radius: 4)
            case .ink: Circle().trim(from: 0.06, to: 0.95).stroke(edge, style: .init(lineWidth: hot ? 2.4 : 1.7, lineCap: .round)).rotationEffect(.degrees(-70)).padding(1); if done { RoundedRectangle(cornerRadius: 2).fill(Look.ember).padding(3.5).rotationEffect(.degrees(-6)) }
            case .glass: Circle().strokeBorder(edge, lineWidth: 1.2); if done { Circle().fill(Look.cyan).padding(3.5) }
            }
        }.frame(width: 17, height: 17)
    }
}
/// The five views. Each theme has its own way of showing where you are.
struct Tabs: View {
    @Binding var mode: WidgetMode
    @Namespace private var ns
    @Environment(\.still) var still
    var body: some View {
        let all = WidgetMode.allCases, i = CGFloat(all.firstIndex(of: mode) ?? 0)
        let row = HStack(spacing: 0) {
            ForEach(all, id: \.self) { m in
                Button { withAnimation(Look.theme == .big ? .spring(response: 0.34, dampingFraction: 0.62) : Look.theme == .eye ? .spring(response: 0.5, dampingFraction: 0.72) : .easeOut(duration: 0.18)) { mode = m } } label: { label(m).frame(maxWidth: .infinity).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityAddTraits(mode == m ? .isSelected : [])
            }
        }
        switch Look.theme {
        case .big: row.padding(4).background(Capsule().fill(Look.ink.opacity(0.12)))
        case .fight: row.overlay(alignment: .top) { Rectangle().fill(Look.ink).frame(height: 2.5) }.overlay(alignment: .bottom) { Rectangle().fill(Look.ink).frame(height: 2.5) }
        case .eye:   // the tuning dial, with a needle that swings to the station
            row.frame(height: 40).background { GeometryReader { g in
                let w = g.size.width / CGFloat(all.count)
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 5).fill(RadialGradient(colors: [Color(0xFFE7AE), Color(0xF0BB62), Color(0xC98634)], center: .init(x: (i + 0.5) / CGFloat(all.count), y: 0.4), startRadius: 4, endRadius: g.size.width * 0.75))
                    Canvas { c, s in for k in 0...50 { let x = 6 + (s.width - 12) * CGFloat(k) / 50, h: CGFloat = k % 5 == 0 ? 8 : 4.5; c.fill(Path(CGRect(x: x, y: s.height - h - 2, width: 1, height: h)), with: .color(Color(0x4A1C10, 0.75))) } }
                    Rectangle().fill(Color(0xD0201A)).frame(width: 2).shadow(color: .black.opacity(0.4), radius: 1.5, x: 2).offset(x: w * (i + 0.5) - 1)
                    RoundedRectangle(cornerRadius: 5).strokeBorder(.black.opacity(0.6), lineWidth: 1.5)
                }
            } }
        case .ink: row
        case .glass: row.background(alignment: .bottom) { Rectangle().fill(Look.line).frame(height: 0.8) }
        }
    }
    @ViewBuilder private func label(_ m: WidgetMode) -> some View {
        let on = mode == m
        switch Look.theme {
        case .big: Text(m.title).type(14, on ? 650 : 550, on ? Look.ink : Look.soft).padding(.vertical, 7).frame(maxWidth: .infinity).background { if on { Capsule().fill(.white).shadow(color: Look.ink.opacity(0.25), radius: 0, y: 2.5).matchedGeometryEffect(id: "thumb", in: ns) } }
        case .fight: Text(m.title).type(16, on ? 650 : 550, on ? Color(0xFFD63A) : Look.ink).padding(.vertical, 6).frame(maxWidth: .infinity).background(on ? Look.ink : .clear)
        case .eye: Text(m.title).type(13.5, on ? 650 : 500, Color(0x3A120C)).padding(.bottom, 12).background { if on { Ellipse().fill(Color(0xFFE9B5)).blur(radius: 6).padding(.horizontal, -5).padding(.bottom, 8) } }
        case .ink: Text(m.title).type(14.5, on ? 650 : 500, on ? Look.ink : Look.soft).padding(.vertical, 6).background(alignment: .bottom) { if on { Brush(seed: Double(m.title.count)).fill(Look.ember).frame(height: 5).padding(.horizontal, 4).offset(y: 2) } }
        case .glass: VStack(spacing: 5) { Text(m.title).type(14, on ? 650 : 500, on ? Look.ink : Look.soft); Rectangle().fill(on ? Look.cyan : .clear).frame(height: 1.4).shadow(color: Look.cyan.opacity(on ? 0.9 : 0), radius: 4) }
        }
    }
}

// MARK: What each world is made of

extension Look {
    /// The panel's colour from top to bottom. Stretches with the panel.
    static var wall: [(Color, CGFloat)] {
        switch theme {
        case .big: [(Color(0xC6EAFF), 0), (Color(0x9AD2FB), 1)]
        case .fight: [(Color(0xFFD63A), 0), (Color(0xFFC02E), 0.35), (Color(0xFF9A3D), 0.8), (Color(0xFF8350), 1)]
        case .eye: [(Color(0x5E211F), 0), (Color(0x3E1215), 0.5), (Color(0x2B0B10), 1)]
        case .ink: [(Color(0xD8E4DE), 0), (Color(0xCCDBD3), 1)]
        case .glass: [(Color(0x0A1A21), 0), (Color(0x07131A), 1)]
        }
    }
    static var radius: CGFloat { switch theme { case .big: 54; case .fight: 5; case .eye: 24; case .ink: 12; case .glass: 42 } }
}
/// The grain on top of that colour: foam, dry ink, bakelite, paper. Drawn once at full size, then cut to shape.
struct Texture: View {
    var body: some View {
        Canvas { c, s in
            let area = s.width * s.height
            func at(_ g: inout Lcg) -> CGPoint { .init(x: .random(in: -20...s.width, using: &g), y: .random(in: -20...s.height, using: &g)) }
            switch Look.theme {
            case .big:   // moulded foam: soft pits, not a pattern you'd notice
                var g = Lcg(7); for _ in 0..<Int(area / 260) { let r = CGFloat.random(in: 0.5...1.3, using: &g), p = at(&g); c.fill(Path(ellipseIn: CGRect(x: p.x, y: p.y, width: r, height: r)), with: .color(Bool.random(using: &g) ? .white.opacity(0.35) : Color(0x2A6CA8, 0.16))) }
            case .fight:   // the roller's dry patches and paper flecks of a letterpress poster
                var g = Lcg(21); for _ in 0..<Int(area / 190) { let w = CGFloat.random(in: 0.4...1.6, using: &g), p = at(&g); c.fill(Path(CGRect(x: p.x, y: p.y, width: w, height: w * .random(in: 0.5...2.4, using: &g))), with: .color(.white.opacity(.random(in: 0.12...0.4, using: &g)))) }
            case .eye:   // mottled bakelite, polished along the top
                var g = Lcg(5); c.drawLayer { b in b.addFilter(.blur(radius: 13)); for _ in 0..<Int(area / 3600) { let w = CGFloat.random(in: 30...120, using: &g), o = at(&g); b.fill(Path(ellipseIn: CGRect(x: o.x, y: o.y, width: w, height: w * .random(in: 0.25...0.6, using: &g))), with: .color(Bool.random(using: &g) ? Color(0xC0543A, 0.20) : Color(0x0E0204, 0.30))) } }
                c.fill(Path(CGRect(x: 0, y: 0, width: s.width, height: 120)), with: .linearGradient(Gradient(colors: [.white.opacity(0.12), .clear]), startPoint: .zero, endPoint: .init(x: 0, y: 120)))
            case .ink:   // long fibres in the paper
                var g = Lcg(11); for _ in 0..<Int(area / 1500) { let l = CGFloat.random(in: 5...18, using: &g), a = CGFloat.random(in: 0...(.pi), using: &g), o = at(&g); var p = Path(); p.move(to: o); p.addQuadCurve(to: .init(x: o.x + cos(a) * l, y: o.y + sin(a) * l), control: .init(x: o.x + cos(a + 0.18) * l * 0.5, y: o.y + sin(a + 0.18) * l * 0.5)); c.stroke(p, with: .color(Bool.random(using: &g) ? .white.opacity(0.42) : Color(0x4A6B5E, 0.13)), lineWidth: 0.7) }
            case .glass: break
            }
        }
    }
}
/// Repeatable randomness, so a texture is the same every time it's drawn.
struct Lcg: RandomNumberGenerator { var s: UInt64; init(_ v: UInt64) { s = v &* 0x9E3779B97F4A7C15 | 1 }; mutating func next() -> UInt64 { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return s &* 0x2545F4914F6CDD1D } }
