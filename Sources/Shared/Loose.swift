import GuyCore
import SwiftUI

// The loose looks keep every fact as its own piece, held close together on glass dark enough to stand out from anything behind it.

/// One floating piece: where it is and how the glass behind it is drawn.
struct PieceBox: Equatable {
    /// bare: softly dimmed, no edge. card: a clean pane. back: a pane partly hidden by the one in front of it.
    enum Kind { case bare, card, back }
    var id: String, rect: CGRect, r: CGFloat, kind: Kind
    var shape: CGPath { let r = min(r, rect.width / 2.001, rect.height / 2.001); return CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil) }
    /// A hidden pane shows its top and sides only, and carries on under the front one.
    var edge: CGPath {
        guard kind == .back else { return shape }
        let p = CGMutablePath(), q = rect; p.move(to: .init(x: q.minX, y: q.maxY)); p.addArc(tangent1End: .init(x: q.minX, y: q.minY), tangent2End: .init(x: q.midX, y: q.minY), radius: r); p.addArc(tangent1End: .init(x: q.maxX, y: q.minY), tangent2End: .init(x: q.maxX, y: q.maxY), radius: r); p.addLine(to: .init(x: q.maxX, y: q.maxY)); return p
    }
    var fill: CGPath { guard kind == .back else { return shape }; var b = self; b.kind = .card; b.rect.size.height += r + 2; return b.shape }
}
struct PieceKey: PreferenceKey { static let defaultValue: [PieceBox] = []; static func reduce(value: inout [PieceBox], nextValue: () -> [PieceBox]) { value += nextValue() } }
extension Look {
    static let glass = "glass"
    /// Reduce Transparency or Increase Contrast is on in the system's settings: solid glass, full-strength rims.
    static var clearer: Bool {
        #if os(macOS)
        NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        #else
        UIAccessibility.isReduceTransparencyEnabled || UIAccessibility.isDarkerSystemColorsEnabled
        #endif
    }
    /// The rim of each piece. The blue looks have a blue one.
    static var rim: Color { theme.blue ? cyan : .white }
    /// Where a piece was put is remembered for each look on its own.
    static func spot(_ id: String) -> String { theme == .core ? id : "\(theme.rawValue).\(id)" }
    static var bareDim: Double { switch theme { case .street: 0.50; case .halo: 0.62; default: 0.55 } }
    /// Dark enough that white words read over a white page and a busy one.
    static var cardDim: Double { clearer ? 1 : theme == .signal || theme.blue ? 0.90 : 0.86 }
    static var bareFeather: CGFloat { theme == .halo ? 15 : 12 }
    /// The bright rim is what separates him from a dark window; the shadow does it on a light one.
    static var edge: Double { if clearer { return 1 }; return switch theme { case .signal: 0.30; case .reactor, .cobalt, .orbit, .horizon: 0.62; case .street: 0.55; default: 0.42 } }
}
private struct PieceMod: ViewModifier {
    let id: String, r: CGFloat, kind: PieceBox.Kind
    @Environment(\.still) var still
    func body(content: Content) -> some View {
        content.background { if still || !Device.mac { PieceBack(r: r, kind: kind) } }
            .background { GeometryReader { g in Color.clear.preference(key: PieceKey.self, value: [PieceBox(id: id, rect: g.frame(in: .named(Look.glass)), r: r, kind: kind)]) } }
    }
}
extension View { func piece(_ id: String, _ kind: PieceBox.Kind = .bare, r: CGFloat = 26) -> some View { modifier(PieceMod(id: id, r: r, kind: kind)) } }
/// A piece that sits on glass already there: a thin outline and a touch of light.
extension View { func inner(_ r: CGFloat) -> some View { background(RoundedRectangle(cornerRadius: r, style: .continuous).fill(.white.opacity(0.06))).overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(.white.opacity(0.34), lineWidth: 1).allowsHitTesting(false)) } }
/// The glass behind a piece, for the phone and for pictures. On the Mac's screen GlassView draws it over the real desktop.
struct PieceBack: View {
    let r: CGFloat, kind: PieceBox.Kind
    var body: some View {
        Canvas { c, s in
            let pad: CGFloat = 30, b = PieceBox(id: "", rect: CGRect(x: pad, y: pad, width: s.width - 2 * pad, height: s.height - 2 * pad), r: r, kind: kind)
            if kind == .bare { c.drawLayer { l in l.addFilter(.blur(radius: Look.bareFeather)); l.opacity = Look.bareDim + 0.12; l.fill(Path(b.shape), with: .color(Look.veil)) } }
            else { c.drawLayer { l in l.addFilter(.shadow(color: .black.opacity(0.5), radius: 12, y: 4)); l.fill(Path(b.shape), with: .color(Look.veil.opacity(Look.cardDim + 0.04))) }; if Look.edge > 0 { c.stroke(Path(b.edge), with: .color(Look.rim.opacity(Look.edge)), lineWidth: 1) } }
        }.padding(-30).allowsHitTesting(false)
    }
}

/// The time with an ordinary space. The system writes a special narrow one that some fonts on a phone draw far too wide.
func clock(_ d: Date) -> String { d.formatted(.dateTime.hour().minute()).replacingOccurrences(of: "\u{202F}", with: " ") }
/// How wide the desktop pieces are: fixed on the Mac, the screen's width on a phone.
@MainActor enum Span {
    #if os(macOS)
    static let w: CGFloat = 392
    #else
    static var w: CGFloat { min(UIScreen.main.bounds.width, 440) - 18 }
    #endif
}
/// The few numbers the loose looks show at a glance. Only what's really recorded.
@MainActor struct Facts {
    let open: [TaskItem], due: [TaskItem], done: Int, hours: Set<Int>, week: [Workout], income: String?, next: Meeting?, cur: Meeting?, guy: Guy
    init(_ g: Guy) {
        guy = g; let t = g.today
        open = (try? g.store.openTasks()) ?? []; due = open.filter { $0.due.map { $0 <= t } ?? false }; done = ((try? g.store.doneTasks(on: t)) ?? []).count
        hours = Set(((try? g.store.hours(t)) ?? []).map(\.hour))
        let wd = (Calendar.current.component(.weekday, from: t.start()) - Calendar.current.firstWeekday + 7) % 7
        week = (try? g.store.workouts(from: t.adding(-wd).start(), to: t.adding(1).start())) ?? []
        income = g.report.flatMap { $0.month == t.month && !$0.totals.isEmpty ? $0.totals.map { Say.money($0.cents, $0.currency) }.joined(separator: " and ") : nil }
        next = Meeting.next(g.meetings, now: g.now); cur = Meeting.current(g.meetings, now: g.now)
    }
    var hot: TaskItem? { due.first { $0.streak >= 3 } }
    var minsToNext: Double? { next.map { $0.start.timeIntervalSince(guy.now) / 60 } }
    /// The one thing that matters most right now, if anything does.
    var urgent: WidgetMode? { if cur != nil || (minsToNext ?? 999) <= 60 { return .now }; if hot != nil { return .tasks }; if guy.openHour != nil { return .day }; return nil }
    /// Big and small words for each view.
    func say(_ m: WidgetMode) -> (String, String) {
        switch m {
        case .now:
            if let c = cur { return (c.title, "until \(Say.time(c.end))") }
            if let n = next, let k = minsToNext { return Day(n.start) == guy.today ? (k < 60 ? "\(max(1, Int(k.rounded(.up)))) min" : Say.time(n.start), n.title) : (Say.day(Day(n.start), today: guy.today).capitalized, n.title) }
            return (guy.connected ? "Clear" : "No calendar", guy.connected ? "nothing coming up" : "")
        case .tasks: return due.isEmpty ? (open.isEmpty ? "No tasks" : "None due", open.isEmpty ? "" : "\(open.count) waiting") : ("\(due.count) due", (hot ?? due[0]).title)
        case .day: return (hours.isEmpty ? "No hours yet" : "\(hours.count) hour\(hours.count == 1 ? "" : "s")", hours.isEmpty ? "" : "logged today")
        case .fitness: return week.isEmpty ? ("No workouts", "this week") : (Say.minutes(week.reduce(0) { $0 + $1.minutes }), "moving this week")
        case .income: return (income ?? "No number", income == nil ? "" : "this month")
        case .life:
            let g = guy.pacing, late = g.filter { $0.1.slipping }
            return g.isEmpty ? ("No goals", "") : late.isEmpty ? ("On track", "\(g.count) going") : ("\(late.count) slipping", late[0].0.title)
        }
    }
}
/// The full view for wherever you are, inside whatever piece holds it.
struct FullPane: View {
    @ObservedObject var guy: Guy
    var body: some View {
        Group { switch guy.mode { case .now: NowPane(guy: guy); case .tasks: TasksPane(guy: guy); case .day: DayPane(guy: guy); case .fitness: FitnessPane(guy: guy); case .income: IncomePane(guy: guy); case .life: LifePane(guy: guy) } }
            .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.2).delay(0.09)), removal: .opacity.animation(.easeOut(duration: 0.08))))
    }
}
struct Him: View {
    @ObservedObject var guy: Guy; let size: CGFloat
    var body: some View {
        Button { guy.summon() } label: { OrbView(mood: guy.out ? guy.mood : .idle, fps: guy.out ? 30 : 15).frame(width: size, height: size).contentShape(Circle()) }.buttonStyle(.plain).help("Talk to GUY").accessibilityLabel("Talk to GUY")
    }
}
struct Gear: View {
    @ObservedObject var guy: Guy
    var body: some View {
        HStack(spacing: 0) {
            if Device.mac { Button { guy.full = false } label: { Image(systemName: "arrow.down.right.and.arrow.up.left").font(.system(size: 12.5, weight: .medium)).foregroundStyle(Look.cyan).frame(width: 30, height: 30).contentShape(Rectangle()) }.buttonStyle(.plain).help("Back to the notch").accessibilityLabel("Collapse to the notch") }
            Button { guy.openSettings() } label: { Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .light)).foregroundStyle(Look.soft).frame(width: 30, height: 30).contentShape(Rectangle()) }.buttonStyle(.plain).help("Settings").accessibilityLabel("Settings")
        }
    }
}
@MainActor private func go(_ g: Guy, _ m: WidgetMode) { withAnimation(.easeInOut(duration: 0.26)) { g.mode = m } }

