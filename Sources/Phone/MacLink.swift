import Combine
import Foundation
import GuyCore
import Network
import UIKit

/// The phone's end. It looks for the Mac on the local network whenever the app is open.
@MainActor final class MacLink: ObservableObject {
    enum State { case unpaired, looking, on }
    @Published private(set) var state: State = .unpaired
    @Published private(set) var last: Date? = UserDefaults.standard.object(forKey: "lastSync") as? Date
    @Published private(set) var waiting = 0      // changes the Mac hasn't got yet
    @Published private(set) var blocked = false  // iOS isn't letting the app look
    private let guy: Guy
    private var key: Data?, browser: NWBrowser?, found: [NWEndpoint] = [], ch: Channel?, retry: Timer?, watch: AnyCancellable?, sending = false
    private var asks: [Int: (text: (String) -> Void, done: (String?) -> Void)] = [:], n = 0

    init(_ g: Guy) {
        guy = g; key = Keychain.get("mac.key").flatMap { Data(base64Encoded: $0) }; state = key == nil ? .unpaired : .looking
        g.brain.warm = { [weak self] in MainActor.assumeIsolated { self?.ch?.send(Wire(kind: .warm)) } }
        g.brain.hush = { [weak self] in MainActor.assumeIsolated { guard let s = self, !s.asks.isEmpty else { return }; s.asks = [:]; s.ch?.send(Wire(kind: .hush)) } }
        g.brain.send = { [weak self] p, t, d in MainActor.assumeIsolated {
            guard let s = self, let c = s.ch, c.open else { d("I can't reach the Mac."); return }
            s.n += 1; s.asks[s.n] = (t, d); c.send(Wire(kind: .ask, id: s.n, text: p))
        } }
        if let e = g.store.get("extras").flatMap({ try? JSONDecoder().decode(Extras.self, from: Data($0.utf8)) }) { g.learn(e) }
        count()
        watch = g.$version.dropFirst().debounce(for: .seconds(0.25), scheduler: DispatchQueue.main).sink { [weak self] _ in MainActor.assumeIsolated { self?.count(); if self?.waiting ?? 0 > 0 { self?.sync() } } }
    }
    @discardableResult func pair(_ s: String) -> Bool {
        guard let k = Pairing.key(s), Keychain.set("mac.key", k.base64EncodedString()) else { return false }
        pause(); key = k; state = .looking; resume(); return true
    }
    /// Stops using the Mac. What's on the phone stays on the phone.
    func unpair() { pause(); key = nil; Keychain.set("mac.key", nil); state = .unpaired }

    func resume() {
        guard key != nil, browser == nil else { return }
        let p = NWParameters(); p.includePeerToPeer = true
        let b = NWBrowser(for: .bonjour(type: Channel.service, domain: nil), using: p); browser = b
        b.browseResultsChangedHandler = { [weak self] r, _ in MainActor.assumeIsolated { self?.found = r.map(\.endpoint); self?.connect() } }
        b.stateUpdateHandler = { [weak self] s in MainActor.assumeIsolated { if case .waiting = s { self?.blocked = true } else if case .ready = s { self?.blocked = false } } }
        b.start(queue: .main)
        retry = Timer.scheduledTimer(withTimeInterval: 4, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.connect() } }
    }
    func pause() { browser?.cancel(); browser = nil; retry?.invalidate(); retry = nil; found = []; let c = ch; ch = nil; c?.close(); drop() }
    private var next = 0
    private func connect() {
        guard ch == nil, let k = key, !found.isEmpty else { return }
        let c = Channel(NWConnection(to: found[next % found.count], using: Channel.parameters(k))); next += 1; ch = c   // more than one GUY nearby: try each. Only yours has the key.
        c.ready = { [weak self] in guard let s = self else { return }; s.state = .on; s.guy.brains = [BrainChoice(kind: .claude, model: "mac", path: "", label: "Your Mac")]; s.sending = false; s.sync() }
        c.ended = { [weak self, weak c] in guard let s = self, s.ch === c else { return }; s.ch = nil; s.drop() }
        c.got = { [weak self] w in self?.got(w) }
        c.start()
    }
    private func drop() {
        sending = false; guy.brains = []; if key != nil { state = .looking }
        let a = asks.values; asks = [:]; a.forEach { $0.done("I lost the Mac halfway.") }
    }
    private func count() { waiting = (try? guy.store.outbox().count) ?? 0 }
    func sync() {
        guard let c = ch, c.open, !sending else { return }
        sending = true; c.send(Wire(kind: .sync, ops: (try? guy.store.outbox()) ?? []))
    }
    private func got(_ w: Wire) {
        switch w.kind {
        case .state:
            guard let s = w.state else { return }
            let was = w.acked != nil
            do { try guy.store.adopt(s, acked: w.acked ?? []) } catch { guy.problem = "I couldn't save what the Mac sent. \(error.localizedDescription)"; sending = false; return }
            if let d = try? JSONEncoder().encode(s.extras) { guy.store.set("extras", String(decoding: d, as: UTF8.self)) }
            guy.learn(s.extras); last = Date(); UserDefaults.standard.set(last, forKey: "lastSync"); count(); Bells.set(guy)
            if was { sending = false; if waiting > 0 { sync() } }
        case .text: if let i = w.id, let t = w.text { asks[i]?.text(t) }
        case .done: if let i = w.id, let a = asks.removeValue(forKey: i) { a.done(w.bad) }
        default: break
        }
    }
}
