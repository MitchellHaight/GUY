import Foundation

// Goals, bills, day plans, small steps, nights, people, and taking things back.

public struct Goal: Identifiable, Equatable {
    public let id: Int; public var title: String
    /// "day" or "week" for a habit. Nil for a goal you finish once.
    public var per: String?; public var target: Double; public var unit: String; public var by: Day?
    /// Counted from what's already recorded: "run", "workout" or "task". Nil when you tick it yourself.
    public var auto: String?; public var created: Date
}
public struct Pace: Equatable { public let have: Double, target: Double, slipping: Bool, words: String }
public struct Bill: Identifiable, Equatable { public let id: Int; public var title: String; public var cents: Int?; public var currency: String; public var due: Day; public var every: String?; public var warn: Int }
public struct Block: Identifiable, Equatable { public let id: Int; public let start: Date; public let minutes: Int; public let task: Int?; public let title: String
    public init(id: Int = 0, start: Date, minutes: Int, task: Int?, title: String) { self.id = id; self.start = start; self.minutes = minutes; self.task = task; self.title = title }
    public var end: Date { start.addingTimeInterval(Double(minutes) * 60) } }
public struct Step: Identifiable, Equatable { public let id: Int; public let task: Int; public let title: String; public let done: Bool }
public struct Night: Equatable { public let day: Day; public let minutes: Double?; public let pulse: Double? }
public struct Fact: Identifiable, Equatable, Hashable { public let id: Int; public var text: String; public var about: String?; public let at: Date }
public struct Watch: Identifiable, Equatable { public let id: Int; public let url: String, what: String; public var last: String?, print: String?; public var checked: Date?, changed: Date?; public var problem: String? }
public struct Job: Identifiable, Equatable { public let id: Int; public let ask: String; public var result: String?, problem: String?; public let at: Date; public var done: Date?; public var seen: Bool }

extension Change {
    /// Which rows a change is about to touch, so it can be taken back. The numbers are places in its values.
    var touches: [(table: String, by: String, args: [Int])] {
        switch self {
        case .setDone, .rename, .drop, .due: [("tasks", "id=?", [1])]
        case .push: [("pushes", "task=? AND day=?", [0, 1])]
        case .logHour, .clearHour: [("hours", "day=? AND hour=?", [0, 1])]
        case .deleteWorkout: [("workouts", "id=?", [0]), ("sets", "workout=?", [0])]
        case .archiveBusiness: [("businesses", "id=?", [1])]
        case .deleteIncome: [("income", "id=?", [0])]
        case .confirmMonth: [("months", "month=? AND currency=?", [0, 1])]
        case .remember: [("facts", "text=?", [1])]
        case .forget: [("facts", "text=?", [0])]
        case .fixFact: [("facts", "id=?", [2])]
        case .stepDone: [("steps", "id=?", [1])]
        case .clearSteps: [("steps", "task=?", [0])]
        case .clearPlan: [("plan", "day=?", [0])]
        case .dropGoal: [("goals", "id=?", [1])]
        case .mark: [("marks", "goal=? AND day=?", [0, 1])]
        case .billDue, .dropBill: [("bills", "id=?", [1])]
        case .night: [("nights", "day=?", [0])]
        case .addTask, .addWorkout, .addSet, .addBusiness, .addIncome, .explain, .addStep, .addPlan, .addGoal, .addBill, .calledOut, .greeted: []
        }
    }
    /// The table a brand-new row goes in.
    var adds: String? {
        switch self { case .addTask: "tasks"; case .addWorkout: "workouts"; case .addSet: "sets"; case .addBusiness: "businesses"; case .addIncome: "income"; case .explain: "reasons"; case .addStep: "steps"; case .addPlan: "plan"; case .addGoal: "goals"; case .addBill: "bills"; default: nil }
    }
    var words: String {
        switch self {
        case .addTask: "the new task"; case .setDone: "the tick"; case .rename: "the new name"; case .drop: "the task you dropped"; case .due, .push: "the new date"; case .logHour, .clearHour: "that hour"
        case .addWorkout, .addSet, .deleteWorkout: "that workout"; case .addIncome, .deleteIncome: "that amount"; case .confirmMonth: "that month's figure"; case .addBusiness, .archiveBusiness: "that business"
        case .remember, .forget, .fixFact: "what I remembered"; case .explain: "that reason"; case .addStep, .stepDone, .clearSteps: "those steps"; case .addPlan, .clearPlan: "that plan"; case .addGoal, .dropGoal, .mark: "that goal"; case .addBill, .billDue, .dropBill: "that bill"
        case .calledOut, .greeted, .night: "that" }
    }
}
struct Undo: Codable { struct One: Codable { var table: String, by: String, args: [Val], was: [Row], words: String }; var all: [One] = [] }

