#if os(macOS)
import AppKit
#endif
import GuyCore
import SwiftUI

#if os(macOS)
/// The glass that lives on the desktop. One panel that turns into whatever the moment needs.
struct WidgetView: View {
    @ObservedObject var guy: Guy; var height: (CGFloat) -> Void = { _ in }
    static let width: CGFloat = 392
    var body: some View { if Look.theme.loose { LooseWidget(guy: guy) } else { panel } }
    @ViewBuilder private var panel: some View {
        let _ = guy.version
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Button { guy.summon() } label: { OrbView(mood: guy.out ? guy.mood : .idle, fps: guy.out ? 30 : 15).frame(width: 74, height: 74).contentShape(Circle()) }.buttonStyle(.plain).padding(-8).help("Talk to GUY (\(guy.keyLabel))").accessibilityLabel("Talk to GUY")
                VStack(alignment: .leading, spacing: 0) { Text(guy.now, format: .dateTime.hour().minute()).type(27, 220).monospacedDigit(); Text(guy.now, format: .dateTime.weekday(.wide).month(.wide).day()).type(13.5, 500, Look.soft) }
                Spacer()
                Button { guy.openSettings() } label: { Image(systemName: "slider.horizontal.3").font(.system(size: 14, weight: .light)).foregroundStyle(Look.soft).frame(width: 32, height: 32).contentShape(Rectangle()) }.buttonStyle(.plain).help("Settings").accessibilityLabel("Settings")
            }
            Tabs(mode: $guy.mode)
            FullPane(guy: guy)
        }
        .padding(.horizontal, 34).padding(.top, 28).padding(.bottom, 36).frame(width: Self.width, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height($0) }
    }
}

#endif

struct NowPane: View {
    @ObservedObject var guy: Guy
    var body: some View {
        let open = (try? guy.store.openTasks()) ?? [], due = open.filter { $0.due.map { $0 <= guy.today } ?? false }, next = Meeting.next(guy.meetings, now: guy.now), cur = Meeting.current(guy.meetings, now: guy.now)
        VStack(alignment: .leading, spacing: 14) {
            if let p = guy.problem { Text(p).type(14, 550, Look.amber).fixedSize(horizontal: false, vertical: true) }
            if let c = cur { big(c.title, "until \(Say.time(c.end))", c.link, Look.amber) }
            else if let n = next { big(n.title, (Day(n.start) == guy.today ? "" : Say.day(Day(n.start), today: guy.today) + " at ") + Say.time(n.start) + (Day(n.start) == guy.today ? ", \(Say.gap(n.start.timeIntervalSince(guy.now)))" : ""), n.link, Look.cyan) }
            else if guy.connected { Text("Nothing coming up.").type(21, 270) }
            else { Agenda(guy: guy, day: guy.today) }
            if let p = guy.calendarProblem, guy.connected { Text(p).type(13, 500, Look.amber).fixedSize(horizontal: false, vertical: true) }
            if let h = guy.openHour { Hair(color: Look.amber); HourAsk(guy: guy, day: h.0, hour: h.1, guess: h.2).id(h.1) }
            if let l = guy.bodyLine { Text(l).type(14, 500, Look.soft).fixedSize(horizontal: false, vertical: true) }
            ForEach(guy.billsDue.prefix(2)) { b in BillRow(guy: guy, b: b) }
            Hair()
            if due.isEmpty { Text(open.isEmpty ? "Your list is empty. Add something under Tasks, or tell me." : "Nothing due today. \(open.count) waiting under Tasks.").type(14.5, 500, Look.soft).fixedSize(horizontal: false, vertical: true) }
            VStack(alignment: .leading, spacing: 0) { ForEach(due.prefix(4)) { TaskRow(guy: guy, t: $0, full: false) }; if due.count > 4 { Text("and \(due.count - 4) more today").type(13, 500, Look.faint).padding(.top, 4) } }
        }
    }
    func big(_ t: String, _ s: String, _ u: URL?, _ c: Color) -> some View {
        HStack(alignment: .firstTextBaseline) { VStack(alignment: .leading, spacing: 2) { Text(t).type(21, 270).lineLimit(2); Text(s).type(14, 600, c) }; Spacer(); if let u { Link(destination: u) { Text("Join").type(14, 650, Look.cyan) } } }
    }
}

