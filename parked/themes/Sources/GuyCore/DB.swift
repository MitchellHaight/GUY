import Foundation
import SQLite3

public enum Val: Equatable {
    case int(Int64), real(Double), text(String), null
    public var int: Int64? { if case .int(let i) = self { return i }; if case .real(let d) = self { return Int64(d) }; return nil }
    public var real: Double? { if case .real(let d) = self { return d }; if case .int(let i) = self { return Double(i) }; return nil }
    public var text: String? { if case .text(let s) = self { return s }; return nil }
}
public protocol Bindable { var val: Val { get } }
extension Int: Bindable { public var val: Val { .int(Int64(self)) } }
extension Int64: Bindable { public var val: Val { .int(self) } }
extension Double: Bindable { public var val: Val { .real(self) } }
extension String: Bindable { public var val: Val { .text(self) } }
extension Date: Bindable { public var val: Val { .real(timeIntervalSince1970) } }
extension Optional: Bindable where Wrapped: Bindable { public var val: Val { self?.val ?? .null } }

public typealias Row = [String: Val]
extension Dictionary where Key == String, Value == Val {
    public func s(_ k: String) -> String { self[k]?.text ?? "" }
    public func sOpt(_ k: String) -> String? { self[k]?.text }
    public func i(_ k: String) -> Int { Int(self[k]?.int ?? 0) }
    public func d(_ k: String) -> Double { self[k]?.real ?? 0 }
    public func dOpt(_ k: String) -> Double? { self[k]?.real }
    public func date(_ k: String) -> Date? { self[k]?.real.map(Date.init(timeIntervalSince1970:)) }
}

/// A problem in words the owner can act on.
public struct DBError: LocalizedError, CustomStringConvertible {
    public let description: String
    public init(description: String) { self.description = description }
    public var errorDescription: String? { description }
}

/// A small wrapper over the system's SQLite. One connection behind a lock.
public final class DB {
    private var h: OpaquePointer?
    private let lock = NSRecursiveLock()
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    public init(path: String) throws {
        guard sqlite3_open(path, &h) == SQLITE_OK else { throw DBError(description: "Couldn't open \(path)") }
        try run("PRAGMA journal_mode=WAL"); try run("PRAGMA foreign_keys=ON")
    }
    deinit { sqlite3_close(h) }

    @discardableResult public func run(_ sql: String, _ args: [Bindable] = []) throws -> Int64 {
        _ = try rows(sql, args)
        return sqlite3_last_insert_rowid(h)
    }
    public func rows(_ sql: String, _ args: [Bindable] = []) throws -> [Row] {
        lock.lock(); defer { lock.unlock() }
        var st: OpaquePointer?
        guard sqlite3_prepare_v2(h, sql, -1, &st, nil) == SQLITE_OK else { throw DBError(description: String(cString: sqlite3_errmsg(h)) + " in " + sql) }
        defer { sqlite3_finalize(st) }
        for (n, a) in args.enumerated() {
            let i = Int32(n + 1)
            switch a.val {
            case .int(let v): sqlite3_bind_int64(st, i, v)
            case .real(let v): sqlite3_bind_double(st, i, v)
            case .text(let v): sqlite3_bind_text(st, i, v, -1, Self.transient)
            case .null: sqlite3_bind_null(st, i)
            }
        }
        var out: [Row] = []
        while true {
            let r = sqlite3_step(st)
            if r == SQLITE_DONE { return out }
            guard r == SQLITE_ROW else { throw DBError(description: String(cString: sqlite3_errmsg(h))) }
            var row: Row = [:]
            for c in 0..<sqlite3_column_count(st) {
                let k = String(cString: sqlite3_column_name(st, c))
                switch sqlite3_column_type(st, c) {
                case SQLITE_INTEGER: row[k] = .int(sqlite3_column_int64(st, c))
                case SQLITE_FLOAT: row[k] = .real(sqlite3_column_double(st, c))
                case SQLITE_TEXT: row[k] = .text(String(cString: sqlite3_column_text(st, c)))
                default: row[k] = .null
                }
            }
            out.append(row)
        }
    }
    public func transaction(_ f: () throws -> Void) throws {
        lock.lock(); defer { lock.unlock() }
        try run("BEGIN")
        do { try f(); try run("COMMIT") } catch { _ = try? run("ROLLBACK"); throw error }
    }
}