extension Store {
    static let more = [
        "CREATE TABLE IF NOT EXISTS steps(id INTEGER PRIMARY KEY, task INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE, title TEXT NOT NULL, done REAL)",
        "CREATE TABLE IF NOT EXISTS plan(id INTEGER PRIMARY KEY, day TEXT NOT NULL, start REAL NOT NULL, minutes INTEGER NOT NULL, task INTEGER, title TEXT NOT NULL)",
        "CREATE TABLE IF NOT EXISTS goals(id INTEGER PRIMARY KEY, title TEXT NOT NULL, per TEXT, target REAL NOT NULL, unit TEXT NOT NULL DEFAULT '', due TEXT, auto TEXT, created REAL NOT NULL, archived REAL)",
        "CREATE TABLE IF NOT EXISTS marks(goal INTEGER NOT NULL REFERENCES goals(id), day TEXT NOT NULL, amount REAL NOT NULL, PRIMARY KEY(goal, day))",
        "CREATE TABLE IF NOT EXISTS bills(id INTEGER PRIMARY KEY, title TEXT NOT NULL, cents INTEGER, currency TEXT NOT NULL, due TEXT NOT NULL, every TEXT, warn INTEGER NOT NULL DEFAULT 3, day INTEGER, archived REAL)",
        "CREATE TABLE IF NOT EXISTS nights(day TEXT PRIMARY KEY, minutes REAL, pulse REAL)",
        "CREATE TABLE IF NOT EXISTS pops(id INTEGER PRIMARY KEY, at REAL NOT NULL, kind TEXT NOT NULL, useful INTEGER)",
        "CREATE TABLE IF NOT EXISTS watches(id INTEGER PRIMARY KEY, url TEXT NOT NULL, what TEXT NOT NULL, last TEXT, print TEXT, checked REAL, changed REAL, problem TEXT, archived REAL)",
        "CREATE TABLE IF NOT EXISTS jobs(id INTEGER PRIMARY KEY, ask TEXT NOT NULL, result TEXT, problem TEXT, at REAL NOT NULL, done REAL, seen INTEGER NOT NULL DEFAULT 0)",
        "CREATE TABLE IF NOT EXISTS undo(id INTEGER PRIMARY KEY, grp INTEGER NOT NULL, at REAL NOT NULL, data TEXT NOT NULL)",
    ]
    func grow() throws {
        for s in Self.more { try db.run(s) }
        if try !db.rows("PRAGMA table_info(facts)").contains(where: { $0.s("name") == "about" }) { try db.run("ALTER TABLE facts ADD COLUMN about TEXT") }
    }

