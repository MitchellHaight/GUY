import AppKit
import MetalKit
import SwiftUI

enum Mood: String, CaseIterable { case idle, listening, thinking, speaking, pushing }

/// What the orb looks like right now. Each number glides to its target, so moods melt into each other.
struct OrbLook {
    var a = SIMD3<Float>(0.30, 0.78, 0.92), b = SIMD3<Float>(0.75, 0.97, 1.0)
    var swirl: Float = 0.25, glow: Float = 0.5, ring: Float = 0.3, core: Float = 0.8, sharp: Float = 0, inward: Float = 0
    static func of(_ m: Mood) -> OrbLook {
        switch m {
        case .idle: OrbLook()
        case .listening: OrbLook(a: [0.25, 0.86, 0.95], b: [0.88, 1, 1], swirl: 0.35, glow: 0.8, ring: 1, core: 1, sharp: 0, inward: 0)
        case .thinking: OrbLook(a: [0.95, 0.62, 0.25], b: [1, 0.9, 0.65], swirl: 1.5, glow: 0.7, ring: 0.7, core: 0.65, sharp: 0.15, inward: 1)
        case .speaking: OrbLook(a: [0.35, 0.85, 0.98], b: [1, 1, 1], swirl: 0.55, glow: 1, ring: 0.65, core: 1.15, sharp: 0.1, inward: 0)
        case .pushing: OrbLook(a: [1, 0.36, 0.20], b: [1, 0.84, 0.66], swirl: 0.9, glow: 1, ring: 0.85, core: 1.15, sharp: 0.8, inward: 0)
        }
    }
    mutating func glide(to o: OrbLook, _ k: Float) {
        a += (o.a - a) * k; b += (o.b - b) * k; swirl += (o.swirl - swirl) * k; glow += (o.glow - glow) * k; ring += (o.ring - ring) * k; core += (o.core - core) * k; sharp += (o.sharp - sharp) * k; inward += (o.inward - inward) * k
    }
}

final class OrbRenderer: NSObject, MTKViewDelegate {
    struct U { var a: SIMD4<Float>; var b: SIMD4<Float>; var p: SIMD4<Float>; var q: SIMD4<Float>; var g: SIMD4<Float> }
    static let device = MTLCreateSystemDefaultDevice()
    private static let queue = device?.makeCommandQueue()
    private static let pipe: MTLRenderPipelineState? = {
        guard let d = device else { return nil }
        let lib: MTLLibrary
        do { lib = try d.makeLibrary(source: src, options: nil) } catch { NSLog("GUY: orb shader: \(error)"); return nil }
        let p = MTLRenderPipelineDescriptor(); p.vertexFunction = lib.makeFunction(name: "v"); p.fragmentFunction = lib.makeFunction(name: "f")
        p.colorAttachments[0].pixelFormat = .bgra8Unorm
        return try? d.makeRenderPipelineState(descriptor: p)
    }()
    static var works: Bool { pipe != nil }

    var mood: Mood = .idle
    var level: () -> Float = { 0 }
    var look = OrbLook(), phase: Float = 0, lev: Float = 0, gaze = SIMD2<Float>(0, 0), blink: Float = 0
    private var last = CACurrentMediaTime(), nextBlink = CACurrentMediaTime() + 3, blinkAt: Double = -9, nextLook = CACurrentMediaTime() + 5, wander = SIMD2<Float>(0, 0), clock: Float = 0

