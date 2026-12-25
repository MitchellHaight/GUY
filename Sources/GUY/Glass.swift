import AppKit
import QuartzCore
import SwiftUI

final class FloatPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r }
    var onEscape: () -> Void = {}
    override func cancelOperation(_ sender: Any?) { onEscape() }
}

/// The notch, on the first screen that has one. Same rule as Clatt.
struct Notch {
    let screen: NSScreen, rect: NSRect
    static func find() -> Notch? {
        for s in NSScreen.screens {
            let h = s.safeAreaInsets.top; guard h > 0 else { continue }
            var w: CGFloat = 200, x = s.frame.midX - 100
            if let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea { w = s.frame.width - l.width - r.width; x = s.frame.minX + l.width }
            return Notch(screen: s, rect: NSRect(x: x, y: s.frame.maxY - h, width: w, height: h))
        }
        return nil
    }
    /// No notch (an outside display, lid shut): he comes from the middle of the top edge instead.
    static func place() -> Notch {
        find() ?? { let s = NSScreen.main ?? NSScreen.screens[0]; return Notch(screen: s, rect: NSRect(x: s.frame.midX - 90, y: s.frame.maxY - 2, width: 180, height: 2)) }()
    }
}

/// Clatt's surface, in native layers. One outline cuts Apple's glass and draws the edge, so they can't drift apart.
final class GlassView: NSView {
    struct Box: Equatable { var l: CGFloat, r: CGFloat, t: CGFloat, b: CGFloat }
    let docked: Bool
    var rest: Box { didSet { if !open && !moving { box = rest } } }
    private(set) var box: Box
    private var vel = [CGFloat](repeating: 0, count: 4)
    private var goal: Box
    private(set) var open = false
    var fullWidth: CGFloat
    /// Warm colour on the glint: how hard he's pushing, 0 to 1.
    var heat: CGFloat = 0 { didSet { colourGlint() } }
    /// The edge keeps drifting while open. Off for the desktop widget once it settles, to save power.
    var alive = true
    var onSettle: (Bool) -> Void = { _ in }
    var onMove: () -> Void = {}

    private let holder = NSView(), lens = NSGlassEffectView(), mask = CAShapeLayer()
    private let tint = CAShapeLayer(), ink = CAGradientLayer(), edge = CAShapeLayer(), in1 = CAShapeLayer(), in2 = CAShapeLayer(), glint = CAGradientLayer(), glintMask = CAShapeLayer(), art = CALayer()
    private let below = NSView(), shade = CAShapeLayer(), wall = CAGradientLayer(), grain = CALayer(), stuff = NSView()
    private var link: CADisplayLink?, last: CFTimeInterval = 0, moving = false, tick = 0
    private(set) var path = CGPath(rect: .zero, transform: nil)
    override var isFlipped: Bool { true }