struct TasksPane: View {
    @ObservedObject var guy: Guy; @State private var new = ""; @State private var today = true
    func add() { if case .addTask(let t, let d, let r)? = Quick.parse("add task " + new, open: []) { try? guy.store.addTask(t, due: d ?? (today ? guy.today : nil), remind: r) } else { try? guy.store.addTask(new, due: today ? guy.today : nil) }; new = "" }
    var body: some View {
        let open = (try? guy.store.openTasks()) ?? [], done = (try? guy.store.doneTasks(on: guy.today)) ?? []
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) { Field(hint: "Add a task", text: $new, submit: add); Button(today ? "Today" : "No date") { today.toggle() }.buttonStyle(WordButton(color: today ? Look.cyan : Look.faint)).help("When new tasks are for") }
            if open.isEmpty { Empty(title: "Nothing here yet.", hint: "Type one above, tell me, \(Device.mac ? "or bring your list over from Notes. I only read Notes, I never change it." : "or bring your list over from Notes on the Mac.")") }
            Tall(max: 330) { VStack(alignment: .leading, spacing: 0) { ForEach(open) { TaskRow(guy: guy, t: $0) }
                if !done.isEmpty { Text("Done today").type(13, 600, Look.faint).padding(.top, 10); ForEach(done) { TaskRow(guy: guy, t: $0) } } } }
            #if os(macOS)
            Button("Import from Notes") { NotesWindow.show(guy) }.buttonStyle(open.isEmpty ? AnyStyle(GlassButton()) : AnyStyle(WordButton()))
            #endif
        }
    }
}
struct AnyStyle: ButtonStyle { let f: (Configuration) -> AnyView; init<S: ButtonStyle>(_ s: S) { f = { AnyView(s.makeBody(configuration: $0)) } }; func makeBody(configuration c: Configuration) -> some View { f(c) } }
/// As tall as its contents, up to a limit, then it scrolls.
struct Tall<C: View>: View {
    let max: CGFloat; var to: Int? = nil; @ViewBuilder let content: C; @State private var h: CGFloat = 0
    @Environment(\.still) var still
    var body: some View {
        if still || !Device.mac { content } else { ScrollViewReader { p in ScrollView { content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h = $0 } }.scrollIndicators(h > max ? .automatic : .never).frame(height: min(Look.theme.loose ? max * 0.8 : max, h)).onChange(of: h > 0, initial: true) { _, up in if up, let to { p.scrollTo(to, anchor: .center) } } } }
    }
}

