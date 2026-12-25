import AppKit
import GuyCore

/// `GUY --test <folder>`: the real app with its own throwaway memory, driven by typed commands on standard input.
/// It never opens the owner's data or the microphone. Settings can be passed the usual way, for example `-speak NO`.
@MainActor final class Drive {
    let app: App, dir: String; private var buf = Data(), t0 = Date()
    init(_ a: App, _ d: String) {
        app = a; dir = d; Ears.fake = true; setvbuf(stdout, nil, _IOLBF, 0)
        FileHandle.standardInput.readabilityHandler = { [weak self] h in
            let d = h.availableData; if d.isEmpty { h.readabilityHandler = nil; DispatchQueue.main.async { NSApp.terminate(nil) }; return }
            DispatchQueue.main.async { self?.got(d) }
        }
    }
    func log(_ s: String) { print(String(format: "%7.2f  ", Date().timeIntervalSince(t0)) + s) }
    private var seen: [Any] = []
    func watch() {
        let g = app.guy!
        seen = [g.$mood.removeDuplicates().sink { [weak self] in self?.log("mood \($0)") }, g.$out.removeDuplicates().sink { [weak self] in self?.log($0 ? "out of the notch" : "back in the notch") },
                g.$heard.removeDuplicates().sink { [weak self] in if !$0.isEmpty { self?.log("heard: \($0)") } }, g.$reply.removeDuplicates().sink { [weak self] in if !$0.isEmpty { self?.log("reply: \($0)") } },
                g.$problem.removeDuplicates().sink { [weak self] in if let p = $0 { self?.log("problem: \(p)") } }, g.$brains.sink { [weak self] in self?.log("brains: \($0.map(\.label))") }]
        g.voice.onSound = { [weak self] in self?.log("first sound after \(String(format: "%.2f", $0)) s") }
    }
    private func got(_ d: Data) {
        buf += d
        while let i = buf.firstIndex(of: 10) { let l = String(decoding: buf[buf.startIndex..<i], as: UTF8.self); buf.removeSubrange(buf.startIndex...i); run(l) }
    }
    private func run(_ l: String) {
        let g = app.guy!, p = l.split(separator: " ", maxSplits: 1).map(String.init); guard let c = p.first else { return }
        let a = p.count > 1 ? p[1] : ""; log("> \(l)")
        switch c {
        case "key": g.hotkeyPressed()
        case "phone": if a == "off" { app.host.stop() } else { app.host.pair() }; log("pairing: \(app.host.key.map(Pairing.link) ?? "off")")
        case "seen":   // is each window really visible, and are its instruments drawing?
            for w in NSApp.windows where w.isVisible { var n: [String] = []; func walk(_ v: NSView) { if let o = v as? OrbView.Live.Pass { n.append("\(Int(o.bounds.width))pt drawn \(o.drawn)") }; v.subviews.forEach(walk) }; w.contentView.map(walk); log("\(Int(w.frame.width)) wide, level \(w.level.rawValue), \(w.occlusionState.contains(.visible) ? "visible" : "covered"), \(n)") }
        case "look": if let t = Theme(rawValue: a) { g.theme = t; UserDefaults.standard.removeObject(forKey: "theme") }   // the same switch the picker makes, without keeping it
        case "overhear": if g.out { g.listen(); g.overhear(); g.take(a) } // as if the microphone caught it after a reply
        case "say": if !g.out { g.summon() }; g.take(a)
        case "hear": do { try g.ears.hear(URL(fileURLWithPath: a)) } catch { log("can't play that: \(error)") }
        case "mode": if let m = WidgetMode(rawValue: a) { g.mode = m }
        case "example": Snapshots.example(g, at: Date()); UserDefaults.standard.setVolatileDomain(["calendar": "mac"], forName: UserDefaults.argumentDomain)
        case "volume": g.voice.volume = Float(a) ?? 1
        case "unlocked": g.locked = false; if g.wakeOn { g.ears.start(.wake) }
        case "done": g.dismiss()
        case "settings": app.settings()
        case "state":
            log("mood \(g.mood), out \(g.out), ears \(g.ears.mode), speaking \(g.voice.speaking), pending \(g.pending), card \(g.card), key taken \(g.keyTaken), \(app.where_())")
            log("tasks \(((try? g.store.openTasks()) ?? []).map { "\($0.title) due \($0.due?.description ?? "-") pushed \($0.streak)" }); hours \(((try? g.store.hours(g.today)) ?? []).map { "\($0.hour): \($0.text)" })")
        case "shot": app.shoot(dir + "/" + a)
        case "quit": NSApp.terminate(nil)
        default: log("don't know that one")
        }
    }
}