    func mtkView(_ v: MTKView, drawableSizeWillChange s: CGSize) {}
    func draw(in v: MTKView) {
        let now = CACurrentMediaTime(), dt = Float(min(0.1, now - last)); last = now
        look.glide(to: .of(mood), 1 - exp(-dt * 5)); phase += dt * look.swirl; clock += dt
        let l = level(); lev += (l - lev) * (1 - exp(-dt * (l > lev ? 30 : 9)))
        // He looks at the pointer when it's near, and glances about when it isn't.
        if let w = v.window {
            let c = w.convertPoint(toScreen: v.convert(NSPoint(x: v.bounds.midX, y: v.bounds.midY), to: nil)), m = NSEvent.mouseLocation
            var d = SIMD2<Float>(Float(m.x - c.x), Float(m.y - c.y)); let far = simd_length(d)
            if now > nextLook { nextLook = now + .random(in: 2...7); wander = .init(.random(in: -0.5...0.5), .random(in: -0.35...0.35)) }
            d = far > 420 || mood == .thinking ? wander : d / max(far, 1) * min(1, far / 160)
            gaze += (d - gaze) * (1 - exp(-dt * 6))
        }
        if now > nextBlink { blinkAt = now; nextBlink = now + .random(in: 2.6...6.5) }
        let bt = Float(now - blinkAt) / 0.2; blink = bt < 1 ? sin(bt * .pi) : 0
        guard let rp = v.currentRenderPassDescriptor, let dr = v.currentDrawable, let cb = Self.queue?.makeCommandBuffer() else { return }
        encode(cb, rp, Float(v.drawableSize.width)); cb.present(dr); cb.commit()
    }
    private func encode(_ cb: MTLCommandBuffer, _ rp: MTLRenderPassDescriptor, _ px: Float) {
        guard let pipe = Self.pipe, let e = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        var u = U(a: .init(look.a, look.glow), b: .init(look.b, look.core), p: .init(clock, lev, phase, px), q: .init(look.ring, look.sharp, look.inward, blink), g: .init(gaze.x, gaze.y, 0, 0))
        e.setRenderPipelineState(pipe); e.setFragmentBytes(&u, length: MemoryLayout<U>.stride, index: 0); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3); e.endEncoding()
    }
    /// One still, for checking the design without a screen.
    static func still(_ m: Mood, px: Int, time: Float, level: Float, gaze: SIMD2<Float> = .zero, blink: Float = 0) -> NSImage? {
        guard let d = device, let cb = queue?.makeCommandBuffer() else { return nil }
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: px, height: px, mipmapped: false); td.usage = [.renderTarget, .shaderRead]; td.storageMode = .shared
        guard let t = d.makeTexture(descriptor: td) else { return nil }
        let r = OrbRenderer(); r.look = .of(m); r.clock = time; r.phase = time * r.look.swirl; r.lev = level; r.gaze = gaze; r.blink = blink
        let rp = MTLRenderPassDescriptor(); rp.colorAttachments[0].texture = t; rp.colorAttachments[0].loadAction = .clear; rp.colorAttachments[0].storeAction = .store; rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        r.encode(cb, rp, Float(px)); cb.commit(); cb.waitUntilCompleted()
        var b = [UInt8](repeating: 0, count: px * px * 4); t.getBytes(&b, bytesPerRow: px * 4, from: MTLRegionMake2D(0, 0, px, px), mipmapLevel: 0)
        guard let cg = b.withUnsafeMutableBytes({ CGContext(data: $0.baseAddress, width: px, height: px, bitsPerComponent: 8, bytesPerRow: px * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage() }) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: px / 2, height: px / 2))
    }

    /// A glass ball. Slow weather inside it, and at the centre a small light made of pixels: the part that looks back.
    static let src = """
    #include <metal_stdlib>
    using namespace metal;
    struct U { float4 a, b, p, q, g; };
    struct V { float4 pos [[position]]; float2 uv; };
    vertex V v(uint i [[vertex_id]]) { float2 c = float2((i << 1) & 2, i & 2); V o; o.pos = float4(c * 2 - 1, 0, 1); o.uv = c * 2 - 1; return o; }
    float h2(float2 p) { p = fract(p * float2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
    float n2(float2 p) { float2 i = floor(p), f = fract(p); f = f * f * (3 - 2 * f); return mix(mix(h2(i), h2(i + float2(1, 0)), f.x), mix(h2(i + float2(0, 1)), h2(i + 1), f.x), f.y); }
    float fbm(float2 p) { float s = 0, a = .5; for (int i = 0; i < 4; i++) { s += a * n2(p); p = float2x2(1.6, 1.2, -1.2, 1.6) * p; a *= .5; } return s; }
    fragment float4 f(V in [[stage_in]], constant U &u [[buffer(0)]]) {
        float2 uv = in.uv; float t = u.p.x, lev = u.p.y, ph = u.p.z, aa = 2.5 / u.p.w;
        float glow = u.a.w, core = u.b.w, ring = u.q.x, sharp = u.q.y, inward = u.q.z, blink = u.q.w;
        float3 A = u.a.rgb, B = u.b.rgb; float r = length(uv), an = atan2(uv.y, uv.x);
        float breath = sin(t * 1.25) * .5 + sin(t * .53) * .25;
        // The skin: breathes, ripples with a voice, and tightens into facets when he's pushing.
        float R = .52 + .012 * breath + .03 * lev + (.012 + .035 * lev) * (n2(float2(cos(an), sin(an)) * 2.2 + t * .9) - .5) * 2.;
        R += sharp * .016 * (abs(fract(an / 6.28318 * 9. + ph * .12) - .5) * 4. - 1.);
        float3 col = 0; float alpha = 0;
        if (r < R + aa) {
            float2 s = uv / R; float rr = min(1., dot(s, s)), z = sqrt(1 - rr);
            float2 q = s * (.72 + .4 * (1 - z));
            float tw = ph * .5 + (1 - rr) * (1.4 + inward * 3.5), c = cos(tw), n = sin(tw); q = float2x2(c, n, -n, c) * q;
            float2 w = float2(fbm(q * 1.7 + ph * .22), fbm(q * 1.7 + 7.3 - ph * .18));
            float f1 = fbm(q * 2.1 + w * 2.3 + ph * .1);
            float vein = pow(1 - abs(2 * fbm(q * 2.6 + w * 3. - ph * .15) - 1), mix(9., 16., sharp));
            float3 deep = A * .10 + float3(.004, .018, .03);
            col = deep + A * smoothstep(.32, .85, f1) * (.55 + .5 * glow) + B * vein * (.35 + .6 * glow + lev * .7);
            col *= .45 + .75 * z;
            // The soul. Pixels, in a round cluster, looking where he's looking. Blinking squashes it.
            float N = 11.; float2 e = s * (1 + .12 * rr) - u.g.xy * .24; e.y /= max(.12, 1 - blink * .9);
            float2 cell = floor(e * N) + .5, inb = abs(fract(e * N) - .5);
            float cd = length(cell) / N, size = (.36 + .035 * breath + .16 * lev) * (.75 + .25 * core);
            float on = smoothstep(size, size * .25, cd) * (.72 + .28 * sin(t * 2.1 + h2(cell) * 40.));
            float px = smoothstep(.47, .40, max(inb.x, inb.y));
            col *= mix(.22, 1., smoothstep(size * .55, size * 1.7, length(e)));   // the weather clears around him
            float halo = exp(-length(e) * length(e) / (size * size * 1.6));
            col += A * halo * .55 * core; col = mix(col, mix(A, float3(1), .55 + .45 * on) * (1.05 + .35 * core), clamp(on * px * core, 0., 1.));
            // Glass: a bright rim, a window's reflection up top, a caught light below.
            float fr = pow(1 - z, 2.6); col += mix(A, float3(1), .45) * fr * (.55 + .4 * glow);
            float2 hl = s - float2(-.36, .52); col += float3(.95, 1, 1) * exp(-dot(hl * float2(1, 2.1), hl * float2(1, 2.1)) * 17.) * .55;
            float2 lo = s - float2(.30, -.66); col += B * exp(-dot(lo, lo) * 13.) * .32;
            float body = smoothstep(R + aa, R - aa, r); alpha = body * mix(.80, .97, fr); col *= body;
        }
        // Light in the air around him.
        float out_ = max(0., r - R); float air = exp(-out_ * mix(9., 6., lev)) * step(R, r) * (.20 + .34 * glow + .5 * lev) * smoothstep(1., .72, r);
        col += A * air; alpha = max(alpha, air * .55);
        // Instruments: three broken arcs and a dial of ticks that moves with the voice.
        float hud = 0;
        float s1 = fract(an / 6.28318 + ph * .06), s2 = fract(an / 6.28318 - ph * .035), s3 = fract(an / 6.28318 + ph * .11 + .4);
        hud += smoothstep(aa * 1.3, 0., abs(r - .700)) * (smoothstep(.0, .01, s1) * smoothstep(.36, .35, s1) + smoothstep(.55, .56, s1) * smoothstep(.70, .69, s1)) * .9;
        hud += smoothstep(aa, 0., abs(r - .735)) * (smoothstep(.10, .11, s2) * smoothstep(.82, .81, s2)) * .38;
        hud += smoothstep(aa * 1.8, 0., abs(r - .905)) * smoothstep(.0, .01, s3) * smoothstep(.12, .11, s3) * .8;
        float ti = an / 6.28318 * 72., k = floor(ti), len = .020 + .012 * step(fmod(k + 72., 6.), .5) + lev * .10 * n2(float2(k * .7, t * 7.));
        hud += smoothstep(.5, .5 - aa * 14., abs(fract(ti) - .5) * 6.2) * smoothstep(aa, 0., .795 - r) * smoothstep(aa, 0., r - .795 - len) * .75;
        float drops = inward > .01 ? pow(max(0., n2(float2(an * 5., r * 9. + t * 2.4))), 14.) * smoothstep(.9, .56, r) * step(R, r) * 6. * inward : 0.;
        hud = hud * ring + drops; col += mix(A, B, .35) * hud; alpha = max(alpha, hud * .85);
        return float4(min(col, 1.), clamp(max(alpha, max(col.r, max(col.g, col.b)) * .9), 0., 1.));
    }
    """
}

