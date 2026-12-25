import GuyCore
import SwiftUI

/// The whole phone: him at the top, one view of the day beneath, the five views under the thumb.
struct PhoneView: View {
    @ObservedObject var guy: Guy; @ObservedObject var link: MacLink
    @State private var settings = false; @State private var line = ""; @FocusState private var typing: Bool
    var talking: Bool { guy.out && !guy.silent }
    var words: String { guy.reply.isEmpty ? guy.heard : guy.reply }
    var tone: Color { switch guy.mood { case .pushing: Look.ember; case .thinking: Look.amber; default: Look.cyan } }
    var body: some View {
        Group { if Look.theme.loose { pieces } else { framed } }
            .background { ZStack { Color.black; RadialGradient(colors: [Look.cyan.opacity(0.10), .clear], center: UnitPoint(x: 0.5, y: 0.2), startRadius: 10, endRadius: 330); LinearGradient(colors: [.clear, Look.veil.opacity(0.9)], startPoint: .center, endPoint: .bottom) }.ignoresSafeArea() }
            .animation(.easeInOut(duration: 0.3), value: words.isEmpty).animation(.easeInOut(duration: 0.25), value: typing)
            .id(guy.theme)
            .onChange(of: guy.card) { _, c in withAnimation(.easeInOut(duration: 0.28)) { switch c { case .none: break; case .morning: guy.mode = .now; case .tasks: guy.mode = .tasks; case .agenda(let d): guy.viewDay = d; guy.mode = .day; case .income: guy.mode = .income; case .fitness: guy.mode = .fitness; case .hour(let d, _): guy.viewDay = d; guy.mode = .day; case .life: guy.mode = .life; case .draft, .seen, .job: break } } }
            .sheet(isPresented: $settings) { PhoneSettings(guy: guy, link: link) }
            .onAppear { guy.openSettings = { settings = true } }
    }
    /// The same pieces as on the Mac's desktop. What he says comes in above them; talking and typing are under the thumb.
    private var pieces: some View {
        VStack(spacing: 0) {
            HStack { Button { settings = true } label: { HStack(spacing: 7) { Circle().fill(link.state == .on ? Look.cyan : Look.ink.opacity(0.35)).frame(width: 6, height: 6); Text(link.state == .unpaired ? "Pair with your Mac" : link.state == .on ? "Mac connected" : status).type(13.5, 500, link.state == .unpaired ? Look.cyan : Look.soft) }.frame(minHeight: 36).contentShape(Rectangle()) }.buttonStyle(.plain); Spacer() }.padding(.horizontal, 22)
            ScrollViewReader { p in
                ScrollView {
                    VStack(spacing: 7) {
                        if guy.problem != nil || !words.isEmpty || guy.out { said2.id("said").transition(.opacity) }
                        if guy.card == .draft, guy.draft != nil { DraftCard(guy: guy).padding(.horizontal, 20).padding(.vertical, 15).frame(width: Span.w - 4, alignment: .leading).piece("draft", .card, r: 24) }
                        LooseWidget(guy: guy)
                    }.padding(.top, 4).padding(.bottom, 24).frame(maxWidth: .infinity)
                }.scrollIndicators(.never).scrollDismissesKeyboard(.interactively).onChange(of: words) { withAnimation(.easeInOut(duration: 0.25)) { p.scrollTo("said", anchor: .top) } }
            }.mask(VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 20) })
            HStack(spacing: 14) {
                VStack(spacing: 6) {
                    TextField("", text: $line, prompt: Text("Tell him something").foregroundStyle(Look.faint)).textFieldStyle(.plain).type(17).focused($typing).submitLabel(.send).onSubmit(send).accessibilityLabel("Type to GUY")
                    Underline(on: typing)
                }
                Button { typing = false; guy.hotkeyPressed() } label: { OrbView(mood: guy.mood, level: { [guy] in guy.mood == .listening ? guy.ears.level : guy.voice.level }, fps: guy.out ? 60 : 30).frame(width: 84, height: 84).contentShape(Circle()) }.buttonStyle(.plain).accessibilityLabel(guy.out ? "Stop" : "Talk to GUY")
            }.padding(.leading, 24).padding(.trailing, 14).padding(.bottom, 2)
        }
    }
    private var said2: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack { Text(guy.mood == .idle && !guy.out ? "GUY" : label).type(13.5, 600, tone); Spacer(); Button("Done") { typing = false; guy.dismiss(); guy.reply = ""; guy.heard = "" }.buttonStyle(WordButton()).padding(.vertical, -7) }
            if let q = guy.problem { Text(q).type(15, 500, Look.amber).fixedSize(horizontal: false, vertical: true) }
            if !words.isEmpty { Text(words).type(words.count > 110 ? 18 : 22, 300, guy.reply.isEmpty ? Look.soft : Look.ink).lineSpacing(Look.theme == .street ? -4 : 2).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
        }.padding(.horizontal, 20).padding(.vertical, 15).frame(width: Span.w - 4, alignment: .leading).piece("said", .card, r: 24)
    }
    private var framed: some View {
        VStack(spacing: 0) {
            top
            if !typing {
                Button { guy.hotkeyPressed() } label: { OrbView(mood: guy.mood, level: { [guy] in guy.mood == .listening ? guy.ears.level : guy.voice.level }, fps: guy.out ? 60 : 30).frame(width: orb, height: orb).contentShape(Circle()) }
                    .buttonStyle(.plain).accessibilityLabel(guy.out ? "Stop" : "Talk to GUY").padding(.top, 2).transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            speech
            ScrollView {
                VStack(alignment: .leading, spacing: 22) { if guy.card == .draft, guy.draft != nil { DraftCard(guy: guy) }; pane }.padding(.horizontal, 30).padding(.top, 20).padding(.bottom, 30).frame(maxWidth: 560, alignment: .topLeading).frame(maxWidth: .infinity)
            }.scrollIndicators(.never).scrollDismissesKeyboard(.interactively)
                .mask(VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14); Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 18) })
                .overlay { Marks().allowsHitTesting(false).ignoresSafeArea(.keyboard) }.padding(.horizontal, 4)
            if !typing { Tabs(mode: $guy.mode).padding(.horizontal, 18).padding(.top, 10) }
            ask
        }
    }
    private var orb: CGFloat { words.isEmpty ? 218 : 164 }
    private var top: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(guy.now, format: .dateTime.weekday(.wide).month(.wide).day()).type(15, 500, Look.soft)
            Spacer()
            Button { settings = true } label: { HStack(spacing: 7) { Circle().fill(link.state == .on ? Look.cyan : Look.ink.opacity(0.35)).frame(width: 6, height: 6); Text(status).type(13.5, 500, Look.soft); Image(systemName: "slider.horizontal.3").font(.system(size: 15, weight: .light)).foregroundStyle(Look.soft) }.frame(minHeight: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel("Settings. \(status)")
        }.padding(.horizontal, 22)
    }
    private var status: String {
        switch link.state { case .on: "Mac"; case .unpaired: "Not paired"; case .looking: link.waiting > 0 ? "Mac away, \(link.waiting) to send" : "Mac away" }
    }
    @ViewBuilder private var speech: some View {
        VStack(spacing: 7) {
            if let p = guy.problem { Text(p).type(14, 500, Look.amber).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }
            Text(label).type(13, 600, tone)
            if !words.isEmpty {
                ViewThatFits(in: .vertical) { said; ScrollView { said } }.frame(maxHeight: 150)
            }
        }.padding(.horizontal, 30).padding(.top, 2).frame(maxWidth: 560)
    }
    private var said: some View { Text(words).type(guy.reply.isEmpty ? 19 : 22, 300, guy.reply.isEmpty ? Look.soft : Look.ink).multilineTextAlignment(.center).lineSpacing(2).fixedSize(horizontal: false, vertical: true).textSelection(.enabled) }
    private var label: String {
        switch guy.mood { case .listening: "Listening"; case .thinking: "Thinking"; case .speaking: "Speaking"; case .pushing: "Straight up"; case .idle: guy.out ? "Tap to answer" : words.isEmpty ? "Tap to talk" : "GUY" }
    }
    @ViewBuilder private var pane: some View {
        FullPane(guy: guy)
    }
    private var ask: some View {
        HStack(spacing: 12) {
            VStack(spacing: 6) {
                TextField("", text: $line, prompt: Text("Or type to him").foregroundStyle(Look.faint)).textFieldStyle(.plain).type(16).focused($typing).submitLabel(.send).onSubmit(send).accessibilityLabel("Type to GUY")
                Underline(on: typing)
            }
            if guy.out { Button("Done") { typing = false; guy.dismiss(); guy.reply = "" }.buttonStyle(WordButton()) }
        }.padding(.horizontal, 24).padding(.top, 12).padding(.bottom, 10)
    }
    private func send() {
        let t = line.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }; line = ""
        guy.hush(); guy.out = true; guy.silent = true; guy.type(); guy.typing = false; guy.take(t)
    }
}

