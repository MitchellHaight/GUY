import AppKit
import GuyCore
import SwiftUI

/// Pictures of the real screens, drawn off screen. The example data lives in a throwaway database in memory
/// and is labelled in each file name. It never touches the owner's own.
@MainActor enum Snapshots {
    static func run(to root: String) {
        let only = Theme(rawValue: UserDefaults.standard.string(forKey: "theme") ?? "")   // -theme arc draws just that one
        for t in Theme.allCases where only == nil || t == only { Look.theme = t; one(root + "/" + t.rawValue) }
    }
    private static func one(_ dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let sheet = NSImage(size: NSSize(width: 1500, height: 300), flipped: false) { r in
            NSGradient(colors: [NSColor(srgbRed: 0.03, green: 0.05, blue: 0.08, alpha: 1), NSColor(srgbRed: 0.10, green: 0.13, blue: 0.17, alpha: 1)])!.draw(in: r, angle: 60)
            for (n, m) in Mood.allCases.enumerated() { OrbRenderer.still(m, px: 600, time: 4.2 + Float(n) * 3, level: m == .listening ? 0.5 : m == .speaking ? 0.8 : m == .pushing ? 0.45 : 0, gaze: [0.4, -0.3]).map { NSImage(cgImage: $0, size: NSSize(width: 300, height: 300)).draw(in: NSRect(x: n * 300, y: 0, width: 300, height: 300)) } }
            return true
        }
        save(sheet, dir + "/orb-moods.png")
        let blank = Guy(store: try! Store(path: ":memory:")); blank.looking = false
        for m in WidgetMode.allCases { blank.mode = m; widget(blank, dir + "/empty-\(m.rawValue).png") }
        small(blank, dir + "/small-empty"); blank.out = true; blank.mood = .listening; notch(blank, dir + "/notch-listening.png")

        let g = Guy(store: try! Store(path: ":memory:")), s = g.store, t = g.today; g.looking = false
        example(g, at: t.at(14, 35)); g.now = t.at(14, 35)
        UserDefaults.standard.setVolatileDomain(["calendar": "mac"], forName: UserDefaults.argumentDomain)
        for m in WidgetMode.allCases { g.mode = m; widget(g, dir + "/example-\(m.rawValue).png") }
        g.out = true; g.mood = .pushing; g.card = .morning
        g.reply = Persona.morning(now: t.at(7), meetings: g.meetings, connected: true, open: try! s.openTasks(), avoiding: try! s.avoiding(), callOut: try! s.callOut(), lastWorkout: nil).joined(separator: " "); notch(g, dir + "/notch-example-morning.png")
        g.mood = .speaking; g.card = .hour(t, 13); g.pending = .hour(t, 13, "Example app"); g.reply = Persona.askHour(13, guess: "Example app"); notch(g, dir + "/notch-example-hour.png")
        g.pending = .none
        g.seen = Seen(from: "Example app", what: "Example words you selected"); g.card = .seen; g.reply = "This is an example of an explanation. It says what the thing is, then why it matters to you."; notch(g, dir + "/notch-example-seen.png")
        g.draft = .tasks([]); let open = try! s.openTasks()
        g.draft = .plan(open.prefix(3).enumerated().map { Block(start: t.at(15 + $0.offset), minutes: 45, task: $0.element.id, title: $0.element.title) }); g.pending = .draft; g.card = .draft; g.reply = "Example plan. Want it?"; notch(g, dir + "/notch-example-plan.png")
        if let j = try? s.addJob("Example research question") { s.finishJob(j, "Example answer. A real one starts with the answer, then the facts and where each came from.", problem: nil); g.pending = .none; g.draft = nil; g.card = .job(j); g.reply = "That thing you handed me is done."; notch(g, dir + "/notch-example-job.png") }
        render(VStack(spacing: 14) { HandsSign(state: .ready, phrase: "Hey GUY"); HandsSign(state: .working, phrase: ""); HandsSign(state: .waiting, phrase: "") }.padding(20).background(Color.gray), dir + "/hands.png")
        g.card = .none
        small(g, dir + "/small-example"); g.mode = .now; test(g, dir)
        let a = card(g, .now, dir), b2 = card(g, .income, dir)
        render(VStack(spacing: 26) {   // one tall picture to judge a look from a phone
            island(g)
            HStack(alignment: .top, spacing: 14) { a; b2 }.frame(width: 814)
            HStack(spacing: 34) { ForEach([Mood.listening, .thinking, .pushing], id: \.self) { m in VStack(spacing: 4) { OrbView(mood: m).frame(width: 210, height: 210); Text(["listening": "Listening", "thinking": "Thinking", "pushing": "Pushing you"][m.rawValue]!).type(16, 500, .white.opacity(0.85)) } } }
        }.padding(.bottom, 26).frame(width: 830).background(wall), dir + "/look.png")
        g.card = .income(t.month); g.reply = Persona.income(g.report!, confirmed: []); notch(g, dir + "/notch-example-income.png")
    }
    /// Made-up entries, all marked "Example", for a memory that is thrown away.
    static func example(_ g: Guy, at now: Date) {
        let s = g.store, t = g.today
        _ = try! s.addTask("Example: call the bank", due: t.adding(-4)); _ = try! s.addTask("Example: send the invoice", due: t); _ = try! s.addTask("Example: book a dentist", due: t.adding(2)); _ = try! s.addTask("Example: sort the garage")
        try! s.rollOver()
        g.meetings = [Meeting(id: "1", title: "Example meeting", start: now.addingTimeInterval(1500), end: now.addingTimeInterval(3300), link: URL(string: "https://example.com")), Meeting(id: "2", title: "Example dinner", start: now.addingTimeInterval(9900), end: now.addingTimeInterval(15300))]; g.calendarAt = now
        try! s.logHour(t, 9, "Example: editing", origin: "told"); try! s.logHour(t, 10, "Example: email", origin: "confirmed"); try! s.addUse("Example app", from: t.at(13), to: t.at(14))
        for (i, m) in [31.0, 26.5, 0, 48, 28, 33, 61, 40].enumerated() where m > 0 { try! s.add(Workout(start: t.adding(-7 * i).at(6), kind: "Run", minutes: m, meters: m * 185, effort: 6, feel: i == 0 ? "Example: legs heavy, finished strong" : "")) }
        let b = try! s.addBusiness(name: "Example business"); for (d, c) in [(1, 120000), (2, 45050)] { try! s.addIncome(b, Day(y: t.y, m: t.m, d: d), cents: c) }
        let last = Day(y: t.y, m: t.m, d: 1).adding(-1).month; try! s.confirmMonth(last, currency: "USD", cents: 98000, work: "")
        g.report = IncomeReport(month: t.month, lines: [.init(business: try! s.businesses()[0], cents: 165050, working: "$1,200 + $450.50")])
    }
    /// The app icon: him, on dark glass.
    static func icon(to dir: String) {
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        // The iPhone's: full square, no transparency. iOS rounds it.
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!, x = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!, full = CGRect(x: 0, y: 0, width: 1024, height: 1024)
        x.drawLinearGradient(CGGradient(colorsSpace: cs, colors: [CGColor(srgbRed: 0.01, green: 0.03, blue: 0.05, alpha: 1), CGColor(srgbRed: 0.05, green: 0.12, blue: 0.16, alpha: 1)] as CFArray, locations: nil)!, start: .zero, end: CGPoint(x: 400, y: 1024), options: [])
        if let f = OrbRenderer.still(.idle, px: 1024, time: 4.2, level: 0.35, gaze: [0.2, 0.1]) { x.draw(f, in: full.insetBy(dx: 40, dy: 40)) }
        if let i = x.makeImage(), let d = NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:]) { try? d.write(to: URL(fileURLWithPath: dir + "/phone.png")) }
        for (n, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
            let k = CGFloat(px), r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
            let b = NSRect(x: k * 0.098, y: k * 0.098, width: k * 0.804, height: k * 0.804), p = NSBezierPath(roundedRect: b, xRadius: k * 0.18, yRadius: k * 0.18)
            NSGradient(colors: [NSColor(srgbRed: 0.02, green: 0.05, blue: 0.07, alpha: 1), NSColor(srgbRed: 0.10, green: 0.21, blue: 0.24, alpha: 1)])!.draw(in: p, angle: 70)
            NSColor(white: 0.95, alpha: 0.5).setStroke(); p.lineWidth = max(0.5, k * 0.006); p.stroke()
            OrbRenderer.still(.idle, px: 1024, time: 4.2, level: 0.35, gaze: [0.3, -0.2]).map { NSImage(cgImage: $0, size: b.size).draw(in: b.insetBy(dx: k * 0.01, dy: k * 0.01)) }
            NSGraphicsContext.restoreGraphicsState()
            if let d = r.representation(using: .png, properties: [:]) { try? d.write(to: URL(fileURLWithPath: "\(dir)/icon_\(n).png")) }
        }
    }
    static func save(_ i: NSImage, _ p: String) { if let t = i.tiffRepresentation, let r = NSBitmapImageRep(data: t), let d = r.representation(using: .png, properties: [:]) { try? d.write(to: URL(fileURLWithPath: p)) } }
    /// A real, never-shown window, so text fields and menus draw as they do in the app.
    private static func render(_ v: some View, _ p: String) {
        let h = NSHostingView(rootView: v.environment(\.still, true).environment(\.colorScheme, .dark).fixedSize())
        h.frame = NSRect(origin: .zero, size: h.fittingSize)
        let w = NSWindow(contentRect: h.frame, styleMask: .borderless, backing: .buffered, defer: false); w.appearance = NSAppearance(named: .darkAqua); w.contentView = h
        RunLoop.main.run(until: Date().addingTimeInterval(0.25)); h.frame = NSRect(origin: .zero, size: h.fittingSize); h.layoutSubtreeIfNeeded(); shot(h, p)
    }
    static func shot(_ v: NSView, _ p: String) {
        let k = 2.0, r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(v.bounds.width * k), pixelsHigh: Int(v.bounds.height * k), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        r.size = v.bounds.size; v.cacheDisplay(in: v.bounds, to: r); if let d = r.representation(using: .png, properties: [:]) { try? d.write(to: URL(fileURLWithPath: p)) }
    }
    /// The hardest things to stand out from: a white page full of text and pictures, and a dark window full of code.
    static func busy(_ dark: Bool) -> some View {
        Canvas { c, z in
            c.fill(Path(CGRect(origin: .zero, size: z)), with: .color(dark ? Color(0x15171C) : .white)); var y: CGFloat = 14, n = 7
            while y < z.height { var x: CGFloat = CGFloat(n % 4) * 14 + 16; while x < z.width { n = (n * 73 + 41) % 997; let w = CGFloat(18 + n % 74); c.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: 8), cornerRadius: 2), with: .color(dark ? [Color(0x7FB4FF), Color(0xE5C07B), Color(0x98C379), Color(0xC8CCD4)][n % 4].opacity(0.75) : Color(0x30343A).opacity(0.8))); x += w + 8 }; y += 19 }
            for (i, k) in [Color(0xE4572E), Color(0x17BEBB), Color(0xFFC914), Color(0x2E86FF)].enumerated() where !dark { c.fill(Path(roundedRect: CGRect(x: CGFloat(i) * z.width / 4 + 10, y: z.height * [0.12, 0.44, 0.30, 0.70][i], width: z.width / 4.6, height: 120), cornerRadius: 8), with: .color(k)) }
        }
    }
    private static func test(_ g: Guy, _ dir: String) { for d in [false, true] { render(HStack(alignment: .top, spacing: 0) { scene(g, 24); if !Look.theme.wide { island(g) } }.overlay(alignment: .top) { if Look.theme.wide { island(g) } }.padding(10).background(busy(d)), dir + "/over-\(d ? "dark" : "bright").png") } }
    static var wall: LinearGradient { LinearGradient(colors: [Color(0x8A6A54), Color(0x41605C), Color(0x1E3440)], startPoint: .topLeading, endPoint: .bottomTrailing) }
    private static func card(_ g: Guy, _ m: WidgetMode, _ dir: String) -> some View { let p = dir + "/part-\(m.rawValue).png"; g.mode = m; g.out = false; let e: CGFloat = Look.theme.loose ? 30 : 0; if Look.theme.wide { render(scene(g, 0).scaleEffect(0.27).frame(width: 400, height: 233), p) } else { render(WidgetView(guy: g).background(Pane()).padding(e), p) }; g.out = true; defer { try? FileManager.default.removeItem(atPath: p) }; let i = NSImage(contentsOfFile: p) ?? NSImage(); return Image(nsImage: i).padding(-e) }
    /// Core is drawn on a whole laptop screen, because that's what it fills.
    @ViewBuilder private static func scene(_ g: Guy, _ pad: CGFloat) -> some View { if Look.theme.wide { WidgetView(guy: g).frame(width: 1470, height: 860) } else { WidgetView(guy: g).background(Pane()).padding(pad) } }
    static func widget(_ g: Guy, _ p: String) { render(scene(g, 24).background(wall), p) }
    /// `tab` nil draws whatever he's doing; otherwise the panel you get by pointing, or the strip.
    private static func island(_ g: Guy, tab: WidgetMode? = nil) -> some View { let i = Isle(); tab.map { i.show($0) }; return Island(guy: g, isle: i).overlay(alignment: .top) { UnevenRoundedRectangle(bottomLeadingRadius: 10, bottomTrailingRadius: 10).fill(.black).frame(width: 220, height: 38) } }
    static func notch(_ g: Guy, _ p: String) { render(island(g).padding([.horizontal, .bottom], 28).background(wall), p) }
    /// The strip and every panel, over a white page and over a dark one.
    static func small(_ g: Guy, _ p: String) {
        let was = g.out; g.out = false; defer { g.out = was }
        for d in [false, true] { render(VStack(spacing: 22) { island(g); ForEach([[WidgetMode.now, .tasks], [.day, .fitness], [.income, .life]], id: \.self) { r in HStack(alignment: .top, spacing: 22) { ForEach(r, id: \.self) { island(g, tab: $0) } } } }.padding([.horizontal, .bottom], 24).background(busy(d)), p + (d ? "-dark.png" : "-bright.png")) }
    }
}
