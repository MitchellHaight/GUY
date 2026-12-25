import AppKit
import ApplicationServices
import GuyCore
import ScreenCaptureKit

/// Reads the screen, only at the moment he's asked to: first through Accessibility, which gives words and no picture,
/// and only then one still picture of one window. Nothing is recorded and no picture touches the disk.
/// The order of reading and the browser switches follow OsmoDive (MIT, © 2026 Shrey Vaughn). See CREDITS.md.
enum Eyes {
    struct App { let pid: pid_t, name: String, bundle: String }
    struct Item { var thing: Thing; let el: AXUIElement; let box: CGRect }
    static var canRead: Bool { AXIsProcessTrusted() }
    static var canPicture: Bool { CGPreflightScreenCaptureAccess() }
    static func askToRead() { _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary) }
    static var pointer: CGPoint { CGEvent(source: nil)?.location ?? .zero }

    /// The app you're using. If that's GUY himself, the one right behind him.
    @MainActor static func front() -> App? {
        if let a = NSWorkspace.shared.frontmostApplication, a.processIdentifier != getpid() { return App(pid: a.processIdentifier, name: a.localizedName ?? "this app", bundle: a.bundleIdentifier ?? "") }
        return windows().first.flatMap { NSRunningApplication(processIdentifier: $0.pid) }.map { App(pid: $0.processIdentifier, name: $0.localizedName ?? "this app", bundle: $0.bundleIdentifier ?? "") }
    }
    /// Front to back. Owners and places only.
    static func windows() -> [(pid: pid_t, rect: CGRect)] {
        ((CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []).compactMap { w in
            guard w[kCGWindowLayer as String] as? Int == 0, let p = w[kCGWindowOwnerPID as String] as? pid_t, p != getpid(), let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.width > 90, r.height > 60 else { return nil }
            return (p, r) }
    }

    // MARK: Words
    static func get(_ e: AXUIElement, _ k: String) -> AnyObject? { var v: AnyObject?; return AXUIElementCopyAttributeValue(e, k as CFString, &v) == .success ? v : nil }
    static func str(_ e: AXUIElement, _ k: String) -> String? { (get(e, k) as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
    static func el(_ e: AXUIElement, _ k: String) -> AXUIElement? { get(e, k).flatMap { CFGetTypeID($0) == AXUIElementGetTypeID() ? ($0 as! AXUIElement) : nil } }
    static func kids(_ e: AXUIElement) -> [AXUIElement] { get(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    static func box(_ e: AXUIElement) -> CGRect? {
        guard let p = get(e, kAXPositionAttribute), let s = get(e, kAXSizeAttribute), CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var o = CGPoint.zero, z = CGSize.zero; AXValueGetValue(p as! AXValue, .cgPoint, &o); AXValueGetValue(s as! AXValue, .cgSize, &z); return CGRect(origin: o, size: z)
    }
    static func app(_ p: pid_t) -> AXUIElement { let a = AXUIElementCreateApplication(p); AXUIElementSetMessagingTimeout(a, 0.4); return a }
    /// Browsers and Electron apps only describe their pages once something asks.
    static func wake(_ a: App) { AXUIElementSetAttributeValue(app(a.pid), (a.bundle.range(of: "chrome|brave|edge|vivaldi|opera|browser|spotify", options: [.regularExpression, .caseInsensitive]) != nil ? "AXEnhancedUserInterface" : "AXManualAccessibility") as CFString, kCFBooleanTrue) }
    static func window(_ a: App) -> AXUIElement? { let x = app(a.pid); return el(x, kAXFocusedWindowAttribute) ?? el(x, kAXMainWindowAttribute) }
    static func title(_ a: App) -> String { window(a).flatMap { str($0, kAXTitleAttribute) } ?? "" }
    static func selected(_ a: App) -> String {
        guard let f = el(app(a.pid), kAXFocusedUIElementAttribute), str(f, kAXSubroleAttribute) != kAXSecureTextFieldSubrole else { return "" }
        return str(f, kAXSelectedTextAttribute) ?? ""
    }
    /// What's under a point: its words, and whether it's something words can't describe.
    static func under(_ p: CGPoint, _ a: App) -> (text: String, picture: Bool) {
        var f: AXUIElement?, owner: pid_t = 0
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(p.x), Float(p.y), &f) == .success, var e = f, AXUIElementGetPid(e, &owner) == .success, owner == a.pid else { return ("", true) }
        var pic = false
        for i in 0..<5 {
            let role = str(e, kAXRoleAttribute) ?? ""; if role == kAXWindowRole || role == "AXWebArea" || role == kAXApplicationRole { break }
            if str(e, kAXSubroleAttribute) == kAXSecureTextFieldSubrole { return ("A password field", false) }
            if role == kAXImageRole || role == "AXCanvas" || role == "AXVideo" { pic = true }
            let t = i < 3 ? inside(e) : [str(e, kAXTitleAttribute), str(e, kAXDescriptionAttribute)].compactMap { $0 }.joined(separator: " ")
            if t.count > (pic ? 60 : 1) { return (String(t.prefix(3000)), pic) }
            guard let up = el(e, kAXParentAttribute) else { break }; e = up
        }
        return ("", true)
    }
    private static func inside(_ e: AXUIElement) -> String {
        var q = [e], out: [String] = [], n = 0
        while let x = q.popLast(), n < 120, out.count < 40 { n += 1
            if str(x, kAXSubroleAttribute) == kAXSecureTextFieldSubrole { continue }
            for s in [str(x, kAXValueAttribute), str(x, kAXTitleAttribute), str(x, kAXDescriptionAttribute)] { if let s, s.count > 1, !out.contains(s) { out.append(s) } }
            q += kids(x).prefix(40).reversed()
        }
        return out.joined(separator: " ")
    }
    /// The window's words, in reading order. Never what's typed in a password field.
    static func words(_ a: App, limit: Int = 120) -> String {
        guard let w = window(a) else { return "" }
        let f = box(w) ?? .infinite, end = Date().addingTimeInterval(0.7); var q = [w], out: [String] = [], had = Set<String>(), n = 0
        while let x = q.popLast(), n < 3000, out.count < limit, Date() < end { n += 1
            let role = str(x, kAXRoleAttribute) ?? ""; if str(x, kAXSubroleAttribute) == kAXSecureTextFieldSubrole || role == kAXMenuRole { continue }
            if n > 1, let b = box(x), b.width > 0, b.height > 0, !b.intersects(f) { continue }
            for s in [role == kAXStaticTextRole ? str(x, kAXValueAttribute) : nil, str(x, kAXTitleAttribute), str(x, kAXDescriptionAttribute)] { if let s, s.count > 1, had.insert(s).inserted { out.append(String(s.prefix(400))) } }
            q += kids(x).prefix(300).reversed()
        }
        return out.joined(separator: "\n")
    }
    private static let kinds = [kAXButtonRole: "button", kAXCheckBoxRole: "checkbox", kAXRadioButtonRole: "option", "AXLink": "link", kAXPopUpButtonRole: "menu", kAXMenuButtonRole: "menu", kAXMenuItemRole: "menu item", kAXMenuBarItemRole: "menu", kAXTextFieldRole: "field", kAXTextAreaRole: "text box", kAXComboBoxRole: "field", kAXRowRole: "row", kAXDisclosureTriangleRole: "arrow"]
    /// Everything in the front window that can be pressed or typed in, numbered.
    static func things(_ a: App, limit: Int = 160) -> [Item] {
        guard !Gate.vault(a.bundle), let w = window(a) else { return [] }
        let f = box(w) ?? .infinite, end = Date().addingTimeInterval(0.9); var q: [(AXUIElement, Bool)] = [(w, true)], i = 0, out: [Item] = []
        if let bar = el(app(a.pid), kAXMenuBarAttribute) { for m in kids(bar).dropFirst() { q.append((m, false)); if get(m, kAXSelectedAttribute) as? Bool == true { q += kids(m).flatMap(kids).map { ($0, false) } } } }
        while i < q.count, i < 3500, out.count < limit, Date() < end {
            let (x, inWin) = q[i]; i += 1
            let role = str(x, kAXRoleAttribute) ?? "", sub = str(x, kAXSubroleAttribute) ?? "", b = box(x)
            if inWin, i > 1, let b, b.width > 0, b.height > 0, !b.intersects(f) { continue }
            if var k = kinds[role], let b, b.width > 3, b.height > 3, get(x, kAXEnabledAttribute) as? Bool != false {
                if sub == kAXSecureTextFieldSubrole { k = "password" } else if sub == kAXSearchFieldSubrole { k = "search" } else if sub == "AXTabButton" { k = "tab" }
                var name = [kAXTitleAttribute, kAXDescriptionAttribute, "AXPlaceholderValue", kAXHelpAttribute].lazy.compactMap { str(x, $0) }.first { !$0.isEmpty } ?? ""
                if name.isEmpty, !["field", "text box", "search", "password"].contains(k) { name = String(inside(x).prefix(120)) }
                let v = k == "password" ? "" : ["field", "text box", "search", "checkbox"].contains(k) ? (get(x, kAXValueAttribute).map { "\($0)" } ?? "") : ""
                out.append(Item(thing: Thing(n: out.count + 1, kind: k, name: String(name.prefix(120)), value: String(v.prefix(200))), el: x, box: b))
            }
            if role == kAXMenuBarItemRole || role == kAXStaticTextRole { continue }
            q += (get(x, kAXVisibleRowsAttribute) as? [AXUIElement] ?? kids(x)).prefix(300).map { ($0, inWin) }
        }
        return out
    }
    static func focused(_ a: App) -> Thing? {
        guard let f = el(app(a.pid), kAXFocusedUIElementAttribute), let r = str(f, kAXRoleAttribute) else { return nil }
        let sub = str(f, kAXSubroleAttribute); return Thing(n: 0, kind: sub == kAXSecureTextFieldSubrole ? "password" : sub == kAXSearchFieldSubrole ? "search" : kinds[r] ?? "other", name: str(f, kAXTitleAttribute) ?? str(f, kAXDescriptionAttribute) ?? "")
    }

    // MARK: One picture
    /// One still of the window you're pointing at, with a ring where the pointer is. Password apps are refused.
    static func picture(_ a: App, at p: CGPoint?) async -> (Data, CGRect)? {
        guard canPicture, !Gate.vault(a.bundle), let c = try? await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true) else { return nil }
        let own = c.windows.filter { $0.owningApplication?.processID == a.pid && $0.frame.width > 90 && $0.frame.height > 60 }
        guard let w = own.first(where: { x in p.map { x.frame.contains($0) } ?? true }) ?? own.first else { return nil }
        let s = SCStreamConfiguration(), k = min(2, 1500 / max(w.frame.width, w.frame.height)); s.width = Int(w.frame.width * k); s.height = Int(w.frame.height * k); s.showsCursor = false
        guard var i = try? await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: w), configuration: s) else { return nil }
        if let p, w.frame.contains(p), let g = CGContext(data: nil, width: i.width, height: i.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) {
            let z = CGFloat(i.width) / w.frame.width, o = CGPoint(x: (p.x - w.frame.minX) * z, y: CGFloat(i.height) - (p.y - w.frame.minY) * z)
            g.draw(i, in: CGRect(x: 0, y: 0, width: i.width, height: i.height)); g.setLineWidth(5); g.setStrokeColor(CGColor(red: 1, green: 0.1, blue: 0.3, alpha: 1)); g.strokeEllipse(in: CGRect(x: o.x - 34, y: o.y - 34, width: 68, height: 68)); i = g.makeImage() ?? i
        }
        return NSBitmapImageRep(cgImage: i).representation(using: .jpeg, properties: [.compressionFactor: 0.72]).map { ($0, w.frame) }
    }

    enum Look { case got(Seen), none(String) }
    /// Selected words first, then what's under the pointer, then one picture.
    static func look(_ a: App, at p: CGPoint) async -> Look {
        if Gate.vault(a.bundle) { return .none("I don't look inside password apps.") }
        var s = Seen(from: a.name, what: ""), pic = true
        if canRead {
            wake(a); let t = title(a); if !t.isEmpty { s.from = "\(a.name), \(t.prefix(80))" }
            s.what = selected(a); if s.what.count > 1 { pic = false } else { let u = under(p, a); s.what = u.text; pic = u.picture }
            s.words = words(a)
        }
        if pic, canPicture { s.picture = await picture(a, at: p)?.0 }
        if s.what.isEmpty, s.picture == nil, s.words.isEmpty { return .none(canRead ? "I can't make out anything there. Allow Screen Recording for GUY and I can look at a picture of it." : "") }
        return .got(s)
    }
}
