import Foundation

public struct TaskItem: Identifiable, Equatable {
    public let id: Int; public var title: String; public var due: Day?; public var created: Date; public var done: Date?
    public var source: String; public var streak: Int; public var pushes: Int; public var reason: String?; public var remind: Date?
}
public struct HourEntry: Identifiable, Equatable {
    public var id: String { "\(day)-\(hour)" }
    public let day: Day; public let hour: Int; public var text: String
    /// "told" (the owner said it), "confirmed" (GUY guessed, the owner agreed)
    public var origin: String
}
public struct Workout: Identifiable, Equatable {
    public struct Set: Equatable { public var exercise: String; public var reps: Int; public var kg: Double
        public init(exercise: String, reps: Int, kg: Double) { self.exercise = exercise; self.reps = reps; self.kg = kg } }
    public var id: Int = 0; public var start: Date; public var kind: String; public var minutes: Double; public var meters: Double?
    public var effort: Int?; public var feel: String; public var sets: [Set]
    public init(id: Int = 0, start: Date, kind: String, minutes: Double, meters: Double? = nil, effort: Int? = nil, feel: String = "", sets: [Set] = []) {
        self.id = id; self.start = start; self.kind = kind; self.minutes = minutes; self.meters = meters; self.effort = effort; self.feel = feel; self.sets = sets }
    public var isRun: Bool { kind.lowercased().contains("run") }
    public var volumeKg: Double { sets.reduce(0) { $0 + Double($1.reps) * $1.kg } }
}
public struct Business: Identifiable, Codable, Equatable {
    public let id: Int; public var name: String
    /// "typed", "csv" or "url"
    public var source: String; public var ref: String; public var metric: String; public var currency: String
}
public struct IncomeRow: Identifiable, Equatable { public let id: Int; public let business: Int; public let day: Day; public let cents: Int; public let note: String }
public struct ConfirmedMonth: Equatable { public let month: String; public let currency: String; public let cents: Int; public let work: String; public let at: Date }

/// Every change the owner can make, by name. The phone sends the Mac a name and values, never SQL.
public enum Change: String, CaseIterable {
    case addTask, setDone, rename, drop, push, due, explain, calledOut, logHour, clearHour, addWorkout, addSet, deleteWorkout, addBusiness, archiveBusiness, addIncome, deleteIncome, confirmMonth, remember, forget, greeted
    case fixFact, addStep, stepDone, clearSteps, addPlan, clearPlan, addGoal, dropGoal, mark, addBill, billDue, dropBill, night
    var sql: String {
        switch self {
        case .addTask: "INSERT INTO tasks(id,title,due,created,source,source_id,remind) VALUES(?,?,?,?,?,?,?)"
        case .setDone: "UPDATE tasks SET done=? WHERE id=?"
        case .rename: "UPDATE tasks SET title=? WHERE id=?"
        case .drop: "UPDATE tasks SET dropped=? WHERE id=?"
        case .push: "INSERT OR IGNORE INTO pushes VALUES(?,?)"
        case .due: "UPDATE tasks SET due=? WHERE id=?"
        case .explain: "INSERT INTO reasons(task,at,streak,text) VALUES(?,?,?,?)"
        case .calledOut: "INSERT OR IGNORE INTO callouts VALUES(?,?)"
        case .logHour: "INSERT INTO hours VALUES(?,?,?,?,?) ON CONFLICT(day,hour) DO UPDATE SET text=excluded.text, origin=excluded.origin, at=excluded.at WHERE excluded.at>=hours.at"   // the later word wins, whichever device it came from
        case .clearHour: "DELETE FROM hours WHERE day=? AND hour=?"
        case .addWorkout: "INSERT INTO workouts(id,start,kind,minutes,meters,effort,feel) VALUES(?,?,?,?,?,?,?)"
        case .addSet: "INSERT INTO sets(workout,exercise,reps,kg) VALUES(?,?,?,?)"
        case .deleteWorkout: "DELETE FROM workouts WHERE id=?"
        case .addBusiness: "INSERT INTO businesses(id,name,source,ref,metric,currency) VALUES(?,?,?,?,?,?)"
        case .archiveBusiness: "UPDATE businesses SET archived=? WHERE id=?"
        case .addIncome: "INSERT INTO income(id,business,day,cents,note) VALUES(?,?,?,?,?)"
        case .deleteIncome: "DELETE FROM income WHERE id=?"
        case .confirmMonth: "INSERT INTO months VALUES(?,?,?,?,?) ON CONFLICT(month,currency) DO UPDATE SET cents=excluded.cents, work=excluded.work, at=excluded.at WHERE excluded.at>=months.at"
        case .remember: "INSERT OR IGNORE INTO facts(at,text,about) VALUES(?,?,?)"
        case .forget: "DELETE FROM facts WHERE text=?"
        case .fixFact: "UPDATE OR IGNORE facts SET text=?, about=? WHERE id=?"
        case .addStep: "INSERT INTO steps(id,task,title) VALUES(?,?,?)"
        case .stepDone: "UPDATE steps SET done=? WHERE id=?"
        case .clearSteps: "DELETE FROM steps WHERE task=?"
        case .addPlan: "INSERT INTO plan(id,day,start,minutes,task,title) VALUES(?,?,?,?,?,?)"
        case .clearPlan: "DELETE FROM plan WHERE day=?"
        case .addGoal: "INSERT INTO goals(id,title,per,target,unit,due,auto,created) VALUES(?,?,?,?,?,?,?,?)"
        case .dropGoal: "UPDATE goals SET archived=? WHERE id=?"
        case .mark: "INSERT INTO marks VALUES(?,?,?) ON CONFLICT(goal,day) DO UPDATE SET amount=amount+excluded.amount"
        case .addBill: "INSERT INTO bills(id,title,cents,currency,due,every,warn,day) VALUES(?,?,?,?,?,?,?,?)"
        case .billDue: "UPDATE bills SET due=? WHERE id=?"
        case .dropBill: "UPDATE bills SET archived=? WHERE id=?"
        case .night: "INSERT INTO nights VALUES(?,?,?) ON CONFLICT(day) DO UPDATE SET minutes=coalesce(excluded.minutes,minutes), pulse=coalesce(excluded.pulse,pulse)"
        case .greeted: "INSERT INTO kv VALUES('morning',?) ON CONFLICT(k) DO UPDATE SET v=excluded.v"
        }
    }
}

