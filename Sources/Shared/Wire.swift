import Foundation
import GuyCore
import Network
import Security

/// What the Mac and the phone say to each other. One of these per message.
struct Wire: Codable {
    enum Kind: String, Codable { case sync, state, warm, ask, hush, text, done }
    var kind: Kind
    var ops: [Op]?, acked: [String]?, state: Snapshot?   // sync carries ops up; state carries the record down
    var id: Int?, text: String?, bad: String?            // one question and its streamed answer
}

/// The encrypted connection. Both ends must already hold the pairing key, or the handshake fails and nothing is said.
@MainActor final class Channel {
    static let service = "_guy._tcp"
    static func parameters(_ key: Data) -> NWParameters {
        let tls = NWProtocolTLS.Options(), o = tls.securityProtocolOptions, d = { (x: Data) in x.withUnsafeBytes { DispatchData(bytes: $0) } as __DispatchData }
        sec_protocol_options_add_pre_shared_key(o, d(key), d(Data("guy".utf8)))
        sec_protocol_options_append_tls_ciphersuite(o, tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_256_GCM_SHA384))!)
        sec_protocol_options_set_min_tls_protocol_version(o, .TLSv12); sec_protocol_options_set_max_tls_protocol_version(o, .TLSv12)
        let tcp = NWProtocolTCP.Options(); tcp.enableKeepalive = true; tcp.keepaliveIdle = 5; tcp.keepaliveInterval = 4; tcp.keepaliveCount = 2; tcp.noDelay = true; tcp.connectionTimeout = 6
        let p = NWParameters(tls: tls, tcp: tcp); p.includePeerToPeer = true; return p   // works in the same room even without Wi-Fi
    }
    private let c: NWConnection
    var ready: () -> Void = {}, got: (Wire) -> Void = { _ in }, ended: () -> Void = {}
    private(set) var open = false, over = false
    init(_ c: NWConnection) { self.c = c }
    func start() {
        c.stateUpdateHandler = { [weak self] s in MainActor.assumeIsolated { guard let self else { return }
            switch s { case .ready: self.open = true; self.ready(); self.read(); case .failed, .cancelled: self.close(); case .waiting: self.close(); default: break } } }
        c.start(queue: .main)
        // A stranger who connects and never proves the key gets hung up on.
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in if let s = self, !s.open { s.close() } }
    }
    func close() { guard !over else { return }; over = true; open = false; c.stateUpdateHandler = nil; c.cancel(); ended() }
    func send(_ w: Wire) {
        guard open, let d = try? JSONEncoder().encode(w) else { return }
        var n = UInt32(d.count).bigEndian; c.send(content: Data(bytes: &n, count: 4) + d, completion: .contentProcessed { [weak self] e in if e != nil { MainActor.assumeIsolated { self?.close() } } })
    }
    private func read() {
        c.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] d, _, _, e in MainActor.assumeIsolated {
            guard let self, let d, d.count == 4, e == nil else { self?.close(); return }
            let n = d.reduce(0) { $0 << 8 | Int($1) }; guard n > 0, n < 64 << 20 else { self.close(); return }
            self.c.receive(minimumIncompleteLength: n, maximumLength: n) { [weak self] d, _, _, e in MainActor.assumeIsolated {
                guard let self, let d, d.count == n, e == nil, !self.over else { self?.close(); return }
                if let w = try? JSONDecoder().decode(Wire.self, from: d) { self.got(w) }
                self.read()
            } }
        } }
    }
}
