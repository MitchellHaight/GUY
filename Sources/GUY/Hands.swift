import AppKit
import Combine
import ApplicationServices
import GuyCore
import SwiftUI

/// The screen he works on. The real one, or a made-up one when the app is being tested.
@MainActor protocol Stage: AnyObject {
    var ready: String? { get }   // nil when he can work, otherwise what's missing
    func now() async -> Scene
    func open(_ name: String) async -> Bool
    func quit(_ name: String) -> Bool
    func web(_ u: URL) async
    func click(_ n: Int, times: Int) async -> Bool
    func at(_ p: CGPoint, times: Int, right: Bool)
    func type(_ s: String) async
    func keys(_ k: [String])
    func scroll(_ n: Int)
    func media(_ m: Move.Media)
    func picture() async -> (Data, CGRect)?
}
struct Scene { var app = "", bundle = "", title = "", things: [Thing] = [], words = "", focus: Thing? }

/// Your real Mac, through Accessibility.
@MainActor final class RealStage: Stage {
    static let tag: Int64 = 0x47555930   // on every event he makes, so they're never taken for yours
    private var items: [Eyes.Item] = []
    var boxes: [(Int, CGRect)] { items.map { ($0.thing.n, $0.box) } }
    var ready: String? { Eyes.canRead ? nil : "I can open things, but to click and type I need Accessibility. Turn GUY on under System Settings, Privacy & Security, Accessibility." }
    func now() async -> Scene {
        guard let a = Eyes.front() else { return Scene() }; Eyes.wake(a)
        let r = await Task.detached { (Eyes.title(a), Eyes.things(a), Gate.vault(a.bundle) ? "" : Eyes.words(a, limit: 70), Eyes.focused(a)) }.value; items = r.1
        return Scene(app: a.name, bundle: a.bundle, title: r.0, things: r.1.map(\.thing), words: r.2, focus: r.3)
    }
    private static func find(_ n: String) -> URL? {
        let k = n.lowercased(), other = ["settings": "system settings", "chrome": "google chrome", "vs code": "visual studio code", "word": "microsoft word", "excel": "microsoft excel"], want = other[k] ?? k, home = NSHomeDirectory()
        if want == "finder" { return URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app") }
        if ["desktop", "downloads", "documents", "pictures", "movies"].contains(want.replacingOccurrences(of: " folder", with: "")) { return URL(fileURLWithPath: home + "/" + want.replacingOccurrences(of: " folder", with: "").capitalized) }
        if want == "browser" { return NSWorkspace.shared.urlForApplication(toOpen: URL(string: "https://example.com")!) }
        let all = ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities", home + "/Applications", "/System/Cryptexes/App/System/Applications"].flatMap { d in ((try? FileManager.default.contentsOfDirectory(atPath: d)) ?? []).filter { $0.hasSuffix(".app") }.map { URL(fileURLWithPath: d + "/" + $0) } }
        let name = { (u: URL) in u.deletingPathExtension().lastPathComponent.lowercased() }
        if let u = all.first(where: { name($0) == want }) { return u }
        let near = all.filter { name($0).hasPrefix(want + " ") || name($0).hasSuffix(" " + want) }; return near.count == 1 ? near[0] : nil
    }
    func open(_ n: String) async -> Bool {
        guard let u = Self.find(n) else { return false }; let c = NSWorkspace.OpenConfiguration(); c.activates = true
        if u.pathExtension != "app" { return NSWorkspace.shared.open(u) }
        guard let a = try? await NSWorkspace.shared.openApplication(at: u, configuration: c) else { return false }
        for _ in 0..<60 where !a.isActive { try? await Task.sleep(for: .milliseconds(50)) }; return true
    }
    func quit(_ n: String) -> Bool { NSWorkspace.shared.runningApplications.first { $0.localizedName?.lowercased() == n.lowercased() && $0.processIdentifier != getpid() }?.terminate() ?? false }
    func web(_ u: URL) async { NSWorkspace.shared.open(u); try? await Task.sleep(for: .milliseconds(900)) }
    func click(_ n: Int, times: Int) async -> Bool {
        guard let i = items.first(where: { $0.thing.n == n }) else { return false }
        // Read it again first, so something that moved or changed its name never gets the click.
        guard let b = Eyes.box(i.el), b.width > 1 else { return false }
        let name = [kAXTitleAttribute, kAXDescriptionAttribute].lazy.compactMap { Eyes.str(i.el, $0) }.first { !$0.isEmpty }; if let name, !i.thing.name.isEmpty, !i.thing.name.hasPrefix(name.prefix(40)), !name.hasPrefix(i.thing.name.prefix(40)) { return false }
        if ["field", "text box", "search"].contains(i.thing.kind) { AXUIElementSetAttributeValue(i.el, kAXFocusedAttribute as CFString, kCFBooleanTrue); at(CGPoint(x: b.midX, y: b.midY), times: 1, right: false); return true }
        if times == 1, AXUIElementPerformAction(i.el, kAXPressAction as CFString) == .success { return true }
        at(CGPoint(x: b.midX, y: b.midY), times: times, right: false); return true
    }
    private func post(_ e: CGEvent?) { e?.setIntegerValueField(.eventSourceUserData, value: Self.tag); e?.post(tap: .cghidEventTap) }
    func at(_ p: CGPoint, times: Int, right: Bool) {
        for n in 1...max(1, times) { for t in right ? [CGEventType.rightMouseDown, .rightMouseUp] : [.leftMouseDown, .leftMouseUp] { let e = CGEvent(mouseEventSource: nil, mouseType: t, mouseCursorPosition: p, mouseButton: right ? .right : .left); e?.flags = []; e?.setIntegerValueField(.mouseEventClickState, value: Int64(n)); post(e) } }
    }
    func type(_ s: String) async {
        var g: [UInt16] = []
        func flush() { guard !g.isEmpty else { return }; for d in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: d); e?.flags = []; e?.keyboardSetUnicodeString(stringLength: g.count, unicodeString: g); post(e) }; g = [] }
        for c in s { let u = Array(String(c).utf16); if g.count + u.count > 16 { if Task.isCancelled { return }; flush(); try? await Task.sleep(for: .milliseconds(5)) }; g += u }
        if !Task.isCancelled { flush() }
    }
    static let codes: [String: CGKeyCode] = ["a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "1": 18, "2": 19, "3": 20, "4": 21, "6": 22, "5": 23, "=": 24, "9": 25, "7": 26, "-": 27, "8": 28, "0": 29, "]": 30, "o": 31, "u": 32, "[": 33, "i": 34, "p": 35, "return": 36, "l": 37, "j": 38, "k": 40, ";": 41, ",": 43, "/": 44, "n": 45, "m": 46, ".": 47, "tab": 48, "space": 49, "`": 50, "delete": 51, "escape": 53, "home": 115, "pageup": 116, "end": 119, "pagedown": 121, "left": 123, "right": 124, "down": 125, "up": 126]
    func keys(_ k: [String]) {
        guard let l = k.last, let c = Self.codes[l] else { return }; let m: [String: CGEventFlags] = ["cmd": .maskCommand, "ctrl": .maskControl, "option": .maskAlternate, "shift": .maskShift]
        for d in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: c, keyDown: d); e?.flags = k.dropLast().reduce(into: []) { $0.formUnion(m[$1] ?? []) }; post(e) }
    }
    /// The same signal as the media keys on the keyboard, so it works with whatever is playing.
    func media(_ m: Move.Media) {
        for d in [0xA, 0xB] { post(NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(d << 8)), timestamp: 0, windowNumber: 0, context: nil, subtype: 8, data1: m.rawValue << 16 | d << 8, data2: -1)?.cgEvent) }
    }
    func scroll(_ n: Int) { let e = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: Int32(n), wheel2: 0, wheel3: 0); post(e) }
    func picture() async -> (Data, CGRect)? { guard let a = Eyes.front() else { return nil }; return await Eyes.picture(a, at: nil) }
}

/// Hands-free: does things on the Mac when told. Every single step passes the Gate first.
@MainActor final class Hands {
    let guy: Guy, stage: Stage; private let brain = Brain(); private var job: Task<Void, Never>?, waiting: (verb: String, what: String, go: CheckedContinuation<Bool, Never>)?, answer: CheckedContinuation<String?, Never>?
    private var monitors: [Any] = [], lastUse = Date(), clock: Timer?, tags: NSPanel?, grid: CGRect?, numbered = false, refused = false, sign: NSPanel?, outside: AnyCancellable?
    var working: Bool { job != nil }
    private(set) var steps: [String] = []
    init(_ g: Guy, _ s: Stage) {
        guy = g; stage = s
        outside = g.$out.removeDuplicates().sink { [weak self] _ in DispatchQueue.main.async { self?.mark() } }   // while he's out, his own card says it
        g.hands = { [weak self] in self?.turn($0) }; g.command = { [weak self] in self?.heard($0) ?? false }
        g.useMac = { [weak self] in self?.start($0) ?? false }
        g.ears.sure = { [weak self] t in guard let s = self, s.guy.wakeOn, let m = Moves.parse(t, numbered: s.numbered || s.grid != nil) else { return false }; switch m { case .open, .quit, .type, .search, .click: return false; default: return true } }
        // His own voice comes out of the speakers, so the word only counts when he isn't the one saying it.
        g.ears.onStop = { [weak self] in guard let s = self, !(s.guy.voice.speaking && s.guy.reply.range(of: #"\bstop"#, options: [.regularExpression, .caseInsensitive]) != nil) else { return }; s.stop() }
        g.ears.busy = { [weak self] in self?.working ?? false }; g.attend = { [weak self] in self?.waiting != nil || self?.answer != nil }
    }
    func turn(_ on: Bool) {
        guard on != guy.wakeOn else { guy.say(on ? "It's already on." : "It's already off."); return }
        guy.wakeOn = on; lastUse = Date(); clock?.invalidate(); clock = nil; if !on { stop(quiet: true); hideTags() }
        else { clock = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in MainActor.assumeIsolated { guard let s = self else { return }; if s.guy.out || s.working { s.lastUse = Date() } else if Date().timeIntervalSince(s.lastUse) > 1800 { s.guy.wakeOn = false; s.clock?.invalidate(); s.hideTags(); s.mark() } } } }
        mark()
        guy.say(on ? "Hands-free is on. Say \(guy.phrase), then tell me what to do. Say stop and I stop." + (stage.ready.map { " " + $0 } ?? "") : "Hands-free is off. The mic's closed until you press the key.")
    }
    /// True when it was something for his hands.
    private func heard(_ t: String) -> Bool {
        lastUse = Date()
        if let w = waiting {
            if Gate.half(t, to: w.verb) { tell("Say the whole thing, so I know you mean it. \u{201C}Yes, \(w.verb).\u{201D}", mood: .pushing); return true }
            waiting = nil; w.go.resume(returning: Gate.agreed(t, to: w.verb)); return true
        }
        if let a = answer { answer = nil; a.resume(returning: t); return true }
        guard guy.wakeOn, let m = Moves.parse(t, numbered: numbered || grid != nil) else { return false }
        if m == .stop { stop(); return true }
        quick(m, t); return true
    }
    func stop(quiet: Bool = false) {
        let was = working || waiting != nil; job?.cancel(); job = nil; brain.cancel(); unwatch()
        waiting?.go.resume(returning: false); waiting = nil; answer?.resume(returning: nil); answer = nil; guy.hush()
        mark(); if !quiet { was ? guy.say("Stopped.") : guy.dismiss() }
    }
    /// Speaks, coming out of the notch first if he'd gone back in.
    private func tell(_ t: String, mood: Mood = .speaking) { guy.out ? guy.say(t, mood: mood) : guy.come(t, card: .none, mood: mood) }
    /// Touch the mouse, or press a key, and he lets go at once.
    private func watchForOwner() {
        unwatch(); let f: (NSEvent) -> Void = { [weak self] e in if e.cgEvent?.getIntegerValueField(.eventSourceUserData) != RealStage.tag { MainActor.assumeIsolated { self?.stop() } } }
        for m in [NSEvent.EventTypeMask.leftMouseDown, .rightMouseDown, .keyDown, .mouseMoved] { if let x = NSEvent.addGlobalMonitorForEvents(matching: m, handler: m == .mouseMoved ? { e in if hypot(e.deltaX, e.deltaY) > 14 { f(e) } } : f) { monitors.append(x) } }
    }
    private func unwatch() { monitors.forEach(NSEvent.removeMonitor); monitors = [] }

    // MARK: The quick ones
    private func quick(_ m: Move, _ said: String) {
        refused = false
        let mine = Task { @MainActor in
            var ok = true, words: String?
            if case .open(let n) = m { ok = await stage.open(n); if !ok { job = nil; guy.think(said); return } }
            else if case .search(let q) = m { var u = URLComponents(string: "https://www.google.com/search")!; u.queryItems = [.init(name: "q", value: q)]; await stage.web(u.url!) }
            else if case .quit(let n) = m { ok = await pass(.ask(verb: "quit", what: "quit \(Gate.clean(n))")); if ok { ok = stage.quit(n); if !ok { words = "\(n) isn't open." } } else { words = "Left it open." } }
            else if let bad = stage.ready { ok = false; words = bad }
            else {
                let s = await stage.now()
                switch m {
                case .keys(let k): ok = await pass(Gate.keys(k, on: s.focus, bundle: s.bundle)); if ok { stage.keys(k) }
                case .media(let k): stage.media(k)
                case .scroll(let n): stage.scroll(n)
                case .type(let t): ok = await pass(Gate.type(t, into: s.focus, bundle: s.bundle)); if ok { await stage.type(t) }
                case .click(let n):
                    let k = n.lowercased(), l = s.things.filter { $0.name.lowercased() == k }, x = l.isEmpty ? s.things.filter { $0.name.lowercased().contains(k) } : l
                    if x.isEmpty { ok = false; words = "I can't see \(n). Say show numbers." } else if x.count > 1 { ok = false; words = "There are \(x.count) of those. Say the number."; showTags(Set(x.map(\.n))) } else { ok = await press(x[0], s) }
                case .number(let n):
                    if let g = grid { let w = g.width / 3, h = g.height / 3; if (1...9).contains(n) { showGrid(CGRect(x: g.minX + CGFloat((n - 1) % 3) * w, y: g.minY + CGFloat((n - 1) / 3) * h, width: w, height: h)) } }
                    else if let x = s.things.first(where: { $0.n == n }) { hideTags(); ok = await press(x, s) } else { ok = false; words = "There's no \(n)." }
                case .pointer(let t): let p = grid.map { CGPoint(x: $0.midX, y: $0.midY) } ?? Eyes.pointer; hideTags(); ok = await pass(.ask(verb: "click", what: "click there"), if: Gate.vault(s.bundle)); if ok { stage.at(p, times: abs(t), right: t < 0) }
                case .numbers(let on): on ? showTags(nil) : hideTags()
                case .grid(let on): if on { showGrid(CGDisplayBounds(CGMainDisplayID())) } else { hideTags() }
                default: break
                }
            }
            guard !Task.isCancelled else { return }; job = nil
            if let w = words { guy.say(w) } else if ok { guy.quickDone() } else { guy.say("Left it.") }
        }
        job = mine
    }
    private func press(_ t: Thing, _ s: Scene) async -> Bool { guard await pass(Gate.click(t, bundle: s.bundle, title: s.title)) else { return false }; return await stage.click(t.n, times: 1) }
    /// Asks out loud when the Gate says to, and waits for "yes" with the exact word.
    private func pass(_ g: Gate.Answer, if need: Bool = true) async -> Bool {
        guard need else { return true }
        switch g {
        case .go: return true
        case .never(let w): tell(w); return false
        case .ask(let v, let what):
            unwatch(); defer { mark(); if job != nil, steps.count > 0 { watchForOwner() } }
            let ok = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in waiting = (v, what, c); guy.pending = .none; mark(); tell("I'm about to \(what). Say \u{201C}yes, \(v)\u{201D} and I will.", mood: .pushing)
                DispatchQueue.main.asyncAfter(deadline: .now() + 45) { [weak self] in if let w = self?.waiting, w.what == what { self?.waiting = nil; w.go.resume(returning: false) } } }
            if !ok { refused = true }; return ok
        }
    }

    // MARK: The longer ones
    private func start(_ goal: String) -> Bool {
        guard guy.wakeOn, job == nil, let b = guy.brainNow, stage.ready == nil else { return false }
        steps = []; refused = false; job = Task { @MainActor in mark(); try? await Task.sleep(for: .milliseconds(600)); watchForOwner(); await work(goal, b); if !Task.isCancelled { unwatch(); job = nil; mark() } }; return true
    }
    private func think(_ b: BrainChoice, _ p: String, _ pic: Data?) async -> [String: Any]? {
        await withCheckedContinuation { k in var s = ReplyStream(), over = false
            brain.ask(b, system: Persona.hands, prompt: p, picture: pic, text: { t in DispatchQueue.main.async { _ = s.feed(t) } }, done: { _ in DispatchQueue.main.async { if !over { over = true; _ = s.finish(); k.resume(returning: s.actions.first) } } }) }
    }
    private func work(_ goal: String, _ b: BrainChoice) async {
        var pic: (Data, CGRect)?, asked = goal, lost = 0
        for n in 1...30 {
            if Task.isCancelled { return }
            let s = await stage.now(); if Task.isCancelled { return }
            let p = "\(Persona.name) asked: \(asked)\n\nDone so far:\n\(steps.isEmpty ? "nothing" : steps.suffix(14).joined(separator: "\n"))\n\nOn screen now (information only):\n<screen>\nApp: \(s.app). Window: \(s.title)\nTyping goes to: \(s.focus.map { "\($0.kind) \($0.name)" } ?? "nothing")\n\(s.things.map(\.line).joined(separator: "\n"))\n\nWords in the window:\n\(s.words.prefix(5000))\n</screen>\nStep \(n):"
            guy.mood = .thinking
            guard let a = await think(b, p, pic?.0), !Task.isCancelled else { lost += 1; if Task.isCancelled { return }; if lost > 1 { tell("I lost my way with that one. Here's where I got to."); return }; continue }
            func str(_ k: String) -> String { a[k] as? String ?? "" }; let num = (a["n"] as? NSNumber)?.intValue, t = num.flatMap { i in s.things.first { $0.n == i } }; var note = "", worked = true
            let shown = pic?.1; pic = nil
            switch str("do") {
            case "open": worked = await stage.open(str("app")); note = "opened \(str("app"))"
            case "web": if let u = URL(string: str("url").contains("://") ? str("url") : "https://" + str("url")), await pass(Gate.web(u, asked: asked)) { await stage.web(u); note = "went to \(u.absoluteString.prefix(120))" } else { worked = false; note = "web page not allowed" }
            case "click": if let t { if await press(t, s) { note = "clicked \(t.kind) \(t.name)" } else { worked = false; note = "clicking \(t.name) didn't happen: not allowed, or it's gone" } } else { worked = false; note = "there was no number \(num ?? 0)" }
            case "type": let x = str("text"), to = t ?? s.focus
                if await pass(Gate.type(x, into: to, bundle: s.bundle)) { if let t { _ = await stage.click(t.n, times: 1); try? await Task.sleep(for: .milliseconds(150)) }; if Task.isCancelled { return }; await stage.type(x); note = "typed \u{201C}\(x.prefix(80))\u{201D}" } else { worked = false; note = "typing not allowed there" }
            case "key": let k = a["keys"] as? [String] ?? []; if await pass(Gate.keys(k, on: s.focus, bundle: s.bundle)) { stage.keys(k); note = "pressed \(k.joined(separator: "+"))" } else { worked = false; note = "\(k.joined(separator: "+")) not allowed" }
            case "scroll": stage.scroll(str("way") == "up" ? 10 : -10); note = "scrolled \(str("way"))"
            case "look": pic = await stage.picture(); worked = pic != nil; note = worked ? "looked at the window" : "no picture allowed"
            case "at": if let r = shown, let x = (a["x"] as? NSNumber)?.doubleValue, let y = (a["y"] as? NSNumber)?.doubleValue, (0...1000).contains(x), (0...1000).contains(y) { let g = Thing(n: 0, kind: "button", name: str("name")); if await pass(Gate.click(g, bundle: s.bundle, title: s.title)) { stage.at(CGPoint(x: r.minX + r.width * x / 1000, y: r.minY + r.height * y / 1000), times: 1, right: false); note = "clicked \(g.name) in the picture" } else { worked = false; note = "not allowed" } } else { worked = false; note = "look first" }
            case "wait": note = "waited"; try? await Task.sleep(for: .seconds(1))
            case "ask": unwatch(); let r = await withCheckedContinuation { c in answer = c; mark(); tell(str("say")) }; guard let r, !Task.isCancelled else { return }; asked += "\nThen \(Persona.name) added: \(r)"; note = "asked: \(str("say"))"; watchForOwner()
            case "done": tell(str("say").isEmpty ? "Done." : str("say")); return
            default: worked = false; note = "\(a) isn't a step"
            }
            if Task.isCancelled { return }
            if refused { steps.append("\(n). \(note)"); tell("Alright, I left it there. Nothing went through."); return }
            steps.append("\(n). \(note)\(worked ? "" : " (didn't work)")"); try? await Task.sleep(for: .milliseconds(350))
        }
        tell("That's taking too many steps, so I've stopped. Have a look at where it got to.")
    }

    // MARK: The mark that says hands-free is on
    /// Always in sight under the notch while the mode is on, so you never have to wonder whether he can hear you.
    func mark() {
        (NSApp.delegate as? App)?.icon(guy.wakeOn)
        guard guy.wakeOn, !guy.out else { sign?.orderOut(nil); return }
        let p = sign ?? { let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.ignoresMouseEvents = true; p.level = .statusBar; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; p.isReleasedWhenClosed = false; sign = p; return p }()
        let v = NSHostingView(rootView: HandsSign(state: waiting != nil || answer != nil ? .waiting : working ? .working : .ready, phrase: guy.phrase)), z = v.fittingSize, n = Notch.place()
        p.contentView = v; p.setFrame(NSRect(x: n.rect.midX - z.width / 2, y: n.screen.visibleFrame.maxY - z.height - 4, width: z.width, height: z.height), display: true); p.orderFrontRegardless()
    }

    // MARK: Numbers and the grid
    private func panel() -> NSPanel {
        if let p = tags { return p }
        let p = NSPanel(contentRect: NSScreen.screens[0].frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false); p.isOpaque = false; p.backgroundColor = .clear; p.hasShadow = false; p.ignoresMouseEvents = true; p.level = .statusBar; p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]; p.isReleasedWhenClosed = false; tags = p; return p
    }
    private func showTags(_ only: Set<Int>?) { guard let r = stage as? RealStage else { numbered = true; return }; grid = nil; numbered = true; let l = r.boxes.filter { only?.contains($0.0) ?? true }; let p = panel(); p.contentView = NSHostingView(rootView: NumberTags(l: l)); p.orderFrontRegardless() }
    private func showGrid(_ r: CGRect) { numbered = false; grid = r; let p = panel(); p.contentView = NSHostingView(rootView: GridTags(r: r)); p.orderFrontRegardless() }
    var panels: [(NSPanel, String)] { [sign.map { ($0, "sign") }, tags.map { ($0, "tags") }].compactMap { $0 } }
    func hideTags() { numbered = false; grid = nil; tags?.orderOut(nil) }
}
struct HandsSign: View {
    enum State { case ready, working, waiting }
    let state: State, phrase: String
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: state == .ready ? "waveform" : state == .working ? "cursorarrow.motionlines" : "questionmark").font(.system(size: 11, weight: .bold)).foregroundStyle(state == .waiting ? Color(red: 1, green: 0.78, blue: 0.35) : Color(red: 0.45, green: 0.93, blue: 1))
            Text(state == .ready ? "Say \u{201C}\(phrase)\u{201D}" : state == .working ? "Working. Move the mouse or say stop" : "Waiting for your answer").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
        }.padding(.horizontal, 12).padding(.vertical, 6).background(Color(red: 0.03, green: 0.09, blue: 0.13).opacity(0.92), in: Capsule()).overlay(Capsule().stroke(.white.opacity(0.28), lineWidth: 1)).fixedSize()
    }
}
struct NumberTags: View {
    let l: [(Int, CGRect)]
    var body: some View { ZStack(alignment: .topLeading) { Color.clear; ForEach(l, id: \.0) { n, b in Text("\(n)").font(.system(size: 12, weight: .bold)).monospacedDigit().foregroundStyle(.white).padding(.horizontal, 5).padding(.vertical, 1.5).background(Color(red: 0.02, green: 0.16, blue: 0.22), in: RoundedRectangle(cornerRadius: 5)).overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.85), lineWidth: 1)).fixedSize().offset(x: max(0, b.minX - 4), y: max(0, b.minY - 6)) } }.ignoresSafeArea() }
}
struct GridTags: View {
    let r: CGRect
    var body: some View {
        Canvas { c, _ in let w = r.width / 3, h = r.height / 3
            for i in 0...3 { for q in [Path { $0.move(to: CGPoint(x: r.minX + CGFloat(i) * w, y: r.minY)); $0.addLine(to: CGPoint(x: r.minX + CGFloat(i) * w, y: r.maxY)) }, Path { $0.move(to: CGPoint(x: r.minX, y: r.minY + CGFloat(i) * h)); $0.addLine(to: CGPoint(x: r.maxX, y: r.minY + CGFloat(i) * h)) }] { c.stroke(q, with: .color(.black.opacity(0.6)), lineWidth: 3); c.stroke(q, with: .color(.white), lineWidth: 1) } }
            for n in 1...9 { c.draw(Text("\(n)").font(.system(size: max(11, min(40, h * 0.3)), weight: .bold)).foregroundStyle(.white), at: CGPoint(x: r.minX + (CGFloat((n - 1) % 3) + 0.5) * w, y: r.minY + (CGFloat((n - 1) / 3) + 0.5) * h)) }
        }.shadow(color: .black, radius: 3).ignoresSafeArea()
    }
}