/// The same frame marks as on the Mac, without the dimming.
struct Marks: View {
    var body: some View {
        Canvas { c, s in
            let f = Frame.paths(CGRect(origin: .zero, size: s), docked: false), g = Look.theme == .mind
            c.drawLayer { l in l.addFilter(.shadow(color: Look.cyan.opacity(0.7), radius: 4))
                if g { l.fill(Path(f.fine), with: .color(Look.cyan.opacity(0.45))); l.fill(Path(f.bright), with: .color(Look.cyan)) } else { l.stroke(Path(f.fine), with: .color(Look.cyan.opacity(0.4)), lineWidth: 0.9); l.stroke(Path(f.bright), with: .color(Look.cyan.opacity(0.9)), lineWidth: 1.5) } }
        }
    }
}

struct PhoneSettings: View {
    @ObservedObject var guy: Guy; @ObservedObject var link: MacLink
    @Environment(\.dismiss) private var close
    @State private var code = ""; @State private var bad = false; @State private var sure = false; @State private var health = SleepLink.on; @State private var note: String?
    var body: some View {
        NavigationStack {
            Form {
                Section("Your Mac") {
                    switch link.state {
                    case .unpaired:
                        Text("On the Mac, open GUY's settings, turn on \u{201C}Let my iPhone connect\u{201D}, then point this phone's camera at the code.")
                        HStack { TextField("Or paste the code", text: $code).textInputAutocapitalization(.never).autocorrectionDisabled().onSubmit(pair); Button("Pair", action: pair).disabled(code.isEmpty) }
                        if bad { Text("That isn't a GUY code. It starts with guy://pair.").foregroundStyle(.orange) }
                    case .looking:
                        Text(link.blocked ? "This phone isn't letting GUY look for your Mac. Turn on Local Network for GUY in Settings." : "Can't see it. GUY has to be open on the Mac, and both on the same Wi-Fi. Everything here still works, and gets sent when it's back.")
                        if link.waiting > 0 { Text("\(link.waiting) change\(link.waiting == 1 ? "" : "s") waiting to be sent.") }
                    case .on: Text(link.waiting > 0 ? "Connected. Sending \(link.waiting)." : "Connected and up to date.")
                    }
                    if let l = link.last { LabeledContent("Last synced", value: l.formatted(.relative(presentation: .named))) }
                    if link.state != .unpaired { Button("Unpair this phone", role: .destructive) { sure = true }.confirmationDialog(link.waiting > 0 ? "\(link.waiting) changes haven't reached the Mac. They stay on this phone." : "GUY stops syncing with the Mac.", isPresented: $sure, titleVisibility: .visible) { Button("Unpair", role: .destructive) { link.unpair() } } }
                }
                Section("Look") {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) { ForEach(Theme.allCases) { t in LookTile(guy: guy, t: t) } }.padding(.vertical, 6)
                }
                Section("Voice") {
                    Toggle("Speak out loud when I talk to him", isOn: Binding(get: { guy.speak }, set: { guy.speak = $0 }))
                    Text("He uses the phone's own British voice here. When you type, he answers in writing.").font(.footnote).foregroundStyle(.secondary)
                }
                Section("Sleep") {
                    Toggle("Read my sleep from Health", isOn: Binding(get: { health }, set: { v in health = v; note = nil; if v { Task { note = await SleepLink.turnOn(guy) } } else { SleepLink.on = false } }))
                    Text(note ?? "Any watch or tracker that saves to Apple Health works. GUY sees hours slept and resting heart rate, and nothing else.").font(.footnote).foregroundStyle(note == nil ? Color.secondary : .orange)
                }
                Section("Reminders") {
                    Toggle("Tell me 5 minutes before a meeting", isOn: Binding(get: { guy.pushy != .silent }, set: { guy.pushy = $0 ? .rare : .silent; Bells.set(guy) }))
                    Button("Allow notifications") { Bells.ask() }
                }
            }.navigationTitle("GUY").navigationBarTitleDisplayMode(.inline).toolbar { Button("Done") { close() } }
        }.tint(Look.cyan).preferredColorScheme(.dark)
    }
    private func pair() { bad = !link.pair(code); if !bad { code = "" } }
}
struct LookTile: View {
    @ObservedObject var guy: Guy; let t: Theme; @State private var face: CGImage?
    var body: some View {
        let on = guy.theme == t
        Button { guy.theme = t } label: {
            VStack(spacing: 7) {
                ZStack { RoundedRectangle(cornerRadius: 16).fill(Color.black); if let f = face { Image(decorative: f, scale: 3).resizable().scaledToFit().padding(10) } }
                    .frame(height: 140).overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(on ? Look.with(t) { Look.cyan } : .white.opacity(0.15), lineWidth: on ? 2 : 1))
                Text(t.title).font(.system(size: 15, weight: on ? .semibold : .regular))
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).onAppear { if face == nil { face = Look.with(t) { OrbRenderer.still(.idle, px: 480, time: 4.2, level: 0, gaze: [0.25, 0.1]) } } }
    }
}
