import MetalKit
import SwiftUI

enum Mood: String, CaseIterable { case idle, listening, thinking, speaking, pushing }

final class OrbRenderer: NSObject, MTKViewDelegate {
    struct U { var p: SIMD4<Float>; var g: SIMD4<Float>; var m: SIMD4<Float> }
    static let device = MTLCreateSystemDefaultDevice()
    private static let queue = device?.makeCommandQueue()
    private static let lib: MTLLibrary? = { do { return try device?.makeLibrary(source: Faces.src, options: nil) } catch { NSLog("GUY: face shader: \(error)"); return nil } }()
    private static var pipes: [Theme: MTLRenderPipelineState] = [:]
    private static var pipe: MTLRenderPipelineState? {
        if let p = pipes[Look.theme] { return p }
        guard let d = device, let lib else { return nil }
        let p = MTLRenderPipelineDescriptor(), dots = Look.theme == .mind, c = p.colorAttachments[0]!
        p.vertexFunction = lib.makeFunction(name: dots ? "v_mind" : "v"); p.fragmentFunction = lib.makeFunction(name: "f_\(Look.theme.rawValue)"); c.pixelFormat = .bgra8Unorm
        if dots { c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .one }   // light adds up
        let made = try? d.makeRenderPipelineState(descriptor: p); pipes[Look.theme] = made; return made
    }
    static var works: Bool { pipe != nil }

    var mood: Mood = .idle
    var level: () -> Float = { 0 }
    var phase: Float = 0, lev: Float = 0, gaze = SIMD2<Float>(0, 0), blink: Float = 0, mix = SIMD4<Float>.zero   // how much he is listening, thinking, speaking, pushing
    /// Everything turns slowly. Thinking is quicker, never frantic.
    static func speed(_ m: SIMD4<Float>) -> Float { 0.22 + m.y * 0.75 + m.z * 0.15 + m.w * 0.1 }
    static func weights(_ m: Mood) -> SIMD4<Float> { [m == .listening ? 1 : 0, m == .thinking ? 1 : 0, m == .speaking ? 1 : 0, m == .pushing ? 1 : 0] }
    private var last = CACurrentMediaTime(), nextBlink = CACurrentMediaTime() + 3, blinkAt: Double = -9, nextLook = CACurrentMediaTime() + 5, wander = SIMD2<Float>(0, 0), clock: Float = 0

    func mtkView(_ v: MTKView, drawableSizeWillChange s: CGSize) {}
    func draw(in v: MTKView) {
        let now = CACurrentMediaTime(), dt = Float(min(0.1, now - last)); last = now
        mix += (Self.weights(mood) - mix) * (1 - exp(-dt * 4)); phase += dt * Self.speed(mix); clock += dt
        let l = level(); lev += (l - lev) * (1 - exp(-dt * (l > lev ? 30 : 9)))
        // He looks at the pointer when it's near, and glances about when it isn't.
        if now > nextLook { nextLook = now + .random(in: 2...7); wander = .init(.random(in: -0.5...0.5), .random(in: -0.35...0.35)) }
        var d = wander
        #if os(macOS)
        if let w = v.window, mood != .thinking {
            let c = w.convertPoint(toScreen: v.convert(NSPoint(x: v.bounds.midX, y: v.bounds.midY), to: nil)), m = NSEvent.mouseLocation
            let to = SIMD2<Float>(Float(m.x - c.x), Float(m.y - c.y)), far = simd_length(to); if far < 420 { d = to / max(far, 1) * min(1, far / 160) }
        }
        #endif
        gaze += (d - gaze) * (1 - exp(-dt * 2.6))
        if now > nextBlink { blinkAt = now; nextBlink = now + .random(in: 2.6...6.5) }
        let bt = Float(now - blinkAt) / 0.2; blink = bt < 1 ? sin(bt * .pi) : 0
        guard let rp = v.currentRenderPassDescriptor, let dr = v.currentDrawable, let cb = Self.queue?.makeCommandBuffer() else { return }
        encode(cb, rp, Float(v.drawableSize.width)); cb.present(dr); cb.commit()
    }
    private func encode(_ cb: MTLCommandBuffer, _ rp: MTLRenderPassDescriptor, _ px: Float) {
        guard let pipe = Self.pipe, let e = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        var u = U(p: .init(clock, lev, phase, px), g: .init(gaze.x, gaze.y, blink, 0), m: mix); let n = MemoryLayout<U>.stride
        e.setRenderPipelineState(pipe); e.setVertexBytes(&u, length: n, index: 0); e.setFragmentBytes(&u, length: n, index: 0)
        if Look.theme == .mind { let rows = px < 220 ? 64 : 170; e.drawPrimitives(type: .point, vertexStart: 0, vertexCount: rows * rows) } else { e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }
        e.endEncoding()
    }
    /// One still, for checking the design without a screen.
    static func still(_ m: Mood, px: Int, time: Float, level: Float, gaze: SIMD2<Float> = .zero, blink: Float = 0) -> CGImage? {
        guard let d = device, let cb = queue?.makeCommandBuffer() else { return nil }
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: px, height: px, mipmapped: false); td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
        guard let t = d.makeTexture(descriptor: td) else { return nil }
        let r = OrbRenderer(); r.mix = weights(m); r.clock = time; r.phase = time * speed(r.mix); r.lev = level; r.gaze = gaze; r.blink = blink
        let rp = MTLRenderPassDescriptor(); rp.colorAttachments[0].texture = t; rp.colorAttachments[0].loadAction = .clear; rp.colorAttachments[0].storeAction = .store; rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        r.encode(cb, rp, Float(px)); cb.commit(); cb.waitUntilCompleted()
        var b = [UInt8](repeating: 0, count: px * px * 4); t.getBytes(&b, bytesPerRow: px * 4, from: MTLRegionMake2D(0, 0, px, px), mipmapLevel: 0)
        guard let cg = b.withUnsafeMutableBytes({ CGContext(data: $0.baseAddress, width: px, height: px, bitsPerComponent: 8, bytesPerRow: px * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage() }) else { return nil }
        return cg
    }