/// Everything GUY knows, in one SQLite file on this device.
public final class Store {
    public let db: DB
    /// On the phone every change is also written down until the Mac has it.
    public var journal = false
    /// Called after every write, so the screens redraw.
    public var changed: () -> Void = {}

    public static func defaultPath() throws -> String {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("GUY")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return dir.appendingPathComponent("guy.db").path
    }

    public init(path: String) throws {
        db = try DB(path: path)
        for s in [
            "CREATE TABLE IF NOT EXISTS tasks(id INTEGER PRIMARY KEY, title TEXT NOT NULL, due TEXT, created REAL NOT NULL, done REAL, dropped REAL, source TEXT NOT NULL DEFAULT 'guy', source_id TEXT UNIQUE, remind REAL)",
            "CREATE TABLE IF NOT EXISTS pushes(task INTEGER NOT NULL REFERENCES tasks(id), day TEXT NOT NULL, UNIQUE(task, day))",
            "CREATE TABLE IF NOT EXISTS reasons(id INTEGER PRIMARY KEY, task INTEGER NOT NULL REFERENCES tasks(id), at REAL NOT NULL, streak INTEGER NOT NULL, text TEXT NOT NULL)",
            "CREATE TABLE IF NOT EXISTS callouts(task INTEGER NOT NULL, day TEXT NOT NULL, UNIQUE(task, day))",
            "CREATE TABLE IF NOT EXISTS hours(day TEXT NOT NULL, hour INTEGER NOT NULL, text TEXT NOT NULL, origin TEXT NOT NULL, at REAL NOT NULL, PRIMARY KEY(day, hour))",
            "CREATE TABLE IF NOT EXISTS app_use(day TEXT NOT NULL, hour INTEGER NOT NULL, app TEXT NOT NULL, seconds REAL NOT NULL, PRIMARY KEY(day, hour, app))",
            "CREATE TABLE IF NOT EXISTS workouts(id INTEGER PRIMARY KEY, start REAL NOT NULL, kind TEXT NOT NULL, minutes REAL NOT NULL, meters REAL, effort INTEGER, feel TEXT NOT NULL DEFAULT '')",
            "CREATE TABLE IF NOT EXISTS sets(id INTEGER PRIMARY KEY, workout INTEGER NOT NULL REFERENCES workouts(id) ON DELETE CASCADE, exercise TEXT NOT NULL, reps INTEGER NOT NULL, kg REAL NOT NULL)",
            "CREATE TABLE IF NOT EXISTS businesses(id INTEGER PRIMARY KEY, name TEXT NOT NULL, source TEXT NOT NULL, ref TEXT NOT NULL DEFAULT '', metric TEXT NOT NULL, currency TEXT NOT NULL DEFAULT 'USD', archived REAL)",
            "CREATE TABLE IF NOT EXISTS income(id INTEGER PRIMARY KEY, business INTEGER NOT NULL REFERENCES businesses(id), day TEXT NOT NULL, cents INTEGER NOT NULL, note TEXT NOT NULL DEFAULT '')",
            "CREATE TABLE IF NOT EXISTS months(month TEXT NOT NULL, currency TEXT NOT NULL, cents INTEGER NOT NULL, work TEXT NOT NULL, at REAL NOT NULL, PRIMARY KEY(month, currency))",
            "CREATE TABLE IF NOT EXISTS talk(id INTEGER PRIMARY KEY, at REAL NOT NULL, who TEXT NOT NULL, text TEXT NOT NULL)",
            "CREATE TABLE IF NOT EXISTS facts(id INTEGER PRIMARY KEY, at REAL NOT NULL, text TEXT NOT NULL UNIQUE)",
            "CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT NOT NULL)",
            "CREATE TABLE IF NOT EXISTS outbox(n INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE, change TEXT NOT NULL, args TEXT NOT NULL)",
            "CREATE TABLE IF NOT EXISTS applied(id TEXT PRIMARY KEY, at REAL NOT NULL)",
        ] { try db.run(s) }
        try grow(); nextGroup()
    }
    /// Changes made together carry the same number.
    var group = 1, kept = Date.distantPast
    /// Makes one change. On the phone it goes in the outbox in the same breath, so neither can happen without the other.
    @discardableResult func put(_ c: Change, _ a: [Bindable]) throws -> Int64 {
        var id: Int64 = 0
        try db.transaction {
            let was = journal ? [] : try before(c, a)
            id = try db.run(c.sql, a)
            if !journal { try keep(c, was, new: id) }
            if journal { try db.run("INSERT INTO outbox(id,change,args) VALUES(?,?,?)", [UUID().uuidString, c.rawValue, String(decoding: try JSONEncoder().encode(a.map(\.val)), as: UTF8.self)]) }
        }
        return id
    }
    private func write(_ c: Change, _ a: [Bindable]) throws { try put(c, a); changed() }
    /// Rows made on the phone carry an id the Mac won't hand out itself. In time order, so lists keep their order.
    var newID: Int? { journal ? Int(Date().timeIntervalSince1970 - 1_760_000_000) * 1000 + .random(in: 0..<1000) : nil }

