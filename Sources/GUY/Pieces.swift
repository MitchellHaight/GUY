import Charts
import GuyCore
import SwiftUI

/// A hairline with a lit start, the instrument layer's divider.
struct Hair: View { var color = Look.cyan
    var body: some View { LinearGradient(colors: [color.opacity(0.8), Look.line, Look.line.opacity(0.3)], startPoint: .leading, endPoint: .trailing).frame(height: 0.8) } }
struct Empty: View {
    let title: String, hint: String
    var body: some View { VStack(alignment: .leading, spacing: 5) { Text(title).type(19, 300); Text(hint).type(14, 500, Look.soft).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6) }
}
struct Field: View {
    let hint: String; @Binding var text: String; var submit: () -> Void = {}; var focusNow = false
    @FocusState private var on: Bool
    var body: some View {
        VStack(spacing: 5) {
            TextField("", text: $text, prompt: Text(hint).foregroundStyle(Look.faint)).textFieldStyle(.plain).type(15).focused($on).onSubmit(submit).accessibilityLabel(hint)
            Rectangle().fill(on ? Look.cyan : Look.line).frame(height: 1)
        }.onAppear { if focusNow { on = true } }
    }
}

struct TaskRow: View {
    @ObservedObject var guy: Guy; let t: TaskItem; var full = true
    @State private var edit = false; @State private var name = ""; @State private var pick = false; @State private var date = Date()
    var due: String? {
        guard let d = t.due else { return full ? "no date" : nil }
        return d == guy.today ? (full ? "today" : nil) : Say.day(d, today: guy.today)
    }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button { withAnimation(.easeOut(duration: 0.2)) { try? guy.store.setDone(t.id, t.done == nil) } } label: {
                ZStack { Circle().strokeBorder(t.streak >= 3 ? Look.ember : Look.soft, lineWidth: 1.2); if t.done != nil { Circle().fill(Look.cyan).padding(3.5) } }.frame(width: 17, height: 17).padding(6).contentShape(Rectangle()).padding(-6)
            }.buttonStyle(.plain).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3.5 }.accessibilityLabel(t.done == nil ? "Finish \(t.title)" : "Reopen \(t.title)")
            VStack(alignment: .leading, spacing: 1) {
                if edit { Field(hint: "Task", text: $name, submit: { if !name.isEmpty { try? guy.store.rename(t.id, name) }; edit = false }, focusNow: true) }
                else { Text(t.title).type(15, 500, t.done == nil ? Look.ink : Look.faint).strikethrough(t.done != nil).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
                if t.done == nil, t.streak > 0 || due != nil || t.remind != nil {
                    HStack(spacing: 6) {
                        if t.streak > 0 { Text(t.streak == 1 ? "pushed once" : "pushed \(t.streak) days running").type(12.5, 600, t.streak >= 3 ? Look.ember : Look.amber) }
                        if let r = t.remind { Text("reminder at \(Say.time(r))").type(12.5, 500, Look.cyan) }
                        if let d = due { Text(d).type(12.5, 500, Look.faint) }
                    }
                }
            }
            Spacer(minLength: 0)
            if full, t.done == nil {
                Menu {
                    Button("Today") { try? guy.store.move(t.id, to: guy.today) }
                    Button("Tomorrow") { try? guy.store.move(t.id, to: guy.today.adding(1)) }
                    Button("Next week") { try? guy.store.move(t.id, to: guy.today.adding(7)) }
                    Button("Pick a day…") { date = (t.due ?? guy.today).start(); pick = true }
                    Button("No date") { try? guy.store.move(t.id, to: nil) }
                    Divider(); Button("Rename") { name = t.title; edit = true }; Button("Drop it", role: .destructive) { try? guy.store.drop(t.id) }
                } label: { Text("Move").type(13, 550, Look.faint) }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .popover(isPresented: $pick) { VStack { DatePicker("", selection: $date, in: guy.today.start()..., displayedComponents: .date).datePickerStyle(.graphical).labelsHidden(); Button("Set") { try? guy.store.move(t.id, to: Day(date)); pick = false } }.padding() }
            }
        }.padding(.vertical, 4)
    }
}

