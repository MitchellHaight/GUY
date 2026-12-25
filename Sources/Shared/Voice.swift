import AVFoundation
import Foundation
import GuyCatch
import GuyCore

/// Speaks sentences in order. Everything goes through one player, so the orb can move to the real sound.
final class Voice: NSObject {
    enum Engine: String { case mac, voicebox }
    var engine: Engine = .mac
    /// A profile name in Voicebox.
    var profile = "GUY"
    /// Two of the voices made from Daniel talk at their own speed.
    static let pace = ["GUY Daniel Close": 0.94, "GUY Daniel Crisp": 1.08]
    var onIdle: () -> Void = {}
    private(set) var speaking = false
    private(set) var level: Float = 0
    /// How long the last reply took to make its first sound, for the settings screen.
    private(set) var firstSound: Double?
    var onSound: (Double) -> Void = { _ in }

    private let audio = AVAudioEngine(), player = AVAudioPlayerNode(), format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var synth = AVSpeechSynthesizer()
    private var queue: [String] = [], making = false, waiting = 0, run = 0, asked: Date?
    private(set) var note: String?

    var volume: Float { get { audio.mainMixerNode.outputVolume } set { audio.mainMixerNode.outputVolume = newValue } }

    override init() {
        super.init()
        audio.attach(player); audio.connect(player, to: audio.mainMixerNode, format: format)
        // A headset plugged in or out stops the engine; the next sentence starts it again.
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: audio, queue: .main) { [weak self] _ in
            guard let self, self.speaking else { return }
            if !self.start() || !self.go() { self.give(up: self.run) }
        }
    }
    /// The best British voice this Mac has. Premium ones are a free download in System Settings.
    static func macVoice() -> AVSpeechSynthesisVoice? {
        let gb = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-GB" && $0.gender != .female && !$0.voiceTraits.contains(.isNoveltyVoice) }
        return gb.max { ($0.quality.rawValue, $0.name.hasPrefix("Daniel") ? 1 : 0) < ($1.quality.rawValue, $1.name.hasPrefix("Daniel") ? 1 : 0) } ?? AVSpeechSynthesisVoice(language: "en-GB")
    }
    static func voicebox() async -> [String]? {
        var r = URLRequest(url: URL(string: "http://127.0.0.1:17493/profiles")!); r.timeoutInterval = 1.5
        guard let (d, _) = try? await URLSession.shared.data(for: r), let j = try? JSONSerialization.jsonObject(with: d) else { return nil }
        let l = j as? [[String: Any]] ?? (j as? [String: Any])?["profiles"] as? [[String: Any]] ?? []
        return l.compactMap { $0["name"] as? String }
    }
    /// Loads the voice model quietly, so the first real line isn't the slow one.
    func warmUp() { guard engine == .voicebox else { return }; Task { [profile, format] in _ = await Self.fetch("Good.", profile, format) } }
    private func start() -> Bool {
        if audio.isRunning { return true }
        #if !os(macOS)
        try? Sound.on()
        #endif
        audio.mainMixerNode.removeTap(onBus: 0)
        audio.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: nil) { [weak self] b, _ in
            guard let c = b.floatChannelData?[0] else { return }
            var s: Float = 0; for i in 0..<Int(b.frameLength) { s += c[i] * c[i] }
            let v = min(1, sqrt(s / Float(max(1, b.frameLength))) * 5.5)
            DispatchQueue.main.async { self?.level = v }
        }
        var ok = false
        if GuyCatch({ ok = (try? self.audio.start()) != nil }) == nil, ok { return true }
        note = "The speakers wouldn't start."; return false
    }
    /// Starts the player. If the speakers dropped out underneath it, starts them again once.
    private func go() -> Bool {
        if player.isPlaying { return true }
        if GuyCatch({ self.player.play() }) == nil { return true }
        audio.stop(); return start() && GuyCatch({ self.player.play() }) == nil
    }
    /// No sound to be had. The words are on screen, so carry on as if he'd said them.
    private func give(up r: Int) {
        guard run == r, speaking else { return }
        stop(); note = "The speakers dropped out, so that one's only on screen."; onIdle()
    }
    func say(_ s: String) {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }
        if !speaking { asked = Date(); firstSound = nil }
        speaking = true; queue.append(t); make()
    }
    func stop() {
        run += 1; queue = []; making = false; waiting = 0; speaking = false; level = 0
        synth.stopSpeaking(at: .immediate); player.stop()
    }
    private func make() {
        guard !making, !queue.isEmpty else { return }
        making = true; let s = queue.removeFirst(), r = run
        let ended = { [weak self] in DispatchQueue.main.async { guard let self, self.run == r else { return }; self.making = false; self.make(); self.check() } }
        if engine == .voicebox {
            Task { [profile] in
                if let b = await Self.fetch(s, profile, self.format) { DispatchQueue.main.async { if self.run == r { self.note = nil; self.play(b, r); ended() } } }
                else { DispatchQueue.main.async { guard self.run == r else { return }; self.note = "Voicebox isn't answering, so this is the Mac's voice."; self.mac(s, r, ended) } }
            }
        } else { mac(s, r, ended) }
    }
    private func mac(_ s: String, _ r: Int, _ ended: @escaping () -> Void) {
        let u = AVSpeechUtterance(string: s); u.voice = Self.macVoice(); u.rate = 0.53; u.pitchMultiplier = 0.92; u.postUtteranceDelay = 0
        var conv: AVAudioConverter?, over = false
        synth.write(u) { [weak self] b in
            guard let self, let p = b as? AVAudioPCMBuffer else { return }
            if p.frameLength == 0 { if !over { over = true; ended() }; return }
            if conv == nil { conv = AVAudioConverter(from: p.format, to: self.format) }
            guard let c = conv, let o = Self.convert(p, c, self.format) else { return }
            DispatchQueue.main.async { if self.run == r { self.play(o, r) } }
        }
    }
    static func convert(_ p: AVAudioPCMBuffer, _ c: AVAudioConverter, _ f: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let o = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(Double(p.frameLength) * f.sampleRate / p.format.sampleRate) + 64) else { return nil }
        var fed = false, e: NSError?
        c.convert(to: o, error: &e) { _, st in if fed { st.pointee = .noDataNow; return nil }; fed = true; st.pointee = .haveData; return p }
        return e == nil && o.frameLength > 0 ? o : nil
    }
    private static func fetch(_ s: String, _ profile: String, _ f: AVAudioFormat) async -> AVAudioPCMBuffer? {
        // His own voice goes by the route that keeps British sounds in the text; any other voice is just sent the words.
        if let gb = british, let id = await kokoro(profile) { if let b = await ask("generate/stream", ["profile_id": id, "engine": "kokoro", "language": "en", "text": gb.mark(s), "max_chunk_chars": 5000], f) { route = "British"; return b } }
        route = "plain"; return await ask("v1/audio/speech", ["model": "tts-1", "voice": profile, "input": s, "speed": pace[profile] ?? 1], f)
    }
    private static let british = British(url: Bundle.main.url(forResource: "british", withExtension: "txt") ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath + "/Resources/british.txt"))
    /// Which way the last line was sent, for test runs.
    private(set) static var route = ""
    private static var ids: [String: String] = [:]
    /// The id of a profile that uses one of Kokoro's British voices at an ordinary pace, or nil.
    private static func kokoro(_ name: String) async -> String? {
        if let i = ids[name] { return i.isEmpty ? nil : i }
        guard pace[name] == nil, let u = URL(string: "http://127.0.0.1:17493/profiles"), let (d, _) = try? await URLSession.shared.data(from: u), let l = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { return nil }
        let p = l.first { $0["name"] as? String == name }, v = p?["preset_voice_id"] as? String ?? ""
        let i = p?["preset_engine"] as? String == "kokoro" && (v.hasPrefix("bm_") || v.hasPrefix("bf_")) ? p?["id"] as? String ?? "" : ""; ids[name] = i; return i.isEmpty ? nil : i
    }
    private static func ask(_ path: String, _ body: [String: Any], _ f: AVAudioFormat) async -> AVAudioPCMBuffer? {
        var r = URLRequest(url: URL(string: "http://127.0.0.1:17493/" + path)!); r.httpMethod = "POST"; r.timeoutInterval = 25
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (d, resp) = try? await URLSession.shared.data(for: r), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("guy-\(UUID().uuidString).wav"); defer { try? FileManager.default.removeItem(at: u) }
        guard (try? d.write(to: u)) != nil, let file = try? AVAudioFile(forReading: u), let b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)), (try? file.read(into: b)) != nil, let c = AVAudioConverter(from: b.format, to: f) else { return nil }
        return convert(b, c, f)
    }
    private func play(_ b: AVAudioPCMBuffer, _ r: Int) {
        guard start() else { give(up: r); return }
        if firstSound == nil, let a = asked { let s = Date().timeIntervalSince(a); firstSound = s; onSound(s) }
        waiting += 1
        player.scheduleBuffer(b, completionCallbackType: .dataPlayedBack) { [weak self] _ in DispatchQueue.main.async { guard let self, self.run == r else { return }; self.waiting -= 1; self.check() } }
        if !go() { give(up: r) }
    }
    private func check() {
        guard speaking, !making, queue.isEmpty, waiting <= 0 else { return }
        speaking = false; level = 0; onIdle()
        // Let go of the speakers when he's quiet.
        let r = run; DispatchQueue.main.asyncAfter(deadline: .now() + 4) { if self.run == r, !self.speaking { self.player.stop(); self.audio.stop() } }
    }
}