/// The desktop pieces, arranged each look's own way.
struct LooseWidget: View {
    @ObservedObject var guy: Guy
    var body: some View {
        let _ = guy.version
        let f = Facts(guy)
        Group { switch Look.theme { case .core: CoreWidget(guy: guy, f: f); case .street: StreetWidget(guy: guy, f: f); case .signal: SignalWidget(guy: guy, f: f); case .halo: HaloWidget(guy: guy, f: f); case .reactor: CoreWidget(guy: guy, f: f); case .cobalt: CobaltWidget(guy: guy, f: f); case .orbit: OrbitWidget(guy: guy, f: f); case .horizon: HorizonWidget(guy: guy, f: f); default: DepthWidget(guy: guy, f: f) } }
            .task(id: guy.version) { if guy.report == nil { guy.workOutIncome(guy.today.month) } }
    }
}
/// What needs saying above everything else: a fault, or the hour he'd like filled in.
struct Notes: View {
    @ObservedObject var guy: Guy; var r: CGFloat = 14
    var body: some View {
        if let p = guy.problem ?? (guy.connected ? guy.calendarProblem : nil) { Text(p).type(14, 550, Look.amber).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 16).padding(.vertical, 11).modifier(NoteBack(id: "problem", r: r)) }
        if guy.mode == .now, let h = guy.openHour { HourAsk(guy: guy, day: h.0, hour: h.1, guess: h.2).id(h.1).frame(width: Look.theme == .street ? Span.w - 68 : Look.theme.wide || Look.theme == .orbit ? Span.w - (Device.mac ? 60 : 32) : Look.theme == .cobalt ? Span.w - 56 : 300).padding(.horizontal, 16).padding(.vertical, 12).modifier(NoteBack(id: "hour", r: r)) }
    }
}

private struct NoteBack: ViewModifier { let id: String, r: CGFloat; func body(content: Content) -> some View { if Look.theme == .core || Look.theme == .signal || Look.theme.blue { content.piece(id, .card, r: r) } else { content.inner(r) } } }

// MARK: Core