struct DayPane: View {
    @ObservedObject var guy: Guy; @State private var edit: Int?; @State private var text = ""
    var body: some View {
        let d = guy.viewDay, log = Dictionary(uniqueKeysWithValues: ((try? guy.store.hours(d)) ?? []).map { ($0.hour, $0) })
        let ms = guy.meetings.filter { !$0.allDay && Day($0.start) == d }, nowH = d == guy.today ? Calendar.current.component(.hour, from: guy.now) : (d < guy.today ? 24 : -1)
        let plan = (try? guy.store.plan(d)) ?? [], drafts = d > guy.today ? [] : (6..<max(6, min(23, nowH))).compactMap { h in log[h] == nil ? guy.guess(d, h).map { (h, $0) } : nil }
        let hs = ([6, 22] + log.keys + ms.map { Calendar.current.component(.hour, from: $0.start) }), range = hs.min()!...hs.max()!
        VStack(alignment: .leading, spacing: 10) {
            HStack { Button("Earlier") { step(-1) }.buttonStyle(WordButton()); Spacer(); Text(Say.day(d, today: guy.today).capitalized).type(18, 330); Spacer(); Button("Later") { step(1) }.buttonStyle(WordButton()) }
            Text(log.isEmpty ? (d > guy.today ? "What's booked." : "Nothing logged. \(Device.tap) an hour to write what you did.") : "\(log.count) hour\(log.count == 1 ? "" : "s") logged. \(Device.tap) one to change it.").type(13.5, 500, Look.soft)
            HStack(spacing: 14) {
                if d == guy.today { Button(plan.isEmpty ? "Plan my day" : "Plan it again") { guy.planDay() }.buttonStyle(WordButton(color: Look.cyan)) }
                if drafts.count > 1 { Button("Keep all \(drafts.count) guesses") { guy.store.nextGroup(); for (h, g) in drafts { try? guy.store.logHour(d, h, g, origin: "confirmed") } }.buttonStyle(WordButton(color: Look.cyan)) }
            }.padding(.vertical, -4)
            Tall(max: 380, to: d == guy.today ? nowH : nil) { VStack(spacing: 0) { ForEach(Array(range), id: \.self) { h in row(d, h, log[h], ms.filter { $0.overlap(d.at(h), d.at(h).addingTimeInterval(3600)) > 0 }, plan.filter { Day($0.start) == d && Calendar.current.component(.hour, from: $0.start) == h }, nowH).id(h) } } }
        }.onChange(of: d) { edit = nil }
    }
    func step(_ n: Int) { guy.viewDay = guy.viewDay.adding(n) }
    func row(_ d: Day, _ h: Int, _ e: HourEntry?, _ ms: [Meeting], _ ps: [Block], _ nowH: Int) -> some View {
        let past = h < nowH, g = past && e == nil && edit != h ? guy.guess(d, h) : nil
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(Say.hour(h)).type(12.5, h == nowH ? 700 : 500, h == nowH ? Look.amber : Look.faint).monospacedDigit().frame(width: 38, alignment: .trailing)
            Rectangle().fill(h == nowH ? Look.amber : e != nil ? Look.cyan : Look.line).frame(width: e != nil || h == nowH ? 1.6 : 0.8).padding(.vertical, -4)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(ms) { m in Text(m.title + ", " + Say.time(m.start)).type(14, 600, Look.cyan).lineLimit(1) }
                ForEach(ps) { p in Text("Plan: \(p.title), \(Say.time(p.start))").type(13.5, 500, Look.soft).lineLimit(1) }
                if edit == h { Field(hint: "What did you do?", text: $text, submit: { try? guy.store.logHour(d, h, text, origin: "told"); edit = nil }, focusNow: true) }
                else if let e { Text(e.text).type(14.5).fixedSize(horizontal: false, vertical: true) }
                else if let g { HStack { Text("\(g)?").type(14, 500, Look.faint).lineLimit(1); Spacer(); Button("Yes") { try? guy.store.logHour(d, h, g, origin: "confirmed") }.buttonStyle(WordButton(color: Look.cyan)).padding(.vertical, -7) } }
            }.frame(maxWidth: .infinity, minHeight: 18, alignment: .leading)
        }.padding(.vertical, 4).contentShape(Rectangle()).onTapGesture { if h <= nowH, edit != h { text = e?.text ?? guy.guess(d, h) ?? ""; edit = h } }
            .accessibilityElement(children: .combine).accessibilityAddTraits(h <= nowH ? .isButton : [])
    }
}