    // The shaders themselves are in Faces.swift.
}

private struct StillKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var still: Bool { get { self[StillKey.self] } set { self[StillKey.self] = newValue } } }

struct OrbView: View {
    var mood: Mood; var level: () -> Float = { 0 }; var fps = 60
    @Environment(\.still) var still
    var body: some View {
        if still { if let i = OrbRenderer.still(mood, px: 480, time: 6.3, level: mood == .speaking || mood == .listening ? 0.55 : 0) { Image(decorative: i, scale: 2).resizable() } }
        else { Live(mood: mood, level: level, fps: fps) }
    }
    #if os(macOS)
    typealias Rep = NSViewRepresentable
    #else
    typealias Rep = UIViewRepresentable
    #endif
    struct Live: Rep {
        var mood: Mood; var level: () -> Float; var fps: Int
        func makeCoordinator() -> OrbRenderer { OrbRenderer() }
        #if os(macOS)
        func makeNSView(context: Context) -> MTKView { make(context) }
        func updateNSView(_ v: MTKView, context: Context) { update(v, context) }
        static func dismantleNSView(_ v: MTKView, coordinator: OrbRenderer) { (v as? Pass)?.end(); v.delegate = nil }
        #else
        func makeUIView(context: Context) -> MTKView { make(context) }
        func updateUIView(_ v: MTKView, context: Context) { update(v, context) }
        static func dismantleUIView(_ v: MTKView, coordinator: OrbRenderer) { (v as? Pass)?.end(); v.delegate = nil }
        #endif
        func make(_ context: Context) -> MTKView {
            let v = Pass(frame: .zero, device: OrbRenderer.device); v.delegate = context.coordinator
            #if os(macOS)
            v.layer?.isOpaque = false
            #else
            v.isOpaque = false; v.backgroundColor = .clear; v.isUserInteractionEnabled = false
            #endif
            v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            v.colorPixelFormat = .bgra8Unorm; v.fps = fps; return v
        }
        func update(_ v: MTKView, _ context: Context) { context.coordinator.mood = mood; context.coordinator.level = level; (v as? Pass)?.fps = fps; (v as? Pass)?.check() }
        /// Draws on its own clock, only as often as asked, and not at all when nobody can see it.
        final class Pass: MTKView {
            var fps = 60 { didSet { if fps != oldValue { pace() } } }
            private var link: CADisplayLink?
            private func pace() { let f = Float(fps); link?.preferredFrameRateRange = CAFrameRateRange(minimum: f / 2, maximum: f, preferred: f) }
            private(set) var drawn = 0
            @objc private func beat() { drawn += 1; draw() }
            func check() {
                #if os(macOS)
                link?.isPaused = !(window?.occlusionState.contains(.visible) ?? false)
                #else
                link?.isPaused = window == nil
                #endif
            }
            func end() { link?.invalidate(); link = nil }
            #if os(macOS)
            override func hitTest(_ p: NSPoint) -> NSView? { nil }
            private var ob: NSObjectProtocol?
            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow(); if let o = ob { NotificationCenter.default.removeObserver(o); ob = nil }; end()
                guard let w = window else { return }
                isPaused = true; enableSetNeedsDisplay = false
                link = displayLink(target: self, selector: #selector(beat)); pace(); check(); link?.add(to: .main, forMode: .common)
                DispatchQueue.main.async { [weak self] in self?.beat() }   // one frame even if covered, so he is never blank when uncovered
                ob = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
            }
            #else
            override func didMoveToWindow() {
                super.didMoveToWindow(); end(); guard window != nil else { return }
                isPaused = true; enableSetNeedsDisplay = false
                link = CADisplayLink(target: self, selector: #selector(beat)); pace(); check(); link?.add(to: .main, forMode: .common)
            }
            #endif
        }
    }
}