    // MARK: Taking it back
    /// What the rows looked like just before.
    func before(_ c: Change, _ a: [Bindable]) throws -> [Undo.One] {
        try c.touches.map { t in let k = t.args.map { a[$0].val }; return .init(table: t.table, by: t.by, args: k, was: try db.rows("SELECT * FROM \(t.table) WHERE \(t.by)", k), words: c.words) }
    }
    func keep(_ c: Change, _ was: [Undo.One], new id: Int64) throws {
        var u = was; if let t = c.adds { u.append(.init(table: t, by: "id=?", args: [.int(id)], was: [], words: c.words)) }
        guard !u.isEmpty else { return }
        if Date().timeIntervalSince(kept) > 2.5 { nextGroup() }; kept = Date()
        try db.run("INSERT INTO undo(grp,at,data) VALUES(?,?,?)", [group, Date(), String(decoding: try JSONEncoder().encode(Undo(all: u)), as: UTF8.self)])
        try db.run("DELETE FROM undo WHERE id <= (SELECT max(id) FROM undo) - 200")
    }
    /// Everything from the owner's next words on belongs together, and is taken back together.
    public func nextGroup() { group = (try? db.rows("SELECT max(grp) AS g FROM undo"))?.first.map { $0.i("g") + 1 } ?? 1 }
    /// Puts the last change back the way it was. Returns what it was, or nil when there's nothing to take back.
    public func undoLast(since: Date = Date().addingTimeInterval(-86400)) throws -> String? {
        guard let g = try db.rows("SELECT grp FROM undo WHERE at>=? ORDER BY id DESC LIMIT 1", [since]).first?.i("grp") else { return nil }
        let l = try db.rows("SELECT id,data FROM undo WHERE grp=? ORDER BY id DESC", [g]); var words = "", heads = Set<String>()
        try db.transaction {
            try db.run("PRAGMA defer_foreign_keys=ON")
            for r in l {
                for o in try JSONDecoder().decode(Undo.self, from: Data(r.s("data").utf8)).all.reversed() {
                    words = o.words; if o.table == "tasks", o.was.isEmpty { heads.insert("\(o.args)") }
                    if o.was.isEmpty {
                        if o.table == "tasks" { for t in ["pushes", "reasons", "steps"] { try db.run("DELETE FROM \(t) WHERE task=?", [o.args[0]]) } }
                        if o.table == "goals" { try db.run("DELETE FROM marks WHERE goal=?", [o.args[0]]) }
                        try db.run("DELETE FROM \(o.table) WHERE \(o.by)", o.args); continue
                    }
                    let there = try !db.rows("SELECT 1 FROM \(o.table) WHERE \(o.by)", o.args).isEmpty
                    for w in o.was { let c = w.keys.sorted()
                        if there, o.was.count == 1 { try db.run("UPDATE \(o.table) SET \(c.map { "\($0)=?" }.joined(separator: ",")) WHERE \(o.by)", c.map { w[$0]! } + o.args) }
                        else { try db.run("INSERT OR REPLACE INTO \(o.table)(\(c.joined(separator: ","))) VALUES(\(c.map { _ in "?" }.joined(separator: ",")))", c.map { w[$0]! }) } }
                }
                try db.run("DELETE FROM undo WHERE id=?", [r.i("id")])
            }
        }
        changed(); return heads.count > 1 ? "those \(heads.count) new tasks" : words
    }

    // MARK: Small steps
    public func steps(_ task: Int) throws -> [Step] { try db.rows("SELECT * FROM steps WHERE task=? ORDER BY id", [task]).map { Step(id: $0.i("id"), task: task, title: $0.s("title"), done: $0.date("done") != nil) } }
    public func setSteps(_ task: Int, _ l: [String]) throws {
        let t = l.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.prefix(8); guard !t.isEmpty else { return }
        let n = newID; try put(.clearSteps, [task]); for (i, x) in t.enumerated() { try put(.addStep, [n.map { $0 + i }, task, x]) }; changed()
    }
    public func stepDone(_ id: Int, _ on: Bool, now: Date = Date()) throws { try put(.stepDone, [on ? now : Date?.none, id]); changed() }

