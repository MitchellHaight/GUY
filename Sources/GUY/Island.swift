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
    @State private var typed = ""; @State private var tall: CGFloat = 0; @State private var chosen: Int?
    @Environment(\.still) var still
    enum Phase { case strip, glance, talk }
    var phase: Phase { guy.out ? .talk : isle.open ? .glance : .strip }
    static let wing: CGFloat = 54, flare: CGFloat = 11
    private var wide: Bool { if case .morning = guy.card { return true }; return false }
    private var width: CGFloat { switch phase { case .strip: isle.notch.width + 2 * Self.wing; case .glance: 500; case .talk: wide ? 680 : 560 } }
    private var round: CGFloat { phase == .strip ? 16 : 36 }
    private var calm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    var body: some View {
        let w = width + 2 * Self.flare, h = phase == .strip ? isle.notch.height + 4 : min(700, max(tall, 120)), s = IslandShape(r: round, flare: Self.flare)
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
    /// One flat, solid sheet, nearly black with a little of the look's blue in it. It starts pure black so the notch disappears into it.
    private func glass(_ s: IslandShape) -> some View {
        GeometryReader { g in
            let n = min(1, isle.notch.height / max(1, g.size.height)), c = phase == .strip ? Color.black : Self.sheet
            s.fill(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: n * 0.6), .init(color: c, location: min(1, n * 1.3))], startPoint: .top, endPoint: .bottom))
            if Look.clearer { IslandShape(r: s.r, flare: s.flare, closed: false).stroke(Look.rim, lineWidth: 2) }
        }
    }
    static var sheet: Color { Look.veil.mix(with: .black, by: 0.56) }

    // MARK: The strip
    private var strip: some View {
        let f = Facts(guy)
        return Button { isle.show(f.urgent ?? .now) } label: {
            HStack(spacing: 0) {
                Mark().padding(2).frame(width: 27, height: 27).background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Look.veil)).frame(width: Self.wing)
                Spacer(minLength: isle.notch.width)
                news(f).frame(width: Self.wing)
            }.frame(height: isle.notch.height).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("GUY. \(f.say(f.urgent ?? .now).0)")
    }
    /// One real thing, or nothing but his own mark.
    @ViewBuilder private func news(_ f: Facts) -> some View {
        if guy.wakeOn { Image(systemName: "waveform").font(.system(size: 13, weight: .semibold)).foregroundStyle(Look.cyan) }
        else if f.cur != nil { Text("Now").type(12.5, 650, Look.amber) }
        else if let k = f.minsToNext, k <= 60 { Text("\(max(1, Int(k.rounded(.up)))) min").type(12.5, 650, Look.amber).monospacedDigit().fixedSize() }
        else if !f.due.isEmpty { HStack(spacing: 4) { Image(systemName: "checkmark.circle").font(.system(size: 11.5, weight: .semibold)); Text("\(f.due.count)").type(13, 650, f.hot != nil ? Look.ember : Look.cyan).monospacedDigit() }.foregroundStyle(f.hot != nil ? Look.ember : Look.cyan) }
        else { Bars(tall: 15) }
    }

    // MARK: The panel under the pointer
    /// The two corners either side of the notch: a name and a count on the left, one button on the right.
    private func band(_ t: String, _ sub: String, @ViewBuilder _ r: () -> some View) -> some View {
        HStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 7) { Text(t).type(15.5, 700); Text(sub).type(12, 500, Look.soft) }.lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: isle.notch.width - 14, height: 1)
            HStack(spacing: 6) { r() }.frame(maxWidth: .infinity, alignment: .trailing)
        }.padding(.horizontal, 20).frame(height: isle.notch.height + 4)
    }
    private func resize(_ words: Bool) -> some View {
        Button { let on = !guy.full; if on, !guy.out { guy.mode = isle.tab }; guy.full = on } label: {
            HStack(spacing: 5) { Image(systemName: guy.full ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right").font(.system(size: 10.5, weight: .bold)); if words { Text(guy.full ? "Collapse" : "Expand") } }.type(12.5, 650).padding(.horizontal, words ? 11 : 0).frame(minWidth: 28, minHeight: 28).background(Capsule().fill(.white.opacity(0.09))).contentShape(Capsule())
        }.buttonStyle(PieceButton(r: 14)).help(guy.full ? "Back to the notch" : "Open the full view").accessibilityLabel(guy.full ? "Collapse" : "Expand")
    }
    private var glance: some View {
        let _ = guy.version, f = Facts(guy), n = name(f)
        return VStack(alignment: .leading, spacing: 12) {
            band(n.0, n.1) { resize(true) }
            Group { switch isle.tab { case .now: now(f); case .tasks: tasks(f); case .day: day(f); case .fitness: fitness(f); case .income: income(f); case .life: if guy.pacing.isEmpty, ((try? guy.store.bills()) ?? []).isEmpty { none("No goals or bills yet", "Add a goal", ask) } else { LifeLines(guy: guy).padding(.horizontal, 4) } } }.padding(.horizontal, 18).frame(minHeight: 96, alignment: .top)
            dock.frame(maxWidth: .infinity)
        }.padding(.bottom, 14)
    }
    private func name(_ f: Facts) -> (String, String) {
        switch isle.tab {
        case .now: (clock(guy.now), guy.now.formatted(.dateTime.weekday(.abbreviated).day()))
        case .tasks: ("Tasks", f.open.isEmpty ? "" : "\(f.open.count) open")
        case .day: ("Hours", f.hours.isEmpty ? "" : "\(f.hours.count) logged")
        case .fitness: ("Fitness", "last 7 days")
        case .income: ("Income", "this month")
        case .life: ("Goals", guy.pacing.isEmpty ? "" : "\(guy.pacing.count) going")
        }
    }
    /// The views, a thin line, then the two ways to speak to him.
    private var dock: some View {
        HStack(spacing: 0) {
            ForEach(WidgetMode.allCases, id: \.self) { m in key(Self.icon(m), m.title, lit: isle.tab == m) { isle.tab = m }.accessibilityAddTraits(isle.tab == m ? .isSelected : []) }
            Rectangle().fill(.white.opacity(0.16)).frame(width: 1, height: 16).padding(.horizontal, 6)
            key("keyboard", "Type to GUY") { guy.summon(); guy.type() }
            key("mic", "Talk to GUY") { guy.hotkeyPressed() }
        }.padding(.horizontal, 7).frame(height: 34).background(Capsule().fill(.white.opacity(0.07)))
    }
    private func key(_ i: String, _ t: String, lit: Bool = false, _ go: @escaping () -> Void) -> some View {
        Button(action: go) { Image(systemName: i).symbolRenderingMode(.palette).font(.system(size: 14, weight: lit ? .semibold : .regular)).foregroundStyle(lit ? Look.cyan : Look.soft).frame(width: 40, height: 30).contentShape(Rectangle()) }.buttonStyle(PieceButton(r: 15)).help(t).accessibilityLabel(t)
    }
    static func icon(_ m: WidgetMode) -> String { switch m { case .now: "clock"; case .tasks: "checklist"; case .day: "calendar.day.timeline.left"; case .fitness: "figure.run"; case .income: "dollarsign.circle"; case .life: "flag" } }

    /// Laid out like a record that's playing: the picture, what's on, and how far through it you are.
    private func now(_ f: Facts) -> some View {
        let m = f.cur ?? f.next.flatMap { Day($0.start) == guy.today ? $0 : nil }, live = f.cur != nil
        let from = live ? m!.start : guy.today.start(), to = live ? m!.end : m?.start ?? guy.today.adding(1).start()
        let done = min(1, max(0, guy.now.timeIntervalSince(from) / max(1, to.timeIntervalSince(from))))
        return VStack(spacing: 13) {
            HStack(spacing: 15) {
                tile(74)
                VStack(alignment: .leading, spacing: 3) {
                    Text(m?.title ?? (guy.connected ? "Nothing else today" : "No calendar yet")).type(20, 700).lineLimit(1)
                    if let m { Text(live ? "Until \(Say.time(m.end))" : "Starts at \(Say.time(m.start))").type(14, 500, Look.soft) }
                    else if guy.source == .none { Button("Connect it") { guy.openSettings() }.buttonStyle(WordButton(color: Look.cyan)).padding(.vertical, -4).padding(.leading, -3) }
                    else if let p = guy.calendarProblem { Text(p).type(14, 500, Look.soft).lineLimit(2) }
                }
                Spacer(minLength: 8)
                if let u = m?.link { Link(destination: u) { Text("Join").type(13.5, 700, Self.sheet).padding(.horizontal, 15).frame(height: 30).background(Capsule().fill(Look.cyan)) } } else { Bars(tall: 24) }
            }
            HStack(spacing: 13) {
                Text(live ? Say.time(m!.start) : "Midnight").type(12.5, 500, Look.soft).fixedSize()
                GeometryReader { g in ZStack(alignment: .leading) { Capsule().fill(.white.opacity(0.22)); Capsule().fill(Look.ink).frame(width: max(6, g.size.width * done)) } }.frame(height: 6)
                Text("\(Say.minutes(max(1, (to.timeIntervalSince(guy.now) / 60).rounded(.up)))) \(live || m == nil ? "left" : "to go")").type(12.5, 500, Look.soft).monospacedDigit().fixedSize()
            }.accessibilityElement(children: .combine)
        }
    }
    private func none(_ t: String, _ b: String, _ go: @escaping () -> Void) -> some View {
        HStack(spacing: 15) { tile(74); VStack(alignment: .leading, spacing: 5) { Text(t).type(17, 650); Button(b, action: go).buttonStyle(WordButton(color: Look.cyan)).padding(.vertical, -4).padding(.leading, -3) }; Spacer(minLength: 0) }
    }
    private func ask() { guy.summon(); guy.type() }
    private func tasks(_ f: Facts) -> some View {
        VStack(spacing: 4) {
            if f.open.isEmpty { none("Nothing on your list", "Add a task", ask) }
            ForEach(f.open.prefix(4)) { t in
                let hot = t.streak >= 3
                HStack(spacing: 11) {
                    Button { withAnimation(.easeOut(duration: 0.2)) { try? guy.store.setDone(t.id, true) } } label: { Image(systemName: "circle").font(.system(size: 16, weight: .medium)).foregroundStyle(hot ? Look.ember : Look.soft).frame(width: 28, height: 32).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel("Finish \(t.title)")
                    Text(t.title).type(14.5, 600).lineLimit(1)
                    Spacer(minLength: 8)
                    Text(hot ? "pushed \(t.streak) days" : t.due.map { $0 == guy.today ? "today" : Say.day($0, today: guy.today) } ?? "").type(12.5, 550, hot ? Look.ember : Look.soft).fixedSize()
                }.padding(.leading, 6).padding(.trailing, 13).frame(height: 32).modifier(Cell(on: hot, tone: Look.ember))
            }
        }
    }
    private func day(_ f: Facts) -> some View {
        let h = Calendar.current.component(.hour, from: guy.now), l = (try? guy.store.hours(guy.today)) ?? [], open = guy.openHour, pick = chosen ?? open?.1
        return VStack(alignment: .leading, spacing: 11) {
            if h == 0 { Text("The day's just started. There's nothing to log yet.").type(14.5, 500, Look.soft) }
            HStack(spacing: 7) { ForEach(Array(max(0, h - 5)..<h), id: \.self) { i in
                let e = l.first { $0.hour == i }
                Button { chosen = i } label: {
                    VStack(alignment: .leading, spacing: 5) { Text(Say.span(i)).type(12, 600, Look.soft).lineLimit(1).minimumScaleFactor(0.8); if let e { Text(e.text).type(13, 600).lineLimit(2).multilineTextAlignment(.leading) } else { Image(systemName: "plus").font(.system(size: 14, weight: .semibold)).foregroundStyle(Look.cyan) }; Spacer(minLength: 0) }.padding(9).frame(minWidth: 0, maxWidth: h < 5 ? 110 : .infinity, minHeight: 72, maxHeight: 72, alignment: .topLeading).modifier(Cell(on: i == pick && e == nil, tone: Look.cyan)).contentShape(Rectangle())
                }.buttonStyle(PieceButton(r: 11)).disabled(e != nil)
            } }
            if let p = pick, p < h, !l.contains(where: { $0.hour == p }) { HourAsk(guy: guy, day: guy.today, hour: p, guess: open?.1 == p ? open?.2 : nil).id(p).padding(.horizontal, 4) }
        }
    }
    private func fitness(_ f: Facts) -> some View {
        let days = (0..<7).map { guy.today.adding($0 - 6) }, all = (try? guy.store.workouts(from: days[0].start(), to: guy.today.adding(1).start())) ?? [], mins = days.map { d in all.filter { Day($0.start) == d }.reduce(0) { $0 + $1.minutes } }, top = max(mins.max() ?? 0, 1)
        return Group {
            if all.isEmpty { none("No workouts in the last 7 days", "Log one", ask) }
            else { VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 7) { ForEach(0..<7, id: \.self) { i in VStack(spacing: 5) { Text(mins[i] > 0 ? "\(Int(mins[i]))" : " ").type(12, 650).monospacedDigit(); ZStack(alignment: .bottom) { Capsule().fill(.white.opacity(0.10)); if mins[i] > 0 { Capsule().fill(Look.cyan).frame(height: max(8, 30 * mins[i] / top)) } }.frame(width: 8, height: 30); Text(days[i].start().formatted(.dateTime.weekday(.abbreviated))).type(12, 550, i == 6 ? Look.ink : Look.soft) }.frame(maxWidth: .infinity).padding(.vertical, 7).modifier(Cell(on: false, tone: Look.cyan)) } }
                WeekLine(guy: guy).padding(.horizontal, 4)
            } }
        }
    }
    private func income(_ f: Facts) -> some View {
        VStack(spacing: 4) {
            if let r = guy.report, f.income != nil {
                HStack { Text(f.income!).type(24, 700).monospacedDigit(); Spacer() }.padding(.horizontal, 4).padding(.bottom, 3)
                ForEach(r.lines.prefix(3), id: \.business.id) { l in HStack { Text(l.business.name).type(14.5, 600).lineLimit(1); Spacer(minLength: 10); Text(l.working).type(12.5, 500, Look.soft).lineLimit(1) }.padding(.horizontal, 13).frame(height: 32).modifier(Cell(on: false, tone: Look.cyan)) }
            } else { none("Nothing recorded this month", "Add income", ask) }
        }
    }
    /// Him, framed like cover art.
    private func tile(_ s: CGFloat) -> some View { face(s - 10).padding(5).background(RoundedRectangle(cornerRadius: s * 0.2, style: .continuous).fill(Look.veil)) }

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
        VStack(alignment: .leading, spacing: 14) {
            band(status, "") { resize(false); Button { guy.dismiss() } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Look.ink).frame(width: 28, height: 28).background(Circle().fill(.white.opacity(0.09))).contentShape(Circle()) }.buttonStyle(PieceButton(r: 14)).help("Done").accessibilityLabel("Done") }
            HStack(alignment: .top, spacing: 16) {
                tile(74)
                VStack(alignment: .leading, spacing: 9) {
                    if !line.isEmpty { Text(line).type(line.count > 130 ? 15.5 : line.count > 70 ? 17 : 20, line.count > 70 ? 550 : 650, guy.reply.isEmpty && guy.mood != .idle && !guy.heard.isEmpty ? Look.soft : Look.ink).lineSpacing(2.5).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
                    if guy.typing { Field(hint: "Ask, tell or add something", text: $typed, submit: { let t = typed; typed = ""; guy.take(t) }, focusNow: true) }
                    if guy.pop != nil { Worth(guy: guy).padding(.top, 8) }
                }.frame(maxWidth: .infinity, minHeight: 74, alignment: .leading)
                Bars(tall: 24, tone: tone, level: { [guy] in guy.mood == .listening ? guy.ears.level : guy.voice.level }, live: [.listening, .speaking, .pushing].contains(guy.mood)).padding(.top, 4)
            }.padding(.horizontal, 20)
            if guy.card != .none { card.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.white.opacity(0.06))).padding(.horizontal, 18) }
            HStack(spacing: 0) { key("keyboard", "Type", lit: guy.typing) { guy.type() }; key("mic", "Talk", lit: guy.mood == .listening) { guy.listen() } }.padding(.horizontal, 7).frame(height: 34).background(Capsule().fill(.white.opacity(0.07))).frame(maxWidth: .infinity)
        }.padding(.bottom, 14)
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
/// A row or a tile inside the panel. The one that matters gets an outline.
private struct Cell: ViewModifier {
    let on: Bool, tone: Color
    func body(content: Content) -> some View { let s = RoundedRectangle(cornerRadius: 11, style: .continuous); content.background(s.fill(.white.opacity(on ? 0.10 : 0.055))).overlay(s.strokeBorder(tone.opacity(on ? 0.9 : 0), lineWidth: 1.5).allowsHitTesting(false)) }
}
/// Five bars. They only move with a real voice, his or yours.
private struct Bars: View {
    let tall: CGFloat; var tone = Look.cyan, level: () -> Float = { 0 }, live = false
    @Environment(\.still) var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !live || still)) { t in
            let v = live && !still ? CGFloat(min(1, level() * 1.4)) : 0.45, s = t.date.timeIntervalSinceReferenceDate
            HStack(spacing: tall * 0.11) { ForEach(0..<5, id: \.self) { i in let w = live && !still ? 0.75 + 0.25 * sin(s * 9 + Double(i) * 1.9) : 1; Capsule().fill(tone).frame(width: tall * 0.13, height: tall * max(0.18, [0.42, 0.72, 1, 0.72, 0.42][i] * (0.25 + 0.75 * v / 0.45 * w).clamped(1))) } }.frame(height: tall)
        }.accessibilityHidden(true)
    }
}
private extension Double { func clamped(_ m: Double) -> Double { Swift.min(self, m) } }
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