struct Agenda: View {
    @ObservedObject var guy: Guy; let day: Day; var limit = 6
    var body: some View {
        let l = guy.meetings.filter { $0.allDay ? ($0.start <= day.start() && $0.end > day.start()) : Day($0.start) == day }
        VStack(alignment: .leading, spacing: 7) {
            if !guy.connected { Text(guy.source == .none ? "No calendar yet." : guy.calendarProblem ?? "Reading your calendar.").type(14.5, 500, Look.soft).fixedSize(horizontal: false, vertical: true); if guy.source == .none || guy.calendarProblem != nil { Button("Connect it") { guy.openSettings() }.buttonStyle(WordButton(color: Look.cyan)) } }
            else if l.isEmpty { Text("Nothing booked \(Say.day(day, today: guy.today)).").type(14.5, 500, Look.soft) }
            ForEach(l.prefix(limit)) { m in
                let past = !m.allDay && m.end < guy.now, on = !m.allDay && m.start <= guy.now && m.end > guy.now
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(m.allDay ? "all day" : Say.time(m.start)).type(13.5, 600, on ? Look.amber : Look.cyan).monospacedDigit().frame(width: 58, alignment: .leading)
                    Text(m.title).type(15).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    if let u = m.link, !past { Link(destination: u) { Text("Join").type(13, 650, Look.cyan) } }
                }.opacity(past ? 0.55 : 1)
            }
            if l.count > limit { Text("and \(l.count - limit) more").type(13, 500, Look.faint) }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// "2 to 3pm looks like Xcode. Right?" The same question in the notch and on the widget.
struct HourAsk: View {
    @ObservedObject var guy: Guy; let day: Day, hour: Int; var guess: String?, spoken = false   // spoken: he has just asked it in words
    @State private var text = ""; @State private var write = false
    func save(_ t: String, _ o: String) { try? guy.store.logHour(day, hour, t, origin: o); if case .hour = guy.pending { guy.pending = .none }; if guy.out, !guy.speak || guy.mood == .idle { guy.dismiss() } }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let e = (try? guy.store.hours(day))?.first(where: { $0.hour == hour }) {
                Text("\(Say.span(hour)): \(e.text)").type(16, 400).fixedSize(horizontal: false, vertical: true)
            } else if let g = guess, !write {
                if !spoken { Text("\(Say.span(hour)) looks like \(g).").type(16, 400).fixedSize(horizontal: false, vertical: true) }
                HStack(spacing: 14) { Button("That's right") { save(g, "confirmed") }.buttonStyle(GlassButton(tint: Look.cyan)); Button("No, it was…") { write = true; if guy.out { guy.type() } }.buttonStyle(WordButton()) }
            } else {
                if !spoken || write { Text("What did you do from \(Say.span(hour))?").type(16, 400) }
                Field(hint: "A few words will do", text: $text, submit: { save(text, "told") }, focusNow: write)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Thin single-colour columns. The newest is bright; hovering shows any column's exact value.
struct Columns: View {
    struct Bar: Identifiable { let id: String, value: Double, words: String }
    let bars: [Bar]; var height: CGFloat = 92
    @State private var over: String?
    var body: some View {
        let sel = bars.first { $0.id == over } ?? bars.last
        VStack(alignment: .leading, spacing: 4) {
            if let s = sel { Text("\(s.id): \(s.words)").type(13, 550, Look.soft).contentTransition(.identity) }
            Chart(bars) { b in
                BarMark(x: .value("When", b.id), y: .value("Amount", b.value), width: .fixed(14)).cornerRadius(4).foregroundStyle(b.id == sel?.id ? Look.cyan : Look.cyan.opacity(0.42))
            }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 2)) { _ in AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6)).foregroundStyle(Look.line) } }
            .chartXAxis { AxisMarks { v in AxisValueLabel { if let s = v.as(String.self) { Text(s).type(11.5, 500, Look.faint) } } } }
            .chartXSelection(value: $over).chartOverlay { p in GeometryReader { g in Color.clear.contentShape(Rectangle()).onContinuousHover { if case .active(let q) = $0, let f = p.plotFrame { over = p.value(atX: q.x - g[f].minX) } else { over = nil } } } }
            .frame(height: height)
        }.accessibilityElement(children: .ignore).accessibilityLabel(bars.map { "\($0.id), \($0.words)" }.joined(separator: ". "))
    }
}
