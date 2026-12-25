import AppKit
import GuyCore
import SwiftUI

/// The state of the small GUY at the notch: a strip, a panel that opens under the pointer, or a conversation.
@MainActor final class Isle: ObservableObject {
    @Published private(set) var open = false
    @Published var tab = WidgetMode.now
    @Published var notch = CGSize(width: 220, height: 38)
    /// The size of the shape on screen, so clicks beside it reach whatever is underneath.
    var size = CGSize.zero
    private var hover = Hover()
    /// Test runs hold him open, because nobody's pointer is on him.
    var held = false
    static let clatt = "local.clatt"
    /// Clatt opens when the pointer is on the notch itself. While it's running, GUY only answers on his own two ends.
    static var shared: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: clatt).isEmpty }

    /// `p` is measured from the middle of the notch's top edge, down being positive.
    func over(_ p: CGPoint, margin: CGFloat = 0) -> Bool { abs(p.x) <= size.width / 2 + margin && p.y <= size.height + margin }
    func ends(_ p: CGPoint, sharing: Bool) -> Bool { over(p) && (!sharing || abs(p.x) > notch.width / 2 + 13) }
    /// Called ten times a second. A short rest opens him; leaving closes him a moment later.
    func follow(_ p: CGPoint, allowed: Bool, sharing: Bool, busy: Bool, fresh: () -> WidgetMode) {
        if !held, hover.follow(on: ends(p, sharing: sharing), near: over(p, margin: hover.open ? 10 : 0), allowed: allowed, busy: busy, now: Date()) { if hover.open { tab = fresh() }; open = hover.open }
    }
    func show(_ t: WidgetMode) { tab = t; hover.show(); open = true }
    func shut() { hover.shut(); open = false }
    func rest() { hover.rest(); open = false }
}

extension Look { /// These two rest as a small light instead of a dial.
    static var dot: Bool { theme == .cobalt || theme == .signal } }

/// Hangs from the top edge of the screen and curves out into it, so it looks grown from the notch.
struct IslandShape: Shape {
    var r: CGFloat, flare: CGFloat, closed = true
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { .init(r, flare) } set { r = newValue.first; flare = newValue.second } }
    func path(in b: CGRect) -> Path {
        let f = min(flare, b.height / 2), r = max(0, min(r, b.height - f, b.width / 2 - f)); var p = Path()
        p.move(to: .init(x: b.minX, y: b.minY)); p.addQuadCurve(to: .init(x: b.minX + f, y: b.minY + f), control: .init(x: b.minX + f, y: b.minY))
        p.addLine(to: .init(x: b.minX + f, y: b.maxY - r)); p.addArc(tangent1End: .init(x: b.minX + f, y: b.maxY), tangent2End: .init(x: b.minX + f + r, y: b.maxY), radius: r)
        p.addLine(to: .init(x: b.maxX - f - r, y: b.maxY)); p.addArc(tangent1End: .init(x: b.maxX - f, y: b.maxY), tangent2End: .init(x: b.maxX - f, y: b.maxY - r), radius: r)
        p.addLine(to: .init(x: b.maxX - f, y: b.minY + f)); p.addQuadCurve(to: .init(x: b.maxX, y: b.minY), control: .init(x: b.maxX - f, y: b.minY))
        if closed { p.closeSubpath() }; return p
    }
}

