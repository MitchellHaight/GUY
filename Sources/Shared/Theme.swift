import SwiftUI

extension Color {
    init(_ h: UInt32, _ a: Double = 1) { self.init(.sRGB, red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255, opacity: a) }
}

/// Thirteen pairs of glasses. All of them are light over the real world: no characters, nothing that bounces.
/// The blue four and the five after them are drawn as separate pieces on dark glass. The last four are one view with a frame.
enum Theme: String, CaseIterable, Identifiable {
    case reactor, cobalt, orbit, horizon, core, street, signal, halo, depth, arc, flight, gold, mind
    var loose: Bool { switch self { case .arc, .flight, .gold, .mind: false; default: true } }
    /// Spread round the edges of the whole screen, instead of one group you drag about.
    var wide: Bool { self == .core || self == .reactor || self == .horizon }
    var blue: Bool { self == .reactor || self == .cobalt || self == .orbit || self == .horizon }
    /// The blue looks borrow their type, buttons and small marks from one of the two they grew out of.
    var kin: Theme { switch self { case .reactor, .cobalt: .signal; case .orbit, .horizon: .core; default: self } }
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var blurb: String {
        switch self {
        case .reactor: "Electric blue. Core's big dial, with your day in small pills round the edge of the screen."
        case .cobalt: "Solid cobalt glass. One tidy column, and every line has its own small chart."
        case .orbit: "Ice blue. The dial in the middle and your six views circling it."
        case .horizon: "Steel blue. Everything along the bottom of the screen, so the rest stays clear."
        case .core: "The dial from the workshop, on clean glass. Every segment is a real reading of your day."
        case .street: "Thin white and lime. Your day is a map, with a route to what's next."
        case .signal: "Small smoked pills, one fact each. One yellow dot marks what matters now."
        case .halo: "A ring of light with the time inside and your day marked around it."
        case .depth: "Pure white. Your five views are panes of glass, one behind the other."
        case .arc: "Reactor rings in ice blue, set at different depths."
        case .flight: "A pilot's head-up display. The horizon carries his voice."
        case .gold: "The view from inside the suit. The lens opens as he talks."
        case .mind: "A globe of light and circuitry. His voice runs through it."
        }
    }
}