    // MARK: Small saved values
    public func greeted(_ day: Day) { _ = try? put(.greeted, [day.description]) }
    public func get(_ k: String) -> String? { (try? db.rows("SELECT v FROM kv WHERE k=?", [k]))?.first?.s("v") }
    public func set(_ k: String, _ v: String) { _ = try? db.run("INSERT INTO kv VALUES(?,?) ON CONFLICT(k) DO UPDATE SET v=excluded.v", [k, v]) }

    // MARK: Tasks
    /// Returns the new id, or nil when a task from the same source is already here.
    @discardableResult public func addTask(_ title: String, due: Day? = nil, source: String = "guy", sourceID: String? = nil, remind: Date? = nil, now: Date = Date()) throws -> Int? {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if let sid = sourceID, try !db.rows("SELECT 1 FROM tasks WHERE source_id=?", [sid]).isEmpty { return nil }
        let id = try put(.addTask, [newID, t, due?.description, now, source, sourceID, remind])
        changed(); return Int(id)
    }
    private func item(_ r: Row, today: Day) throws -> TaskItem {
        let id = r.i("id")
        let pushed = try db.rows("SELECT day FROM pushes WHERE task=? ORDER BY day DESC", [id]).compactMap { Day($0.s("day")) }
        let why = try db.rows("SELECT text FROM reasons WHERE task=? ORDER BY id DESC LIMIT 1", [id]).first?.s("text")
        return TaskItem(id: id, title: r.s("title"), due: r.sOpt("due").flatMap { Day($0) }, created: r.date("created")!, done: r.date("done"),
                        source: r.s("source"), streak: Self.streak(pushed, today: today), pushes: pushed.count, reason: why, remind: r.date("remind"))
    }
    /// Days in a row a task was pushed, counted back from the latest push. It ends if a day passes without one.
    public static func streak(_ pushed: [Day], today: Day) -> Int {
        let s = pushed.sorted(by: >)
        guard let last = s.first, last >= today.adding(-1) else { return 0 }
        var n = 1
        while n < s.count, s[n] == last.adding(-n) { n += 1 }
        return n
    }
    /// Open tasks: most pushed first, then by date, undated last.
    public func openTasks(today: Day = Day(Date())) throws -> [TaskItem] {
        try db.rows("SELECT * FROM tasks WHERE done IS NULL AND dropped IS NULL ORDER BY due IS NULL, due, id").map { try item($0, today: today) }
            .enumerated().sorted { a, b in
                let da = a.element.due ?? Day(y: 9999, m: 1, d: 1), db = b.element.due ?? Day(y: 9999, m: 1, d: 1)
                if da != db { return da < db }
                if a.element.streak != b.element.streak { return a.element.streak > b.element.streak }
                return a.offset < b.offset
            }.map(\.element)
    }
    public func doneTasks(on day: Day) throws -> [TaskItem] {
        try db.rows("SELECT * FROM tasks WHERE done >= ? AND done < ? ORDER BY done", [day.start(), day.adding(1).start()]).map { try item($0, today: day) }
    }
    public func task(_ id: Int, today: Day = Day(Date())) throws -> TaskItem? { try db.rows("SELECT * FROM tasks WHERE id=? AND dropped IS NULL", [id]).first.map { try item($0, today: today) } }
    public func setDone(_ id: Int, _ done: Bool, now: Date = Date()) throws { try write(.setDone, [done ? now : Date?.none, id]) }
    public func rename(_ id: Int, _ title: String) throws { try write(.rename, [title, id]) }
    /// Hidden, not erased.
    public func drop(_ id: Int, now: Date = Date()) throws { try write(.drop, [now, id]) }
    /// Moving something due today or earlier to a later day counts as a push. Pulling it closer, or setting a first date, doesn't.
    public func move(_ id: Int, to day: Day?, today: Day = Day(Date())) throws {
        guard let t = try task(id, today: today) else { return }
        try db.transaction {
            if let due = t.due, due <= today, day.map({ $0 > today }) ?? true { try put(.push, [id, today.description]) }
            try put(.due, [day?.description, id])
        }
        changed()
    }
    /// A dated task that wasn't done by the end of its day slipped. Each missed day counts once, and the task lands on today.
    public func rollOver(today: Day = Day(Date())) throws {
        let late = try db.rows("SELECT id, due FROM tasks WHERE done IS NULL AND dropped IS NULL AND due < ?", [today.description])
        guard !late.isEmpty else { return }
        try db.transaction {
            for r in late {
                guard var d = Day(r.s("due")) else { continue }
                while d < today { try db.run("INSERT OR IGNORE INTO pushes VALUES(?,?)", [r.i("id"), d.description]); d = d.adding(1) }
                try db.run("UPDATE tasks SET due=? WHERE id=?", [today.description, r.i("id")])
            }
        }
        changed()
    }
    /// The one task worth calling out now: pushed three or more days running, not raised today, and not explained
    /// within the last three pushes. One a day, so he never nags in circles.
    public func callOut(today: Day = Day(Date())) throws -> TaskItem? {
        try rollOver(today: today)   // so yesterday's slip is counted before judging the streak
        guard try db.rows("SELECT 1 FROM callouts WHERE day=?", [today.description]).isEmpty else { return nil }
        return try openTasks(today: today).filter { t in
            guard t.streak >= 3 else { return false }
            let told = try db.rows("SELECT streak FROM reasons WHERE task=? ORDER BY id DESC LIMIT 1", [t.id]).first?.i("streak")
            return told.map { t.streak < $0 || t.streak >= $0 + 3 } ?? true
        }.max { ($0.streak, -$0.id) < ($1.streak, -$1.id) }
    }
    public func markCalledOut(_ id: Int, today: Day = Day(Date())) throws { try put(.calledOut, [id, today.description]) }
    public func explain(_ id: Int, _ why: String, today: Day = Day(Date()), now: Date = Date()) throws {
        guard let t = try task(id, today: today) else { return }
        try write(.explain, [id, now, t.streak, why])
    }
    /// Reminders whose time has come. Each fires once.
    public func dueReminders(now: Date = Date()) throws -> [TaskItem] {
        let r = try db.rows("SELECT * FROM tasks WHERE remind<=? AND done IS NULL AND dropped IS NULL", [now]).map { try item($0, today: Day(now)) }
        for t in r { try db.run("UPDATE tasks SET remind=NULL WHERE id=?", [t.id]) }
        return r
    }
    /// What's being avoided: the longest push streak, else the oldest task that's sat undated for a week.
    public func avoiding(today: Day = Day(Date())) throws -> TaskItem? {
        let open = try openTasks(today: today)
        if let p = open.filter({ $0.streak > 0 }).max(by: { ($0.streak, $0.pushes) < ($1.streak, $1.pushes) }) { return p }
        return open.filter { $0.due == nil && Day($0.created).days(to: today) >= 7 }.min { $0.created < $1.created }
    }