/// The outline round a readout: a thin line, one corner cut, one stretch of the top drawn heavier, and two pins.
struct Plate: ViewModifier {
    var on = false, flip = false
    func body(content: Content) -> some View {
        content.background { Canvas { c, s in
            let k: CGFloat = 9, w = s.width, h = s.height; if flip { c.translateBy(x: w, y: 0); c.scaleBy(x: -1, y: 1) }
            let p = Path { p in p.addLines([.init(x: k, y: 0.5), .init(x: w - 0.5, y: 0.5), .init(x: w - 0.5, y: h - 0.5), .init(x: 0.5, y: h - 0.5), .init(x: 0.5, y: k)]); p.closeSubpath() }
            c.fill(p, with: .color((on ? Look.cyan : .white).opacity(on ? 0.15 : 0.045))); c.stroke(p, with: .color((on ? Look.cyan : Look.ink).opacity(on ? 0.95 : 0.36)), lineWidth: 1)
            c.fill(Path(CGRect(x: k, y: 0, width: min(30, w * 0.3), height: 2.4)), with: .color(on ? Look.cyan : Look.ink.opacity(0.85)))
            for q in [CGPoint(x: w - 0.5, y: h - 0.5), CGPoint(x: 0.5, y: h - 0.5)] { c.fill(Path(CGRect(x: q.x - 1.8, y: q.y - 1.8, width: 3.6, height: 3.6)), with: .color(on ? Look.cyan : Look.ink.opacity(0.8))) }
        }.allowsHitTesting(false) }
    }
}
/// A row of little blocks. Bright ones are there, dim ones aren't yet.
struct Blocks: View {
    let k: [Color?]; var h: CGFloat = 7
    var body: some View { HStack(spacing: 2) { ForEach(Array(k.enumerated()), id: \.offset) { Rectangle().fill($0.element ?? Look.ink.opacity(0.17)) } }.frame(height: h).accessibilityHidden(true) }
}
/// Core's own glass: every reading is a separate piece you can pick up and put anywhere in view.
private struct Hud: ViewModifier {
    @ObservedObject var guy: Guy; let id: String, r: CGFloat
    func body(content: Content) -> some View { content.piece(id, .card, r: r).offset(guy.spots[Look.spot(id)] ?? .zero) }
}
/// What each readout charts, from what's really recorded.
struct Graph: View {
    @ObservedObject var guy: Guy; let f: Facts, m: WidgetMode
    @ViewBuilder var body: some View {
        let h = Calendar.current.component(.hour, from: guy.now)
        switch m {
        case .now: EmptyView()
        case .tasks:   // one block for each task due today or finished today
            let l = Array(repeating: Look.cyan as Color?, count: f.done) + f.due.map { $0.streak >= 3 ? Look.ember : nil }; Blocks(k: l.isEmpty ? [nil] : Array(l.prefix(12)))
        case .day: Blocks(k: (6..<24).map { f.hours.contains($0) ? Look.cyan : $0 == h ? Look.ember : nil })   // 6am to midnight
        case .fitness:   // minutes for each day this week
            let days = weekDays, top = max(1, days.compactMap { $0 }.max() ?? 1)
            HStack(alignment: .bottom, spacing: 3) { ForEach(Array(days.enumerated()), id: \.offset) { Rectangle().fill(($0.element ?? 0) > 0 ? Look.cyan : Look.ink.opacity(0.17)).frame(height: ($0.element ?? 0) > 0 ? max(3, 14 * $0.element! / top) : 2) } }.frame(height: 14, alignment: .bottom).accessibilityHidden(true)
        case .life: Blocks(k: guy.pacing.isEmpty ? [nil] : guy.pacing.prefix(8).map { $0.1.slipping ? Look.ember : $0.1.have >= $0.1.target ? Look.cyan : nil })
        case .income: MonthLine(points: money, days: Calendar.current.range(of: .day, in: .month, for: guy.now)?.count ?? 30, at: Calendar.current.component(.day, from: guy.now)).frame(height: 14)
        }
    }
    private var weekDays: [Double?] {
        let wd = (Calendar.current.component(.weekday, from: guy.today.start()) - Calendar.current.firstWeekday + 7) % 7
        return (0..<7).map { i in i > wd ? nil : f.week.filter { Day($0.start) == guy.today.adding(i - wd) }.reduce(0) { $0 + $1.minutes } }
    }
    /// This month's income as it added up, day by day, in the currency listed first.
    private var money: [(Int, Double)] {
        guard let r = guy.report, r.month == guy.today.month, let c = r.totals.first?.currency else { return [] }
        let rows = r.lines.filter { $0.business.currency == c }.flatMap { (try? guy.store.income($0.business.id, month: r.month)) ?? [] }; var sum = 0.0
        return rows.map { (Calendar.current.component(.day, from: $0.day.start()), Double($0.cents)) }.sorted { $0.0 < $1.0 }.map { sum += $0.1; return ($0.0, sum) }
    }
}
/// The big dial with the time in it. Click it to talk.
struct Dial: View {
    @ObservedObject var guy: Guy; let f: Facts, d: CGFloat
    var body: some View {
        ZStack {
            OrbView(mood: guy.out ? guy.mood : .idle, fps: guy.out ? 30 : 15).frame(width: d, height: d).allowsHitTesting(false)
            CoreDial(guy: guy, f: f).frame(width: d, height: d)
            Button { guy.summon() } label: {
                let t = clock(guy.now).split(separator: " "), big = d > 150
                VStack(spacing: big ? -3 : 0) { Text(t.first ?? "").type(d > 270 ? 42 : d > 200 ? 35 : big ? 29 : 21, 300).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6); if big, t.count > 1 { Text(t[1]).type(13, 600, Look.soft) } }.padding(.top, big ? 4 : 0).frame(width: d * 0.40, height: d * 0.40).contentShape(Circle())
            }.buttonStyle(.plain).help("Talk to GUY").accessibilityLabel("Talk to GUY")
        }
    }
}
struct CoreWidget: View {
    @ObservedObject var guy: Guy; let f: Facts
    private var now: Bool { guy.mode == .now }
    private var pills: Bool { Look.theme == .reactor }
    private func hud<V: View>(_ id: String, _ r: CGFloat = 14, @ViewBuilder _ v: () -> V) -> some View { v().modifier(Hud(guy: guy, id: id, r: r)) }
    #if os(macOS)
    /// Seen through glasses: the middle of the view stays clear, and the readings sit round the edge of it.
    var body: some View {
        ZStack {
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 16) { ForEach(Array([WidgetMode.tasks, .day, .fitness, .income, .life].enumerated()), id: \.element) { i, m in if pills { pill(m).padding(.leading, [54, 20, 4, 20, 54][i]) } else { readout(m).frame(width: 158).padding(.leading, [30, 12, 6, 12, 30][i]) } } }.frame(width: pills ? 370 : 190, alignment: .leading)
                if !now { hud("pane", 18) { pane.frame(width: 364, alignment: .leading).padding(18) } }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 18) {
                hud("dial", 150) { Dial(guy: guy, f: f, d: 284).padding(8) }
                hud("date", 17) { date.padding(.leading, 16).padding(.trailing, 8).frame(height: 34) }
                if let t = f.hot ?? f.due.first { hud("task", pills ? 26 : 14) { TaskRow(guy: guy, t: t, full: false).fixedSize().padding(.horizontal, 16).padding(.vertical, 9) } }
                Notes(guy: guy, r: pills ? 26 : 14)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            hud("ahead", pills ? 32 : 14) { ahead.frame(width: f.cur ?? f.next == nil ? 210 : 440).padding(.horizontal, 18).padding(.vertical, 13) }.padding(.leading, now ? 0 : pills ? 420 : 300).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }.padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 22)
    }
    #else
    var body: some View {
        let w = Span.w, d: CGFloat = now ? w - 188 : 132, side = (w - d) / 2 - 12
        VStack(spacing: 12) {
            hud("date", 17) { date.padding(.leading, 16).padding(.trailing, 8).frame(height: 36) }
            HStack(spacing: 8) {
                VStack(spacing: now ? 22 : 10) { readout(.tasks); readout(.day) }.frame(width: side)
                hud("dial", d / 2) { Dial(guy: guy, f: f, d: d) }
                VStack(spacing: now ? 22 : 10) { readout(.fitness); readout(.income) }.frame(width: side)
            }
            readout(.life).frame(width: w)
            if now {
                hud("ahead") { ahead.frame(width: w - 32).padding(.horizontal, 16).padding(.vertical, 12) }
                Notes(guy: guy)
                if let t = f.hot ?? f.due.first { hud("task") { TaskRow(guy: guy, t: t, full: false).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 8) } }
            } else { hud("pane", 18) { pane.frame(width: w - 36, alignment: .leading).padding(18) } }
        }.frame(width: w, alignment: .top)
    }
    #endif
    private var date: some View { HStack(spacing: 6) { Text(guy.now, format: .dateTime.weekday(.wide).month(.wide).day()).type(15, 600, Look.soft); Gear(guy: guy) } }
    private var pane: some View { VStack(alignment: .leading, spacing: 8) { HStack { Text(guy.mode.title).type(20, 300); Spacer(); Button("Close") { go(guy, .now) }.buttonStyle(WordButton()).padding(.vertical, -5) }; FullPane(guy: guy) } }
    /// One fact in a pill, with its chart as a thin line inside it.
    private func pill(_ m: WidgetMode) -> some View {
        let on = guy.mode == m, s = f.say(m), hot = m == .tasks && f.hot != nil
        return Button { go(guy, on ? .now : m) } label: {
            HStack(spacing: 12) {
                Image(systemName: m.icon).font(.system(size: 16, weight: .medium)).foregroundStyle(on ? Look.veil : Look.cyan).frame(width: 40, height: 40).background(Circle().fill(on ? Look.cyan : Look.cyan.opacity(0.16)))
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) { Text(s.0).type(17, 600, hot ? Look.ember : Look.ink).monospacedDigit().fixedSize(); if !s.1.isEmpty { Text(s.1).type(14, 500, Look.soft).lineLimit(1) } }
                    Graph(guy: guy, f: f, m: m).frame(width: 150)
                }.frame(maxWidth: 262, alignment: .leading).fixedSize(horizontal: s.1.count < 24, vertical: false)
            }.padding(.leading, 9).padding(.trailing, 24).frame(height: 62).contentShape(Capsule())
        }.buttonStyle(PieceButton(r: 31)).modifier(Hud(guy: guy, id: m.rawValue, r: 31)).accessibilityLabel("\(m.title), \(s.0) \(s.1)").accessibilityAddTraits(on ? .isSelected : [])
    }
    private func readout(_ m: WidgetMode) -> some View {
        let on = guy.mode == m, s = f.say(m), chart = Device.mac || now
        return Button { go(guy, on ? .now : m) } label: {
            VStack(alignment: .leading, spacing: chart ? 4 : 2) {
                Text(m.title).type(13, 600, on ? Look.cyan : Look.soft)
                Text(s.0).font(.system(size: 17, weight: .medium).width(.condensed)).foregroundStyle(m == .tasks && f.hot != nil ? Look.ember : Look.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.55)
                if chart { Spacer(minLength: 0); Graph(guy: guy, f: f, m: m) }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Device.mac ? 13 : 10).padding(.vertical, chart ? 11 : 8).frame(height: chart ? 88 : 58).overlay(alignment: .top) { if on { Capsule().fill(Look.cyan).frame(width: 34, height: 2.5) } }.contentShape(Rectangle())
        }.buttonStyle(.plain).modifier(Hud(guy: guy, id: m.rawValue, r: 14)).accessibilityLabel("\(m.title), \(s.0) \(s.1)").accessibilityAddTraits(on ? .isSelected : [])
    }
    @ViewBuilder private var ahead: some View {
        if let m = f.cur ?? f.next {
            let left = f.cur != nil ? m.end.timeIntervalSince(guy.now) / max(1, m.end.timeIntervalSince(m.start)) : (f.minsToNext ?? 999) / 60, soon = f.cur != nil || left <= 1
            VStack(spacing: 9) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(m.title).type(20, 300).lineLimit(1); Spacer(minLength: 0)
                    Text(f.cur != nil ? "until \(Say.time(m.end))" : soon ? "in \(f.say(.now).0)" : Day(m.start) == guy.today ? "at \(Say.time(m.start))" : "\(Say.day(Day(m.start), today: guy.today)) at \(Say.time(m.start))").type(15, 600, Look.cyan).lineLimit(1).fixedSize()
                    if soon, let u = m.link { Link(destination: u) { Text("Join") }.buttonStyle(GlassButton(tint: Look.cyan)).padding(.vertical, -6) }
                }
                if soon { let n = max(1, Int((left * 24).rounded(.up))); Blocks(k: (0..<24).map { $0 < n ? (n <= 4 ? Look.ember : Look.cyan) : nil }, h: 5) }   // time left: an hour's worth before it starts, the meeting itself once it has
            }
        } else { HStack { if guy.connected { Text("Nothing coming up").type(18, 300) } else { Agenda(guy: guy, day: guy.today) }; Spacer(minLength: 0) } }
    }
}
/// A step up each day money came in. The faint line is the month still to go.
struct MonthLine: View {
    let points: [(Int, Double)], days: Int, at: Int
    var body: some View {
        Canvas { c, s in
            let x = { (d: Int) in s.width * CGFloat(d) / CGFloat(max(1, days)) }, top = points.last?.1 ?? 0
            c.stroke(Path { $0.move(to: .init(x: 0, y: s.height - 0.5)); $0.addLine(to: .init(x: s.width, y: s.height - 0.5)) }, with: .color(Look.ink.opacity(0.25)), lineWidth: 1)
            guard top > 0 else { return }
            var y = s.height - 1; let p = Path { p in p.move(to: .init(x: 0, y: y)); for q in points { p.addLine(to: .init(x: x(q.0), y: y)); y = s.height - 1 - (s.height - 3) * q.1 / top; p.addLine(to: .init(x: x(q.0), y: y)) }; p.addLine(to: .init(x: x(at), y: y)) }
            c.stroke(p, with: .color(Look.cyan), lineWidth: 1.5); c.fill(Path(CGRect(x: x(at) - 2, y: y - 2, width: 4, height: 4)), with: .color(Look.ink))
        }.accessibilityHidden(true)
    }
}
/// Your day around the dial, noon at the top. A lit block is an hour you've logged, an arc is a meeting, and the red needle is now.
struct CoreDial: View {
    @ObservedObject var guy: Guy; let f: Facts
    var body: some View {
        let cal = Calendar.current, hr = { (d: Date) in Double(cal.component(.hour, from: d)) + Double(cal.component(.minute, from: d)) / 60 }, ms = guy.meetings.filter { !$0.allDay && Day($0.start) == guy.today }
        Canvas { c, s in
            let R = s.width / 2, o = CGPoint(x: R, y: R), ang = { (h: Double) in Angle.radians((h - 12) / 24 * 2 * .pi - .pi / 2) }, at = { (h: Double, r: CGFloat) in CGPoint(x: o.x + r * cos(ang(h).radians), y: o.y + r * sin(ang(h).radians)) }
            func arc(_ a: Double, _ b: Double, _ r: CGFloat, _ w: CGFloat, _ k: Color) { c.stroke(Path { $0.addArc(center: o, radius: r, startAngle: ang(a), endAngle: ang(b), clockwise: false) }, with: .color(k), style: StrokeStyle(lineWidth: w)) }
            for h in f.hours { arc(Double(h) + 0.10, Double(h) + 0.90, R * 0.735, R * 0.07, Look.ink) }
            for m in ms { let a = hr(m.start), b = Day(m.end) == guy.today ? hr(m.end) : 24; arc(a, max(a + 0.3, b), R * 0.835, max(3, R * 0.045), m.end < guy.now ? Look.cyan.opacity(0.4) : Look.cyan) }
            let n = hr(guy.now); c.stroke(Path { $0.move(to: at(n, R * 0.60)); $0.addLine(to: at(n, R * 0.86)) }, with: .color(Look.ember), lineWidth: max(1.6, R * 0.018))
            c.fill(Path { p in p.move(to: at(n, R * 0.80)); p.addLine(to: at(n - 0.28, R * 0.92)); p.addLine(to: at(n + 0.28, R * 0.92)); p.closeSubpath() }, with: .color(Look.ember))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: Cobalt

/// One column of solid blue glass, every line the same width with its own chart at the end.
struct CobaltWidget: View {
    @ObservedObject var guy: Guy; let f: Facts
    private var w: CGFloat { Span.w - 24 }
    var body: some View {
        VStack(alignment: .trailing, spacing: 7) {
            HStack(spacing: 12) {
                Him(guy: guy, size: 48)
                VStack(alignment: .leading, spacing: -1) { Text(clock(guy.now)).type(29, 300).monospacedDigit(); Text(guy.now, format: .dateTime.weekday(.wide).month(.wide).day()).type(14.5, 500, Look.soft) }
                Spacer(minLength: 0); Gear(guy: guy)
            }.padding(.leading, 14).padding(.trailing, 14).frame(width: w, height: 78).piece("top", .card, r: 26)
            ForEach(WidgetMode.allCases, id: \.self) { m in
                if m == guy.mode, m != .now { VStack(alignment: .leading, spacing: 14) { HStack { Text(m.title).type(21, 300); Spacer(); Button("Close") { go(guy, .now) }.buttonStyle(WordButton()).padding(.vertical, -5) }; FullPane(guy: guy) }.frame(width: w - 44, alignment: .leading).padding(22).piece(m.rawValue, .card, r: 24) }
                else if guy.mode == .now || m == .now { line(m) }
            }
            if guy.mode != .now {   // the ones you're not looking at fold up
                HStack(spacing: 7) { ForEach(WidgetMode.allCases.filter { $0 != guy.mode && $0 != .now }, id: \.self) { m in
                    Button { go(guy, m) } label: { VStack(spacing: 2) { Image(systemName: m.icon).font(.system(size: 16, weight: .medium)).frame(height: 20); Text(m.title).type(12, 600) }.foregroundStyle(f.urgent == m ? Look.cyan : Look.ink).frame(width: (w - 21) / 4, height: 52).contentShape(Rectangle()) }.buttonStyle(PieceButton(r: 18)).piece("s-\(m.rawValue)", .card, r: 18).accessibilityLabel("\(m.title), \(f.say(m).0) \(f.say(m).1)") } }
            }
            Notes(guy: guy, r: 22)
        }.frame(width: Span.w - 8, alignment: .topTrailing)
    }
    private func line(_ m: WidgetMode) -> some View {
        let s = f.say(m), hot = m == .tasks && f.hot != nil, link = m == .now && (f.cur != nil || (f.minsToNext ?? 999) <= 60) ? (f.cur ?? f.next)?.link : nil
        return HStack(spacing: 0) {
            Button { go(guy, m) } label: {
                HStack(spacing: 12) {
                    Image(systemName: m == .now ? "location.north.fill" : m.icon).font(.system(size: 15, weight: .medium)).foregroundStyle(Look.cyan).frame(width: 22)
                    VStack(alignment: .leading, spacing: 0) { Text(s.0).type(17, 600, hot ? Look.ember : Look.ink).monospacedDigit().lineLimit(1); if !s.1.isEmpty { Text(s.1).type(14, 500, Look.soft).lineLimit(1) } }
                    Spacer(minLength: 8)
                    if m != .now { Graph(guy: guy, f: f, m: m).frame(width: 96) }
                }.padding(.leading, 18).padding(.trailing, link == nil ? 20 : 8).frame(height: 56).contentShape(Rectangle())
            }.buttonStyle(PieceButton(r: 20)).allowsHitTesting(m != .now || guy.mode != .now).accessibilityLabel("\(m.title), \(s.0) \(s.1)")
            if let u = link { Link(destination: u) { Text("Join").type(15, 600, Look.veil).padding(.horizontal, 17).frame(height: 36).background(Capsule().fill(Look.ink)) }.padding(.trailing, 11) }
        }.frame(width: w).piece(m.rawValue, .card, r: 20)
    }
}

// MARK: Orbit

/// The dial with six small discs circling it. The rim of each disc fills up with what's really done.
struct OrbitWidget: View {
    @ObservedObject var guy: Guy; let f: Facts
    var body: some View {
        let k = Span.w / 392, now = guy.mode == .now, all = WidgetMode.allCases
        VStack(spacing: 10) {
            if now {
                ZStack {
                    Dial(guy: guy, f: f, d: 182 * k).padding(3).piece("dial", .card, r: 100)
                    ForEach(Array(all.enumerated()), id: \.element) { i, m in let a = Double(i) * .pi / 3 - .pi / 2; disc(m, 96 * k).offset(x: 147 * k * cos(a), y: 147 * k * sin(a)) }
                }.frame(width: Span.w, height: Span.w)
            } else {
                HStack(spacing: 6) { Dial(guy: guy, f: f, d: 80).piece("dial", .card, r: 40); ForEach(all, id: \.self) { small($0) } }
            }
            HStack(spacing: 6) { Text(guy.now, format: .dateTime.weekday(.wide).month(.wide).day()).type(15, 600, Look.soft); Gear(guy: guy) }.padding(.leading, 18).padding(.trailing, 8).frame(height: 36).piece("date", .card, r: 18)
            if now {
                if let m = f.cur ?? f.next, f.cur != nil || (f.minsToNext ?? 999) <= 60 {
                    HStack(spacing: 10) { Text(m.title).type(17, 300).lineLimit(1); Text(f.cur != nil ? "until \(Say.time(m.end))" : "in \(f.say(.now).0)").type(15, 600, Look.cyan).fixedSize(); if let u = m.link { Link(destination: u) { Text("Join") }.buttonStyle(GlassButton(tint: Look.cyan)) } }.padding(.leading, 18).padding(.trailing, 9).frame(minHeight: 48).frame(maxWidth: Span.w - 12).fixedSize(horizontal: m.title.count < 22, vertical: true).piece("ahead", .card, r: 24)
                }
                if let t = f.hot ?? f.due.first { TaskRow(guy: guy, t: t, full: false).fixedSize().padding(.horizontal, 18).padding(.vertical, 9).piece("task", .card, r: 24) }
                Notes(guy: guy, r: 22)
            } else { VStack(alignment: .leading, spacing: 10) { Text(guy.mode.title).type(22, 300); FullPane(guy: guy) }.frame(width: Span.w - 52, alignment: .leading).padding(22).piece("pane", .card, r: 26) }
        }.frame(width: Span.w, alignment: .top)
    }
    /// How far round each rim goes. Nothing recorded means an empty rim.
    private func part(_ m: WidgetMode) -> Double {
        switch m {
        case .now: return f.cur != nil ? 1 : max(0, 1 - (f.minsToNext ?? 60) / 60)
        case .tasks: let n = f.done + f.due.count; return n == 0 ? 0 : Double(f.done) / Double(n)
        case .day: let h = Calendar.current.component(.hour, from: guy.now); return h <= 6 ? 0 : min(1, Double(f.hours.filter { $0 >= 6 && $0 < h }.count) / Double(h - 6))
        case .fitness: return min(1, Double(Set(f.week.map { Day($0.start) }).count) / 7)
        case .income: return 0   // no target to fill towards
        case .life: let g = guy.pacing; return g.isEmpty ? 0 : g.reduce(0) { $0 + min(1, $1.1.have / $1.1.target) } / Double(g.count)
        }
    }
    private func disc(_ m: WidgetMode, _ d: CGFloat) -> some View {
        let s = f.say(m), hot = m == .tasks && f.hot != nil, c = hot ? Look.ember : Look.cyan
        return Button { go(guy, m) } label: {
            VStack(spacing: 3) {
                Image(systemName: m.icon).font(.system(size: 18, weight: .regular)).foregroundStyle(c).frame(height: 22)
                Text(s.0).font(.system(size: 15.5, weight: .semibold).width(.condensed)).foregroundStyle(hot ? Look.ember : Look.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                Text(m == .now ? "Next" : m.title).type(12, 500, Look.soft)
            }.frame(width: d - 18).frame(width: d, height: d)
                .overlay { ZStack { Circle().stroke(Look.ink.opacity(0.18), lineWidth: 3); Circle().trim(from: 0, to: part(m)).stroke(c, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)) }.padding(5) }.contentShape(Circle())
        }.buttonStyle(PieceButton(r: d / 2)).piece("o-\(m.rawValue)", .card, r: d / 2).accessibilityLabel("\(m.title), \(s.0) \(s.1)")
    }
    private func small(_ m: WidgetMode) -> some View {
        let on = guy.mode == m
        return Button { go(guy, on ? .now : m) } label: { Image(systemName: m.icon).font(.system(size: 16, weight: .medium)).foregroundStyle(on ? Look.veil : m == f.urgent ? Look.cyan : Look.ink).frame(width: 45, height: 45).background { if on { Circle().fill(Look.cyan).padding(4) } }.contentShape(Circle()) }.buttonStyle(PieceButton(r: 23)).piece("s-\(m.rawValue)", .card, r: 23).help(m.title).accessibilityLabel(m.title).accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: Horizon

/// Everything along the bottom of the view, curving up a little at the ends. The rest of the screen stays yours.
struct HorizonWidget: View {
    @ObservedObject var guy: Guy; let f: Facts
    #if os(macOS)
    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 0)
            if guy.mode != .now { VStack(alignment: .leading, spacing: 8) { HStack { Text(guy.mode.title).type(20, 300); Spacer(); Button("Close") { go(guy, .now) }.buttonStyle(WordButton()).padding(.vertical, -5) }; FullPane(guy: guy) }.frame(width: 400, alignment: .leading).padding(20).modifier(Hud(guy: guy, id: "pane", r: 18)) }
            else {
                HStack(alignment: .bottom, spacing: 14) {
                    if let m = f.cur ?? f.next, let u = m.link, f.cur != nil || (f.minsToNext ?? 999) <= 60 { HStack(spacing: 14) { Text(m.title).type(18, 300).lineLimit(1); Link(destination: u) { Text("Join") }.buttonStyle(GlassButton(tint: Look.cyan)) }.frame(maxWidth: 330).fixedSize().padding(.leading, 18).padding(.trailing, 10).frame(height: 52).modifier(Hud(guy: guy, id: "ahead", r: 14)) }
                    if let t = f.hot ?? f.due.first { TaskRow(guy: guy, t: t, full: false).fixedSize().padding(.horizontal, 16).padding(.vertical, 8).modifier(Hud(guy: guy, id: "task", r: 14)) }
                    Notes(guy: guy)
                }
            }
            HStack(alignment: .bottom, spacing: 12) {
                tile(.now, 26); tile(.tasks, 10); tile(.day, 0)
                VStack(spacing: 8) { Dial(guy: guy, f: f, d: 168).padding(5).modifier(Hud(guy: guy, id: "dial", r: 100)); HStack(spacing: 4) { Text(guy.now, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day()).type(14.5, 600, Look.soft); Gear(guy: guy) }.padding(.leading, 16).padding(.trailing, 6).frame(height: 32).modifier(Hud(guy: guy, id: "date", r: 16)) }
                tile(.fitness, 0); tile(.income, 10); tile(.life, 26)
            }
        }.padding(.horizontal, 16).padding(.bottom, 18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
    private func tile(_ m: WidgetMode, _ up: CGFloat) -> some View {
        let on = m != .now && guy.mode == m, s = f.say(m), hot = m == .tasks && f.hot != nil
        return Button { go(guy, on ? .now : m) } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) { Image(systemName: m.icon).font(.system(size: 12, weight: .medium)); Text(m == .now ? (f.cur != nil ? "Now" : "Next") : m.title).type(13, 600, on ? Look.cyan : Look.soft) }.foregroundStyle(on ? Look.cyan : Look.soft)
                Text(s.0).font(.system(size: 19, weight: .medium).width(.condensed)).foregroundStyle(hot ? Look.ember : Look.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                if m == .now { let n = f.cur != nil ? 12 : max(0, Int(((60 - (f.minsToNext ?? 60)) / 5).rounded(.down))); Blocks(k: (0..<12).map { $0 < n ? Look.cyan : nil }) } else { Graph(guy: guy, f: f, m: m) }   // the last hour before it, in fives
            }.frame(width: 134, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 11).frame(height: 92).overlay(alignment: .top) { if on { Capsule().fill(Look.cyan).frame(width: 34, height: 2.5) } }.contentShape(Rectangle())
        }.buttonStyle(PieceButton()).modifier(Hud(guy: guy, id: m.rawValue, r: 14)).padding(.bottom, up).accessibilityLabel("\(m.title), \(s.0) \(s.1)").accessibilityAddTraits(on ? .isSelected : [])
    }
    #else
    var body: some View { CoreWidget(guy: guy, f: f) }   // a phone has no bottom edge to spare
    #endif
}

// MARK: Street

struct StreetWidget: View {
    @ObservedObject var guy: Guy; let f: Facts
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Him(guy: guy, size: 74)
                VStack(alignment: .leading, spacing: -4) { Text(clock(guy.now)).type(44, 200).monospacedDigit(); Text(guy.now, format: .dateTime.weekday(.wide).month(.wide).day()).type(15, 500, Look.soft) }
                Spacer(minLength: 0); Gear(guy: guy)
            }
            HStack(spacing: 0) { ForEach(WidgetMode.allCases, id: \.self) { way($0) } }
            if guy.mode == .now {
                ahead
                if let t = f.hot ?? f.due.first {
                    VStack(alignment: .leading, spacing: 6) { TaskRow(guy: guy, t: t, full: false); if f.due.count > 1 { Button("\(f.due.count - 1) more today") { go(guy, .tasks) }.buttonStyle(WordButton(color: Look.cyan)).padding(.leading, 25).padding(.vertical, -6) } }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 8).inner(12)
                }
                Notes(guy: guy, r: 12)
                DayMap(guy: guy, f: f).frame(width: Span.w - 20, height: 186).padding(.horizontal, -8).padding(.vertical, -4)
            } else { FullPane(guy: guy).frame(maxWidth: .infinity, alignment: .leading).padding(16).inner(12) }
        }.frame(width: Span.w - 36, alignment: .topLeading).padding(16).piece("all", .card, r: 24)
    }
    private func way(_ m: WidgetMode) -> some View {
        let on = guy.mode == m
        return Button { go(guy, m) } label: { VStack(spacing: 5) { Image(systemName: m.icon).font(.system(size: 22, weight: .light)).frame(height: 27); Text(m.title).type(12.5, on ? 600 : 500, on ? Look.cyan : Look.soft) }.foregroundStyle(on ? Look.cyan : Look.ink).frame(maxWidth: .infinity).padding(.vertical, 4).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    @ViewBuilder private var ahead: some View {
        HStack(spacing: 18) {
            if let m = f.cur ?? f.next {
                Chevrons(lit: f.cur != nil ? 4 : max(0, 4 - Int((f.minsToNext ?? 999) / 15)))
                VStack(alignment: .leading, spacing: 0) {
                    Text(m.title).type(21, 300).lineLimit(1)
                    Text(f.cur != nil ? "until \(Say.time(m.end))" : (f.minsToNext ?? 999) < 60 ? "\(f.say(.now).0) left" : Day(m.start) == guy.today ? "at \(Say.time(m.start))" : "\(Say.day(Day(m.start), today: guy.today)) at \(Say.time(m.start))").type(15, 500, Look.soft)
                }
                Spacer(minLength: 0)
                if let u = m.link { Link(destination: u) { Text("Join").type(15, 600, Look.cyan) } }
            } else if guy.connected { Text("Clear road. Nothing coming up.").type(21, 300); Spacer(minLength: 0) }
            else { Agenda(guy: guy, day: guy.today) }
        }
    }
}
/// Each chevron is a quarter of an hour. All four lit means go.
struct Chevrons: View {
    let lit: Int
    var body: some View {
        Canvas { c, s in
            for i in 0..<4 { let x = CGFloat(i) * 19 + 1, w: CGFloat = 9.5, h = s.height, k: CGFloat = 13; var p = Path(); p.addLines([.init(x: x, y: 0), .init(x: x + w, y: 0), .init(x: x + w + k, y: h / 2), .init(x: x + w, y: h), .init(x: x, y: h), .init(x: x + k, y: h / 2)]); p.closeSubpath()
                if i < lit { c.fill(p, with: .color(i % 2 == 0 ? Look.amber : Look.cyan)) } else { c.stroke(p, with: .color(.white.opacity(0.6)), lineWidth: 1) } }
        }.frame(width: 82, height: 34).accessibilityHidden(true)
    }
}
/// The day as a street map seen from above and behind. You're the arrow; every cross street is an hour ahead.
struct DayMap: View {
    @ObservedObject var guy: Guy; let f: Facts
    var body: some View {
        let cal = Calendar.current, now = Double(cal.component(.hour, from: guy.now)) + Double(cal.component(.minute, from: guy.now)) / 60
        let ahead = guy.meetings.filter { !$0.allDay && Day($0.start) == guy.today && $0.end > guy.now }.sorted { $0.start < $1.start }.prefix(3)
        Canvas { c, s in draw(&c, s, now, Array(ahead)) }
            .mask { Canvas { c, s in c.addFilter(.blur(radius: 16)); c.fill(Path(ellipseIn: CGRect(origin: .zero, size: s).insetBy(dx: 12, dy: 10)), with: .color(.black)); c.fill(Path(roundedRect: CGRect(origin: .zero, size: s).insetBy(dx: 34, dy: 22), cornerRadius: 40), with: .color(.black)) } }
            .accessibilityElement().accessibilityLabel("Your day as a map. \(ahead.map { "\($0.title) at \(Say.time($0.start))" }.joined(separator: ", "))")
    }
    private func draw(_ c: inout GraphicsContext, _ s: CGSize, _ now: Double, _ ahead: [Meeting]) {
        let a = -0.40, step = 0.86, eye = 3.6
        func depth(_ x: Double, _ h: Double) -> Double { x * sin(a) + h * step * cos(a) + eye }
        func at(_ x: Double, _ h: Double) -> CGPoint { let k = eye / max(0.7, depth(x, h)), X = x * cos(a) - h * step * sin(a); return CGPoint(x: s.width * 0.33 + CGFloat(X * k) * 88, y: s.height * -0.06 + s.height * 0.84 * CGFloat(k)) }
        func quad(_ x0: Double, _ x1: Double, _ h0: Double, _ h1: Double) -> Path { Path { p in p.addLines([at(x0, h0), at(x1, h0), at(x1, h1), at(x0, h1)]); p.closeSubpath() } }
        let road = Color.white, first = Int(now.rounded(.down)) - 2, last = min(24, first + 13)
        // blocks you've already filled in
        for h in f.hours { let r = Double(h) - now; if r > -3 { c.fill(quad(-0.92, -0.12, r + 0.07, r + 0.93), with: .color(Look.cyan.opacity(0.85))) } }
        // side streets that don't mean anything but make it a place, always the same ones
        for (x, h0, h1) in [(-3.0, -2.0, 9.0), (-2.0, -2.0, 4.0), (-1.0, -2.5, 11.0), (1.0, -2.5, 6.0), (2.0, -2.0, 10.0), (3.0, 1.0, 8.0), (4.0, -1.0, 9.0)] { let b = Double(first) + 2 - now; c.fill(quad(x - 0.035, x + 0.035, h0 + b, h1 + b), with: .color(road.opacity(0.34))) }
        for i in 0..<6 { let b = Double(first + 1 + i * 2) - now, x = Double([-2, 1, 3, -3, 2, -1][i]); c.fill(Path { p in p.addLines([at(x, b), at(x + 0.07, b), at(x + 1.05, b + 1.0), at(x + 0.98, b + 1.0)]); p.closeSubpath() }, with: .color(road.opacity(0.30))) }
        for h in first...last { let r = Double(h) - now, big = h % 2 == 0; c.fill(quad(-4.2, 4.6, r - 0.03, r + 0.03), with: .color(road.opacity(big ? 0.42 : 0.26))) }
        c.fill(quad(-0.09, 0.09, -2.6, Double(last) - now), with: .color(road.opacity(0.85)))   // the main road: today
        for h in (first + 2)...last where h % 2 == 0 && h < 24 && Double(h) - now > 0.35 { let p = at(-0.2, Double(h) - now), k = eye / depth(-0.2, Double(h) - now); if k > 0.40 { c.draw(Text(Say.hour(h)).font(Look.font(8.5 + 4 * k, 600)).foregroundStyle(.white.opacity(0.85)), at: CGPoint(x: p.x - 4, y: p.y - 6), anchor: .trailing) } }
        // the route: up the main road, then a turn at its hour
        let me = at(0, 0)
        for (i, m) in ahead.enumerated().reversed() {
            let cal = Calendar.current, r = max(0.12, Double(cal.component(.hour, from: m.start)) + Double(cal.component(.minute, from: m.start)) / 60 - now), x = i % 2 == 0 ? 1.05 : 1.45; guard r < 11 else { continue }
            let to = at(x, r)
            if i == 0 { var p = Path(); p.move(to: me); p.addLine(to: at(0, r)); p.addLine(to: to); c.stroke(p, with: .color(Color(0x0A1013)), style: StrokeStyle(lineWidth: 7, lineCap: .round, lineJoin: .round)); c.stroke(p, with: .color(Look.amber), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round, dash: [0.1, 7.5])) }
            let k: CGFloat = i == 0 ? 1 : 0.62; pin(&c, to, k, i == 0)
            c.draw(Text(m.title).font(Look.font(i == 0 ? 14 : 12, 600)).foregroundStyle(.white), at: CGPoint(x: to.x + 15 * k, y: to.y - 27 * k), anchor: .leading)
            c.draw(Text(Say.time(m.start)).font(Look.font(i == 0 ? 13 : 11.5, 500)).foregroundStyle(.white.opacity(0.88)), at: CGPoint(x: to.x + 15 * k, y: to.y - 27 * k + 15), anchor: .leading)
        }
        let o = CGRect(x: me.x - 21, y: me.y - 10.5, width: 42, height: 21); c.fill(Path(ellipseIn: o), with: .color(.white)); c.stroke(Path(ellipseIn: o.insetBy(dx: 2.5, dy: 1.8)), with: .color(Look.amber), lineWidth: 1.2)
        c.fill(Path { p in p.addLines([.init(x: me.x + 3, y: me.y - 7), .init(x: me.x + 11, y: me.y + 5), .init(x: me.x + 1, y: me.y + 1.5), .init(x: me.x - 11, y: me.y + 5)]); p.closeSubpath() }, with: .color(Color(0x0B9CC4)))
    }
    private func pin(_ c: inout GraphicsContext, _ p: CGPoint, _ k: CGFloat, _ main: Bool) {
        let r = 12 * k, o = CGPoint(x: p.x, y: p.y - 24 * k); let t = Path { q in q.addArc(center: o, radius: r, startAngle: .degrees(148), endAngle: .degrees(32), clockwise: false); q.addQuadCurve(to: p, control: .init(x: o.x + r * 0.55, y: o.y + r * 1.25)); q.addQuadCurve(to: .init(x: o.x + r * cos(148 * .pi / 180), y: o.y + r * sin(148 * .pi / 180)), control: .init(x: o.x - r * 0.55, y: o.y + r * 1.25)); q.closeSubpath() }
        c.fill(t, with: .color(main ? Look.cyan : .white)); c.stroke(t, with: .color(.white), lineWidth: 1.6); c.fill(Path(ellipseIn: CGRect(x: o.x - 4.5 * k, y: o.y - 4.5 * k, width: 9 * k, height: 9 * k)), with: .color(main ? .white : Color(0x0A1013)))
    }
}

