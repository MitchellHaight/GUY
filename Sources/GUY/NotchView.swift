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
    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            OrbView(mood: guy.mood, level: { [guy] in guy.mood == .listening ? guy.ears.level : guy.voice.level })
                .frame(width: 168, height: 168).padding(.leading, -18).padding(.vertical, -14)
                .offset(y: here || still ? 0 : -150).scaleEffect(here || still ? 1 : 0.35)   // he drops out of the notch and settles
                .onTapGesture { guy.hotkeyPressed() }.accessibilityLabel("GUY, \(status)").accessibilityAddTraits(.isButton)
            VStack(alignment: .leading, spacing: 10) {
                HStack { Text(status).type(13, 600, tone); Spacer()
                    Button(guy.typing ? "Talk" : "Type") { guy.typing ? guy.listen() : guy.type() }.buttonStyle(WordButton()).padding(.vertical, -7)
                    Button("Done") { guy.dismiss() }.buttonStyle(WordButton()).padding(.vertical, -7).padding(.leading, 10) }
                Text(line).font(Look.font(line.count > 130 ? 18 : line.count > 70 ? 21 : 26, line.count > 70 ? 320 : 260))
                    .foregroundStyle(guy.reply.isEmpty && guy.mood != .idle && !guy.heard.isEmpty ? Look.soft : Look.ink).lineSpacing(Look.theme == .ink ? 5 : 1).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                if guy.typing { Field(hint: "Ask, tell or add something", text: $typed, submit: { let t = typed; typed = ""; guy.take(t) }, focusNow: true) }
                if guy.card != .none { Hair(color: tone).padding(.top, 2); card }
            }.opacity(here || still ? 1 : 0)
        }
        .padding(.leading, 58).padding(.trailing, 62).padding(.top, 54).padding(.bottom, 34).frame(width: 684, alignment: .topLeading)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height($0) }
        .onChange(of: guy.out, initial: true) { _, o in withAnimation(o ? .spring(response: 0.52, dampingFraction: 0.68).delay(0.08) : .easeIn(duration: 0.14)) { here = o } }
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

/// Each business's number and exactly how it was reached.
struct Working: View {
    @ObservedObject var guy: Guy; let report: IncomeReport
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            ForEach(report.lines, id: \.business.id) { l in
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) { Text(l.business.name).type(15); Text(l.working).type(12.5, 500, l.cents == nil ? Look.amber : Look.faint).fixedSize(horizontal: false, vertical: true) }
                    Spacer(); Text(l.cents.map { Say.money($0, l.business.currency) } ?? "no number").type(15, 600, l.cents == nil ? Look.amber : Look.ink).monospacedDigit()
                }
            }
        }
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
