import Foundation

/// When the notch opens under the pointer and when it closes again. Asked about ten times a second.
public struct Hover {
    public private(set) var open = false
    private var since: Date?, left: Date?, blocked = false
    public init() {}
    /// `on`: over the part that opens him. `near`: anywhere on him, give or take a little. `busy`: typing in him or holding the mouse button.
    /// Returns true when it changed.
    public mutating func follow(on: Bool, near: Bool, allowed: Bool = true, busy: Bool = false, now: Date) -> Bool {
        let was = open
        if open {
            if near || busy { left = nil } else if let l = left { if now.timeIntervalSince(l) > 0.35 { shut() } } else { left = now }
        } else if blocked { if !near { blocked = false } }
        else if allowed, on, !busy { if let s = since { if now.timeIntervalSince(s) > 0.14 { since = nil; open = true } } else { since = now } }
        else { since = nil }
        return open != was
    }
    public mutating func show() { open = true; left = nil; since = nil; blocked = false }
    public mutating func shut() { open = false; left = nil; since = nil }
    /// Sent away on purpose: he stays small until the pointer has been somewhere else.
    public mutating func rest() { shut(); blocked = true }
}