struct FitnessPane: View {
    @ObservedObject var guy: Guy; @State private var adding = false
    var body: some View {
        let t = guy.today, wd = (Calendar.current.component(.weekday, from: t.start()) - Calendar.current.firstWeekday + 7) % 7, week = t.adding(-wd)
        let all = (try? guy.store.workouts(from: week.adding(-49).start(), to: t.adding(1).start())) ?? [], mine = all.filter { $0.start >= week.start() }, dist = mine.compactMap(\.meters).reduce(0, +)
        VStack(alignment: .leading, spacing: 12) {
            if adding { WorkoutForm(guy: guy) { adding = false } }
            else {
                if all.isEmpty { Empty(title: "No workouts yet.", hint: "Log one here, or tell me: \u{201C}I ran 5k in 26 minutes.\u{201D}") }
                else {
                    HStack(alignment: .firstTextBaseline, spacing: 16) { stat("\(mine.count)", mine.count == 1 ? "workout" : "workouts"); stat(Say.minutes(mine.reduce(0) { $0 + $1.minutes }), "moving"); if dist > 0 { stat(Say.distance(dist, metric: guy.metric), "covered") }; Spacer(); Text("this week").type(13, 500, Look.faint) }
                    Columns(bars: (0..<8).reversed().map { i in let a = week.adding(-7 * i), m = all.filter { $0.start >= a.start() && $0.start < a.adding(7).start() }.reduce(0) { $0 + $1.minutes }; return .init(id: i == 0 ? "Now" : "\(a.m)/\(a.d)", value: m, words: m == 0 ? "nothing" : Say.minutes(m)) })
                    Hair()
                    Tall(max: 210) { VStack(alignment: .leading, spacing: 9) { ForEach(all) { row($0) } } }
                }
                Button("Log a workout") { adding = true }.buttonStyle(GlassButton())
            }
        }
    }
    func stat(_ v: String, _ l: String) -> some View { VStack(alignment: .leading, spacing: 0) { Text(v).type(24, 260).lineLimit(1).fixedSize(); Text(l).type(12.5, 500, Look.faint).lineLimit(1).fixedSize() } }
    func row(_ w: Workout) -> some View {
        let more = [Say.minutes(w.minutes), w.meters.map { Say.distance($0, metric: guy.metric) }, w.isRun ? w.meters.flatMap { Say.pace(minutes: w.minutes, meters: $0, metric: guy.metric) } : nil, w.sets.isEmpty ? nil : "\(w.sets.count) sets, \(Int((w.volumeKg * (guy.metric ? 1 : 2.20462)).rounded())) \(guy.metric ? "kg" : "lb") lifted", w.effort.map { "effort \($0) of 10" }].compactMap { $0 }.joined(separator: ", ")
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 1) { Text("\(w.kind), \(Say.day(Day(w.start), today: guy.today)) at \(Say.time(w.start))").type(15); Text(more).type(13, 500, Look.soft).fixedSize(horizontal: false, vertical: true); if !w.feel.isEmpty { Text(w.feel).type(13, 500, Look.faint).fixedSize(horizontal: false, vertical: true) } }
            Spacer(); Menu { Button("Delete", role: .destructive) { try? guy.store.deleteWorkout(w.id) } } label: { Text("Edit").type(13, 600, Look.faint).contentShape(Rectangle()) }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        }
    }
}
struct WorkoutForm: View {
    @ObservedObject var guy: Guy; let done: () -> Void
    @State private var kind = "Run"; @State private var start = Date(); @State private var mins = ""; @State private var dist = ""; @State private var effort = 0.0; @State private var feel = ""; @State private var bad: String?
    @State private var sets: [Workout.Set] = []; @State private var ex = ""; @State private var reps = ""; @State private var kg = ""
    /// "26", "26:30" or "1:02:10"
    var minutes: Double? { let p = mins.split(separator: ":").map { Double($0) }; guard !p.contains(nil), let a = p.first as? Double else { return nil }; let v = p.compactMap { $0 }; return v.count == 1 ? a : v.count == 2 ? a + v[1] / 60 : v.count == 3 ? a * 60 + v[1] + v[2] / 60 : nil }
    func addSet() { guard !ex.isEmpty, let r = Int(reps), r > 0 else { bad = "A set needs an exercise and reps."; return }; let w = kg.isEmpty ? 0 : Double(kg); guard let w else { bad = "That weight isn't a number."; return }; bad = nil; sets.append(.init(exercise: ex, reps: r, kg: guy.metric ? w : w / 2.20462)); reps = "" }
    func save() {
        guard let m = minutes, m > 0, m < 1440 else { bad = "How long was it? 26 or 26:30 both work."; return }
        let d = dist.isEmpty ? nil : Double(dist.replacingOccurrences(of: ",", with: ".")); if !dist.isEmpty, d == nil { bad = "That distance isn't a number."; return }
        if !ex.isEmpty, !reps.isEmpty { addSet(); if bad != nil { return } }
        do { try guy.store.add(Workout(start: start, kind: kind, minutes: m, meters: d.map { $0 * (guy.metric ? 1000 : 1609.344) }, effort: effort > 0 ? Int(effort) : nil, feel: feel, sets: sets)); done() } catch { bad = error.localizedDescription }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(spacing: 14) { ForEach(["Run", "Lift", "Ride", "Swim", "Walk", "Other"], id: \.self) { k in Button(k) { kind = k }.buttonStyle(WordButton(color: kind == k ? Look.cyan : Look.faint)).padding(.vertical, -4) } }
            DatePicker("Started", selection: $start, in: ...Date()).type(14, 500, Look.soft).datePickerStyle(.compact)
            HStack(spacing: 16) { Field(hint: "Time, like 26:30", text: $mins); if kind != "Lift" { Field(hint: guy.metric ? "Distance in km" : "Distance in miles", text: $dist) } }
            if let m = minutes, let d = Double(dist), let p = Say.pace(minutes: m, meters: d * (guy.metric ? 1000 : 1609.344), metric: guy.metric), kind == "Run" { Text(p).type(14, 600, Look.cyan) }
            if kind == "Lift" || kind == "Other" {
                ForEach(Array(sets.enumerated()), id: \.offset) { i, s in HStack { Text("\(s.exercise): \(s.reps) at \(Int((s.kg * (guy.metric ? 1 : 2.20462)).rounded())) \(guy.metric ? "kg" : "lb")").type(14); Spacer(); Button("Remove") { sets.remove(at: i) }.buttonStyle(WordButton(color: Look.faint)).padding(.vertical, -7) } }
                HStack(spacing: 10) { Field(hint: "Exercise", text: $ex, submit: addSet); Field(hint: "Reps", text: $reps, submit: addSet).frame(width: 46); Field(hint: guy.metric ? "kg" : "lb", text: $kg, submit: addSet).frame(width: 46); Button("Add") { addSet() }.buttonStyle(WordButton(color: Look.cyan)) }
            }
            HStack { Text(effort == 0 ? "Effort" : "Effort \(Int(effort)) of 10").type(14, 500, Look.soft).frame(width: 104, alignment: .leading); Slider(value: $effort, in: 0...10, step: 1).tint(Look.amber).accessibilityLabel("Effort") }
            Field(hint: "How did it go?", text: $feel, submit: save)
            if let b = bad { Text(b).type(13.5, 550, Look.amber) }
            HStack(spacing: 14) { Button("Save it") { save() }.buttonStyle(GlassButton(tint: Look.cyan)); Button("Cancel") { done() }.buttonStyle(WordButton()) }
        }
    }
}

