import GuyCore
import SwiftUI

/// What's on the glass when he's out of the notch: him on the left, the words, and whatever the moment needs.
struct NotchView: View {
    @ObservedObject var guy: Guy; var height: (CGFloat) -> Void = { _ in }
    @State private var typed = ""; @State private var here = false
    @Environment(\.still) var still
    var line: String {
        if let p = guy.problem { return p }
        if !guy.reply.isEmpty { return guy.reply }
        switch guy.mood {
        case .listening: return guy.heard.isEmpty ? "Go on." : guy.heard
        case .thinking: return guy.heard
        default: return guy.heard.isEmpty ? "What do you need?" : guy.heard
        }
    }
    var status: String { switch guy.mood { case .idle: guy.typing ? "Type it" : guy.wakeOn ? "Say “\(guy.phrase)” to answer" : "Press \(guy.keyLabel) to answer"; case .listening: "Listening"; case .thinking: "Thinking"; case .speaking: "Speaking"; case .pushing: "Straight up" } }
    var tone: Color { switch guy.mood { case .thinking: Look.amber; case .pushing: Look.ember; default: Look.cyan } }
    var body: some View { if Look.theme.loose { loose } else { panel } }
    private var panel: some View {
        HStack(alignment: .top, spacing: 22) {
            OrbView(mood: guy.mood, level: { [guy] in guy.mood == .listening ? guy.ears.level : guy.voice.level })
                .frame(width: 168, height: 168).padding(.leading, -18).padding(.vertical, -14)
                .offset(y: here || still ? 0 : -26).opacity(here || still ? 1 : 0)   // he resolves out of the notch, no bounce
                .onTapGesture { guy.hotkeyPressed() }.accessibilityLabel("GUY, \(status)").accessibilityAddTraits(.isButton)
            VStack(alignment: .leading, spacing: 10) {
                HStack { Text(status).type(13, 600, tone); Spacer(); Worth(guy: guy).padding(.trailing, 10)
                    Button(guy.typing ? "Talk" : "Type") { guy.typing ? guy.listen() : guy.type() }.buttonStyle(WordButton()).padding(.vertical, -7)
                    Button("Done") { guy.dismiss() }.buttonStyle(WordButton()).padding(.vertical, -7).padding(.leading, 10) }
                Text(line).font(Look.font(line.count > 130 ? 18 : line.count > 70 ? 21 : 26, line.count > 70 ? 320 : 260))
                    .foregroundStyle(guy.reply.isEmpty && guy.mood != .idle && !guy.heard.isEmpty ? Look.soft : Look.ink).lineSpacing(2).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                if guy.typing { Field(hint: "Ask, tell or add something", text: $typed, submit: { let t = typed; typed = ""; guy.take(t) }, focusNow: true) }
                if guy.card != .none { Hair(color: tone).padding(.top, 2); card }
            }.opacity(here || still ? 1 : 0)
        }
        .padding(.leading, 58).padding(.trailing, 62).padding(.top, 54).padding(.bottom, 34).frame(width: 684, alignment: .topLeading)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height($0) }
        .onChange(of: guy.out, initial: true) { _, o in withAnimation(o ? .easeOut(duration: 0.38).delay(0.06) : .easeIn(duration: 0.14)) { here = o } }
    }
    // MARK: The loose looks: the same words and cards, as separate pieces hanging below the notch
    private var loose: some View {
        Group { switch Look.theme { case .core: core; case .street: street; case .signal: signal; case .halo: halo; case .reactor: core; case .cobalt: signal; case .orbit: orbit; case .horizon: horizon; default: depth } }
            .padding(.top, 50).frame(width: 720, alignment: .top).opacity(here || still ? 1 : 0)
            .onChange(of: guy.out, initial: true) { _, o in withAnimation(o ? .easeOut(duration: 0.30) : .easeIn(duration: 0.14)) { here = o } }
    }
    private func him(_ s: CGFloat) -> some View {
        OrbView(mood: guy.mood, level: { [guy] in guy.mood == .listening ? guy.ears.level : guy.voice.level }).frame(width: s, height: s).contentShape(Circle()).onTapGesture { guy.hotkeyPressed() }.accessibilityLabel("GUY, \(status)").accessibilityAddTraits(.isButton)
    }
    private var controls: some View {
        HStack(spacing: 14) { Worth(guy: guy); Button(guy.typing ? "Talk" : "Type") { guy.typing ? guy.listen() : guy.type() }.buttonStyle(WordButton()).padding(.vertical, -5); Button("Done") { guy.dismiss() }.buttonStyle(WordButton()).padding(.vertical, -5) }
    }
    private func words(_ big: CGFloat, _ align: TextAlignment = .leading) -> some View {
        Text(line).font(Look.font(line.count > 130 ? big * 0.68 : line.count > 70 ? big * 0.8 : big, 300)).foregroundStyle(guy.reply.isEmpty && guy.mood != .idle && !guy.heard.isEmpty ? Look.soft : Look.ink).multilineTextAlignment(align).lineSpacing(Look.theme == .street ? -6 : 3).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }
    private var field: some View { Field(hint: "Ask, tell or add something", text: $typed, submit: { let t = typed; typed = ""; guy.take(t) }, focusNow: true) }
    private var wide: Bool { if case .morning = guy.card { return true }; return false }

    private var core: some View {
        let f = Facts(guy)
        return VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 16) {
                him(172).padding(6).piece("him", .card, r: 92)
                VStack(alignment: .leading, spacing: 9) { HStack { Text(status).type(15, 600, tone); Spacer(); controls }; Hair(color: tone); words(28); if guy.typing { field } }.padding(.horizontal, 22).padding(.vertical, 18).frame(width: 470).piece("say", .card, r: 18).padding(.top, 14)
            }
            if guy.card != .none { card.padding(.horizontal, 20).padding(.vertical, 16).frame(width: wide ? 670 : 470, alignment: .leading).piece("card", .card, r: 18).padding(.leading, wide ? 0 : 200) }
            else { HStack(spacing: 14) { ForEach([WidgetMode.now, .tasks, .day, .fitness], id: \.self) { m in let s = f.say(m); VStack(alignment: .leading, spacing: 1) { Text(m == .now ? "Next" : m.title).type(12.5, 600, Look.soft); Text(s.0).type(15.5, 600, m == .tasks && f.hot != nil ? Look.ember : Look.ink).lineLimit(1) }.frame(width: 124, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 9).piece("f-\(m.rawValue)", .card, r: 14).accessibilityElement(children: .combine) } } }
        }
    }
    private var street: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 18) {
                him(124).padding(.top, -6)
                VStack(alignment: .leading, spacing: 8) { HStack { Text(status).type(14.5, 600, tone); Spacer(); controls }; words(30); if guy.typing { field } }.padding(.top, 10)
            }
            if guy.card != .none { card.padding(16).frame(maxWidth: .infinity, alignment: .leading).inner(12).padding(.leading, wide ? 0 : 142) }
        }.padding(18).frame(width: 640).piece("all", .card, r: 26)
    }
    private var signal: some View {
        VStack(spacing: 5) {
            HStack(spacing: 10) { him(46); Text(status).type(17, 300); controls.padding(.leading, 10) }.padding(.leading, 8).padding(.trailing, 20).frame(height: 56).piece("top", .card, r: 28)
            if !line.isEmpty || guy.typing { VStack(alignment: .leading, spacing: 12) { if !line.isEmpty { words(25) }; if guy.typing { field.frame(width: 440) } }.padding(.horizontal, 26).padding(.vertical, 18).frame(maxWidth: 580).fixedSize(horizontal: false, vertical: true).piece("say", .card, r: 28) }
            if guy.card != .none { card.padding(.horizontal, 24).padding(.vertical, 18).frame(width: wide ? 580 : 420, alignment: .leading).piece("card", .card, r: 28) }
        }
    }
    /// The dial by itself, and the words hanging under it.
    private var orbit: some View {
        VStack(spacing: 10) {
            him(150).padding(4).piece("him", .card, r: 80)
            HStack(spacing: 14) { Text(status).type(15, 600, tone); controls }.padding(.horizontal, 20).frame(height: 40).piece("top", .card, r: 20)
            if !line.isEmpty || guy.typing { VStack(spacing: 12) { if !line.isEmpty { words(27, .center) }; if guy.typing { field.frame(width: 420) } }.padding(.horizontal, 28).padding(.vertical, 18).frame(maxWidth: 560).fixedSize(horizontal: false, vertical: true).piece("say", .card, r: 28) }
            if guy.card != .none { card.padding(.horizontal, 24).padding(.vertical, 18).frame(width: wide ? 620 : 440, alignment: .leading).piece("card", .card, r: 28) }
        }
    }
    /// One long line of glass, the way a caption sits in a pair of glasses.
    private var horizon: some View {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 18) {
                him(96)
                VStack(alignment: .leading, spacing: 6) { HStack { Text(status).type(15, 600, tone); Spacer(); controls }; words(26); if guy.typing { field } }.padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.leading, 14).padding(.trailing, 26).padding(.vertical, 10).frame(width: 700).piece("say", .card, r: 20)
            if guy.card != .none { card.padding(.horizontal, 22).padding(.vertical, 16).frame(width: wide ? 700 : 480, alignment: .leading).piece("card", .card, r: 20) }
        }
    }
    private var halo: some View {
        VStack(spacing: 2) {
            ZStack { him(200); Text(status).type(14.5, 600, tone).multilineTextAlignment(.center).frame(width: 110) }.padding(.top, -10)
            VStack(spacing: 12) { words(29, .center); if guy.typing { field.frame(width: 420) }; controls }.fixedSize(horizontal: false, vertical: true)
            if guy.card != .none { Hair().padding(.vertical, 12); card.frame(width: wide ? 520 : 400, alignment: .leading) }
        }.padding(.horizontal, 34).padding(.bottom, 24).frame(width: 600).piece("all", .card, r: 44)
    }
    /// What you said is the pane behind. What he says is in front of it, and anything to act on is nearest.
    private var depth: some View {
        VStack(spacing: 0) {
            if !guy.reply.isEmpty, !guy.heard.isEmpty { Text(guy.heard).type(15, 500, Look.soft).lineLimit(1).padding(.horizontal, 22).frame(width: 580, height: 42, alignment: .leading).piece("heard", .back, r: 20) }
            HStack(alignment: .top, spacing: 18) {
                him(118)
                VStack(alignment: .leading, spacing: 8) { HStack { Text(status).type(14, 600, tone); Spacer(); controls }; words(28); if guy.typing { field } }.padding(.top, 8)
            }.padding(.leading, 18).padding(.trailing, 28).padding(.vertical, 18).frame(width: 640).piece("say", .card, r: 26)
            if guy.card != .none { card.padding(.horizontal, 28).padding(.vertical, 20).frame(width: 690, alignment: .leading).piece("card", .card, r: 28).padding(.top, 6) }
        }
    }
    @ViewBuilder var card: some View {
        let _ = guy.version
        switch guy.card {
        case .none: EmptyView()
        case .morning: HStack(alignment: .top, spacing: 26) { Agenda(guy: guy, day: guy.today, limit: 5); tasks(4) }
        case .tasks: tasks(6)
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
    func tasks(_ n: Int) -> some View {
        let l = (try? guy.store.openTasks()) ?? []
        return VStack(alignment: .leading, spacing: 1) {
            if l.isEmpty { Text("Nothing on your list.").type(14.5, 500, Look.soft) }
            ForEach(l.prefix(n)) { TaskRow(guy: guy, t: $0, full: false) }
            if l.count > n { Text("and \(l.count - n) more on the widget").type(13, 500, Look.faint) }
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