enum Look {
    static var theme: Theme = Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "") ?? .core
    private static func c(_ arc: UInt32, _ flight: UInt32, _ gold: UInt32, _ mind: UInt32, _ street: UInt32, _ signal: UInt32, _ halo: UInt32, _ depth: UInt32, _ core: UInt32, _ blue: [UInt32]) -> Color {
        switch theme { case .reactor: Color(blue[0]); case .cobalt: Color(blue[1]); case .orbit: Color(blue[2]); case .horizon: Color(blue[3]); case .arc: Color(arc); case .flight: Color(flight); case .gold: Color(gold); case .mind: Color(mind); case .street: Color(street); case .signal: Color(signal); case .halo: Color(halo); case .depth: Color(depth); case .core: Color(core) }
    }
    static var ink: Color { c(0xEAFBFF, 0xD2FFD9, 0xFFF4E0, 0xF4F6FF, 0xFFFFFF, 0xFFFFFF, 0xF1F6FF, 0xFFFFFF, 0xEEFFFB, [0xECF5FF, 0xFFFFFF, 0xEDFAFF, 0xEEF3FF]) }
    static var soft: Color { ink.opacity(0.84) }
    static var faint: Color { ink.opacity(0.70) }
    static var line: Color { ink.opacity(0.24) }
    /// The thing to press, and good news.
    static var cyan: Color { c(0x74E1FF, 0x80FF97, 0xFFC765, 0xB3C6FF, 0xB2FF2E, 0xFFDC30, 0x86B6FF, 0xFFFFFE, 0x72F0DC, [0x4DB5FF, 0x9FD2FF, 0x7FE3FF, 0x9DBEFF]) }
    /// Effort, now, careful.
    static var amber: Color { c(0xFFC884, 0xFFD970, 0xFFE3AE, 0xFFD3A1, 0x4DE6FF, 0xFFDC30, 0xFFDDB0, 0xFFF1DC, 0xFFE2B8, [0xFFD08A, 0xFFD98F, 0xFFD9A0, 0xFFD5A0]) }
    /// When he's pushing.
    static var ember: Color { c(0xFF8A78, 0xFF9A7E, 0xFF8168, 0xFF93A0, 0xFF7A66, 0xFF7B5E, 0xFF8795, 0xFF8672, 0xFF5660, [0xFF8F8A, 0xFFA59C, 0xFFA2A4, 0xFF9C98]) }
    /// What the glasses dim behind the words, so they read over anything.
    static var veil: Color { c(0x03101A, 0x020E08, 0x120A03, 0x070914, 0x0A1013, 0x131416, 0x040A1C, 0x0B0C0F, 0x050C10, [0x06266A, 0x0B2F8C, 0x053A5E, 0x1C3258]) }
    static let dim = 0.70
    static var glow: Bool { !theme.loose || theme == .halo || theme.wide || theme == .orbit }
    static var radius: CGFloat { switch theme { case .arc: 56; case .flight: 10; case .gold: 22; case .mind: 46; default: 24 } }
    static func bar(_ on: Bool) -> Color { let c = theme.kin == .signal && theme != .reactor ? ink : cyan; return on ? c : c.opacity(0.42) }
    /// Borrow another theme for a moment, to draw a preview of it.
    static func with<R>(_ t: Theme, _ f: () -> R) -> R { let was = theme; theme = t; defer { theme = was }; return f() }

    /// Under 350 means display. Each theme answers with its own type.
    static func font(_ s: CGFloat, _ w: CGFloat = 500) -> Font {
        let show = w < 350
        switch theme.kin {
        case .arc: return .custom(show ? (s >= 24 ? "HelveticaNeue-Thin" : "HelveticaNeue-Light") : w >= 600 ? "HelveticaNeue-Medium" : "HelveticaNeue", fixedSize: show ? s : s * 0.96)
        case .flight: return .custom("DINAlternate-Bold", fixedSize: show ? s * 0.98 : s)
        case .gold: return show ? .custom("AvenirNext-Regular", fixedSize: s * 0.96) : .custom(w >= 600 ? "AvenirNext-DemiBold" : "AvenirNext-Medium", fixedSize: s * 0.98)
        case .core: return .system(size: s * 0.96, weight: show ? (s >= 30 ? .thin : .light) : w >= 600 ? .semibold : .regular).width(show ? .standard : .condensed)
        case .street: return .custom(show ? "Avenir-Light" : w >= 600 ? "Avenir-Heavy" : "Avenir-Medium", fixedSize: s)
        case .signal, .reactor, .cobalt, .orbit, .horizon: return .system(size: show ? s * 0.92 : s * 0.95, weight: show || w >= 600 ? .semibold : .medium)
        case .halo: return .system(size: s * 0.95, weight: show ? (s >= 34 ? .thin : .light) : w >= 600 ? .semibold : .regular, design: .rounded)
        case .depth: return .system(size: s * 0.95, weight: show ? (s >= 30 ? .ultraLight : .light) : w >= 600 ? .medium : .regular)
        case .mind: return .system(size: show ? s * 0.86 : s * 0.92, weight: show ? .light : w >= 600 ? .semibold : .regular).width(show ? .expanded : .standard)
        }
    }
}
extension WidgetMode { var icon: String { switch self { case .now: "location.north"; case .tasks: "checklist"; case .day: "calendar.day.timeline.left"; case .fitness: "figure.run"; case .income: "chart.line.uptrend.xyaxis"; case .life: "target" } } }
extension View {
    /// Big words glow a little, the way they do on a waveguide.
    func type(_ s: CGFloat, _ w: CGFloat = 500, _ c: Color = Look.ink) -> some View { font(Look.font(s, w)).foregroundStyle(c).shadow(color: w < 350 && Look.glow ? Look.cyan.opacity(0.45) : .clear, radius: w < 350 && Look.glow ? 7 : 0) }
}

