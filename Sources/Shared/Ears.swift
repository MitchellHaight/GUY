import AVFoundation
#if os(macOS)
import CoreAudio
#endif
import Foundation
import GuyCore
import Speech

/// The microphone and Apple's on-device recogniser. Sound is never saved and never leaves this Mac.
final class Ears {
    enum Mode { case off, wake, command }
    private(set) var mode: Mode = .off
    var phrase = "hey guy"
    var onWake: (String) -> Void = { _ in }, onPartial: (String) -> Void = { _ in }, onFinal: (String) -> Void = { _ in }, onSilence: () -> Void = {}, onProblem: (String) -> Void = { _ in }
    private(set) var level: Float = 0
    /// While GUY is talking, so he never hears himself.
    var muted = false

    /// Hands-free: while he talks or works, the microphone stays open for one word only.
    var guardStop = false, onStop: () -> Void = {}, busy: () -> Bool = { false }
    /// Short commands that need no waiting for a pause.
    var sure: (String) -> Bool = { _ in false }

    private var engine: AVAudioEngine?
    private var analyzer: SpeechAnalyzer?, feed: AsyncStream<AnalyzerInput>.Continuation?, results: Task<Void, Never>?, session = 0
    private var fixed = "", soft = "", from = 0, changed = Date(), began = Date(), sent = false
    private var conv: AVAudioConverter?, format: AVAudioFormat?
    private var floor: Float = -55, openUntil = Date.distantPast, held: [AVAudioPCMBuffer] = []
    private var timer: Timer?, wakeCheck: Date?, spoke: Date?
    private let lock = NSLock()

    /// Test runs feed a sound file through the same path instead of opening the microphone.
    static var fake = false
    private var want = 0
    static func allowed() -> Bool { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }

    func start(_ m: Mode, deaf: Bool = false) {
        want += 1; let w = want
        Task { @MainActor in
            let ok = if Self.fake { true } else { await AVCaptureDevice.requestAccess(for: .audio) }
            guard w == want else { return }   // stopped or restarted while macOS was asking
            guard ok else { onProblem(Device.mac ? "I can't hear you yet. Turn on GUY under System Settings, Privacy & Security, Microphone." : "I can't hear you yet. Turn on the microphone for GUY in Settings."); return }
            mode = m; muted = deaf; level = 0
            do { try await open(); guard w == want else { return }; try mic() } catch { stop(); onProblem("The microphone wouldn't start. \(error.localizedDescription)") }
        }
    }
    /// Opens the microphone for "stop" and nothing else.
    func onlyStop() { guard guardStop else { return }; start(.command, deaf: true) }
    func stop() {
        want += 1; mode = .off; level = 0; timer?.invalidate(); timer = nil
        engine?.inputNode.removeTap(onBus: 0); engine?.stop(); engine = nil; close()
    }
    /// Done with one command: go back to waiting for the wake phrase, or switch off.
    func rest(wake: Bool) { wake ? start(.wake) : stop() }