    // MARK: The day's plan
    public func plan(_ d: Day) throws -> [Block] { try db.rows("SELECT * FROM plan WHERE day=? ORDER BY start", [d.description]).map { Block(id: $0.i("id"), start: $0.date("start")!, minutes: $0.i("minutes"), task: $0["task"]?.int.map(Int.init), title: $0.s("title")) } }
    public func setPlan(_ d: Day, _ l: [Block]) throws {
        let n = newID; try put(.clearPlan, [d.description]); for (i, b) in l.enumerated() { try put(.addPlan, [n.map { $0 + i }, d.description, b.start, b.minutes, b.task, b.title]) }; changed()
    }

    // MARK: Goals and habits
    public func goals() throws -> [Goal] {
        try db.rows("SELECT * FROM goals WHERE archived IS NULL ORDER BY id").map { Goal(id: $0.i("id"), title: $0.s("title"), per: $0.sOpt("per"), target: $0.d("target"), unit: $0.s("unit"), by: $0.sOpt("due").flatMap { Day($0) }, auto: $0.sOpt("auto"), created: $0.date("created")!) }
    }
    @discardableResult public func addGoal(_ title: String, per: String? = nil, target: Double = 1, unit: String = "", by: Day? = nil, auto: String? = nil, now: Date = Date()) throws -> Int? {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty, target > 0, per == nil || per == "day" || per == "week" else { return nil }
        let id = try put(.addGoal, [newID, t, per, target, unit, by?.description, ["run", "workout", "task"].contains(auto ?? "") ? auto : nil, now]); changed(); return Int(id)
    }
    public func dropGoal(_ id: Int) throws { try put(.dropGoal, [Date(), id]); changed() }
    public func mark(_ id: Int, _ d: Day, _ n: Double) throws { try put(.mark, [id, d.description, n]); changed() }
    /// How far along it is for the day, the week, or in all, and whether it's behind where it should be by now.
    public func pace(_ g: Goal, now: Date = Date(), cal: Calendar = .current) throws -> Pace {
        let t = Day(now), wd = (cal.component(.weekday, from: now) - cal.firstWeekday + 7) % 7
        let from = g.per == "day" ? t : g.per == "week" ? t.adding(-wd) : Day(g.created)
        let have: Double
        switch g.auto {
        case "run", "workout":
            let l = try workouts(from: from.start(), to: t.adding(1).start()).filter { g.auto == "workout" || $0.isRun }
            have = g.unit == "km" ? l.compactMap(\.meters).reduce(0, +) / 1000 : g.unit.hasPrefix("mi") && g.unit != "min" && g.unit != "minutes" ? l.compactMap(\.meters).reduce(0, +) / 1609.344 : g.unit.hasPrefix("min") ? l.reduce(0) { $0 + $1.minutes } : Double(l.count)
        case "task": have = Double(try db.rows("SELECT COUNT(*) AS n FROM tasks WHERE done>=? AND done<?", [from.start(), t.adding(1).start()]).first?.i("n") ?? 0)
        default: have = try db.rows("SELECT SUM(amount) AS n FROM marks WHERE goal=? AND day>=? AND day<=?", [g.id, from.description, t.description]).first?.d("n") ?? 0
        }
        let left = max(0, g.target - have), n = { (x: Double) in x == x.rounded() ? "\(Int(x))" : String(format: "%.1f", x) }, u = g.unit.isEmpty ? "" : " " + g.unit
        if left == 0 { return Pace(have: have, target: g.target, slipping: false, words: g.per == nil ? "Done" : "Done for \(g.per == "day" ? "today" : "this week")") }
        switch g.per {
        case "day": return Pace(have: have, target: g.target, slipping: cal.component(.hour, from: now) >= 18, words: "\(n(have)) of \(n(g.target))\(u) today")
        case "week":
            // Behind when a steady week would have more by now. Something counted in days can also just run out of them.
            let days = 7 - wd, due = g.target * Double(wd) / 7
            let late = wd > 0 && (have < due - 0.999 || g.unit.isEmpty && left > Double(days)) && Day(g.created) <= from.adding(1)
            return Pace(have: have, target: g.target, slipping: late || (g.unit.isEmpty && left >= Double(days) && wd > 0 && Day(g.created) <= from.adding(1)), words: "\(n(have)) of \(n(g.target))\(u), \(days) day\(days == 1 ? "" : "s") left")
        default:
            guard let by = g.by else { return Pace(have: have, target: g.target, slipping: false, words: "\(n(have)) of \(n(g.target))\(u)") }
            let all = Double(max(1, Day(g.created).days(to: by))), gone = Double(Day(g.created).days(to: t)), rest = t.days(to: by)
            return Pace(have: have, target: g.target, slipping: rest < 0 || (gone / all > 0.25 && have / g.target < gone / all - 0.2), words: rest < 0 ? "\(-rest) day\(rest == -1 ? "" : "s") late" : "\(n(have)) of \(n(g.target))\(u), \(rest) day\(rest == 1 ? "" : "s") left")
        }
    }