    // MARK: Hours
    public func logHour(_ day: Day, _ hour: Int, _ text: String, origin: String, now: Date = Date()) throws {
        guard (0..<24).contains(hour) else { return }
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { try write(.clearHour, [day.description, hour]); return }
        try write(.logHour, [day.description, hour, t, origin, now])
    }
    public func hours(_ day: Day) throws -> [HourEntry] {
        try db.rows("SELECT * FROM hours WHERE day=? ORDER BY hour", [day.description]).map { HourEntry(day: day, hour: $0.i("hour"), text: $0.s("text"), origin: $0.s("origin")) }
    }
    public func addUse(_ app: String, from: Date, to: Date, cal: Calendar = .current) throws {
        var a = from
        while a < to {
            let next = cal.nextDate(after: a, matching: DateComponents(minute: 0, second: 0), matchingPolicy: .nextTime)!, b = min(next, to)
            try db.run("INSERT INTO app_use VALUES(?,?,?,?) ON CONFLICT(day,hour,app) DO UPDATE SET seconds=seconds+excluded.seconds",
                       [Day(a, cal: cal).description, cal.component(.hour, from: a), app, b.timeIntervalSince(a)])
            a = b
        }
    }
    /// A guess from the Mac's own record: which apps were in front that hour. Nil under ten minutes of use.
    public func guess(_ day: Day, _ hour: Int, meetings: [Meeting] = []) throws -> String? {
        let a = day.at(hour), b = a.addingTimeInterval(3600)
        if let m = meetings.filter({ !$0.allDay }).max(by: { $0.overlap(a, b) < $1.overlap(a, b) }), m.overlap(a, b) >= 20 * 60 { return m.title }
        let u = try db.rows("SELECT app, seconds FROM app_use WHERE day=? AND hour=? ORDER BY seconds DESC", [day.description, hour])
        guard u.reduce(0, { $0 + $1.d("seconds") }) >= 600, let top = u.first else { return nil }
        if u.count > 1, u[1].d("seconds") >= 600 { return "\(top.s("app")) and \(u[1].s("app"))" }
        return top.s("app")
    }

