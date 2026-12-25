import AppKit
import GuyCore
import Combine
import SwiftUI

final class HostView<V: View>: NSHostingView<V> { override func acceptsFirstMouse(for e: NSEvent?) -> Bool { true } }

/// Redraws everything from scratch when the look changes.
struct Dressed: ViewModifier { @ObservedObject var guy: Guy; func body(content: Content) -> some View { content.id(guy.theme).environment(\.colorScheme, .dark) } }

/// Core fills the screen with separate pieces; the others hang from the top of a small window.
struct Room: ViewModifier { @ObservedObject var guy: Guy; func body(content: Content) -> some View { content.padding(.top, guy.theme.wide ? 0 : 20) } }

@MainActor final class App: NSObject, NSApplicationDelegate {
    var guy: Guy!, host: PhoneHost!, notch: FloatPanel!, widget: FloatPanel!, widgetGlass: GlassView!, watch: Timer?, dragged: Any?, menu: NSStatusItem?
    let isle = Isle()
    var testDir: String?, drive: Drive?, errands: Errands?, services: Services?, arms: Hands?, look2 = HotKey(), over = Overhear(), rest: Timer?
    let nW: CGFloat = 780, nH: CGFloat = 760, wW: CGFloat = 460, wH: CGFloat = 850
    private var grab: (NSPoint, NSPoint)?, held: (id: String, from: NSPoint, was: CGSize, rect: CGRect, moved: Bool)?