struct Island: View {
    @ObservedObject var guy: Guy; @ObservedObject var isle: Isle
    @State private var typed = ""; @State private var tall: CGFloat = 0
    @Environment(\.still) var still
    enum Phase { case strip, glance, talk }
    var phase: Phase { guy.out ? .talk : isle.open ? .glance : .strip }
    static let wing: CGFloat = 56, flare: CGFloat = 9
    private var wide: Bool { if case .morning = guy.card { return true }; return false }
    private var width: CGFloat { switch phase { case .strip: isle.notch.width + 2 * Self.wing; case .glance: 520; case .talk: wide ? 690 : 600 } }
    private var round: CGFloat { phase == .strip ? 13 : Look.theme == .horizon ? 20 : Look.theme == .orbit ? 34 : 28 }
    private var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    var body: some View {
        let w = width + 2 * Self.flare, h = phase == .strip ? isle.notch.height + 3 : min(700, max(tall, 120)), s = IslandShape(r: round, flare: Self.flare)
        Group { switch phase { case .strip: strip; case .glance: glance; case .talk: talk } }
            .frame(width: width).fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { if phase != .strip { tall = $0 } }
            .id(phase).transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2).delay(calm ? 0 : 0.08)), removal: .opacity.animation(.easeOut(duration: 0.07))))
            .frame(width: w, height: still && phase != .strip ? nil : h, alignment: .top)
            .background { glass(s) }.clipShape(s).background { s.fill(.black).shadow(color: .black.opacity(phase == .strip ? 0 : 0.45), radius: 16, y: 6) }
            .animation(calm ? nil : .smooth(duration: 0.3), value: phase).animation(calm ? nil : .smooth(duration: 0.24), value: h).animation(calm ? nil : .smooth(duration: 0.24), value: w)
            .onChange(of: CGSize(width: w, height: h), initial: true) { _, z in isle.size = z }
            .onChange(of: guy.out) { _, o in if !o { typed = "" } }
    }
    /// Black where it meets the notch, the look's own blue further down. Solid, so nothing behind it shows through the words.
    private func glass(_ s: IslandShape) -> some View {
        GeometryReader { g in
            let n = min(1, isle.notch.height / max(1, g.size.height))
            s.fill(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: n * 0.7), .init(color: Look.veil.mix(with: .black, by: phase == .strip ? 0.8 : 0.38), location: min(1, n + 0.22)), .init(color: Look.veil.mix(with: .black, by: phase == .strip ? 0.8 : 0.08), location: 1)], startPoint: .top, endPoint: .bottom))
            IslandShape(r: s.r, flare: s.flare, closed: false).stroke(Look.rim.opacity(Look.clearer ? 1 : 0.62), lineWidth: 2).mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .clear, location: n * 0.45), .init(color: .black, location: 1)], startPoint: .top, endPoint: .bottom))
        }
    }

    // MARK: The strip
    private var strip: some View {
        let f = Facts(guy)
        return Button { isle.show(f.urgent ?? .now) } label: {
            HStack(spacing: 0) {
                Mark().frame(width: 28, height: 28).frame(width: Self.wing)
                Spacer(minLength: isle.notch.width)
                news(f).frame(width: Self.wing)
            }.frame(height: isle.notch.height).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("GUY. \(f.say(f.urgent ?? .now).0)")
    }
    /// One real thing, or nothing but the mark that says he opens.
    @ViewBuilder private func news(_ f: Facts) -> some View {
        if guy.wakeOn { Image(systemName: "waveform").font(.system(size: 13, weight: .semibold)).foregroundStyle(Look.cyan) }
        else if f.cur != nil { Text("Now").type(12.5, 650, Look.amber) }
        else if let k = f.minsToNext, k <= 60 { Text("\(max(1, Int(k.rounded(.up)))) min").type(12.5, 650, Look.amber).monospacedDigit().fixedSize() }
        else if !f.due.isEmpty { HStack(spacing: 4) { Image(systemName: "checkmark.circle").font(.system(size: 11.5, weight: .semibold)); Text("\(f.due.count)").type(13, 650, f.hot != nil ? Look.ember : Look.cyan).monospacedDigit() }.foregroundStyle(f.hot != nil ? Look.ember : Look.cyan) }
        else { Image(systemName: "chevron.compact.down").font(.system(size: 14, weight: .medium)).foregroundStyle(Look.soft) }
    }

    // MARK: The panel under the pointer
    private func band(@ViewBuilder _ l: () -> some View, @ViewBuilder _ r: () -> some View) -> some View {
        HStack(spacing: 0) { l().frame(maxWidth: .infinity, alignment: .leading); Color.clear.frame(width: isle.notch.width + 12, height: 1); HStack(spacing: 12) { r() }.frame(maxWidth: .infinity, alignment: .trailing) }.padding(.horizontal, 20).frame(height: isle.notch.height)
    }
    private var resize: some View { resize(true) }
    private func resize(_ words: Bool) -> some View {
        Button { let on = !guy.full; if on, !guy.out { guy.mode = isle.tab }; guy.full = on } label: { HStack(spacing: 5) { Image(systemName: guy.full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right").font(.system(size: words ? 10.5 : 12.5, weight: .bold)); if words { Text(guy.full ? "Collapse" : "Expand") } }.type(13, 600, Look.cyan).frame(minWidth: 28, minHeight: 28).contentShape(Rectangle()) }
            .buttonStyle(.plain).help(guy.full ? "Back to the notch" : "Open the full view").accessibilityLabel(guy.full ? "Collapse" : "Expand")
    }
    private struct Close: LabelStyle { func makeBody(configuration c: Configuration) -> some View { HStack(spacing: 5) { c.icon.font(.system(size: 10.5, weight: .bold)); c.title } } }
    private var glance: some View {
        VStack(alignment: .leading, spacing: 12) {
            band { Text(isle.tab == .now ? guy.now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) : isle.tab.title).type(13.5, 600, Look.soft).lineLimit(1) } _: { resize }
            HStack(alignment: .top, spacing: 16) {
                face(84).frame(width: Look.dot ? 48 : 84)   // Cobalt rests as a small light
                VStack(alignment: .leading, spacing: 8) { view }.frame(maxWidth: .infinity, minHeight: 84, alignment: .leading)
            }.padding(.horizontal, 20)
            HStack(spacing: 12) {
                HStack(spacing: 0) { ForEach(WidgetMode.allCases, id: \.self) { m in
                    Button { isle.tab = m } label: { Image(systemName: Self.icon(m)).font(.system(size: 13.5, weight: .medium)).foregroundStyle(isle.tab == m ? Look.cyan : Look.soft).frame(width: 38, height: 30).background(Capsule().fill(Look.cyan.opacity(isle.tab == m ? 0.24 : 0))).contentShape(Rectangle()) }.buttonStyle(PieceButton(r: 15)).help(m.title).accessibilityLabel(m.title).accessibilityAddTraits(isle.tab == m ? .isSelected : [])
                } }.padding(2).background(Capsule().fill(.black.opacity(0.34)))
                Spacer(minLength: 0)
                Button("Type") { guy.summon(); guy.type() }.buttonStyle(WordButton())
                Button { guy.hotkeyPressed() } label: { Label("Talk", systemImage: "mic.fill").labelStyle(Close()) }.buttonStyle(GlassButton(tint: Look.cyan))
            }.padding(.horizontal, 20)
        }.padding(.bottom, 16)
    }
    static func icon(_ m: WidgetMode) -> String { switch m { case .now: "clock"; case .tasks: "checklist"; case .day: "calendar.day.timeline.left"; case .fitness: "figure.run"; case .income: "dollarsign.circle"; case .life: "target" } }
    @ViewBuilder private var view: some View {
        let _ = guy.version, f = Facts(guy)
        switch isle.tab {
        case .now: Text(clock(guy.now)).type(30, 300).monospacedDigit(); Agenda(guy: guy, day: guy.today, limit: 2)
        case .tasks: TaskLines(guy: guy, n: 3)
        case .day: Text(f.hours.isEmpty ? "No hours logged yet today." : "\(f.say(.day).0) logged today.").type(16, 500); if let h = guy.openHour { HourAsk(guy: guy, day: h.0, hour: h.1, guess: h.2) }
        case .fitness: WeekLine(guy: guy)
        case .income: if let r = guy.report, f.income != nil { Working(guy: guy, report: r) } else { Text("No income recorded this month.").type(14.5, 500, Look.soft) }
        case .life: LifeLines(guy: guy)
        }
    }

    // MARK: The conversation
    var line: String {
        if let p = guy.problem { return p }
        if !guy.reply.isEmpty { return guy.reply }
        switch guy.mood { case .listening: return guy.heard.isEmpty ? "Go on." : guy.heard; case .thinking: return guy.heard; default: return guy.heard.isEmpty ? "What do you need?" : guy.heard }
    }
    var status: String { switch guy.mood { case .idle: guy.typing ? "Type it" : guy.wakeOn ? "Say “\(guy.phrase)”" : "Press \(guy.keyLabel)"; case .listening: "Listening"; case .thinking: "Thinking"; case .speaking: "Speaking"; case .pushing: "Straight up" } }
    var tone: Color { switch guy.mood { case .thinking: Look.amber; case .pushing: Look.ember; default: Look.cyan } }
    private func face(_ s: CGFloat) -> some View {
        OrbView(mood: guy.out ? guy.mood : .idle, level: { [guy] in guy.mood == .listening ? guy.ears.level : guy.voice.level }, fps: guy.out ? 60 : 20).frame(width: s, height: s).contentShape(Circle()).onTapGesture { guy.hotkeyPressed() }.accessibilityLabel("Talk to GUY").accessibilityAddTraits(.isButton)
    }
    private var talk: some View {
        VStack(alignment: .leading, spacing: 12) {
            band { Text(status).type(13.5, 600, tone).lineLimit(1) } _: { Button(guy.typing ? "Talk" : "Type") { guy.typing ? guy.listen() : guy.type() }.buttonStyle(WordButton()); resize(false); Button("Done") { guy.dismiss() }.buttonStyle(WordButton()) }
            HStack(alignment: .top, spacing: 18) {
                face(104)
                VStack(alignment: .leading, spacing: 10) {
                    if !line.isEmpty { Text(line).font(Look.font(line.count > 130 ? 17 : line.count > 70 ? 20 : 25, line.count > 70 ? 380 : 300)).foregroundStyle(guy.reply.isEmpty && guy.mood != .idle && !guy.heard.isEmpty ? Look.soft : Look.ink).lineSpacing(3).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
                    if guy.typing { Field(hint: "Ask, tell or add something", text: $typed, submit: { let t = typed; typed = ""; guy.take(t) }, focusNow: true) }
                    if guy.pop != nil { Worth(guy: guy).padding(.top, 8) }
                }.frame(maxWidth: .infinity, minHeight: 104, alignment: .leading)
            }
            .padding(.horizontal, 20)
            if guy.card != .none { VStack(alignment: .leading, spacing: 12) { Hair(color: tone); card }.padding(.horizontal, 24) }
        }.padding(.bottom, 20)
    }
    @ViewBuilder private var card: some View {
        let _ = guy.version
        switch guy.card {
        case .none: EmptyView()
        case .morning: HStack(alignment: .top, spacing: 26) { Agenda(guy: guy, day: guy.today, limit: 5); TaskLines(guy: guy, n: 4) }
        case .tasks: TaskLines(guy: guy, n: 6)
        case .agenda(let d): Agenda(guy: guy, day: d)
        case .hour(let d, let h): HourAsk(guy: guy, day: d, hour: h, guess: { if case .hour(_, _, let g) = guy.pending { return g }; return nil }(), spoken: !guy.reply.isEmpty)
        case .income(let m): if let r = guy.report, r.month == m { Working(guy: guy, report: r) }
        case .fitness: WeekLine(guy: guy)
        case .draft: DraftCard(guy: guy)
        case .life: LifeLines(guy: guy)
        case .seen: SeenCard(guy: guy)
        case .job(let i): JobCard(guy: guy, id: i)
        }
    }
}
/// His face, holding still. It sits there all day, so it shouldn't move or cost anything.
/// Drawn lit up, because the resting version is too dim to make out this small.
private struct Mark: View {
    @MainActor private static var made: [Theme: CGImage] = [:]
    var body: some View {
        let i = Self.made[Look.theme] ?? { let i = OrbRenderer.still(.speaking, px: 168, time: 6.3, level: 0.5); Self.made[Look.theme] = i; return i }()
        if let i { Image(decorative: i, scale: 1).resizable().interpolation(.high) }
    }
}
struct TaskLines: View {
    @ObservedObject var guy: Guy; let n: Int
    var body: some View {
        let l = (try? guy.store.openTasks()) ?? []
        VStack(alignment: .leading, spacing: 1) {
            if l.isEmpty { Text("Nothing on your list.").type(14.5, 500, Look.soft) }
            ForEach(l.prefix(n)) { TaskRow(guy: guy, t: $0, full: false) }
            if l.count > n { Text("and \(l.count - n) more in the full view").type(13, 500, Look.faint) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
struct WeekLine: View {
    @ObservedObject var guy: Guy
    var body: some View {
        let l = (try? guy.store.workouts(from: guy.today.adding(-6).start(), to: guy.today.adding(1).start())) ?? [], dist = l.compactMap(\.meters).reduce(0, +)
        if l.isEmpty { Text("Nothing logged in the last 7 days.").type(14.5, 500, Look.soft) }
        else { Text("Last 7 days: \(l.count) workout\(l.count == 1 ? "" : "s"), \(Say.minutes(l.reduce(0) { $0 + $1.minutes }))" + (dist > 0 ? ", \(Say.distance(dist, metric: guy.metric))" : "")).type(15) }
    }
}