    // MARK: Bills
    public func bills() throws -> [Bill] {
        try db.rows("SELECT * FROM bills WHERE archived IS NULL ORDER BY due, id").compactMap { r in Day(r.s("due")).map { Bill(id: r.i("id"), title: r.s("title"), cents: r["cents"]?.int.map(Int.init), currency: r.s("currency"), due: $0, every: r.sOpt("every"), warn: r.i("warn")) } }
    }
    @discardableResult public func addBill(_ title: String, cents: Int?, currency: String = Say.home, due: Day, every: String? = nil, warn: Int = 3) throws -> Int? {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty, every == nil || ["week", "month", "year"].contains(every!) else { return nil }
        let id = try put(.addBill, [newID, t, cents, currency, due.description, every, max(0, min(60, warn)), due.d]); changed(); return Int(id)
    }
    /// The next time it's due. A bill on the 31st stays on the last day of shorter months, and goes back to the 31st after.
    public static func after(_ d: Day, _ every: String, on dom: Int? = nil, times n: Int = 1, cal: Calendar = .current) -> Day {
        if every == "week" { return d.adding(7 * n) }
        let first = cal.date(byAdding: .month, value: every == "year" ? 12 * n : n, to: Day(y: d.y, m: d.m, d: 1).start(cal))!, m = Day(first, cal: cal)
        return Day(y: m.y, m: m.m, d: min(dom ?? d.d, cal.range(of: .day, in: .month, for: first)!.count))
    }
    /// Marks it paid. One that repeats moves to its next date; a one-off goes away.
    public func paid(_ id: Int, today: Day = Day(Date())) throws {
        guard let b = try bills().first(where: { $0.id == id }) else { return }
        let dom = try db.rows("SELECT day FROM bills WHERE id=?", [id]).first?["day"]?.int.map(Int.init)
        if let e = b.every { var n = 1; while Self.after(b.due, e, on: dom, times: n) < today { n += 1 }; try put(.billDue, [Self.after(b.due, e, on: dom, times: n).description, id]) } else { try put(.dropBill, [Date(), id]) }
        changed()
    }
    public func dropBill(_ id: Int) throws { try put(.dropBill, [Date(), id]); changed() }
    public func dueBills(today: Day = Day(Date())) throws -> [Bill] { try bills().filter { today >= $0.due.adding(-$0.warn) } }

    // MARK: Nights
    public func night(_ d: Day, minutes: Double?, pulse: Double?) throws { try put(.night, [d.description, minutes, pulse]); changed() }
    public func nights(_ n: Int, today: Day = Day(Date())) throws -> [Night] { try db.rows("SELECT * FROM nights WHERE day>? AND day<=? ORDER BY day DESC", [today.adding(-n).description, today.description]).compactMap { r in Day(r.s("day")).map { Night(day: $0, minutes: r.dOpt("minutes"), pulse: r.dOpt("pulse")) } } }

