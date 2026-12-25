import Foundation

public struct Meeting: Codable, Identifiable, Equatable {
    public let id: String; public let title: String; public let start: Date; public let end: Date; public let allDay: Bool
    public let place: String?; public let link: URL?
    /// Who else is coming, by name where there is one.
    public var people: [String]?
    public init(id: String, title: String, start: Date, end: Date, allDay: Bool = false, place: String? = nil, link: URL? = nil, people: [String]? = nil) {
        self.people = people
        self.id = id; self.title = title; self.start = start; self.end = end; self.allDay = allDay; self.place = place; self.link = link }
    public func overlap(_ a: Date, _ b: Date) -> TimeInterval { max(0, min(end, b).timeIntervalSince(max(start, a))) }

    public static func next(_ all: [Meeting], now: Date) -> Meeting? { all.filter { !$0.allDay && $0.start > now }.min { $0.start < $1.start } }
    public static func current(_ all: [Meeting], now: Date) -> Meeting? { all.filter { !$0.allDay && $0.start <= now && $0.end > now }.max { $0.start < $1.start } }

    /// Reads one page of Google Calendar's events list. Cancelled events and ones the owner declined are left out.
    public static func google(_ data: Data) throws -> (items: [Meeting], next: String?) {
        guard let j = try JSONSerialization.jsonObject(with: data) as? [String: Any], let items = j["items"] as? [[String: Any]] else { throw DBError(description: "Google sent something that isn't a calendar.") }
        let iso = ISO8601DateFormatter(), frac = ISO8601DateFormatter(); frac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let out: [Meeting] = items.compactMap { e in
            guard e["status"] as? String != "cancelled", let id = e["id"] as? String, let s = e["start"] as? [String: Any], let f = e["end"] as? [String: Any] else { return nil }
            let mine = (e["attendees"] as? [[String: Any]])?.first { $0["self"] as? Bool == true }
            if mine?["responseStatus"] as? String == "declined" { return nil }
            let who = (e["attendees"] as? [[String: Any]])?.filter { $0["self"] as? Bool != true && $0["resource"] as? Bool != true }.compactMap { $0["displayName"] as? String ?? $0["email"] as? String }
            let title = e["summary"] as? String ?? "Untitled event", link = (e["hangoutLink"] as? String).flatMap { URL(string: $0) }
            if let a = (s["date"] as? String).flatMap({ Day($0) }), let b = (f["date"] as? String).flatMap({ Day($0) }) {
                return Meeting(id: id, title: title, start: a.start(), end: b.start(), allDay: true, place: e["location"] as? String, link: link, people: who)
            }
            func when(_ x: [String: Any]) -> Date? { (x["dateTime"] as? String).flatMap { iso.date(from: $0) ?? frac.date(from: $0) } }
            guard let a = when(s), let b = when(f) else { return nil }
            return Meeting(id: id, title: title, start: a, end: b, place: e["location"] as? String, link: link, people: who)
        }
        return (out, j["nextPageToken"] as? String)
    }
}
