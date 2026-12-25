import Combine
import CoreImage.CIFilterBuiltins
import GuyCore
import Network
import SwiftUI

/// The Mac's end of the phone link. Off until the owner turns it on, and only up while GUY is open.
@MainActor final class PhoneHost: ObservableObject {
    @Published private(set) var phones = 0
    @Published private(set) var key: Data?
    @Published var problem: String?
    private let guy: Guy, brain = Brain(), test: Bool
    private var listener: NWListener?, all: [ObjectIdentifier: (c: Channel, sent: Snapshot?)] = [:], watch: AnyCancellable?, asking = 0

    init(_ g: Guy, test: Bool = false) {
        guy = g; self.test = test
        if !test, UserDefaults.standard.bool(forKey: "phone"), let k = Keychain.get("phone.key").flatMap({ Data(base64Encoded: $0) }) { key = k; listen() }
    }
    var on: Bool { key != nil }
    func turn(on: Bool) { on ? pair() : stop() }
    /// A fresh code. Any phone using the old one is cut off.
    func pair() {
        stop(); let k = Pairing.newKey()
        if !test { guard Keychain.set("phone.key", k.base64EncodedString()) else { problem = "The Keychain wouldn't save the code."; return }; UserDefaults.standard.set(true, forKey: "phone") }
        key = k; listen()
    }
    func stop() {
        listener?.cancel(); listener = nil; watch = nil; let l = all.values.map(\.c); all = [:]; l.forEach { $0.close() }; phones = 0; key = nil; problem = nil; brain.shutDown()
        if !test { Keychain.set("phone.key", nil); UserDefaults.standard.set(false, forKey: "phone") }
    }
    /// The app is closing. The pairing stays for next time.
    func end() { listener?.cancel(); all.values.forEach { $0.c.close() }; brain.shutDown() }

    private func listen() {
        guard let k = key else { return }
        do {
            let l = try NWListener(using: Channel.parameters(k)); listener = l
            l.service = NWListener.Service(name: "GUY", type: Channel.service)
            l.stateUpdateHandler = { [weak self] s in MainActor.assumeIsolated { switch s { case .failed(let e): self?.problem = "The phone link stopped. \(e.localizedDescription)"; case .waiting: self?.problem = "Allow GUY under System Settings, Privacy & Security, Local Network."; case .ready: self?.problem = nil; default: break } } }
            l.newConnectionHandler = { [weak self] c in MainActor.assumeIsolated { self?.join(c) } }
            l.start(queue: .main)
        } catch { problem = "The phone link wouldn't start. \(error.localizedDescription)" }
        // Anything that changes here goes to the phone a moment later.
        watch = guy.objectWillChange.debounce(for: .seconds(0.4), scheduler: DispatchQueue.main).sink { [weak self] in MainActor.assumeIsolated { self?.tell() } }
    }
    private func join(_ n: NWConnection) {
        guard all.count < 6 else { n.cancel(); return }
        let c = Channel(n), id = ObjectIdentifier(c); all[id] = (c, nil)
        c.ready = { [weak self] in self?.phones = self?.all.values.filter { $0.c.open }.count ?? 0 }
        c.ended = { [weak self] in guard let s = self else { return }; s.all[id] = nil; s.phones = s.all.values.filter { $0.c.open }.count; if s.phones == 0 { s.brain.cancel(); s.brain.cool() } }
        c.got = { [weak self, weak c] w in guard let s = self, let c else { return }; s.got(w, c, id) }
        c.start()
    }
    private func record() -> Snapshot? {
        var x = Extras(); x.name = Persona.name; x.metric = guy.metric; x.calendar = guy.connected; x.calendarAt = guy.calendarAt; x.calendarProblem = guy.calendarProblem; x.meetings = guy.meetings
        x.report = guy.report.map { r in IncomeReport(month: r.month, lines: r.lines.map { l in var b = l.business; b.ref = ""; return IncomeLine(business: b, cents: l.cents, working: l.working) }) }
        return try? guy.store.snapshot(x)
    }
    private func tell() {
        guard phones > 0, let s = record() else { return }
        for (id, v) in all where v.c.open && v.sent != nil && v.sent != s { all[id]?.sent = s; v.c.send(Wire(kind: .state, state: s)) }
    }
    private func got(_ w: Wire, _ c: Channel, _ id: ObjectIdentifier) {
        switch w.kind {
        case .sync:
            let a = (try? guy.store.apply(w.ops ?? [])) ?? []
            if !a.isEmpty { try? guy.store.rollOver(); guy.workOutIncome(guy.today.month) }
            guard let s = record() else { return }
            all[id]?.sent = s; c.send(Wire(kind: .state, acked: a, state: s))
        case .warm: brain.warmUp(guy.brainNow, system: Persona.system)
        case .hush: asking += 1; brain.cancel()
        case .ask:
            guard let q = w.id, let t = w.text else { return }
            guard let b = guy.brainNow else { c.send(Wire(kind: .done, id: q, bad: "The Mac has no brain to think with yet.")); return }
            asking += 1; let me = asking
            brain.ask(b, system: Persona.system, prompt: t, text: { p in DispatchQueue.main.async { if me == self.asking { c.send(Wire(kind: .text, id: q, text: p)) } } },
                      done: { bad in DispatchQueue.main.async { if me == self.asking { c.send(Wire(kind: .done, id: q, bad: bad)) } } })
        case .state, .text, .done: break
        }
    }
    /// The code as a picture for the phone's camera.
    var picture: NSImage? {
        guard let k = key else { return nil }
        let f = CIFilter.qrCodeGenerator(); f.message = Data(Pairing.link(k).utf8); f.correctionLevel = "M"
        guard let o = f.outputImage?.transformed(by: .init(scaleX: 8, y: 8)) else { return nil }
        let r = NSCIImageRep(ciImage: o), i = NSImage(size: r.size); i.addRepresentation(r); return i
    }
}