    // MARK: Workouts
    @discardableResult public func add(_ w: Workout) throws -> Int {
        var id: Int64 = 0
        try db.transaction {
            id = try put(.addWorkout, [newID, w.start, w.kind, w.minutes, w.meters, w.effort, w.feel])
            for s in w.sets { try put(.addSet, [id, s.exercise, s.reps, s.kg]) }
        }
        changed(); return Int(id)
    }
    public func deleteWorkout(_ id: Int) throws { try write(.deleteWorkout, [id]) }
    public func workouts(from: Date, to: Date) throws -> [Workout] {
        try db.rows("SELECT * FROM workouts WHERE start>=? AND start<? ORDER BY start DESC", [from, to]).map { r in
            Workout(id: r.i("id"), start: r.date("start")!, kind: r.s("kind"), minutes: r.d("minutes"), meters: r.dOpt("meters"), effort: r["effort"]?.int.map(Int.init), feel: r.s("feel"),
                    sets: try db.rows("SELECT * FROM sets WHERE workout=? ORDER BY id", [r.i("id")]).map { .init(exercise: $0.s("exercise"), reps: $0.i("reps"), kg: $0.d("kg")) })
        }
    }

    // MARK: Businesses and income
    @discardableResult public func addBusiness(name: String, source: String = "typed", ref: String = "", metric: String = "Income", currency: String = "USD") throws -> Int {
        let id = try put(.addBusiness, [newID, name, source, ref, metric, currency]); changed(); return Int(id)
    }
    public func archiveBusiness(_ id: Int) throws { try write(.archiveBusiness, [Date(), id]) }
    public func businesses() throws -> [Business] {
        try db.rows("SELECT * FROM businesses WHERE archived IS NULL ORDER BY id").map { Business(id: $0.i("id"), name: $0.s("name"), source: $0.s("source"), ref: $0.s("ref"), metric: $0.s("metric"), currency: $0.s("currency")) }
    }
    @discardableResult public func addIncome(_ business: Int, _ day: Day, cents: Int, note: String = "") throws -> Int {
        let id = try put(.addIncome, [newID, business, day.description, cents, note]); changed(); return Int(id)
    }
    public func deleteIncome(_ id: Int) throws { try write(.deleteIncome, [id]) }
    public func income(_ business: Int, month: String) throws -> [IncomeRow] {
        try db.rows("SELECT * FROM income WHERE business=? AND day LIKE ? ORDER BY day, id", [business, month + "-%"]).compactMap { r in
            Day(r.s("day")).map { IncomeRow(id: r.i("id"), business: business, day: $0, cents: r.i("cents"), note: r.s("note")) } }
    }
    public func confirmMonth(_ month: String, currency: String, cents: Int, work: String, now: Date = Date()) throws {
        try write(.confirmMonth, [month, currency, cents, work, now])
    }
    public func confirmed(_ month: String) throws -> [ConfirmedMonth] {
        try db.rows("SELECT * FROM months WHERE month=? ORDER BY currency", [month]).map { ConfirmedMonth(month: month, currency: $0.s("currency"), cents: $0.i("cents"), work: $0.s("work"), at: $0.date("at")!) }
    }