    init(frame: NSRect, rest: Box, docked: Bool, fullWidth: CGFloat) {
        self.rest = rest; box = rest; goal = rest; self.docked = docked; self.fullWidth = fullWidth
        super.init(frame: frame)
        wantsLayer = true
        below.frame = bounds; below.autoresizingMask = [.width, .height]; below.wantsLayer = true; addSubview(below); below.layer?.addSublayer(shade); shade.isGeometryFlipped = false
        holder.frame = bounds; holder.autoresizingMask = [.width, .height]; holder.wantsLayer = true
        lens.style = .regular; lens.appearance = NSAppearance(named: .darkAqua); holder.addSubview(lens); addSubview(holder)
        stuff.frame = bounds; stuff.autoresizingMask = [.width, .height]; stuff.wantsLayer = true; holder.addSubview(stuff); stuff.layer?.addSublayer(wall); stuff.layer?.addSublayer(grain)
        let paint = NSView(frame: bounds); paint.autoresizingMask = [.width, .height]; paint.wantsLayer = true; addSubview(paint)
        art.frame = bounds; art.isGeometryFlipped = !(paint.layer?.contentsAreFlipped() ?? false); paint.layer?.addSublayer(art)
        holder.layer?.mask = mask
        tint.fillColor = NSColor(srgbRed: 0.02, green: 0.075, blue: 0.10, alpha: 0.64).cgColor
        tint.shadowColor = NSColor(srgbRed: 0.02, green: 0.075, blue: 0.10, alpha: 1).cgColor; tint.shadowOpacity = 0.6; tint.shadowRadius = 9; tint.shadowOffset = .zero
        ink.type = .radial; ink.colors = [NSColor.black.cgColor, NSColor.black.withAlphaComponent(0.9).cgColor, NSColor.black.withAlphaComponent(0.3).cgColor, NSColor.clear.cgColor]
        ink.locations = [0, 0.38, 0.7, 1]; ink.startPoint = CGPoint(x: 0.5, y: 0.5); ink.endPoint = CGPoint(x: 1, y: 1); ink.isHidden = !docked
        for l in [edge, in1, in2] { l.fillColor = nil }
        glint.type = .radial; glint.startPoint = CGPoint(x: 0.5, y: 0.5); glint.endPoint = CGPoint(x: 1, y: 1); glintMask.fillColor = nil; glintMask.strokeColor = NSColor.black.cgColor; glintMask.lineWidth = 2.4
        glint.mask = glintMask
        [shade, wall, grain].forEach { $0.actions = ["path": NSNull(), "bounds": NSNull(), "position": NSNull(), "contents": NSNull(), "colors": NSNull(), "shadowPath": NSNull()] }
        [tint, ink, in1, in2, edge, glint].forEach { $0.actions = ["path": NSNull(), "bounds": NSNull(), "position": NSNull(), "opacity": NSNull(), "colors": NSNull()]; art.addSublayer($0) }
        dress()
    }
    /// Puts on the current theme: what the panel is made of, its edge, and how it moves.
    func dress() {
        let t = Look.theme, glass = t == .glass
        lens.isHidden = !glass; tint.isHidden = !glass; ink.isHidden = !docked || !glass; stuff.isHidden = glass; shade.isHidden = glass; glint.isHidden = !(glass || t == .eye)
        func line(_ l: CAShapeLayer, _ c: Color, _ w: CGFloat) { l.strokeColor = NSColor(c).cgColor; l.lineWidth = w; l.isHidden = w == 0 }
        switch t {
        case .big: line(edge, Color(0x3C86C4, 0.55), 2); line(in1, .white.opacity(0.75), 4); line(in2, .white.opacity(0.22), 7); insets = (3.5, 9); spring = (0.9, 0.5); wobble = 2.2
        case .fight: line(edge, Look.ink, 5); line(in1, Look.ink, 1.4); line(in2, .clear, 0); insets = (8, 9); spring = (1.35, 1); wobble = 0
        case .eye: line(edge, Color(0xD9A95F), 2.4); line(in1, .black.opacity(0.55), 3); line(in2, Color(0xC79A58, 0.5), 0.9); insets = (2.6, 8); spring = (0.85, 0.9); wobble = 0
        case .ink: line(edge, Look.ink.opacity(0.30), 1); line(in1, .white.opacity(0.35), 1.2); line(in2, .clear, 0); insets = (1.6, 9); spring = (0.8, 0.95); wobble = 1
        case .glass: let w = Color(red: 0.957, green: 0.984, blue: 0.976); line(edge, w.opacity(0.78), 1.3); line(in1, w.opacity(0.2), 0.9); line(in2, w.opacity(0.1), 0.9); insets = (7, 15); spring = (1, 0.72); wobble = 3
        }
        if !glass {
            wall.colors = Look.wall.map { NSColor($0.0).cgColor }; wall.locations = Look.wall.map { NSNumber(value: Double($0.1)) }; wall.startPoint = CGPoint(x: 0.5, y: 0); wall.endPoint = CGPoint(x: 0.5, y: 1)
            let r = ImageRenderer(content: Texture().frame(width: bounds.width, height: bounds.height)); r.scale = 2; grain.contents = r.cgImage; grain.frame = bounds; grain.contentsScale = 2
            shade.fillColor = NSColor(Look.wall.last!.0).cgColor; shade.shadowColor = NSColor(t == .big ? Color(0x0B2A4A) : .black).cgColor; shade.shadowOpacity = t == .ink ? 0.28 : 0.38; shade.shadowRadius = t == .fight ? 5 : 11; shade.shadowOffset = CGSize(width: 0, height: (below.layer?.contentsAreFlipped() ?? false) ? 5 : -5)
        }
        colourGlint(); draw(0); if open { run() }
    }
    private var insets: (CGFloat, CGFloat) = (7, 15), spring: (CGFloat, CGFloat) = (1, 0.72), wobble: CGFloat = 3
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ p: NSPoint) -> NSView? { nil }

    private func colourGlint() {
        let cool = NSColor(srgbRed: 0.53, green: 0.92, blue: 0.98, alpha: 1), warm = NSColor(srgbRed: 1, green: 0.55, blue: 0.36, alpha: 1)
        let c = cool.blended(withFraction: heat, of: warm) ?? cool
        glint.colors = [NSColor.white.cgColor, c.cgColor, c.withAlphaComponent(0.55).cgColor, c.withAlphaComponent(0).cgColor]; glint.locations = [0, 0.2, 0.5, 1]
    }
    func set(open o: Bool, height: CGFloat? = nil, at top: CGFloat? = nil) {
        open = o
        if o { let cx = (rest.l + rest.r) / 2, t = top ?? rest.t; goal = Box(l: cx - fullWidth / 2, r: cx + fullWidth / 2, t: t, b: t + (height ?? goal.b - goal.t)) } else { goal = rest }
        run()
    }
    func jump() { box = goal; vel = [0, 0, 0, 0]; draw(0) }
    private func run() {
        moving = true
        guard link == nil else { return }
        last = 0; link = displayLink(target: self, selector: #selector(step(_:))); link?.add(to: .main, forMode: .common)
    }
    func stop() { link?.invalidate(); link = nil }

    @objc private func step(_ l: CADisplayLink) {
        let dt = CGFloat(min(0.05, last == 0 ? 0.016 : l.timestamp - last)); last = l.timestamp; tick += 1
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { box = goal; vel = [0, 0, 0, 0] }
        else if moving {
            let sideW: CGFloat = 15 * spring.0, w: CGFloat = 13 * spring.0, z = spring.1
            (box.l, vel[0]) = Self.spring(box.l, vel[0], goal.l, dt, sideW, open ? z : 1); (box.r, vel[1]) = Self.spring(box.r, vel[1], goal.r, dt, sideW, open ? z : 1)
            (box.t, vel[2]) = Self.spring(box.t, vel[2], goal.t, dt, w, open ? z : 1); (box.b, vel[3]) = Self.spring(box.b, vel[3], goal.b, dt, w, open ? min(1, z * 0.88) : 1)
        }
        let far = max(abs(box.l - goal.l), abs(box.r - goal.r), abs(box.t - goal.t), abs(box.b - goal.b)), v = vel.map { abs($0) }.max()!
        if moving, far < 0.3, v < 2 { box = goal; vel = [0, 0, 0, 0]; moving = false; onSettle(open); if !open || !alive { draw(l.timestamp); stop(); return } }
        if moving || tick % 4 == 0 { draw(l.timestamp) }   // the drifting edge only needs a quarter of the frames
        if moving { onMove() }
    }
    /// The exact solution of a damped spring, so it can't blow up on a slow frame. z = 1 means no overshoot.
    static func spring(_ x: CGFloat, _ v: CGFloat, _ to: CGFloat, _ dt: CGFloat, _ w: CGFloat, _ z: CGFloat) -> (CGFloat, CGFloat) {
        let d = x - to
        if z >= 1 { let c = v + w * d, e = exp(-w * dt); return (to + (d + c * dt) * e, (v - w * c * dt) * e) }
        let q = w * sqrt(1 - z * z), e = exp(-z * w * dt), c = cos(q * dt), n = sin(q * dt), k = (v + z * w * d) / q
        return (to + e * (d * c + k * n), e * ((k * q - z * w * d) * c - (d * q + z * w * k) * n))
    }
    var grown: CGFloat { let w = rest.r - rest.l; return fullWidth - w < 1 ? 1 : max(0, min(1, (box.r - box.l - w) / (fullWidth - w))) }

    /// Clatt's outline, inset by m. Docked: the notch's own shape, bigger, with small flared ears at the top.
    private func outline(_ m: CGFloat, _ t: CGFloat) -> CGPath {
        let k = docked ? grown : 1, a = max(5, (box.r - box.l) / 2 - m), cx = (box.l + box.r) / 2, T = docked ? 0 : box.t + m, B = max(T + 6, box.b - m - (docked ? k * 5 : 0))
        let rad = min((B - T) * 0.49, a * 0.6, (docked ? 10 + k * (Look.radius - 10) : Look.radius * 0.81)) * (1 - m / 90), q2 = CGFloat.pi / 2
        var p: [(CGFloat, CGFloat, CGFloat, CGFloat)] = []
        if docked { let ear = k * 14 * exp(-m / 14); for i in 0...8 { let q = CGFloat(i) / 8 * q2; p.append((a + ear - ear * sin(q), ear - ear * cos(q), 1, 0)) } }
        else {
            for i in 0...14 { p.append(((a - rad) * CGFloat(i) / 14, T, 0, -1)) }
            for i in 1...12 { let q = CGFloat(i) / 12 * q2; p.append((a - rad + rad * pow(sin(q), 0.86), T + rad - rad * pow(max(0, cos(q)), 0.86), sin(q), -cos(q))) }
        }
        let s0 = p.last!.1, s1 = B - rad
        for i in 1...18 { p.append((a, s0 + (s1 - s0) * CGFloat(i) / 18, 1, 0)) }
        for i in 1...14 { let q = CGFloat(i) / 14 * q2; p.append((a - rad + rad * pow(max(0, cos(q)), 0.86), s1 + rad * pow(sin(q), 0.86), cos(q), sin(q))) }
        for i in 1...40 { p.append(((a - rad) * (1 - CGFloat(i) / 40), B, 0, 1)) }
        let all = p + p.dropLast().reversed().map { (-$0.0, $0.1, -$0.2, $0.3) }, n = CGFloat(all.count - 1), out = CGMutablePath()
        for (i, e) in all.enumerated() {
            let z = CGFloat(i) / n * .pi * 2, f = k * (docked ? min(1, e.1 / 46) : 1)
            let d: CGFloat = Look.theme == .ink ? (0.9 * sin(31 * z) + 0.7 * sin(53 * z + 1) + 0.6 * sin(17 * z + 2)) * f   // torn paper: rough, and still
                : alive ? (0.63 * sin(3 * z + t * 0.62 + m * 0.03) + 0.37 * sin(5 * z - t * 0.9)) * f * wobble : 0
            let q = CGPoint(x: cx + e.0 + e.2 * d, y: e.1 + e.3 * d)
            i == 0 ? out.move(to: q) : out.addLine(to: q)
        }
        if !docked { out.closeSubpath() }
        return out
    }
    private func draw(_ time: CFTimeInterval) {
        let t = CGFloat(time.truncatingRemainder(dividingBy: 10_000)), k = docked ? grown : 1
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        path = outline(0, t); if !shade.isHidden { shade.path = (below.layer?.contentsAreFlipped() ?? false) ? path : { var f = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: bounds.height); return path.copy(using: &f) }(); shade.shadowPath = shade.path
            let f = stuff.layer?.contentsAreFlipped() ?? false, H = max(1, box.b - box.t); wall.frame = CGRect(x: box.l - 20, y: f ? box.t : bounds.height - box.b, width: box.r - box.l + 40, height: H); wall.startPoint.y = f ? 0 : 1; wall.endPoint.y = f ? 1 : 0 }
        var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: bounds.height)
        mask.path = (holder.layer?.contentsAreFlipped() ?? false) ? path : path.copy(using: &flip)
        let up: CGFloat = docked ? 60 : 0, h = max(1, box.b - box.t) + up
        lens.frame = NSRect(x: box.l, y: holder.isFlipped ? box.t - up : bounds.height - box.b, width: max(1, box.r - box.l), height: h); lens.cornerRadius = docked ? 10 + k * 32 : 34
        tint.path = outline(6 + 8 * k, t)
        let w = rest.r - rest.l, nh = max(20, rest.b - rest.t)
        ink.frame = CGRect(x: (box.l + box.r) / 2 - w * (0.62 + 0.5 * k), y: -nh * (1 + 1.5 * k), width: w * (1.24 + k), height: nh * (2 + 3 * k))
        edge.path = path; in1.path = outline(insets.0 * k + 1, t); in2.path = outline(insets.1 * k + 1, t)
        let o = Float(docked ? min(1, k * 6) : 1); [edge, in1, in2, glint].forEach { $0.opacity = o }
        // A lit stretch of the edge, wandering slowly along the bottom.
        let gx = (box.l + box.r) / 2 + cos(t * 0.22) * (box.r - box.l) * 0.4, g = CGRect(x: gx - 190, y: box.b - 190, width: 380, height: 380)
        glint.frame = g; var mv = CGAffineTransform(translationX: -g.minX, y: -g.minY); glintMask.path = path.copy(using: &mv)
        holder.isHidden = docked && k < 0.01; below.isHidden = holder.isHidden
        art.isHidden = holder.isHidden
    }
    func contains(_ p: CGPoint) -> Bool { box.b - box.t > 1 && path.contains(p) }
}
