import AppKit
import GuyCore
import SwiftUI

@MainActor enum Win {
    static var open: [String: NSWindow] = [:]
    static func show(_ id: String, _ title: String, _ v: some View) {
        let w = open[id] ?? { let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false); w.isReleasedWhenClosed = false; w.title = title; w.appearance = NSAppearance(named: .darkAqua); open[id] = w; return w }()
        w.contentViewController = NSHostingController(rootView: v); if !w.isVisible { w.center() }; NSApp.activate(); w.makeKeyAndOrderFront(nil)
    }
}
@MainActor enum NotesWindow { static func show(_ g: Guy) { Win.show("notes", "Import from Notes", NotesImport(guy: g)) } }

struct NotesImport: View {
    @ObservedObject var guy: Guy
    @State private var notes: [NotesApp.Note]?; @State private var pick: NotesApp.Note?; @State private var lines: [String] = []; @State private var off: Set<Int> = []; @State private var msg: String?; @State private var busy = false; @State private var find = ""
    var body: some View {
        HSplitView {
            VStack(alignment: .leading) {
                TextField("Search notes", text: $find).textFieldStyle(.roundedBorder).padding([.top, .horizontal], 12)
                if let n = notes { List(n.filter { find.isEmpty || $0.name.localizedCaseInsensitiveContains(find) }, selection: $pick) { x in VStack(alignment: .leading) { Text(x.name); Text(x.folder).font(.caption).foregroundStyle(.secondary) }.tag(x) } }
                else { Spacer(); if busy { ProgressView().frame(maxWidth: .infinity) } else { Button("Show my notes") { load() }.frame(maxWidth: .infinity) }; Spacer() }
            }.frame(minWidth: 220, idealWidth: 250)
            VStack(alignment: .leading, spacing: 10) {
                Text(pick == nil ? "Pick the note with your to-dos. GUY only reads it." : "Untick anything that isn't a task, or that's already done. Notes doesn't tell GUY which boxes you've ticked.").foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                if let m = msg { Text(m).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
                List(Array(lines.enumerated()), id: \.offset) { i, l in Toggle(l, isOn: Binding(get: { !off.contains(i) }, set: { if $0 { off.remove(i) } else { off.insert(i) } })) }
                HStack { Button("Untick all") { off = Set(lines.indices) }.disabled(lines.isEmpty); Spacer(); Button("Import \(lines.count - off.count)") { bring() }.keyboardShortcut(.defaultAction).disabled(lines.count == off.count) }
            }.padding(16).frame(minWidth: 360)
        }.frame(minWidth: 640, minHeight: 440).onChange(of: pick) { _, n in guard let n else { return }; lines = []; msg = nil
            Task { do { let l = try await NotesApp.lines(n); guard pick == n else { return }; lines = l; off = []; if l.isEmpty { msg = "That note's empty or locked." } } catch { msg = error.localizedDescription } } }
    }
    func load() { busy = true; msg = nil; Task { do { notes = try await NotesApp.list() } catch { msg = error.localizedDescription }; busy = false } }
    func bring() {
        guard let p = pick else { return }; var n = 0, had = 0
        do { for (i, l) in lines.enumerated() where !off.contains(i) { if try guy.store.addTask(l, source: "notes", sourceID: "\(p.id)|\(l)") != nil { n += 1 } else { had += 1 } } } catch { msg = error.localizedDescription; return }
        msg = "Brought over \(n)." + (had > 0 ? " \(had) \(had == 1 ? "was" : "were") already here." : "") + " Your note hasn't changed."; off = Set(lines.indices); guy.mode = .tasks
    }
}

struct SettingsView: View {
    @ObservedObject var guy: Guy; @ObservedObject var host: PhoneHost
    @State private var gid = ""; @State private var gsec = ""; @State private var msg: String?; @State private var busy = false; @State private var phrase = ""; @State private var catching = false; @State private var monitor: Any?
    var body: some View {
        Form {
            Section("Look") { ThemePicker(guy: guy) }
            Section("Calling him") {
                LabeledContent("Hotkey") { Button(catching ? "Press the keys" : guy.keyLabel) { catchKey() } }
                if guy.keyTaken { Text("Another app already uses that combination. Pick a different one.").foregroundStyle(.orange) }
                Toggle("Hands-free", isOn: Binding(get: { guy.wakeOn }, set: { on in if on != guy.wakeOn { guy.summon(); guy.hands(on) } }))
                Toggle("Open when I point at the notch", isOn: Binding(get: { guy.opensOnHover }, set: { guy.opensOnHover = $0 }))
                Text("Off, he opens on a click or the hotkey. While Clatt is running, the middle of the notch is Clatt's and GUY answers at either end.").font(.caption).foregroundStyle(.secondary)
                TextField("Wake phrase", text: $phrase).onSubmit { guy.phrase = phrase }
                Text(guy.wakeOn ? "He listens on this Mac for his name and does what you say in your apps. No sound is saved. It turns itself off when the Mac locks or sleeps, when you quit him, or after 30 quiet minutes." : "Off. The microphone stays off until you press the hotkey. Turn it on here, from the menu, or by saying “hands-free on”.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Coming out on his own") {
                Picker("How often", selection: Binding(get: { guy.pushy }, set: { guy.pushy = $0 })) { ForEach(Pushy.allCases, id: \.self) { Text($0.title).tag($0) } }
                Text(guy.pushy.blurb).font(.caption).foregroundStyle(.secondary)
                Picker("Evening wrap-up", selection: Binding(get: { guy.wrapHour }, set: { guy.wrapHour = $0 })) { ForEach(18..<24, id: \.self) { Text(Say.hour($0)).tag($0) }; Text("Never").tag(24) }
                ForEach(guy.store.verdicts().filter { !guy.store.welcome($0.kind) }, id: \.kind) { v in LabeledContent("He's stopped coming out for: " + (["meeting": "meetings", "hour": "your hours", "evening": "the evening wrap-up", "freed": "freed-up time", "watch": "page changes", "job": "finished jobs"][v.kind] ?? v.kind)) { Button("Let him again") { guy.store.forgive(v.kind) } } }
                Toggle("Guess my hours from the apps I use", isOn: Binding(get: { guy.watchApps }, set: { guy.watchApps = $0 }))
                Text("He notes which app is in front, not what's in it, and keeps that on this Mac. If you answer him about an hour, his one-line guess goes to his brain with your answer.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Calendar") {
                if guy.source != .none { LabeledContent(guy.source == .google ? "Google Calendar" : "Mac Calendar") { Button("Disconnect") { if guy.source == .google, !guy.mailOn { guy.cal.signOut() }; guy.source = .none } }
                    Text(guy.calendarProblem ?? guy.calendarAt.map { "Last read at \(Say.time($0))." } ?? "Reading.").font(.caption).foregroundStyle(guy.calendarProblem == nil ? Color.secondary : .orange) }
                else {
                    LabeledContent("Google account already in the Mac's Calendar app") { Button("Use it") { Task { msg = await guy.cal.askMac(); if msg == nil { guy.source = .mac; if !guy.cal.macHasGoogle { msg = "Connected, but there's no Google account in Calendar yet. Add it under System Settings, Internet Accounts." } } } } }
                    DisclosureGroup("Or sign in to Google directly") {
                        Text("Needs a client ID and secret from your own Google Cloud project. Both go in the Keychain. Setup steps are in GOOGLE-CALENDAR.md.").font(.caption).foregroundStyle(.secondary)
                        TextField("Client ID", text: $gid); SecureField("Client secret", text: $gsec)
                        Button(busy ? "Waiting for Google" : "Sign in") { busy = true; msg = nil; Task { do { try await guy.cal.signIn(id: gid.trimmingCharacters(in: .whitespaces), secret: gsec.trimmingCharacters(in: .whitespaces)); gsec = ""; guy.source = .google } catch { msg = error.localizedDescription }; busy = false } }.disabled(busy || gid.isEmpty || gsec.isEmpty)
                    }
                }
                if let m = msg { Text(m).foregroundStyle(.orange) }
            }
            Section("Email") {
                if guy.mailOn { LabeledContent("Gmail") { Button("Disconnect") { guy.mailOn = false; if guy.source != .google { guy.cal.signOut() } } }; Text("Say \u{201C}check my email\u{201D}. He reads the last three days, offers tasks, and puts replies in Drafts. He can't send.").font(.caption).foregroundStyle(.secondary) }
                else {
                    Text("Needs your own Google client ID and secret, the same kind as the calendar. Steps are in GOOGLE-CALENDAR.md. When you ask, he reads the last three days of your inbox, and what he reads goes to his brain, Claude. He can't send.").font(.caption).foregroundStyle(.secondary)
                    TextField("Client ID", text: $gid); SecureField("Client secret", text: $gsec)
                    Button(busy ? "Waiting for Google" : "Sign in to Gmail") { busy = true; msg = nil; Task { do { try await guy.cal.signIn(id: gid.trimmingCharacters(in: .whitespaces), secret: gsec.trimmingCharacters(in: .whitespaces), mail: true); gsec = ""; guy.mailOn = true } catch { msg = error.localizedDescription }; busy = false } }.disabled(busy || gid.isEmpty || gsec.isEmpty)
                }
            }
            Section("Brain") {
                Picker("Thinks with", selection: Binding(get: { guy.brainID }, set: { guy.brainID = $0 })) { Text("Strongest: \(guy.brains.first?.label ?? (guy.looking ? "looking" : "none found"))").tag(""); ForEach(guy.brains) { Text($0.label).tag($0.id) } }
                Button("Look again") { guy.findBrains() }
                Text(guy.brainNow?.local == true ? "Everything stays on this Mac." : "Your question goes to this model's maker, along with your tasks, hours, workouts, this month's income and the week's calendar.").font(.caption).foregroundStyle(.secondary)
            }
            Section("iPhone") {
                Toggle("Let my iPhone connect", isOn: Binding(get: { host.on }, set: { host.turn(on: $0) }))
                if host.on {
                    HStack(alignment: .top, spacing: 16) {
                        if let p = host.picture { Image(nsImage: p).interpolation(.none).resizable().frame(width: 150, height: 150).padding(8).background(.white, in: RoundedRectangle(cornerRadius: 10)).accessibilityLabel("Pairing code") }
                        VStack(alignment: .leading, spacing: 8) {
                            Text(host.phones > 0 ? "Connected." : "Point the iPhone's camera at this and open it in GUY.").fixedSize(horizontal: false, vertical: true)
                            Button("Copy the code instead") { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(host.key.map(Pairing.link) ?? "", forType: .string) }
                            Button("Make a new code") { host.pair() }
                        }
                    }
                }
                Text(host.problem ?? (host.on ? "Anyone with this code can read everything GUY knows, so don't share it. A new code cuts off the old one. It works while GUY is open here and both are on the same Wi-Fi." : "Off. Nothing on the network can reach GUY.")).font(.caption).foregroundStyle(host.problem == nil ? Color.secondary : .orange)
            }
            Section("Voice") {
                Toggle("Speak out loud", isOn: Binding(get: { guy.speak }, set: { guy.speak = $0 }))
                if let v = guy.voiceboxVoices, !v.isEmpty { Toggle("Use Voicebox", isOn: Binding(get: { guy.useVoicebox }, set: { guy.useVoicebox = $0; if guy.voiceProfile.isEmpty { guy.voiceProfile = v[0] } })); if guy.useVoicebox { Picker("Voice", selection: Binding(get: { guy.voiceProfile }, set: { guy.voiceProfile = $0 })) { ForEach(v, id: \.self) { Text($0) } } } }
                else { Text(guy.voiceboxVoices == nil ? "Voicebox isn't running, so he uses the Mac's \(Voice.macVoice()?.name ?? "British") voice." : "Voicebox is running but has no voices yet.").font(.caption).foregroundStyle(.secondary); Button("Check for Voicebox") { Task { guy.voiceboxVoices = await Voice.voicebox() } } }
                Button("Hear him") { guy.voice.say("Three days you've pushed that. What's actually going on?") }
                if let s = guy.voice.firstSound { Text("Started speaking after \(String(format: "%.1f", s)) seconds.").font(.caption).foregroundStyle(.secondary) }
            }
            Section("What he remembers") {
                Picker("Remember what we've said for", selection: Binding(get: { guy.talkDays }, set: { guy.talkDays = $0 })) { Text("A day").tag(1); Text("3 months").tag(90); Text("Always").tag(9999) }
                LabeledContent("Everything we've said") { Button("Forget it") { guy.store.forgetTalk(before: Date()) } }
                Text("Conversations are dropped after a day.").font(.caption).foregroundStyle(.secondary)
                MemoryList(guy: guy)
            }
            Section { Toggle("Kilometres and kilograms", isOn: Binding(get: { guy.metric }, set: { guy.metric = $0 })); Button("Quit GUY") { NSApp.terminate(nil) } }
        }.formStyle(.grouped).frame(width: 520, height: 640).onAppear { phrase = guy.phrase }.onDisappear { guy.phrase = phrase; stopCatching() }
    }
    func stopCatching() { if let m = monitor { NSEvent.removeMonitor(m); monitor = nil }; catching = false }
    func catchKey() {
        guard !catching else { return }; catching = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            let f = e.modifierFlags; var m: UInt32 = 0
            if f.contains(.control) { m |= 0x1000 }; if f.contains(.option) { m |= 0x0800 }; if f.contains(.shift) { m |= 0x0200 }; if f.contains(.command) { m |= 0x0100 }
            if e.keyCode == 53 { stopCatching(); return nil }
            if m & 0x1900 != 0 { guy.hotkey = (UInt32(e.keyCode), m); stopCatching() }
            return nil
        }
    }
}
