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

/// The veil behind the words: the desktop softened and dimmed, with no edge, and the theme's few marks of light on top.
final class GlassView: NSView {
    struct Box: Equatable { var l: CGFloat, r: CGFloat, t: CGFloat, b: CGFloat }
    let docked: Bool
    var rest: Box { didSet { if !open && !moving { box = rest } } }
    private(set) var box: Box
    private var vel = [CGFloat](repeating: 0, count: 4)
    private var goal: Box
    private(set) var open = false
    var fullWidth: CGFloat
    var onSettle: (Bool) -> Void = { _ in }
    var onMove: () -> Void = {}

    private let holder = NSView(), lens = NSVisualEffectView(), mask = CAShapeLayer(), tint = CAShapeLayer(), fine = CAShapeLayer(), bright = CAShapeLayer(), art = CALayer()
    private var link: CADisplayLink?, last: CFTimeInterval = 0, moving = false
    private(set) var path = CGPath(rect: .zero, transform: nil)
    override var isFlipped: Bool { true }

    init(frame: NSRect, rest: Box, docked: Bool, fullWidth: CGFloat) {
        self.rest = rest; box = rest; goal = rest; self.docked = docked; self.fullWidth = fullWidth
        super.init(frame: frame)
        wantsLayer = true
        holder.frame = bounds; holder.autoresizingMask = [.width, .height]; holder.wantsLayer = true; addSubview(holder)
        lens.frame = bounds; lens.autoresizingMask = [.width, .height]; lens.material = .hudWindow; lens.blendingMode = .behindWindow; lens.state = .active; lens.appearance = NSAppearance(named: .darkAqua); holder.addSubview(lens)
        let paint = NSView(frame: bounds); paint.autoresizingMask = [.width, .height]; paint.wantsLayer = true; addSubview(paint)
        art.frame = bounds; art.isGeometryFlipped = !(paint.layer?.contentsAreFlipped() ?? false); paint.layer?.addSublayer(art)
        // A mask with a wide soft edge, so there's no border to see.
        for l in [mask, tint] { l.shadowOffset = .zero; l.shadowRadius = Frame.feather; l.shadowOpacity = 1 }
        mask.shadowColor = NSColor.black.cgColor; holder.layer?.mask = mask
        for l in [fine, bright] { l.shadowOffset = .zero; l.shadowRadius = 4; l.shadowOpacity = 0.8 }
        [tint, fine, bright].forEach { $0.actions = ["path": NSNull(), "shadowPath": NSNull(), "opacity": NSNull(), "bounds": NSNull(), "position": NSNull()]; art.addSublayer($0) }
        dress()
    }
    /// Puts on the current theme.
    func dress() {
        let c = NSColor(Look.cyan), dots = Look.theme == .mind
        tint.shadowColor = NSColor(Look.veil).cgColor
        for (l, a, w) in [(fine, 0.45, 0.9), (bright, 1.0, 1.5)] as [(CAShapeLayer, CGFloat, CGFloat)] { l.fillColor = dots ? c.withAlphaComponent(a).cgColor : nil; l.strokeColor = dots ? nil : c.withAlphaComponent(a).cgColor; l.lineWidth = w; l.shadowColor = c.cgColor }
        draw(0)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ p: NSPoint) -> NSView? { nil }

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
        let dt = CGFloat(min(0.05, last == 0 ? 0.016 : l.timestamp - last)); last = l.timestamp
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { box = goal; vel = [0, 0, 0, 0] }
        else if moving {
            // Eases into place. Nothing overshoots.
            let w: CGFloat = open ? 12 : 16
            (box.l, vel[0]) = Self.spring(box.l, vel[0], goal.l, dt, w); (box.r, vel[1]) = Self.spring(box.r, vel[1], goal.r, dt, w); (box.t, vel[2]) = Self.spring(box.t, vel[2], goal.t, dt, w); (box.b, vel[3]) = Self.spring(box.b, vel[3], goal.b, dt, w)
        }
        let far = max(abs(box.l - goal.l), abs(box.r - goal.r), abs(box.t - goal.t), abs(box.b - goal.b)), v = vel.map { abs($0) }.max()!
        if moving, far < 0.3, v < 2 { box = goal; vel = [0, 0, 0, 0]; moving = false; onSettle(open); draw(l.timestamp); stop(); return }
        draw(l.timestamp); onMove()
    }
    /// The exact solution of a critically damped spring: quick, smooth, and it can't blow up on a slow frame.
    static func spring(_ x: CGFloat, _ v: CGFloat, _ to: CGFloat, _ dt: CGFloat, _ w: CGFloat) -> (CGFloat, CGFloat) { let d = x - to, c = v + w * d, e = exp(-w * dt); return (to + (d + c * dt) * e, (v - w * c * dt) * e) }
    var grown: CGFloat { let w = rest.r - rest.l; return fullWidth - w < 1 ? 1 : max(0, min(1, (box.r - box.l - w) / (fullWidth - w))) }

    private func draw(_ time: CFTimeInterval) {
        let k = docked ? grown : 1, r = CGRect(x: box.l, y: box.t, width: max(1, box.r - box.l), height: max(1, box.b - box.t))
        CATransaction.begin(); CATransaction.setDisableActions(true); defer { CATransaction.commit() }
        path = CGPath(rect: r, transform: nil)
        // Only the blur of the shape is drawn, never the shape itself.
        let v = Frame.veil(r, docked: docked), c = min(Look.radius, v.width / 2.1, v.height / 2.1)
        let soft = CGPath(roundedRect: v, cornerWidth: c, cornerHeight: c, transform: nil); var flip = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: bounds.height)
        mask.shadowPath = (holder.layer?.contentsAreFlipped() ?? false) ? soft : soft.copy(using: &flip); tint.shadowPath = soft
        let o = Float(docked ? min(1, k * 1.6) : 1); holder.alphaValue = CGFloat(o); tint.opacity = o * Float(Look.dim)
        let f = Frame.paths(r, docked: docked), late = Float(docked ? max(0, k * 2.5 - 1.5) : 1); fine.path = f.fine; bright.path = f.bright; fine.opacity = late; bright.opacity = late   // the marks come up last
        holder.isHidden = docked && k < 0.01; art.isHidden = holder.isHidden
    }
    func contains(_ p: CGPoint) -> Bool { box.b - box.t > 1 && path.contains(p) }
}