// MARK: The frame around each view: a few marks that place it in space, never a box

enum Frame {
    /// How softly the dimming fades out, and the area it covers. There is no edge to see.
    static let feather: CGFloat = 9
    static func veil(_ r: CGRect, docked: Bool) -> CGRect { let i = min(9, r.width / 4, r.height / 4); return CGRect(x: r.minX + i, y: r.minY + (docked ? -80 : i), width: r.width - 2 * i, height: r.height - (docked ? i - 80 : 2 * i)) }
    static func bit(_ p: CGMutablePath, _ pts: [(CGFloat, CGFloat)]) { p.move(to: .init(x: pts[0].0, y: pts[0].1)); for q in pts.dropFirst() { p.addLine(to: .init(x: q.0, y: q.1)) } }
    /// Fine lines and bright marks for a view of this size, y pointing down. Docked ones hang from the top edge.
    static func paths(_ r: CGRect, docked: Bool) -> (fine: CGPath, bright: CGPath) {
        let f = CGMutablePath(), b = CGMutablePath(), l = r.minX, R = r.maxX, t = r.minY, B = r.maxY, mid = r.midX, h = r.height
        switch Look.theme {
        case .arc:   // the curve of a visor, left and right
            let m: CGFloat = 13, top = docked ? t + 34 : t + 46, low = B - 46, bow: CGFloat = 9
            for s in [CGFloat(1), -1] { let x = s > 0 ? l + m : R - m
                f.move(to: .init(x: x + s * bow, y: top)); f.addQuadCurve(to: .init(x: x + s * bow, y: low), control: .init(x: x - s * bow * 0.6, y: (top + low) / 2))
                b.move(to: .init(x: x + s * bow, y: low)); b.addQuadCurve(to: .init(x: x + s * 46, y: B - m), control: .init(x: x + s * (bow + 5), y: B - m - 3))
                f.move(to: .init(x: x + s * 46, y: B - m)); f.addLine(to: .init(x: x + s * min(150, r.width * 0.3), y: B - m))
                if !docked { b.move(to: .init(x: x + s * bow, y: top)); b.addQuadCurve(to: .init(x: x + s * 46, y: t + m), control: .init(x: x + s * (bow + 5), y: t + m + 3)) }
                for i in 0..<5 { let y = (top + low) / 2 + CGFloat(i - 2) * 7; bit(f, [(x + s * 2.5, y), (x + s * (i == 2 ? 10 : 6.5), y)]) } }
            for i in -3...3 { bit(f, [(mid + CGFloat(i) * 7, B - m - (i == 0 ? 5 : 2.5)), (mid + CGFloat(i) * 7, B - m)]) }
        case .flight:   // corner marks and an altitude tape
            let m: CGFloat = 12, k: CGFloat = 18
            for s in [CGFloat(1), -1] { let x = s > 0 ? l + m : R - m; bit(b, [(x, B - m - k), (x, B - m), (x + s * k, B - m)]); if !docked { bit(b, [(x, t + m + k), (x, t + m), (x + s * k, t + m)]) } }
            var y = docked ? t + 30 : t + 50, i = 0; while y < B - m - k - 14 { let n: CGFloat = i % 5 == 0 ? 8 : 4; bit(f, [(l + m, y), (l + m + n, y)]); bit(f, [(R - m, y), (R - m - n, y)]); y += 11; i += 1 }
            bit(b, [(mid - 7, B - m), (mid, B - m - 7), (mid + 7, B - m)]); bit(f, [(mid - 60, B - m), (mid - 13, B - m)]); bit(f, [(mid + 13, B - m), (mid + 60, B - m)])
        case .gold:   // armour edges: one long cut corner, doubled where it matters
            let m: CGFloat = 11, c: CGFloat = min(34, h * 0.2), s: CGFloat = 12
            if docked { bit(f, [(l + m, t), (l + m, B - m - s), (l + m + s, B - m), (R - m - c, B - m), (R - m, B - m - c), (R - m, t)]) }
            else { bit(f, [(l + m + s, t + m), (R - m - s, t + m), (R - m, t + m + s), (R - m, B - m - c), (R - m - c, B - m), (l + m + s, B - m), (l + m, B - m - s), (l + m, t + m + s), (l + m + s, t + m)]); bit(b, [(l + m, t + m + s + 26), (l + m, t + m + s), (l + m + s, t + m), (l + m + s + 26, t + m)]) }
            bit(b, [(R - m, B - m - c - 46), (R - m, B - m - c), (R - m - c, B - m), (R - m - c - 90, B - m)]); bit(f, [(R - m - 5, B - m - c - 30), (R - m - 5, B - m - c - 2), (R - m - c - 2, B - m - 5), (R - m - c - 60, B - m - 5)])
        case .reactor, .cobalt, .orbit, .horizon, .core, .street, .signal, .halo, .depth: break   // their pieces carry their own edges
        case .mind:   // two rows of scan points under it, thinning out to the sides
            for (row, y) in [(0, B - 15), (1, B - 10)] as [(Int, CGFloat)] { for i in -40...40 { let x = mid + CGFloat(i) * 6.2 + CGFloat(row) * 3.1, d = abs(x - mid) / (r.width * 0.42); if d < 1, row == 0 || d < 0.6 { (d < 0.3 ? b : f).addEllipse(in: CGRect(x: x - 0.75, y: y - 0.75, width: 1.5, height: 1.5)) } } }
        }
        return (f, b)
    }
}
/// The same frame and dimming in SwiftUI, for the phone and for pictures.
struct Pane: View {
    var docked = false
    var body: some View { if !Look.theme.loose { frame } }
    private var frame: some View {
        Canvas { c, s in
            let r = CGRect(origin: .zero, size: s), f = Frame.paths(r, docked: docked), shape = Path(roundedRect: Frame.veil(r, docked: docked), cornerRadius: Look.radius, style: .continuous)
            c.drawLayer { l in l.addFilter(.blur(radius: Frame.feather)); l.opacity = Look.dim; l.fill(shape, with: .color(Look.veil)) }
            let g = Look.theme == .mind
            c.drawLayer { l in l.addFilter(.shadow(color: Look.cyan.opacity(0.7), radius: 4))
                if g { l.fill(Path(f.fine), with: .color(Look.cyan.opacity(0.5))); l.fill(Path(f.bright), with: .color(Look.cyan)) } else { l.stroke(Path(f.fine), with: .color(Look.cyan.opacity(0.45)), lineWidth: 0.9); l.stroke(Path(f.bright), with: .color(Look.cyan), lineWidth: 1.5) } }
        }
    }
}