// MARK: Signal

struct SignalWidget: View {
    @ObservedObject var guy: Guy; let f: Facts
    var body: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(spacing: 8) {
                Him(guy: guy, size: 40)
                Text(clock(guy.now)).type(22, 300).monospacedDigit()
                Text(guy.now, format: .dateTime.weekday(.abbreviated).month(.abbreviated).day()).type(15, 500, Look.soft)
                Gear(guy: guy).padding(.leading, 2)
            }.padding(.leading, 9).padding(.trailing, 11).frame(height: 54).piece("top", .card, r: 27)
            if guy.mode != .now {   // the others fold up into one row
                HStack(spacing: 5) { ForEach(WidgetMode.allCases.filter { $0 != guy.mode }, id: \.self) { m in
                    Button { go(guy, m) } label: { Image(systemName: m == .now ? "location.north.fill" : m.icon).font(.system(size: 16, weight: .medium)).foregroundStyle(Look.ink).frame(width: 58, height: 44).overlay(alignment: .topTrailing) { if f.urgent == m { dot(m).padding(9) } }.contentShape(Capsule()) }
                        .buttonStyle(.plain).piece("s-\(m.rawValue)", .card, r: 22).help(m.title).accessibilityLabel("\(m.title), \(f.say(m).0) \(f.say(m).1)") } }
            }
            ForEach(guy.mode == .now ? WidgetMode.allCases : [guy.mode], id: \.self) { m in
                if m == guy.mode, m != .now {
                    VStack(alignment: .leading, spacing: 14) { row(m, true); FullPane(guy: guy) }.frame(width: Span.w - 52, alignment: .leading).padding(.horizontal, 22).padding(.top, 15).padding(.bottom, 22).piece(m.rawValue, .card, r: 28)
                } else {
                    HStack(spacing: 0) {
                        Button { go(guy, guy.mode == m ? .now : m) } label: { row(m, false).padding(.leading, 18).padding(.trailing, link(m) == nil ? 19 : 12).frame(height: 48).contentShape(Capsule()) }.buttonStyle(.plain)
                        if let u = link(m) { Link(destination: u) { Text("Join").type(15, 600, Look.veil).padding(.horizontal, 15).frame(height: 34).background(Capsule().fill(Look.ink)) }.padding(.trailing, 7) }
                    }.piece(m.rawValue, .card, r: 24)
                }
            }
            Notes(guy: guy, r: 24)
        }.frame(width: Span.w - 8, alignment: .topTrailing)
    }
    private func dot(_ m: WidgetMode) -> some View { Circle().fill(m == .tasks && f.hot != nil ? Look.ember : Look.cyan).frame(width: 9, height: 9) }
    private func link(_ m: WidgetMode) -> URL? { m == .now && (f.cur != nil || (f.minsToNext ?? 999) <= 60) ? (f.cur ?? f.next)?.link : nil }
    private func row(_ m: WidgetMode, _ big: Bool) -> some View {
        let (a, b) = f.say(m)
        return HStack(spacing: 10) {
            Image(systemName: m == .now ? "location.north.fill" : m.icon).font(.system(size: m == .now ? 13 : 15, weight: .medium)).foregroundStyle(Look.soft).frame(width: 20)
            Text(a).type(big ? 21 : 18, 300).monospacedDigit().lineLimit(1).fixedSize(horizontal: m != .now || f.cur == nil, vertical: false)
            if !b.isEmpty, !big { Text(b).type(15, 500, Look.soft).lineLimit(1).frame(maxWidth: 170, alignment: .leading).fixedSize(horizontal: b.count < 22, vertical: false) }
            if f.urgent == m { dot(m).accessibilityLabel("Needs you") }
            if big { Spacer(); Button("Close") { go(guy, .now) }.buttonStyle(WordButton()) }
        }.accessibilityElement(children: big ? .contain : .combine)
    }
}