    func applicationDidFinishLaunching(_ n: Notification) {
        do { guy = Guy(store: try Store(path: try testDir.map { $0 + "/guy.db" } ?? Store.defaultPath())) }
        catch { let a = NSAlert(); a.messageText = "GUY can't open his memory."; a.informativeText = error.localizedDescription; a.runModal(); NSApp.terminate(nil); return }
        host = PhoneHost(guy, test: testDir != nil)
        buildMenus(); buildNotch(); buildWidget()
        guy.openPanel = { [weak self] in self?.showNotch() }; guy.closePanel = { [weak self] in self?.hideNotch() }
        guy.openSettings = { [weak self] in self?.settings() }; guy.pointerInside = { [weak self] in self.map { $0.isle.over($0.pointer) } ?? false }; guy.onFull = { [weak self] in self?.showFull($0) }
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.placeNotch(); self?.placeWidget() } }
        // Clear parts of both windows let clicks through to whatever's underneath.
        let t = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { guard let s = self else { return }
            s.hover(); let i = s.inside(s.widget, s.widgetGlass); if s.widget.isVisible, NSEvent.pressedMouseButtons == 0, s.widget.ignoresMouseEvents == i { s.widget.ignoresMouseEvents = !i } } }
        RunLoop.main.add(t, forMode: .common); watch = t
        dragged = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp]) { [weak self] e in self?.drag(e) ?? e }
        let make = { [weak self] (s: Stage) in guard let s2 = self else { return }; s2.arms = Hands(s2.guy, s) }; make(testDir == nil ? RealStage() : FakeStage())
        guy.linkMail(); errands = Errands(guy); services = Services(guy); NSApp.servicesProvider = services
        guy.overheard = { [weak self] in self.flatMap { $0.over.on ? $0.over.words(300) : nil } }; guy.listenIn = { [weak self] in self?.listenIn($0) }
        over.onStop = { [weak self] _ in MainActor.assumeIsolated { self?.guy.say("I've lost the Mac's sound, so I've stopped listening in.") } }
        guy.showMemory = { [weak self] in self?.memory() }; guy.explain = { [weak self] in self?.explain() }; guy.follow = { [weak self] in self?.follow($0) }
        look2.pressed = { [weak self] in MainActor.assumeIsolated { self?.explain() } }; _ = look2.register(14, 0x0A00)   // Option+Shift+E
        guy.onTheme = { [weak self] in self?.dress() }; dress()
        if let t = testDir { drive = Drive(self, t); drive?.watch() }
        guy.begin()
    }
    func applicationWillTerminate(_ n: Notification) { over.stop(); errands?.end(); arms?.stop(quiet: true); host?.end(); guy?.end() }
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { guy.summon(); return false }

    private func panel(_ w: CGFloat, _ h: CGFloat) -> FloatPanel {
        let p = FloatPanel(contentRect: NSRect(x: 0, y: 0, width: w, height: h), styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        p.hidesOnDeactivate = false; p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.appearance = NSAppearance(named: .darkAqua); p.ignoresMouseEvents = true; p.isReleasedWhenClosed = false
        return p
    }
    private func inside(_ w: NSWindow, _ g: GlassView) -> Bool { let m = NSEvent.mouseLocation; return g.contains(CGPoint(x: m.x - w.frame.minX, y: w.frame.maxY - m.y)) }

    // MARK: The notch
    private func buildNotch() {
        notch = panel(nW, nH); notch.isFloatingPanel = true
        notch.level = .init(NSWindow.Level.statusBar.rawValue + 1)   // one above Clatt, so he isn't hidden behind it
        notch.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        notch.onEscape = { [weak self] in self?.guy.dismiss() }
        let h = HostView(rootView: Island(guy: guy, isle: isle).modifier(Dressed(guy: guy)).frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top))
        h.frame = NSRect(x: 0, y: 0, width: nW, height: nH); h.sizingOptions = []; h.safeAreaRegions = []; notch.contentView = h
        placeNotch(); notch.orderFrontRegardless()
    }
    private func placeNotch() {
        // No notch: a small tab in the middle of the menu bar instead.
        let p = Notch.place(), real = p.screen.safeAreaInsets.top > 0; isle.notch = real ? p.rect.size : CGSize(width: 24, height: max(24, p.screen.frame.maxY - p.screen.visibleFrame.maxY))
        notch.setFrame(NSRect(x: p.rect.midX - nW / 2, y: p.screen.frame.maxY - nH, width: nW, height: nH), display: true)
    }
    /// The pointer, measured from the middle of the notch's top edge.
    var pretend: CGPoint?   // test runs only
    var pointer: CGPoint { if let p = pretend { return p }; let m = NSEvent.mouseLocation; return CGPoint(x: m.x - notch.frame.midX, y: notch.frame.maxY - m.y) }
    private func hover() {
        let p = pointer, down = NSEvent.pressedMouseButtons != 0, near = isle.over(p, margin: 12), sharing = near && Isle.shared
        if guy.out { if isle.open { isle.shut() } }
        else { isle.follow(p, allowed: guy.opensOnHover, sharing: sharing, busy: down || notch.isKeyWindow && notch.firstResponder is NSTextView) { [guy] in Facts(guy!).urgent ?? .now } }
        let mine = guy.out || isle.open ? isle.over(p) : isle.ends(p, sharing: sharing)
        if !down, notch.ignoresMouseEvents == mine { notch.ignoresMouseEvents = !mine }
    }
    private func showNotch() { isle.shut(); notch.orderFrontRegardless(); notch.makeKey() }
    private func hideNotch() { isle.rest(); if notch.isKeyWindow { notch.resignKey() } }

    // MARK: The full view
    /// The floating pieces, over everything, until they're sent back to the notch.
    private func showFull(_ on: Bool) {
        isle.rest(); let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if on { placeWidget(); widget.alphaValue = still ? 1 : 0; widget.orderFrontRegardless() }
        NSAnimationContext.runAnimationGroup { c in c.duration = still ? 0 : on ? 0.22 : 0.14; widget.animator().alphaValue = on ? 1 : 0 } completionHandler: { [weak self] in MainActor.assumeIsolated { if self?.guy.full == false { self?.widget.orderOut(nil) } } }
    }

    // MARK: The pieces
    private func buildWidget() {
        widget = panel(wW, wH); widget.level = .floating; widget.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]; widget.becomesKeyOnlyIfNeeded = true
        let root = NSView(frame: NSRect(x: 0, y: 0, width: wW, height: wH)); root.wantsLayer = true
        let x = (wW - WidgetView.width) / 2, box = GlassView.Box(l: x, r: x + WidgetView.width, t: 20, b: 320)
        widgetGlass = GlassView(frame: root.bounds, rest: box, docked: false, fullWidth: WidgetView.width); root.addSubview(widgetGlass)
        let h = HostView(rootView: WidgetView(guy: guy, height: { [weak self] v in guard let s = self else { return }; s.widgetGlass.set(open: true, height: min(s.wH - 30, v)) }).modifier(Dressed(guy: guy)).modifier(Room(guy: guy)).frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top).modifier(Pieces(to: widgetGlass)))
        h.frame = root.bounds; widgetGlass.autoresizingMask = [.width, .height]; h.autoresizingMask = [.width, .height]; h.sizingOptions = []; h.safeAreaRegions = []; root.addSubview(h); widget.contentView = root
        placeWidget()
    }
    private func placeWidget() {
        // Pieces sit round the edge of the screen, clear of the menu bar and the Dock.
        if Look.theme.wide { widget.setFrame((NSScreen.screens.first ?? NSScreen.main!).visibleFrame, display: true); return }
        widget.setContentSize(NSSize(width: wW, height: wH))
        let d = UserDefaults.standard, saved = d.string(forKey: "widgetTop").map(NSPointFromString).map { NSPoint(x: $0.x, y: $0.y - wH) } ?? d.string(forKey: "widgetAt").map(NSPointFromString).map { NSPoint(x: $0.x, y: $0.y + 760 - wH) }
        if let s = saved, NSScreen.screens.contains(where: { $0.visibleFrame.contains(NSPoint(x: s.x + wW / 2, y: s.y + wH - 60)) }) { widget.setFrameOrigin(s); return }
        let f = (NSScreen.main ?? NSScreen.screens[0]).visibleFrame; widget.setFrameOrigin(NSPoint(x: f.maxX - wW + 6, y: f.maxY - wH))
    }
    /// Drag the widget by its top strip, where the clock is.
    private func drag(_ e: NSEvent) -> NSEvent? {
        guard e.window === widget else { return e }
        if Look.theme.wide { return carry(e) }
        switch e.type {
        case .leftMouseDown where Look.theme == .orbit: if let p = widgetGlass.piece(at: CGPoint(x: e.locationInWindow.x, y: wH - e.locationInWindow.y)), p.id == "date", e.locationInWindow.x < p.rect.maxX - 44 { grab = (NSEvent.mouseLocation, widget.frame.origin) }
        case .leftMouseDown: if e.locationInWindow.y > wH - (Look.theme == .halo ? 74 : 108), e.locationInWindow.x > (Look.theme == .halo ? 30 : Look.theme == .signal ? 170 : 130), e.locationInWindow.x < wW - 80 { grab = (NSEvent.mouseLocation, widget.frame.origin) }
        case .leftMouseDragged: if let (m, o) = grab { let p = NSEvent.mouseLocation; widget.setFrameOrigin(NSPoint(x: o.x + p.x - m.x, y: o.y + p.y - m.y)); return nil }
        default: if grab != nil { grab = nil; UserDefaults.standard.set(NSStringFromPoint(NSPoint(x: widget.frame.minX, y: widget.frame.maxY)), forKey: "widgetTop") }
        }
        return e
    }

    /// Pick up any one piece and put it somewhere else. A click still works as a click.
    private func carry(_ e: NSEvent) -> NSEvent? {
        let m = e.locationInWindow, at = CGPoint(x: m.x, y: widget.frame.height - m.y)
        switch e.type {
        case .leftMouseDown: held = widgetGlass.piece(at: at).flatMap { p in p.id == "pane" && at.y > p.rect.minY + 46 || p.id == "hour" && at.y > p.rect.minY + 30 ? nil : (p.id, m, guy.spots[Look.spot(p.id)] ?? .zero, p.rect, false) }
        case .leftMouseDragged:
            guard var h = held else { return e }
            if !h.moved, hypot(m.x - h.from.x, m.y - h.from.y) < 6 { return nil }
            h.moved = true; held = h; widgetGlass.stiff = true
            let z = widget.frame.size, dx = min(max(m.x - h.from.x, 6 - h.rect.minX), z.width - 6 - h.rect.maxX), dy = min(max(h.from.y - m.y, 6 - h.rect.minY), z.height - 6 - h.rect.maxY)
            guy.spots[Look.spot(h.id)] = CGSize(width: h.was.width + dx, height: h.was.height + dy); return nil
        default:
            guard let h = held else { return e }
            held = nil; guard h.moved else { return e }
            guy.keepSpots(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in self?.widgetGlass.stiff = false }
            // Let go somewhere far away, so the button underneath doesn't think it was clicked.
            return NSEvent.mouseEvent(with: .leftMouseUp, location: NSPoint(x: -9999, y: -9999), modifierFlags: e.modifierFlags, timestamp: e.timestamp, windowNumber: e.windowNumber, context: nil, eventNumber: e.eventNumber, clickCount: 1, pressure: 0)
        }
        return e
    }
    private var moved: [String] { guy.spots.keys.filter { Look.theme == .core ? !$0.contains(".") : $0.hasPrefix(Look.theme.rawValue + ".") } }
    @objc func tidy() { for k in moved { guy.spots[k] = nil }; guy.keepSpots() }

    /// Changes clothes, live.
    private func dress() {
        placeWidget(); widgetGlass.dress()
    }
    @objc func pickTheme(_ i: NSMenuItem) { if let t = (i.representedObject as? String).flatMap(Theme.init) { guy.theme = t } }

    // MARK: For test runs
    func where_() -> String { "notch window \(notch.isVisible ? "up" : "away") at \(notch.frame), level \(notch.level.rawValue); widget \(widget.isVisible ? "up" : "away") at \(widget.frame), level \(widget.level.rawValue)" }
    func shoot(_ p: String) { for (w, n) in [(notch!, "notch"), (widget!, "widget")] + (arms?.panels ?? []) where w.isVisible { Snapshots.shot(w.contentView!, "\(p)-\(n).png") } }

    // MARK: Menus
    private func buildMenus() {
        let m = NSMenu(), a = NSMenuItem(), am = NSMenu(); m.addItem(a); a.submenu = am
        am.addItem(withTitle: "Settings…", action: #selector(settings), keyEquivalent: ",").target = self; am.addItem(.separator()); am.addItem(withTitle: "Quit GUY", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let e = NSMenuItem(), em = NSMenu(title: "Edit"); m.addItem(e); e.submenu = em
        em.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z"); em.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x"); em.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c"); em.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v"); em.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let w = NSMenuItem(), wm = NSMenu(title: "Window"); m.addItem(w); w.submenu = wm; wm.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        NSApp.mainMenu = m
        let s = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength); s.button?.image = NSImage(systemSymbolName: "circle.hexagongrid.circle", accessibilityDescription: "GUY"); let sm = NSMenu(); sm.delegate = self; s.menu = sm; menu = s
    }
    func icon(_ on: Bool) { menu?.button?.image = NSImage(systemSymbolName: on ? "waveform.circle.fill" : "circle.hexagongrid.circle", accessibilityDescription: on ? "GUY, hands-free on" : "GUY") }
    @objc func settings() { if guy.out { guy.dismiss() }; Win.show("settings", "GUY settings", SettingsView(guy: guy, host: host)) }
    @objc func memory() { if guy.out, guy.mood == .idle { guy.dismiss() }; Win.show("memory", "What GUY remembers", Form { MemoryList(guy: guy) }.formStyle(.grouped).frame(width: 560, height: 480)) }
    /// Looks once at what you've selected or what's under the pointer, and says what it is.
    @objc func explain() {
        let p = Eyes.pointer; guard let a = Eyes.front() else { return }
        if !guy.out { guy.summon() }; guy.hush(); guy.ears.stop(); guy.mood = .thinking; guy.store.nextGroup()
        Task { switch await Eyes.look(a, at: p) {
            case .got(let s): guy.explainIt(s)
            case .none(let w) where !w.isEmpty: guy.say(w)
            case .none: if testDir == nil { Eyes.askToRead() }; guy.say("I can't see your screen yet. Turn GUY on under Accessibility, in Privacy and Security. Until then, select some text, right-click, and pick Services, then Ask GUY what this is.") } }
    }
    /// Explains whatever the pointer rests on, until you say stop.
    func follow(_ on: Bool) {
        rest?.invalidate(); rest = nil; guy.following = on; guard on else { guy.say("Alright, I'll stop."); return }
        guard Eyes.canRead else { guy.following = false; explain(); return }
        guy.say("Point at things. I'll keep it short."); var last = "", was = Eyes.pointer, still = Date()
        rest = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in MainActor.assumeIsolated { guard let s = self else { return }
            let p = Eyes.pointer; if hypot(p.x - was.x, p.y - was.y) > 6 { was = p; still = Date(); return }
            guard Date().timeIntervalSince(still) > 1.1, s.guy.mood != .thinking, s.guy.mood != .speaking, !s.guy.pointerInside(), let a = Eyes.front() else { return }
            still = .distantFuture; Task { if case .got(let x) = await Eyes.look(a, at: p), s.guy.following { let k = x.what.isEmpty ? "\(Int(p.x / 60)),\(Int(p.y / 60))" : x.what; if k != last { last = k; if !s.guy.out { s.guy.summon() }; s.guy.ears.stop(); s.guy.explainIt(x) } }; still = Date() }
        } }
    }
    /// The Mac's own sound, turned into words here, until told to stop or an hour has gone.
    func listenIn(_ on: Bool) {
        guard on else { over.stop(); guy.say("Stopped listening in. I've forgotten what I heard."); return }
        Task { do { try await over.start(sound: testDir == nil); guy.say("I'm following. Ask me what they just said whenever you like."); DispatchQueue.main.asyncAfter(deadline: .now() + 3600) { [weak self] in self?.over.stop() } }
            catch { guy.say("I need Screen and System Audio Recording for that. Turn GUY on under System Settings, Privacy and Security.") } }
    }
    @objc func flipHands() { if !guy.out { guy.summon() }; guy.hands(!guy.wakeOn) }
    @objc func flipOver() { if !guy.out { guy.summon() }; guy.ears.stop(); listenIn(!over.on) }
    @objc func call() { guy.summon() }
    @objc func flipFull() { guy.full.toggle() }
}
extension App: NSMenuDelegate {
    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        for (t, a, on) in [("Talk to GUY  \(guy.keyLabel)", #selector(call), false), ("What's this?  ⌥⇧E", #selector(explain), false), ("Hands-free", #selector(flipHands), guy.wakeOn), ("Listen in on what's playing", #selector(flipOver), over.on), ("Full view", #selector(flipFull), guy.full), ("Settings…", #selector(settings), false)] { let i = m.addItem(withTitle: t, action: a, keyEquivalent: ""); i.target = self; i.state = on ? .on : .off }
        let l = NSMenuItem(title: "Look", action: nil, keyEquivalent: ""), lm = NSMenu(); l.submenu = lm; m.insertItem(l, at: 5)
        for t in Theme.allCases { let i = lm.addItem(withTitle: t.title, action: #selector(pickTheme), keyEquivalent: ""); i.target = self; i.representedObject = t.rawValue; i.state = Look.theme == t ? .on : .off }
        if guy.full, Look.theme.wide, !moved.isEmpty { m.insertItem(withTitle: "Put the pieces back", action: #selector(tidy), keyEquivalent: "", at: 5).target = self }
        m.addItem(.separator()); m.addItem(withTitle: "Quit GUY", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }
}

let args = CommandLine.arguments
if args.count > 2, args[1] == "--snapshots" { MainActor.assumeIsolated { Snapshots.run(to: args[2]) }; exit(0) }
if args.count > 2, args[1] == "--icon" { MainActor.assumeIsolated { Snapshots.icon(to: args[2]) }; exit(0) }
MainActor.assumeIsolated {
    let app = NSApplication.shared, d = App(); app.delegate = d; if args.count > 2, args[1] == "--test" { d.testDir = args[2] }; app.setActivationPolicy(.regular)
    withExtendedLifetime(d) { app.run() }
}