// MARK: The parts every theme makes its own way

struct Cut: Shape {   // armour: opposite corners sliced off
    var c: CGFloat = 8
    func path(in r: CGRect) -> Path { Path { p in p.addLines([.init(x: r.minX + c, y: r.minY), .init(x: r.maxX, y: r.minY), .init(x: r.maxX, y: r.maxY - c), .init(x: r.maxX - c, y: r.maxY), .init(x: r.minX, y: r.maxY), .init(x: r.minX, y: r.minY + c)]); p.closeSubpath() } }
}
struct Brackets: Shape {
    var k: CGFloat = 6
    func path(in r: CGRect) -> Path { Path { p in for (x, s) in [(r.minX, k), (r.maxX, -k)] { p.addLines([.init(x: x + s, y: r.minY), .init(x: x, y: r.minY), .init(x: x, y: r.maxY), .init(x: x + s, y: r.maxY)]) } } }
}
struct Hair: View {
    var color = Look.cyan
    var body: some View {
        switch Look.theme.kin {
        case .arc: LinearGradient(colors: [color.opacity(0.9), color.opacity(0.35), color.opacity(0)], startPoint: .leading, endPoint: .trailing).frame(height: 1)
        case .flight: HStack(spacing: 5) { Rectangle().fill(color.opacity(0.8)).frame(width: 14, height: 1.2); Rectangle().fill(color.opacity(0.28)).frame(height: 1.2); Rectangle().fill(color.opacity(0.8)).frame(width: 14, height: 1.2) }
        case .gold: Canvas { c, s in var p = Path(); p.move(to: .init(x: 0, y: 5.5)); p.addLine(to: .init(x: 44, y: 5.5)); p.addLine(to: .init(x: 49, y: 0.5)); p.addLine(to: .init(x: s.width, y: 0.5)); c.stroke(p, with: .linearGradient(Gradient(colors: [color, color.opacity(0.25)]), startPoint: .zero, endPoint: .init(x: s.width, y: 0)), lineWidth: 1) }.frame(height: 6)
        case .core: HStack(spacing: 0) { Rectangle().fill(color.opacity(0.95)).frame(width: 26, height: 2); Rectangle().fill(color.opacity(0.32)).frame(height: 1) }.frame(height: 2)
        case .street, .halo, .depth: Rectangle().fill(color.opacity(0.30)).frame(height: 1)
        case .signal, .reactor, .cobalt, .orbit, .horizon: Color.clear.frame(height: 1)
        case .mind: Canvas { c, s in var x: CGFloat = 0.75; while x < s.width { c.fill(Path(ellipseIn: CGRect(x: x - 0.7, y: 0.3, width: 1.4, height: 1.4)), with: .color(color.opacity(0.85 - 0.65 * x / s.width))); x += 6 } }.frame(height: 2)
        }
    }
}
/// The line under something you type into.
struct Underline: View {
    var on: Bool
    var body: some View { Rectangle().fill(on ? Look.cyan : Look.ink.opacity(0.32)).frame(height: on ? 1.4 : 1).shadow(color: on ? Look.cyan : .clear, radius: 4) }
}
/// The main button. A lit one is the thing to press; a plain one is just an outline.
struct GlassButton: ButtonStyle {
    var tint = Look.ink
    func makeBody(configuration c: Configuration) -> some View {
        let down = c.isPressed, main = tint != Look.ink, dark = Look.veil
        return Group {
            if Look.theme == .orbit || Look.theme == .reactor { c.label.type(14.5, 600, main ? dark : tint).padding(.horizontal, 17).frame(minHeight: 34).background(Capsule().fill(tint.opacity(main ? (down ? 0.75 : 1) : (down ? 0.30 : 0.16)))) }   // round, like everything else on them
            else { switch Look.theme.kin {
            case .arc: c.label.type(14, 600, tint).padding(.horizontal, 17).frame(minHeight: 32).background(Capsule().fill(tint.opacity(down ? 0.34 : main ? 0.18 : 0.06))).overlay(Capsule().inset(by: 0.5).stroke(tint.opacity(main ? 1 : 0.55), lineWidth: 1)).shadow(color: main ? tint.opacity(0.35) : .clear, radius: 7)
            case .flight: c.label.type(14, 600, tint).padding(.horizontal, 14).frame(minHeight: 30).background(tint.opacity(down ? 0.34 : main ? 0.16 : 0)).overlay(Brackets().stroke(tint, lineWidth: 1.5))
            case .gold: c.label.type(14, 600, main ? dark : tint).padding(.horizontal, 17).frame(minHeight: 32).background(Cut().fill(main ? tint.opacity(down ? 0.75 : 1) : tint.opacity(down ? 0.24 : 0.07))).overlay(Cut().stroke(tint.opacity(main ? 1 : 0.6), lineWidth: 1))
            case .core: c.label.type(14.5, 600, main ? dark : tint).padding(.horizontal, 15).frame(minHeight: 32).background(Cut(c: 7).fill(tint.opacity(main ? (down ? 0.75 : 1) : (down ? 0.24 : 0.07)))).overlay(Cut(c: 7).stroke(tint.opacity(main ? 0 : 0.6), lineWidth: 1))
            case .street: c.label.type(14.5, 600, main ? dark : tint).padding(.horizontal, 16).frame(minHeight: 33).background(RoundedRectangle(cornerRadius: 9).fill(tint.opacity(main ? (down ? 0.75 : 1) : (down ? 0.22 : 0)))).overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(tint.opacity(main ? 0 : 0.8), lineWidth: 1))
            case .signal, .reactor, .cobalt, .orbit, .horizon: c.label.type(14, 600, main ? dark : tint).padding(.horizontal, 17).frame(minHeight: 34).background(Capsule().fill(main ? Look.ink.opacity(down ? 0.75 : 1) : tint.opacity(down ? 0.30 : 0.16)))
            case .halo: c.label.type(14, 600, tint).padding(.horizontal, 18).frame(minHeight: 33).background(Capsule().fill(tint.opacity(down ? 0.34 : main ? 0.20 : 0.05))).overlay(Capsule().inset(by: 0.5).stroke(LinearGradient(colors: [tint, tint.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1)).shadow(color: main ? tint.opacity(0.5) : .clear, radius: 8)
            case .depth: c.label.type(14, 600, main ? dark : tint).padding(.horizontal, 17).frame(minHeight: 33).background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(main ? tint.opacity(down ? 0.75 : 0.95) : tint.opacity(down ? 0.28 : 0.12)))
            case .mind: c.label.type(14, 600, main ? dark : tint).padding(.horizontal, 17).frame(minHeight: 32).background(Capsule().fill(main ? Look.ink.opacity(down ? 0.75 : 0.94) : tint.opacity(down ? 0.30 : 0.15)))
            } }
        }.contentShape(Rectangle()).animation(.easeOut(duration: 0.12), value: down)
    }
}
/// A whole piece you can press. It lights up a little under the pointer.
struct PieceButton: ButtonStyle {
    var r: CGFloat = 14
    func makeBody(configuration c: Configuration) -> some View { Lit(c: c, r: r) }
    private struct Lit: View {
        let c: ButtonStyleConfiguration, r: CGFloat; @State private var over = false
        var body: some View { c.label.background(RoundedRectangle(cornerRadius: r, style: .continuous).fill(Look.cyan.opacity(c.isPressed ? 0.30 : over ? 0.16 : 0))).onHover { over = $0 }.animation(.easeOut(duration: 0.12), value: over) }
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
        let edge = hot ? Look.ember : Look.ink.opacity(0.75), w: CGFloat = hot ? 1.9 : 1.2
        ZStack {
            switch Look.theme.kin {
            case .arc: Circle().trim(from: hot ? 0 : 0.06, to: hot ? 1 : 0.94).stroke(edge, lineWidth: w).rotationEffect(.degrees(-90)).padding(1); if done || hot { Circle().fill(done ? Look.cyan : edge).padding(done ? 4.5 : 6) }
            case .flight: Brackets(k: 4).stroke(edge, lineWidth: w + 0.2).padding(1); if done { Rectangle().fill(Look.cyan).padding(5) }
            case .gold: Cut(c: 4.5).stroke(edge, lineWidth: w).padding(1); if done { Cut(c: 3).fill(Look.cyan).padding(4.5) }
            case .core: Rectangle().strokeBorder(edge, lineWidth: w).padding(2); if done || hot { Rectangle().fill(done ? Look.cyan : edge).padding(5.5) }
            case .street: RoundedRectangle(cornerRadius: 4).strokeBorder(edge, lineWidth: w).padding(1); if done { RoundedRectangle(cornerRadius: 2).fill(Look.cyan).padding(4.5) }
            case .signal, .reactor, .cobalt, .orbit, .horizon: Circle().fill(done ? Look.cyan : edge.opacity(hot ? 1 : 0.30)).padding(done || hot ? 3.5 : 2)
            case .halo, .depth: Circle().strokeBorder(edge, lineWidth: w).padding(1.5); if done { Circle().fill(Look.cyan).padding(5) }
            case .mind: Circle().fill(edge.opacity(hot ? 1 : 0.28)).padding(hot ? 4.5 : 2.5); if done { Circle().fill(Look.cyan).padding(4.5) }
            }
        }.frame(width: 17, height: 17)
    }
}
/// The five views. Each theme shows where you are its own way.
struct Tabs: View {
    @Binding var mode: WidgetMode
    @Namespace private var ns
    var body: some View {
        let all = WidgetMode.allCases
        HStack(spacing: 0) {
            ForEach(all, id: \.self) { m in
                Button { withAnimation(.easeInOut(duration: 0.28)) { mode = m } } label: { label(m, mode == m).frame(maxWidth: .infinity).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityAddTraits(mode == m ? .isSelected : [])
            }
        }.background(alignment: .bottom) {
            switch Look.theme.kin {
            case .arc: Rectangle().fill(Look.cyan.opacity(0.28)).frame(height: 1)
            case .flight: Canvas { c, s in for i in 0...50 { let x = 1 + (s.width - 2) * CGFloat(i) / 50, h: CGFloat = i % 5 == 0 ? 6 : 3; c.fill(Path(CGRect(x: x - 0.5, y: s.height - h, width: 1, height: h)), with: .color(Look.cyan.opacity(0.55))) } }.frame(height: 6)
            case .gold: Rectangle().fill(Look.cyan.opacity(0.22)).frame(height: 1)
            default: EmptyView()
            }
        }
    }
    @ViewBuilder private func label(_ m: WidgetMode, _ on: Bool) -> some View {
        switch Look.theme.kin {
        case .arc: Text(m.title).type(14, on ? 600 : 500, on ? Look.ink : Look.faint).padding(.top, 5).padding(.bottom, 9).frame(maxWidth: .infinity)
            .background(alignment: .bottom) { if on { Rectangle().fill(Look.cyan).frame(height: 2).shadow(color: Look.cyan, radius: 5).matchedGeometryEffect(id: "at", in: ns) } }
        case .flight: Text(m.title).type(14, 600, on ? Look.ink : Look.faint).padding(.vertical, 5).frame(maxWidth: .infinity)
            .background { if on { Rectangle().strokeBorder(Look.cyan, lineWidth: 1.3).background(Look.cyan.opacity(0.12)).padding(.horizontal, 2).matchedGeometryEffect(id: "at", in: ns) } }.padding(.bottom, 10)
        case .gold: Text(m.title).type(13.5, 600, on ? Look.veil : Look.soft).padding(.vertical, 6).frame(maxWidth: .infinity)
            .background { if on { Cut(c: 7).fill(Look.cyan).matchedGeometryEffect(id: "at", in: ns) } }.padding(.bottom, 5)
        case .core, .street, .signal, .halo, .depth, .reactor, .cobalt, .orbit, .horizon:   // the phone's; on the Mac each of these has its own way round
            VStack(spacing: 5) { Image(systemName: m.icon).font(.system(size: 21, weight: .light)).frame(height: 26); Text(m.title).type(12, on ? 600 : 500, on ? Look.ink : Look.faint) }.foregroundStyle(on ? Look.cyan : Look.soft).padding(.vertical, 3)
        case .mind: Text(m.title).type(on ? 16 : 14.5, on ? 600 : 500, on ? Look.ink : Look.faint).shadow(color: on ? Look.cyan.opacity(0.7) : .clear, radius: 7).padding(.vertical, 7)
        }
    }
}
