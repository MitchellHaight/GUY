import Foundation

/// A calendar day in the person's own time zone, stored as "2026-12-24".
public struct Day: Hashable, Comparable, CustomStringConvertible {
    public let y: Int, m: Int, d: Int
    public init(y: Int, m: Int, d: Int) { self.y = y; self.m = m; self.d = d }
    public init(_ date: Date, cal: Calendar = .current) {
        let c = cal.dateComponents([.year, .month, .day], from: date); y = c.year!; m = c.month!; d = c.day!
    }
    public init?(_ s: String) {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]), (1...31).contains(p[2]) else { return nil }
        self.init(y: p[0], m: p[1], d: p[2])
        guard Day(start()) == self else { return nil }   // rejects 2026-02-31
    }
    public var description: String { String(format: "%04d-%02d-%02d", y, m, d) }
    public var month: String { String(format: "%04d-%02d", y, m) }
    public static func < (a: Day, b: Day) -> Bool { (a.y, a.m, a.d) < (b.y, b.m, b.d) }
    public func start(_ cal: Calendar = .current) -> Date { cal.date(from: DateComponents(year: y, month: m, day: d))! }
    public func adding(_ n: Int, cal: Calendar = .current) -> Day { Day(cal.date(byAdding: .day, value: n, to: start(cal))!, cal: cal) }
    public func days(to o: Day, cal: Calendar = .current) -> Int { cal.dateComponents([.day], from: start(cal), to: o.start(cal)).day! }
    public func at(_ hour: Int, _ minute: Int = 0, cal: Calendar = .current) -> Date { cal.date(bySettingHour: hour, minute: minute, second: 0, of: start(cal)) ?? start(cal) }
}

public enum Say {
    private static func f(_ t: String) -> DateFormatter { let x = DateFormatter(); x.locale = Locale(identifier: "en_US_POSIX"); x.dateFormat = t; return x }
    /// "3pm", "2:55pm"
    public static func time(_ d: Date) -> String {
        f(Calendar.current.component(.minute, from: d) == 0 ? "ha" : "h:mma").string(from: d).lowercased()
    }
    public static func hour(_ h: Int) -> String { let k = h % 24; return "\(k % 12 == 0 ? 12 : k % 12)\(k < 12 ? "am" : "pm")" }
    public static func span(_ h: Int) -> String {
        let a = h % 24, b = (h + 1) % 24
        return (a < 12) == (b < 12) ? "\(a % 12 == 0 ? 12 : a % 12) to \(hour(b))" : "\(hour(a)) to \(hour(b))"
    }
    public static func day(_ d: Day, today: Day) -> String {
        switch today.days(to: d) {
        case 0: return "today"
        case 1: return "tomorrow"
        case -1: return "yesterday"
        case 2...6: return f("EEEE").string(from: d.start())
        default: return f("MMMM d").string(from: d.start())
        }
    }
    public static func gap(_ s: TimeInterval) -> String {
        let m = Int((s / 60).rounded())
        if m < 1 { return "now" }
        if m < 60 { return "in \(m) minute\(m == 1 ? "" : "s")" }
        let h = m / 60, r = m % 60
        return "in \(h) hour\(h == 1 ? "" : "s")" + (r >= 5 ? " \(r)" : "")
    }
    /// The currency of the place the owner lives, written with a plain $ there. Others keep their full sign, like US$.
    public static var home: String { Locale.current.currency?.identifier ?? "USD" }
    public static func money(_ cents: Int, _ cur: String = home) -> String {
        let n = NumberFormatter(); n.numberStyle = .currency; n.currencyCode = cur; n.locale = Locale(identifier: "en_US")
        if cur == home, ["USD", "CAD", "AUD", "NZD"].contains(cur) { n.currencySymbol = "$" } else if cur == "USD" { n.currencySymbol = "US$" }
        if cents % 100 == 0 { n.maximumFractionDigits = 0 }
        return n.string(from: NSDecimalNumber(value: cents).dividing(by: 100)) ?? "\(cents)"
    }
    public static func minutes(_ m: Double) -> String {
        let t = Int(m.rounded()); return t < 60 ? "\(t) min" : "\(t / 60)h" + (t % 60 == 0 ? "" : " \(t % 60)m")
    }
    public static func pace(minutes: Double, meters: Double, metric: Bool) -> String? {
        guard meters > 0, minutes > 0 else { return nil }
        let s = Int((minutes * 60 / (meters / (metric ? 1000 : 1609.344))).rounded())
        return String(format: "%d:%02d a %@", s / 60, s % 60, metric ? "km" : "mile")
    }
    public static func distance(_ m: Double, metric: Bool) -> String {
        let v = m / (metric ? 1000 : 1609.344)
        return String(format: v < 10 ? "%.2f" : "%.1f", v).replacingOccurrences(of: #"\.?0+$"#, with: "", options: .regularExpression) + (metric ? " km" : " mi")
    }
    public static func monthName(_ ym: String) -> String {
        guard let d = Day(ym + "-01") else { return ym }
        return f("MMMM yyyy").string(from: d.start())
    }
}