    // MARK: Memory
    public func memory() throws -> [Fact] { try db.rows("SELECT * FROM facts ORDER BY about IS NULL, about COLLATE NOCASE, id").map { Fact(id: $0.i("id"), text: $0.s("text"), about: $0.sOpt("about"), at: $0.date("at")!) } }
    public func fix(_ f: Fact) throws { let t = f.text.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }; let a = f.about?.trimmingCharacters(in: .whitespaces); try put(.fixFact, [t, a?.isEmpty == false ? a : nil, f.id]); changed() }
    /// What's known about anyone named here.
    public func about(_ names: [String]) throws -> [Fact] {
        let w = Set(names.flatMap { $0.lowercased().split { !$0.isLetter }.map(String.init) }.filter { $0.count > 2 }); guard !w.isEmpty else { return [] }
        return try memory().filter { f in guard let a = f.about else { return false }; return !w.isDisjoint(with: a.lowercased().split { !$0.isLetter }.map(String.init)) }
    }

    // MARK: Was that worth it?
    @discardableResult public func popped(_ kind: String, now: Date = Date()) -> Int { Int((try? db.run("INSERT INTO pops(at,kind) VALUES(?,?)", [now, kind])) ?? 0) }
    public func rate(_ pop: Int, useful: Bool) { _ = try? db.run("UPDATE pops SET useful=? WHERE id=?", [useful ? 1 : 0, pop]); changed() }
    /// Your last five verdicts on this kind decide. Mostly "not useful" and he stops coming out for it.
    public func welcome(_ kind: String) -> Bool {
        let l = ((try? db.rows("SELECT useful FROM pops WHERE kind=? AND useful IS NOT NULL ORDER BY id DESC LIMIT 5", [kind])) ?? []).map { $0.i("useful") }
        return l.count < 2 || l.prefix(2).contains(1) || Double(l.reduce(0, +)) / Double(l.count) >= 0.5
    }
    public func verdicts() -> [(kind: String, yes: Int, no: Int)] { ((try? db.rows("SELECT kind, SUM(useful) AS y, COUNT(useful) AS n FROM pops WHERE useful IS NOT NULL GROUP BY kind ORDER BY kind")) ?? []).map { ($0.s("kind"), $0.i("y"), $0.i("n") - $0.i("y")) } }
    public func forgive(_ kind: String) { _ = try? db.run("DELETE FROM pops WHERE kind=?", [kind]); changed() }

    // MARK: Pages he's keeping an eye on, and jobs handed to him. These stay on the Mac.
    public func watches() throws -> [Watch] { try db.rows("SELECT * FROM watches WHERE archived IS NULL ORDER BY id").map { Watch(id: $0.i("id"), url: $0.s("url"), what: $0.s("what"), last: $0.sOpt("last"), print: $0.sOpt("print"), checked: $0.date("checked"), changed: $0.date("changed"), problem: $0.sOpt("problem")) } }
    @discardableResult public func addWatch(_ url: String, _ what: String) throws -> Int { let i = try db.run("INSERT INTO watches(url,what) VALUES(?,?)", [url, what]); changed(); return Int(i) }
    public func saw(_ w: Watch) throws { try db.run("UPDATE watches SET last=?,print=?,checked=?,changed=?,problem=? WHERE id=?", [w.last, w.print, w.checked, w.changed, w.problem, w.id]); changed() }
    public func dropWatch(_ id: Int) throws { try db.run("UPDATE watches SET archived=? WHERE id=?", [Date(), id]); changed() }
    public func jobs() throws -> [Job] { try db.rows("SELECT * FROM jobs ORDER BY id DESC LIMIT 20").map { Job(id: $0.i("id"), ask: $0.s("ask"), result: $0.sOpt("result"), problem: $0.sOpt("problem"), at: $0.date("at")!, done: $0.date("done"), seen: $0.i("seen") == 1) } }
    public func addJob(_ ask: String) throws -> Int { let i = try db.run("INSERT INTO jobs(ask,at) VALUES(?,?)", [ask, Date()]); changed(); return Int(i) }
    public func finishJob(_ id: Int, _ result: String?, problem: String? = nil) { _ = try? db.run("UPDATE jobs SET result=?,problem=?,done=? WHERE id=?", [result, problem, Date(), id]); changed() }
    public func sawJob(_ id: Int) { _ = try? db.run("UPDATE jobs SET seen=1 WHERE id=?", [id]); changed() }
    public func dropJob(_ id: Int) { _ = try? db.run("DELETE FROM jobs WHERE id=?", [id]); changed() }
}