private struct StillKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues { var still: Bool { get { self[StillKey.self] } set { self[StillKey.self] = newValue } } }

struct OrbView: View {
    var mood: Mood; var level: () -> Float = { 0 }; var fps = 60
    @Environment(\.still) var still
    var body: some View {
        if still { if let i = OrbRenderer.still(mood, px: 480, time: 6.3, level: mood == .speaking || mood == .listening ? 0.55 : 0) { Image(nsImage: i).resizable() } }
        else { Live(mood: mood, level: level, fps: fps) }
    }
    struct Live: NSViewRepresentable {
        var mood: Mood; var level: () -> Float; var fps: Int
        func makeCoordinator() -> OrbRenderer { OrbRenderer() }
        func makeNSView(context: Context) -> MTKView {
            let v = Pass(frame: .zero, device: OrbRenderer.device); v.delegate = context.coordinator; v.layer?.isOpaque = false; v.clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
            v.colorPixelFormat = .bgra8Unorm; v.fps = fps; return v
        }
        func updateNSView(_ v: MTKView, context: Context) { context.coordinator.mood = mood; context.coordinator.level = level; (v as? Pass)?.fps = fps; (v as? Pass)?.check() }
        static func dismantleNSView(_ v: MTKView, coordinator: OrbRenderer) { (v as? Pass)?.end(); v.delegate = nil }
        /// Draws on its own clock, only as often as asked, and not at all when nobody can see it.
        final class Pass: MTKView {
            var fps = 60 { didSet { if fps != oldValue { pace() } } }
            private var link: CADisplayLink?
            private func pace() { let f = Float(fps); link?.preferredFrameRateRange = CAFrameRateRange(minimum: f / 2, maximum: f, preferred: f) }
            @objc private func beat() { draw() }
            func check() { link?.isPaused = !(window?.occlusionState.contains(.visible) ?? false) }
            func end() { link?.invalidate(); link = nil }
            override func hitTest(_ p: NSPoint) -> NSView? { nil }
            private var ob: NSObjectProtocol?
            override func viewDidMoveToWindow() {
                super.viewDidMoveToWindow(); if let o = ob { NotificationCenter.default.removeObserver(o); ob = nil }; end()
                guard let w = window else { return }
                isPaused = true; enableSetNeedsDisplay = false
                link = displayLink(target: self, selector: #selector(beat)); pace(); check(); link?.add(to: .main, forMode: .common)
                ob = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: w, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
            }
        }
    }
}
