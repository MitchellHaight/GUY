import Foundation

/// One business's figure for a month, with the working shown.
public struct IncomeLine: Codable, Equatable { public let business: Business; public let cents: Int?; public let working: String
    public init(business: Business, cents: Int?, working: String) { self.business = business; self.cents = cents; self.working = working } }
public struct IncomeReport: Codable, Equatable {
    /// No business has a single amount behind it, so there's nothing to agree on yet.
    public var empty: Bool { lines.allSatisfy { $0.working == "nothing logged" } }
    public let month: String; public let lines: [IncomeLine]
    public init(month: String, lines: [IncomeLine]) { self.month = month; self.lines = lines }
    /// Per currency: different currencies are never added together.
    public var totals: [(currency: String, cents: Int)] {
        Dictionary(grouping: lines.filter { $0.cents != nil }, by: \.business.currency).map { ($0.key, $0.value.reduce(0) { $0 + $1.cents! }) }.sorted { $0.0 < $1.0 }
    }
    public var missing: [IncomeLine] { lines.filter { $0.cents == nil } }
    public var working: String { lines.map { "\($0.business.name): \($0.working)" }.joined(separator: "\n") }
    public static func == (a: IncomeReport, b: IncomeReport) -> Bool { a.month == b.month && a.lines == b.lines }
}

public enum Income {
    /// "$1,234.50", "1.234,50", "(20.00)", "-5" to cents. Nil if it isn't a plain amount.
    public static func cents(_ raw: String) -> Int? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var neg = false
        if s.hasPrefix("("), s.hasSuffix(")") { neg = true; s = String(s.dropFirst().dropLast()) }
        s = s.replacingOccurrences(of: #"(?:US|CA|AU?|NZ|C)?[$€£¥]|\s|USD|EUR|GBP|CAD|AUD|NZD"#, with: "", options: .regularExpression)
        if s.hasPrefix("-") { neg.toggle(); s.removeFirst() } else if s.hasPrefix("+") { s.removeFirst() }
        if let c = s.lastIndex(of: ","), s.distance(from: c, to: s.endIndex) <= 3, !(s.lastIndex(of: ".").map { $0 > c } ?? false) {
            s = s.replacingOccurrences(of: ".", with: ""); s = s.replacingOccurrences(of: ",", with: ".")
        } else { s = s.replacingOccurrences(of: ",", with: "") }
        guard s.range(of: #"^\d+(\.\d+)?$|^\.\d+$"#, options: .regularExpression) != nil, let d = Decimal(string: s) else { return nil }
        var x = d * 100, r = Decimal(); NSDecimalRound(&r, &x, 0, .plain)
        let v = NSDecimalNumber(decimal: r).intValue
        return neg ? -v : v
    }
    public static func csv(_ text: String) -> [[String]] {
        var rows: [[String]] = [], row: [String] = [], f = "", q = false
        let c = Array(text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")); var i = 0
        while i < c.count {
            let ch = c[i]
            if q { if ch == "\"" { if i + 1 < c.count, c[i + 1] == "\"" { f.append("\""); i += 1 } else { q = false } } else { f.append(ch) } }
            else if ch == "\"" { q = true } else if ch == "," { row.append(f); f = "" }
            else if ch == "\n" { row.append(f); if row != [""] { rows.append(row) }; row = []; f = "" } else { f.append(ch) }
            i += 1
        }
        row.append(f); if row != [""] { rows.append(row) }
        return rows
    }
    static func slashed(_ s: String) -> [Int]? { let p = s.trimmingCharacters(in: .whitespaces).split(separator: " ").first?.split(separator: "/").compactMap { Int($0) } ?? []; return p.count == 3 && p[0] < 32 ? p : nil }
    static func day(_ s: String, dayFirst: Bool = false) -> Day? {
        let t = s.trimmingCharacters(in: .whitespaces)
        if let d = Day(String(t.prefix(10))) { return d }
        guard let p = slashed(t) else { return nil }
        return Day("\(p[2] < 100 ? 2000 + p[2] : p[2])-\(p[dayFirst ? 1 : 0])-\(p[dayFirst ? 0 : 1])")
    }
    /// Adds up a spreadsheet export's money column for one month. Finds the columns by name, and says what it did.
    public static func sumCSV(_ text: String, column: String, month: String) -> (cents: Int?, working: String) {
        let r = csv(text)
        guard let head = r.first?.map({ $0.trimmingCharacters(in: .whitespaces).lowercased() }) else { return (nil, "The file is empty.") }
        guard let di = head.firstIndex(where: { $0.contains("date") }) ?? head.firstIndex(of: "day") else { return (nil, "I can't find a date column.") }
        let want = column.lowercased()
        guard let ai = head.firstIndex(of: want) ?? ["net", "amount", "total", "income", "revenue"].lazy.compactMap({ w in head.firstIndex { $0.contains(w) } }).first
        else { return (nil, "I can't find a column called \(column).") }
        // 03/12 could be March 12 or 3 December. The whole file settles it; if it can't, say which way it was read.
        let sl = r.dropFirst().compactMap { $0.count > di ? slashed($0[di]) : nil }, dayFirst = sl.contains { $0[0] > 12 } && !sl.contains { $0[1] > 12 }
        let unsure = !sl.isEmpty && !dayFirst && !sl.contains { $0[1] > 12 }
        var sum = 0, n = 0, bad = 0
        for row in r.dropFirst() {
            guard row.count > max(di, ai), let d = day(row[di], dayFirst: dayFirst) else { bad += 1; continue }
            guard d.month == month else { continue }
            guard let c = cents(row[ai]) else { bad += 1; continue }
            sum += c; n += 1
        }
        return (sum, "\(n) row\(n == 1 ? "" : "s") from the \(head[ai]) column" + (bad > 0 ? ", and \(bad) I couldn't read" : "") + (unsure ? ". I read 3/12 as March 12" : ""))
    }
    /// Walks "data.total" or "items.0.net" through a JSON reply.
    public static func json(_ data: Data, path: String) -> Int? {
        var v: Any? = try? JSONSerialization.jsonObject(with: data, options: .fragmentsAllowed)
        for k in path.split(separator: ".") { v = (v as? [String: Any])?[String(k)] ?? Int(k).flatMap { i in (v as? [Any]).flatMap { $0.indices.contains(i) ? $0[i] : nil } } }
        if let s = v as? String { return cents(s) }
        if let n = v as? NSNumber { return cents(n.stringValue) }
        return nil
    }
    /// A confirmed month whose rows have changed since. Returns what it adds up to now.
    public static func drift(_ c: ConfirmedMonth, _ r: IncomeReport) -> Int? {
        let now = r.totals.first { $0.currency == c.currency }?.cents ?? 0
        return now == c.cents ? nil : now
    }
}