/// Fits tasks into the free time around meetings. No model needed.
public enum Planner {
    /// Free stretches of at least `least` minutes, with a few minutes kept clear either side of a meeting.
    public static func gaps(_ meetings: [Meeting], from a: Date, to b: Date, least: Double = 20, room: Double = 5) -> [(Date, Date)] {
        var out: [(Date, Date)] = [], t = a
        for m in meetings.filter({ !$0.allDay && $0.end > a && $0.start < b }).sorted(by: { $0.start < $1.start }) {
            let s = m.start.addingTimeInterval(-room * 60); if s.timeIntervalSince(t) >= least * 60 { out.append((t, s)) }; t = max(t, m.end.addingTimeInterval(room * 60))
        }
        if b.timeIntervalSince(t) >= least * 60 { out.append((t, b)) }
        return out
    }
    /// The most dodged and most urgent go first. Half an hour each unless told otherwise, a break after every two, and never past `until`.
    public static func day(_ tasks: [TaskItem], _ meetings: [Meeting], now: Date, until: Int = 21, minutes: [Int: Int] = [:], cal: Calendar = .current) -> [Block] {
        let t = Day(now), five = Date(timeIntervalSince1970: (now.timeIntervalSince1970 / 300).rounded(.up) * 300), start = max(five, t.at(8))
        var left = tasks.filter { ($0.due ?? t.adding(9)) <= t }.sorted { ($0.streak, -$0.id) > ($1.streak, -$1.id) }
        if left.count < 3 { left += tasks.filter { $0.due.map { $0 > t && $0 <= t.adding(2) } ?? false }.prefix(3 - left.count) }
        if left.count < 3 { left += tasks.filter { $0.due == nil }.prefix(3 - left.count) }
        var out: [Block] = [], run = 0
        for var (a, b) in gaps(meetings, from: start, to: t.at(until)) {
            run = 0
            while let i = left.firstIndex(where: { Double(minutes[$0.id] ?? 30) * 60 <= b.timeIntervalSince(a) }), out.count < 8 {
                let x = left.remove(at: i), n = minutes[x.id] ?? 30; out.append(Block(start: a, minutes: n, task: x.id, title: x.title)); run += 1
                a = a.addingTimeInterval(Double(n + (run % 2 == 0 ? 15 : 5)) * 60)
            }
        }
        return out
    }
    /// Time that was a meeting last time he looked and isn't any more, if enough of it is still ahead.
    public static func freed(_ was: [Meeting], _ now: [Meeting], at t: Date, least: Double = 25) -> (Meeting, Double)? {
        for m in was where !m.allDay && Day(m.start) == Day(t) && m.end > t && !now.contains(where: { $0.id == m.id && $0.start == m.start && $0.end == m.end }) {
            let a = max(t, m.start); if let g = gaps(now, from: a, to: m.end, least: least, room: 0).max(by: { $0.1.timeIntervalSince($0.0) < $1.1.timeIntervalSince($1.0) }) { return (m, g.1.timeIntervalSince(g.0) / 60) }
        }
        return nil
    }
}