    // MARK: Talk and facts
    /// Conversations are only kept long enough to follow the thread.
    public func forgetTalk(before d: Date) { try? db.run("DELETE FROM talk WHERE at < ?", [d.timeIntervalSince1970]) }
    /// Earlier lines, from either of you, about the same thing. Words that turn up everywhere don't count.
    public func recall(_ q: String, before: Date, _ n: Int = 8) throws -> [(at: Date, who: String, text: String)] {
        let dull = Set("about after again also been before could does doing from have into just like make more need over please said should some something than that their them then there they thing this told want were what when where which with would your yours yesterday today tomorrow remember talk talked".split(separator: " ").map(String.init))
        let w = Array(Set(q.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 3 && !dull.contains($0) })).prefix(8); guard !w.isEmpty else { return [] }
        let l = try db.rows("SELECT at,who,text FROM talk WHERE at<? AND (" + w.map { _ in "text LIKE ?" }.joined(separator: " OR ") + ") ORDER BY id DESC LIMIT 200", [before] + w.map { "%\($0)%" })
        let s = l.enumerated().map { (i, r) in (r, w.filter { r.s("text").lowercased().contains($0) }.count, i) }.sorted { ($0.1, -$0.2) > ($1.1, -$1.2) }.prefix(n)
        return s.map { (Date(timeIntervalSince1970: $0.0.d("at")), $0.0.s("who"), $0.0.s("text")) }.sorted { $0.at < $1.at }
    }
    public func said(_ who: String, _ text: String, now: Date = Date()) { _ = try? db.run("INSERT INTO talk(at,who,text) VALUES(?,?,?)", [now, who, text]) }
    public func recentTalk(_ n: Int, since: Date) throws -> [(who: String, text: String)] {
        try db.rows("SELECT who,text FROM talk WHERE at>=? ORDER BY id DESC LIMIT ?", [since, n]).reversed().map { ($0.s("who"), $0.s("text")) }
    }
    public func remember(_ t: String, about: String? = nil) throws { try write(.remember, [Date(), t, about]) }
    public func forget(_ t: String) throws { try write(.forget, [t]) }
    public func facts() throws -> [String] { try db.rows("SELECT text,about FROM facts ORDER BY id").map { ($0.sOpt("about").map { "\($0): " } ?? "") + $0.s("text") } }
}