    private func close() {
        session += 1; feed?.finish(); feed = nil; results?.cancel(); results = nil
        let a = analyzer; analyzer = nil; Task { await a?.cancelAndFinishNow() }
    }
    @MainActor private func open() async throws {
        close(); fixed = ""; soft = ""; from = 0; sent = false; changed = Date(); began = Date(); wakeCheck = nil; held = []; openUntil = .distantPast
        guard SpeechTranscriber.isAvailable, let loc = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en_US")) else { throw DBError(description: "Speech recognition isn't available on this \(Device.name).") }
        let me = session
        let t = SpeechTranscriber(locale: loc, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        _ = try? await AssetInventory.reserve(locale: loc)
        if await AssetInventory.status(forModules: [t]) != .installed, let r = try await AssetInventory.assetInstallationRequest(supporting: [t]) { try await r.downloadAndInstall() }
        let a = SpeechAnalyzer(modules: [t]), ctx = AnalysisContext(); ctx.contextualStrings[.general] = ["Hey GUY", "GUY"]; try? await a.setContext(ctx)
        let f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t])
        let (s, c) = AsyncStream<AnalyzerInput>.makeStream()
        guard me == session else { return }
        results = Task { @MainActor [weak self] in
            do { for try await r in t.results { guard let self, me == self.session else { return }; self.heard(String(r.text.characters), r.isFinal) } }
            catch { if let self, me == self.session, self.mode != .off { self.onProblem("I lost the thread there. Try again.") } }
        }
        try await a.start(inputSequence: s)
        lock.withLock { analyzer = a; feed = c; format = f; conv = nil }
    }
    #if os(macOS)
    /// The built-in microphone. Opening AirPods as a mic all day would turn the owner's music to phone quality.
    private static func builtIn() -> AudioDeviceID? {
        var ad = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDevices, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain), n: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &ad, 0, nil, &n) == noErr else { return nil }
        var ids = [AudioDeviceID](repeating: 0, count: Int(n) / 4); AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &ad, 0, nil, &n, &ids)
        return ids.first { id in
            var t: UInt32 = 0, z = UInt32(4), a = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyTransportType, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            guard AudioObjectGetPropertyData(id, &a, 0, nil, &z, &t) == noErr, t == kAudioDeviceTransportTypeBuiltIn else { return false }
            var s = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreams, mScope: kAudioDevicePropertyScopeInput, mElement: kAudioObjectPropertyElementMain), k: UInt32 = 0
            return AudioObjectGetPropertyDataSize(id, &s, 0, nil, &k) == noErr && k > 0
        }
    }
    #endif
    private func mic() throws {
        if engine?.isRunning == true { return }
        if Self.fake { startTimer(); return }
        #if !os(macOS)
        try Sound.on()
        #endif
        let e = AVAudioEngine(), i = e.inputNode
        #if os(macOS)
        if var d = Self.builtIn(), let u = i.audioUnit { AudioUnitSetProperty(u, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &d, 4) }
        #endif
        let f = i.outputFormat(forBus: 0); guard f.sampleRate > 0, f.channelCount > 0 else { throw DBError(description: "No microphone found.") }
        i.installTap(onBus: 0, bufferSize: 2048, format: f) { [weak self] b, _ in self?.take(b) }
        e.prepare(); try e.start(); engine = e; startTimer()
    }
    /// Plays a recording into the recogniser at normal speed, as if the microphone had heard it.
    func hear(_ u: URL) throws {
        let f = try AVAudioFile(forReading: u)
        Thread.detachNewThread { [weak self] in
            let q = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 2048)!; q.frameLength = 2048; let gap = 2048 / f.processingFormat.sampleRate
            for _ in 0..<Int(0.5 / gap) { self?.take(q); Thread.sleep(forTimeInterval: gap) }
            while let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 2048), (try? f.read(into: b)) != nil, b.frameLength > 0 { self?.take(b); Thread.sleep(forTimeInterval: gap) }
            for _ in 0..<Int(4 / gap) { self?.take(q); Thread.sleep(forTimeInterval: gap) }
        }
    }
    private func startTimer() {
        timer?.invalidate(); timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
    }
    private func take(_ b: AVAudioPCMBuffer) {
        guard let c = b.floatChannelData?[0] else { return }
        var s: Float = 0; for i in 0..<Int(b.frameLength) { s += c[i] * c[i] }
        let db = 20 * log10(max(1e-6, sqrt(s / Float(max(1, b.frameLength)))))
        let m = mode, quiet = muted; DispatchQueue.main.async { self.level = quiet || m != .command ? 0 : max(0, min(1, (db + 50) / 38)) }
        lock.lock(); defer { lock.unlock() }
        guard !muted || guardStop, let f = format, let feed else { return }
        if conv == nil || conv!.inputFormat != b.format { conv = AVAudioConverter(from: b.format, to: f) }
        guard let k = conv, let o = Voice.convert(b, k, f) else { return }
        if mode == .wake {
            // Only sound that stands out from the room reaches the recogniser. That keeps the all-day cost down.
            floor += (db - floor) * (db < floor ? 0.2 : 0.004)
            let loud = db > floor + 9
            if loud { spoke = Date() } else if let q = spoke, Date().timeIntervalSince(q) > 0.22 {
                // A pause: ask for the words now, so "Hey GUY" on its own is caught without waiting for more speech.
                spoke = nil; if let a = analyzer { Task { try? await a.finalize(through: nil) } }
            }
            if loud { openUntil = Date().addingTimeInterval(1.2) }
            if Date() > openUntil { held.append(o); if held.count > 12 { held.removeFirst() }; return }
            held.forEach { feed.yield(AnalyzerInput(buffer: $0)) }; held = []
        }
        feed.yield(AnalyzerInput(buffer: o))
    }
    private func heard(_ t: String, _ final: Bool) {
        if Self.fake { print("            raw\(final ? " final" : ""): \(t)") }
        // Asked to finish early, the recogniser sometimes hands back only the full stop. Keep the words it had.
        let t = final && !t.contains(where: \.isLetter) && soft.contains(where: \.isLetter) ? soft : t
        if final { fixed += t; soft = "" } else { soft = t }
        changed = Date()
        let all = fixed + soft
        if muted {
            if guardStop, all.suffix(40).range(of: #"\bstop\b"#, options: [.regularExpression, .caseInsensitive]) != nil { fixed = ""; soft = ""; onStop() }
            return
        }
        if mode == .wake {
            if guardStop, busy(), all.suffix(40).range(of: #"\bstop\b"#, options: [.regularExpression, .caseInsensitive]) != nil { fixed = ""; soft = ""; onStop(); return }
            let recent = String(all.suffix(160))
            if let r = Wake.match(recent, phrase: phrase, settled: final || soft.hasSuffix(".")) { woke(all, r) } else { wakeCheck = Wake.match(recent, phrase: phrase) == nil ? nil : Date() }
        } else if mode == .command, !sent { onPartial(command) }
    }
    private func woke(_ all: String, _ rest: String) {
        wakeCheck = nil; mode = .command; from = all.count - rest.count; began = Date(); changed = Date(); onWake(rest); if !rest.isEmpty { onPartial(rest) }
    }
    private var command: String { String((fixed + soft).dropFirst(from)).trimmingCharacters(in: CharacterSet(charactersIn: " ,.").union(.newlines)) }
    /// Ends the command now, without waiting for the pause.
    func submit() { guard mode == .command, !sent else { return }; let c = command; sent = true; c.isEmpty ? onSilence() : onFinal(c) }
    private func tick() {
        if muted { began = Date(); return }
        if mode == .wake {
            if let w = wakeCheck, Date().timeIntervalSince(w) > 0.45, let r = Wake.match(String((fixed + soft).suffix(160)), phrase: phrase) { woke(fixed + soft, r) }
            // A fresh session now and then, in a quiet moment, so an all-day transcript never builds up.
            else if fixed.count > 1500, Date().timeIntervalSince(changed) > 4 { fixed = ""; Task { @MainActor in try? await open() } }
        } else if mode == .command, !sent {
            if command.isEmpty { if Date().timeIntervalSince(began) > 7 { sent = true; onSilence() } }
            else if Date().timeIntervalSince(changed) > (sure(command) ? 0.35 : 1.15) { submit() }
        }
    }
}

#if !os(macOS)
/// The phone's speaker and microphone, borrowed while he's talking or listening. Music carries on afterwards.
enum Sound {
    static func on() throws { let s = AVAudioSession.sharedInstance(); try s.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP]); try s.setActive(true) }
    static func off() { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
}
#endif
