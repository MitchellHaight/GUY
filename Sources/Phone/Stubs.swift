import Foundation
import GuyCore
import UserNotifications

/// The phone doesn't read calendars. Meetings come from the Mac with everything else.
@MainActor final class CalendarLink { enum Source: String { case none, google, mac } }

/// Reminders and meetings, set as ordinary iPhone notifications so they arrive with the app closed and the Mac off.
@MainActor enum Bells {
    static func ask() { UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in } }
    static func set(_ g: Guy) {
        let c = UNUserNotificationCenter.current(), now = Date(); var all: [(String, Date, String)] = []
        for t in (try? g.store.openTasks()) ?? [] { if let r = t.remind, r > now { all.append(("task-\(t.id)", r, "You asked me to remind you. \(t.title).")) } }
        if g.pushy != .silent { for m in g.meetings where !m.allDay { let at = m.start.addingTimeInterval(-300); if at > now { all.append(("meeting-\(m.id)", at, "\(m.title) in 5 minutes.")) } } }
        c.removeAllPendingNotificationRequests()
        guard !all.isEmpty else { return }
        for (id, at, text) in all.sorted(by: { $0.1 < $1.1 }).prefix(60) {   // iOS keeps 64
            let n = UNMutableNotificationContent(); n.title = "GUY"; n.body = text; n.sound = .default
            c.add(UNNotificationRequest(identifier: id, content: n, trigger: UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: at), repeats: false)))
        }
    }
}