struct IncomePane: View {
    @ObservedObject var guy: Guy; @State private var adding = false; @State private var logging = false; @State private var month = Day(Date()).month; @State private var past: [Columns.Bar] = []
    func shift(_ n: Int) { let d = Day(month + "-01")!; month = n < 0 ? d.adding(-1).month : d.adding(32).month; guy.workOutIncome(month) }
    var body: some View {
        let biz = (try? guy.store.businesses()) ?? [], agreed = (try? guy.store.confirmed(month)) ?? []
        VStack(alignment: .leading, spacing: 12) {
            if adding { BusinessForm(guy: guy) { adding = false; guy.workOutIncome(month) } }
            else if logging { IncomeForm(guy: guy, options: biz.filter { $0.source == "typed" }) { logging = false; guy.workOutIncome(month) } }
            else if biz.isEmpty { Empty(title: "No businesses yet.", hint: "Add one with a name, where its number lives, and the one number you watch. Then ask me how much you made."); Button("Add a business") { adding = true }.buttonStyle(GlassButton()) }
            else {
                HStack { Button("Earlier") { shift(-1) }.buttonStyle(WordButton()); Spacer(); Text(Say.monthName(month)).type(16, 400); Spacer(); Button("Later") { shift(1) }.buttonStyle(WordButton()).disabled(month >= guy.today.month).opacity(month >= guy.today.month ? 0.3 : 1) }
                if let r = guy.report, r.month == month {
                    Text(r.totals.isEmpty ? "No number yet" : r.totals.map { Say.money($0.cents, $0.currency) }.joined(separator: " and ")).type(34, 220).monospacedDigit()
                    state(r, agreed); Hair(); Working(guy: guy, report: r)
                } else { Text("Adding it up.").type(15, 500, Look.soft) }
                if past.contains(where: { $0.value > 0 }) { Columns(bars: past, height: 74) }
                HStack(spacing: 14) { if biz.contains(where: { $0.source == "typed" }) { Button("Log money in") { logging = true }.buttonStyle(GlassButton()) }; Button("Add a business") { adding = true }.buttonStyle(WordButton())
                    Spacer(); Menu { ForEach(biz) { b in Button("Remove \(b.name)") { try? guy.store.archiveBusiness(b.id); guy.workOutIncome(month) } } } label: { Text("Edit").type(13, 600, Look.faint).contentShape(Rectangle()) }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize() }
            }
        }.task(id: guy.version) {
            // The months we've agreed on, in the owner's main currency.
            if guy.report == nil { guy.workOutIncome(month) }
            guard let cur = biz.first?.currency else { past = []; return }
            var d = Day(guy.today.month + "-01")!, b: [Columns.Bar] = []
            for _ in 0..<6 { let c = ((try? guy.store.confirmed(d.month)) ?? []).first { $0.currency == cur }?.cents; b.insert(.init(id: DateFormatter().shortMonthSymbols[d.m - 1], value: Double(c ?? 0) / 100, words: c.map { Say.money($0, cur) } ?? "not agreed yet"), at: 0); d = Day(d.adding(-1).month + "-01")! }
            past = b
        }
    }
    @ViewBuilder func state(_ r: IncomeReport, _ agreed: [ConfirmedMonth]) -> some View {
        if let bad = agreed.first(where: { Income.drift($0, r) != nil }) {
            Text("We agreed \(Say.money(bad.cents, bad.currency)). The records have changed since.").type(14, 550, Look.amber).fixedSize(horizontal: false, vertical: true)
            Button("Agree the new number") { guy.confirmIncome(month) }.buttonStyle(GlassButton(tint: Look.amber))
        } else if !agreed.isEmpty { Text("Agreed \(Say.day(Day(agreed[0].at), today: guy.today)).").type(14, 550, Look.cyan) }
        else if !r.totals.isEmpty, !r.empty { HStack(spacing: 12) { Text("Not agreed yet.").type(14, 500, Look.soft); Button("That's right") { guy.confirmIncome(month) }.buttonStyle(GlassButton(tint: Look.cyan)) } }
    }
}
struct BusinessForm: View {
    @ObservedObject var guy: Guy; let done: () -> Void
    @State private var name = ""; @State private var source = "typed"; @State private var metric = ""; @State private var file = ""; @State private var url = ""; @State private var path = ""; @State private var key = ""; @State private var cur = Locale.current.currency?.identifier ?? "USD"; @State private var bad: String?
    func save() {
        let n = name.trimmingCharacters(in: .whitespaces); guard !n.isEmpty else { bad = "It needs a name."; return }
        if source == "csv", file.isEmpty { bad = "Pick the file first."; return }
        if source == "url" { guard let u = URL(string: url), u.scheme == "https", u.host != nil, !url.contains(" ") else { bad = "The link has to start with https."; return }; guard !path.isEmpty, !path.contains(" ") else { bad = "Tell me where the number sits, like data.total."; return } }
        do {
            let id = try guy.store.addBusiness(name: n, source: source, ref: source == "csv" ? file : source == "url" ? "\(url) \(path)" : "", metric: metric.isEmpty ? "Income" : metric, currency: cur)
            if source == "url", !key.isEmpty, !Keychain.set("business.\(id)", key) { try guy.store.archiveBusiness(id); bad = "The Keychain wouldn't save that key."; return }
            done()
        } catch { bad = error.localizedDescription }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            Field(hint: "Business or project name", text: $name, focusNow: true)
            Text("Where does its number live?").type(14, 500, Look.soft)
            VStack(alignment: .leading, spacing: 0) { pick("typed", "I'll tell you as money comes in"); if Device.mac { pick("csv", "A spreadsheet export (CSV)"); pick("url", "A web link that returns the number") } else { Text("A spreadsheet or a web link gets added on the Mac.").type(12.5, 500, Look.faint).padding(.top, 4) } }
            #if os(macOS)
            if source == "csv" { HStack { Button(file.isEmpty ? "Choose the file" : "Change") { let p = NSOpenPanel(); p.allowedContentTypes = [.commaSeparatedText, .plainText]; NSApp.activate(); if p.runModal() == .OK { file = p.url?.path ?? "" } }.buttonStyle(GlassButton()); Text((file as NSString).lastPathComponent).type(13.5, 500, Look.soft).lineLimit(1) } }
            #endif
            if source == "url" { Field(hint: "https link", text: $url); Field(hint: "Where the number sits, like data.total", text: $path); SecureField("", text: $key, prompt: Text("Key, if it needs one").foregroundStyle(Look.faint)).textFieldStyle(.plain).type(15); Text("The key goes in your Keychain, nowhere else.").type(12.5, 500, Look.faint) }
            HStack(spacing: 14) { Field(hint: source == "csv" ? "Money column, like Net" : "What you watch, like Net income", text: $metric); Picker("", selection: $cur) { ForEach(Array(Set(["USD", "EUR", "GBP", "CAD", "AUD", cur])).sorted(), id: \.self) { Text($0) } }.labelsHidden().frame(width: 76).accessibilityLabel("Currency") }
            if let b = bad { Text(b).type(13.5, 550, Look.amber) }
            HStack(spacing: 14) { Button("Add it") { save() }.buttonStyle(GlassButton(tint: Look.cyan)); Button("Cancel") { done() }.buttonStyle(WordButton()) }
        }
    }
    func pick(_ v: String, _ t: String) -> some View { Button { source = v } label: { HStack(spacing: 9) { Circle().strokeBorder(source == v ? Look.cyan : Look.faint, lineWidth: 1.2).overlay { if source == v { Circle().fill(Look.cyan).padding(3.5) } }.frame(width: 15, height: 15); Text(t).type(14.5, 500, source == v ? Look.ink : Look.soft) }.padding(.vertical, 5).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityAddTraits(source == v ? .isSelected : []) }
}
struct IncomeForm: View {
    @ObservedObject var guy: Guy; let options: [Business]; let done: () -> Void
    @State private var id = 0; @State private var amount = ""; @State private var note = ""; @State private var date = Date(); @State private var bad: String?
    func save() { guard let c = Income.cents(amount) else { bad = "That amount isn't a number I can read."; return }; do { try guy.store.addIncome(id == 0 ? options[0].id : id, Day(date), cents: c, note: note); done() } catch { bad = error.localizedDescription } }
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            if options.count > 1 { Picker("Business", selection: $id) { ForEach(options) { Text($0.name).tag($0.id) } }.type(14, 500, Look.soft).onAppear { id = options[0].id } } else { Text(options.first?.name ?? "").type(18, 330) }
            Field(hint: "Amount, like 1,200", text: $amount, submit: save, focusNow: true); DatePicker("Day", selection: $date, in: ...Date(), displayedComponents: .date).type(14, 500, Look.soft); Field(hint: "What it was for", text: $note, submit: save)
            if let b = bad { Text(b).type(13.5, 550, Look.amber) }
            HStack(spacing: 14) { Button("Log it") { save() }.buttonStyle(GlassButton(tint: Look.cyan)); Button("Cancel") { done() }.buttonStyle(WordButton()) }
        }
    }
}
