import AVFoundation
import GuyCore
import ScreenCaptureKit
import Speech

/// Turns the sound the Mac is playing (a video, a call) into words, on the Mac, only while the owner has it on.
/// The last few minutes of words stay in memory. No sound is kept and nothing is written down.
final class Overhear: NSObject, SCStreamOutput, SCStreamDelegate {
    private(set) var on = false
    var onStop: (String) -> Void = { _ in }
    private var lockSign: NSObjectProtocol?
    private var stream: SCStream?, analyzer: SpeechAnalyzer?, feed: AsyncStream<AnalyzerInput>.Continuation?, results: Task<Void, Never>?
    private var conv: AVAudioConverter?, format: AVAudioFormat?, lines: [(Date, String)] = [], soft = ""
    private let q = DispatchQueue(label: "guy.overhear"), lock = NSLock()

    /// What was said in the last few minutes, oldest first.
    @MainActor func words(_ seconds: Double) -> String { (lines.filter { $0.0.timeIntervalSinceNow > -seconds }.map(\.1) + (soft.isEmpty ? [] : [soft])).joined(separator: " ").trimmingCharacters(in: .whitespaces) }

    @MainActor func start(sound: Bool = true) async throws {
        guard !on else { return }
        guard let loc = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en_US")) else { throw DBError(description: "Speech recognition isn't available on this Mac.") }
        let t = SpeechTranscriber(locale: loc, transcriptionOptions: [], reportingOptions: [.volatileResults], attributeOptions: [])
        _ = try? await AssetInventory.reserve(locale: loc)
        if await AssetInventory.status(forModules: [t]) != .installed, let r = try await AssetInventory.assetInstallationRequest(supporting: [t]) { try await r.downloadAndInstall() }
        let a = SpeechAnalyzer(modules: [t]), f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [t]), (s, c) = AsyncStream<AnalyzerInput>.makeStream()
        results = Task { @MainActor [weak self] in do { for try await r in t.results { guard let s = self else { return }; let w = String(r.text.characters)
            if r.isFinal { s.soft = ""; s.lines.append((Date(), w.trimmingCharacters(in: .whitespaces))); s.lines.removeAll { $0.0.timeIntervalSinceNow < -300 } } else { s.soft = w } } } catch {} }
        try await a.start(inputSequence: s); lock.withLock { analyzer = a; feed = c; format = f; conv = nil }; on = true
        lockSign = DistributedNotificationCenter.default().addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }
        guard sound else { return }
        do {
            let all = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true); guard let d = all.displays.first else { throw DBError(description: "No screen found.") }
            let k = SCStreamConfiguration(); k.capturesAudio = true; k.excludesCurrentProcessAudio = true; k.sampleRate = 48000; k.channelCount = 1
            k.width = 2; k.height = 2; k.minimumFrameInterval = CMTime(value: 60, timescale: 1)   // only the sound is used; no picture output is ever added
            let x = SCStream(filter: SCContentFilter(display: d, excludingWindows: []), configuration: k, delegate: self); try x.addStreamOutput(self, type: .audio, sampleHandlerQueue: q); try await x.startCapture(); stream = x
        } catch { stop(); throw error }
    }
    @MainActor func stop() {
        on = false; if let l = lockSign { DistributedNotificationCenter.default().removeObserver(l); lockSign = nil }; let x = stream; stream = nil; Task { try? await x?.stopCapture() }
        let a = lock.withLock { () -> SpeechAnalyzer? in feed?.finish(); feed = nil; let a = analyzer; analyzer = nil; return a }; Task { await a?.cancelAndFinishNow() }
        results?.cancel(); results = nil; lines = []; soft = ""
    }
    func take(_ b: AVAudioPCMBuffer) {
        lock.lock(); defer { lock.unlock() }; guard let f = format, let feed else { return }
        if conv == nil || conv!.inputFormat != b.format { conv = AVAudioConverter(from: b.format, to: f) }
        if let k = conv, let o = Voice.convert(b, k, f) { feed.yield(AnalyzerInput(buffer: o)) }
    }
    func stream(_ s: SCStream, didOutputSampleBuffer b: CMSampleBuffer, of t: SCStreamOutputType) {
        guard t == .audio, b.isValid, let d = b.formatDescription, let f = AVAudioFormat(cmAudioFormatDescription: d) as AVAudioFormat?, let p = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: AVAudioFrameCount(b.numSamples)) else { return }
        p.frameLength = AVAudioFrameCount(b.numSamples)
        if CMSampleBufferCopyPCMDataIntoAudioBufferList(b, at: 0, frameCount: Int32(b.numSamples), into: p.mutableAudioBufferList) == noErr { take(p) }
    }
    func stream(_ s: SCStream, didStopWithError e: Error) { DispatchQueue.main.async { if self.on { self.stop(); self.onStop(e.localizedDescription) } } }
    /// Tests play a file through the same path.
    func hear(_ u: URL) throws {
        let f = try AVAudioFile(forReading: u); Thread.detachNewThread { [weak self] in
            while let b = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 4096), (try? f.read(into: b)) != nil, b.frameLength > 0 { self?.take(b); Thread.sleep(forTimeInterval: 4096 / f.processingFormat.sampleRate / 2) }
            let z = AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: 4096)!; z.frameLength = 4096; for _ in 0..<30 { self?.take(z); Thread.sleep(forTimeInterval: 0.05) } }
    }
}
