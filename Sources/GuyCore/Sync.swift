import CryptoKit
import Foundation

/// How the Mac and the phone stay the same. The Mac holds the record. The phone keeps a full copy and an outbox of
/// what the owner did there. The Mac makes those changes, says which it has, and sends its record back whole.
public struct Op: Codable, Equatable { public let id: String, change: String, args: [Val] }
public struct Table: Codable, Equatable { public var cols: [String], rows: [[Val]] }
public struct Extras: Codable, Equatable {
    public var name = "", metric = true, calendar = false, calendarAt: Date?, calendarProblem: String?, meetings: [Meeting] = [], report: IncomeReport?
    public init() {}
}
public struct Snapshot: Codable, Equatable { public var tables: [String: Table], extras: Extras }

extension Store {
    /// Parents before children. Talk stays on the device it happened on.
    static let shared = ["tasks", "pushes", "reasons", "callouts", "hours", "workouts", "sets", "businesses", "income", "months", "facts", "steps", "plan", "goals", "marks", "bills", "nights"]
    private func columns(_ t: String) throws -> [String] { try db.rows("PRAGMA table_info(\(t))").sorted { $0.i("cid") < $1.i("cid") }.map { $0.s("name") } }

    // MARK: The Mac's side
    public func snapshot(_ x: Extras, today: Day = Day(Date())) throws -> Snapshot {
        var out: [String: Table] = [:]
        for t in Self.shared + ["app_use"] {
            let c = try columns(t), r = try t == "app_use" ? db.rows("SELECT * FROM app_use WHERE day>=?", [today.adding(-1).description]) : db.rows("SELECT * FROM \(t) ORDER BY rowid")
            // Where a business keeps its number, such as a file path or a private link, is the Mac's own affair.
            out[t] = Table(cols: c, rows: r.map { row in c.map { t == "businesses" && $0 == "ref" ? .text("") : row[$0] ?? .null } })
        }
        out["kv"] = Table(cols: ["k", "v"], rows: get("morning").map { [[.text("morning"), .text($0)]] } ?? [])
        return Snapshot(tables: out, extras: x)
    }
    /// Makes the phone's changes here, each one once. Returns the ids the phone can cross off.
    public func apply(_ ops: [Op], now: Date = Date()) throws -> [String] {
        var did = false
        for o in ops {
            guard try db.rows("SELECT 1 FROM applied WHERE id=?", [o.id]).isEmpty else { continue }
            try db.transaction { try db.run("INSERT INTO applied VALUES(?,?)", [o.id, now]) }
            // One the Mac can't make, say to a workout deleted here meanwhile, is dropped. It must not hold up the rest.
            if let c = Change(rawValue: o.change), (try? db.run(c.sql, o.args)) != nil { did = true }
        }
        try? db.run("DELETE FROM applied WHERE at<?", [now.addingTimeInterval(-90 * 86400)])
        if did { changed() }
        return ops.map(\.id)
    }

    // MARK: The phone's side
    public func outbox() throws -> [Op] {
        try db.rows("SELECT * FROM outbox ORDER BY n").map { Op(id: $0.s("id"), change: $0.s("change"), args: try JSONDecoder().decode([Val].self, from: Data($0.s("args").utf8))) }
    }
    /// Takes the Mac's record, then puts back anything done here that the Mac hasn't seen yet.
    public func adopt(_ s: Snapshot, acked: [String]) throws {
        try db.transaction {
            try db.run("PRAGMA defer_foreign_keys=ON")
            for id in acked { try db.run("DELETE FROM outbox WHERE id=?", [id]) }
            for t in (Self.shared + ["app_use"]).reversed() where s.tables[t] != nil { try db.run("DELETE FROM \(t)") }
            for t in Self.shared + ["app_use"] {
                guard let new = s.tables[t] else { continue }
                let mine = Set(try columns(t)), keep = new.cols.indices.filter { mine.contains(new.cols[$0]) }; guard !keep.isEmpty else { continue }
                let sql = "INSERT INTO \(t)(\(keep.map { new.cols[$0] }.joined(separator: ","))) VALUES(\(keep.map { _ in "?" }.joined(separator: ",")))"
                for r in new.rows where r.count == new.cols.count { try db.run(sql, keep.map { r[$0] }) }
            }
            for r in s.tables["kv"]?.rows ?? [] where r.count == 2 && r[0].text == "morning" { set("morning", r[1].text ?? "") }
            for o in try outbox() { if let c = Change(rawValue: o.change) { _ = try? db.run(c.sql, o.args) } }
        }
        changed()
    }
}

/// The code that pairs the two. Whoever has it can read everything, so it lives in each device's Keychain and nowhere else.
public enum Pairing {
    public static func newKey() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
    public static func link(_ key: Data) -> String { "guy://pair?k=" + key.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    /// Reads a scanned link, or the same thing pasted.
    public static func key(_ s: String) -> Data? {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines); guard let r = t.range(of: "guy://pair?k=") else { return nil }
        var b = String(t[r.upperBound...]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/"); while b.count % 4 != 0 { b += "=" }
        return Data(base64Encoded: b).flatMap { $0.count == 32 ? $0 : nil }
    }
}