// MARK: Halo

struct HaloWidget: View {
    @ObservedObject var guy: Guy; let f: Facts
    var body: some View {
        let now = guy.mode == .now, d: CGFloat = now ? Span.w - 70 : 168
        VStack(spacing: now ? 2 : 10) {
            ZStack {
                OrbView(mood: guy.out ? guy.mood : .idle, fps: guy.out ? 30 : 15).frame(width: d, height: d).allowsHitTesting(false)
                DayDial(guy: guy, f: f, labels: now).frame(width: d, height: d)
                Button { guy.summon() } label: {
                    VStack(spacing: now ? 2 : 0) {
                        Text(clock(guy.now)).type(now ? 58 : 26, 200).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        if now {
                            Text(guy.now, format: .dateTime.weekday(.wide).month(.abbreviated).day()).type(15, 500, Look.soft)
                            if let m = f.cur ?? f.next { let s = f.say(.now); Text(f.cur != nil ? m.title : "\(m.title)").type(16, 600).lineLimit(1).padding(.top, 9); Text(f.cur != nil ? s.1 : (f.minsToNext ?? 999) < 60 ? "in \(s.0)" : Day(m.start) == guy.today ? "at \(s.0)" : "\(s.0) at \(Say.time(m.start))").type(14, 500, Look.cyan) }
                            else { Text(guy.connected ? "Nothing coming up" : "No calendar yet").type(14, 500, Look.soft).padding(.top, 9) }
                        }
                    }.frame(width: d * 0.56, height: d * 0.52).contentShape(Circle())
                }.buttonStyle(.plain).help("Talk to GUY").accessibilityLabel("Talk to GUY")
            }.padding(now ? -4 : -2)
            HStack(alignment: .top, spacing: 4) { ForEach(Array(WidgetMode.allCases.enumerated()), id: \.element) { i, m in gauge(m).padding(.top, now ? [0, 13, 20, 20, 13, 0][i] : 0) } }.padding(.top, now ? -24 : -6)
            if now {
                VStack(spacing: 10) { if let u = (f.cur ?? f.next)?.link, f.urgent == .now { Link(destination: u) { Text("Join the call").type(14.5, 600, Look.cyan).padding(.horizontal, 14).padding(.vertical, 5) } }; Notes(guy: guy, r: 24)
                    if let t = f.hot ?? f.due.first { TaskRow(guy: guy, t: t, full: false).fixedSize() } }.padding(.top, 4)
            } else { Hair().frame(width: Span.w - 48).padding(.top, 2); FullPane(guy: guy).frame(width: Span.w - 48, alignment: .leading) }
        }.frame(width: Span.w - 20, alignment: .top).padding(.horizontal, 10).padding(.top, 14).padding(.bottom, 20).overlay(alignment: .topTrailing) { Gear(guy: guy).padding(10) }.piece("all", .card, r: 44)
    }
    /// How full each ring is. An empty one means there's nothing recorded, not that it's zero out of something.
    private func part(_ m: WidgetMode) -> Double {
        switch m {
        case .now: return f.cur != nil ? 1 : max(0, 1 - (f.minsToNext ?? 60) / 60)
        case .tasks: let all = f.done + f.due.count; return all == 0 ? 0 : Double(f.done) / Double(all)
        case .day: let h = Calendar.current.component(.hour, from: guy.now); return h <= 6 ? 0 : min(1, Double(f.hours.filter { $0 >= 6 && $0 < h }.count) / Double(h - 6))
        case .fitness: return min(1, Double(Set(f.week.map { Day($0.start) }).count) / 7)
        case .income: return f.income == nil ? 0 : 1
        case .life: let g = guy.pacing; return g.isEmpty ? 0 : g.reduce(0) { $0 + min(1, $1.1.have / $1.1.target) } / Double(g.count)
        }
    }
    private func gauge(_ m: WidgetMode) -> some View {
        let on = guy.mode == m, s = f.say(m), hot = m == .tasks && f.hot != nil
        return Button { go(guy, m) } label: {
            VStack(spacing: 6) {
                ZStack { Circle().stroke(Look.ink.opacity(0.26), lineWidth: 2); Circle().trim(from: 0, to: part(m)).stroke(hot ? Look.ember : Look.cyan, style: StrokeStyle(lineWidth: 2.4, lineCap: .round)).rotationEffect(.degrees(-90)).shadow(color: Look.cyan.opacity(0.8), radius: 5); Image(systemName: m.icon).font(.system(size: 16, weight: .light)).foregroundStyle(on ? Look.cyan : Look.ink) }.frame(width: 44, height: 44)
                Text(m == .now ? "Now" : s.0).type(12.5, on ? 600 : 500, on ? Look.ink : Look.soft).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(width: (Span.w - 40) / 6).padding(.vertical, 5).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("\(m.title), \(s.0) \(s.1)").accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// The whole day around the ring: noon at the top, midnight at the bottom.
struct DayDial: View {
    @ObservedObject var guy: Guy; let f: Facts; var labels = true
    var body: some View {
        let cal = Calendar.current, hr = { (d: Date) in Double(cal.component(.hour, from: d)) + Double(cal.component(.minute, from: d)) / 60 }, ms = guy.meetings.filter { !$0.allDay && Day($0.start) == guy.today }
        Canvas { c, s in
            let R = s.width / 2, o = CGPoint(x: R, y: R), ang = { (h: Double) in Angle.radians((h - 12) / 24 * 2 * .pi - .pi / 2) }, at = { (h: Double, r: CGFloat) in CGPoint(x: o.x + r * cos(ang(h).radians), y: o.y + r * sin(ang(h).radians)) }
            func arc(_ a: Double, _ b: Double, _ r: CGFloat, _ w: CGFloat, _ k: Color) { c.stroke(Path { $0.addArc(center: o, radius: r, startAngle: ang(a), endAngle: ang(b), clockwise: false) }, with: .color(k), style: StrokeStyle(lineWidth: w, lineCap: .round)) }
            for i in 0..<48 { let h = Double(i) / 2, big = i % 12 == 0, r0 = R * 0.835, r1 = R * (big ? 0.885 : i % 2 == 0 ? 0.862 : 0.848); if !labels, i % 2 == 1 { continue }; c.stroke(Path { $0.move(to: at(h, r0)); $0.addLine(to: at(h, r1)) }, with: .color(Look.ink.opacity(big ? 0.9 : 0.42)), lineWidth: big ? 1.3 : 0.9) }
            for h in f.hours { arc(Double(h) + 0.12, Double(h) + 0.88, R * 0.655, labels ? 2.4 : 1.8, Look.ink.opacity(0.75)) }   // what you've logged
            for m in ms { let a = hr(m.start), b = Day(m.end) == guy.today ? hr(m.end) : 24; arc(a, max(a + 0.25, b), R * 0.915, labels ? 5 : 3.5, m.end < guy.now ? Look.cyan.opacity(0.4) : Look.cyan) }
            let p = at(hr(guy.now), R * 0.74), k: CGFloat = labels ? 6.5 : 4.5; c.drawLayer { l in l.addFilter(.shadow(color: Look.cyan, radius: 9)); l.addFilter(.shadow(color: .white.opacity(0.9), radius: 3)); l.fill(Path(ellipseIn: CGRect(x: p.x - k, y: p.y - k, width: 2 * k, height: 2 * k)), with: .color(.white)) }
            if labels { for (h, t) in [(12.0, "noon"), (24.0, "midnight")] { c.draw(Text(t).font(Look.font(12, 500)).foregroundStyle(Look.faint), at: at(h, R * 0.585)) } }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

// MARK: Depth

struct DepthWidget: View {
    @ObservedObject var guy: Guy; let f: Facts
    var body: some View {
        let behind = WidgetMode.allCases.filter { $0 != guy.mode }
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Him(guy: guy, size: 74)
                VStack(alignment: .leading, spacing: 0) { Text(clock(guy.now)).type(46, 200).monospacedDigit(); Text(guy.now, format: .dateTime.weekday(.wide).month(.wide).day()).type(14.5, 500, Look.soft) }
                Gear(guy: guy)
            }.padding(.leading, 10).padding(.trailing, 14).padding(.vertical, 4).piece("top", .card, r: 24).padding(.bottom, 6)
            ForEach(Array(behind.enumerated()), id: \.element) { i, m in   // furthest first
                let far = CGFloat(behind.count - i), s = f.say(m)
                Button { go(guy, m) } label: {
                    HStack(spacing: 8) { Text(m.title).type(16 - far * 0.7, 600); Spacer(); if m == .tasks, f.hot != nil { Circle().fill(Look.ember).frame(width: 7, height: 7) }; Text(m == .now && !s.1.isEmpty && f.cur == nil && guy.connected ? "\(s.1), \(s.0)" : s.0).type(16 - far * 0.7, 500, Look.soft).monospacedDigit().lineLimit(1) }
                        .opacity(1 - Double(far) * 0.055).padding(.horizontal, 20).frame(width: Span.w - 4 - far * 24, height: 43 - far * 2).contentShape(Rectangle())
                }.buttonStyle(.plain).piece(m.rawValue, .back, r: 22 - far * 1.5).accessibilityLabel("\(m.title), \(s.0) \(s.1)")
            }
            VStack(alignment: .leading, spacing: 14) { if guy.mode != .now { Text(guy.mode.title).type(24, 300) }; FullPane(guy: guy) }.frame(width: Span.w - 48, alignment: .leading).padding(24).piece(guy.mode.rawValue, .card, r: 24)
        }.frame(width: Span.w, alignment: .top)
    }
}
