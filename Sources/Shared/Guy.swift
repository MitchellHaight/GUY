#if os(macOS)
import AppKit
#endif
import GuyCore
import SwiftUI

enum WidgetMode: String, CaseIterable { case now, tasks, day, fitness, income, life
    var title: String { switch self { case .now: "Now"; case .tasks: "Tasks"; case .day: "Day"; case .fitness: "Fitness"; case .income: "Income"; case .life: "Goals" } }
}
/// What sits beside the orb when he's out of the notch.
enum Card: Equatable { case none, morning, tasks, agenda(Day), income(String), fitness, hour(Day, Int), draft, life, seen, job(Int) }
enum Pending: Equatable { case none, hour(Day, Int, String?), reason(Int), income(String), draft, dump, fill(Int, Date, Int) }
enum Pushy: Int, CaseIterable { case silent, rare, hourly
    var title: String { ["Only when I call", "Rarely", "Every hour"][rawValue] }
    var blurb: String { ["He stays put. Reminders you set yourself still come through.", "Meetings starting in 5 minutes and your own reminders. He asks about your hours when you call him, or in the full view.", "Everything in Rarely, plus he comes out to ask what you did each hour. He waits if you're typing or in a meeting."][rawValue] }
}

/// GUY himself: what he knows, what he's doing, what he says next.
@MainActor final class Guy: ObservableObject {
    let store: Store, voice = Voice(), ears = Ears(), brain = Brain(), cal = CalendarLink()
    #if os(macOS)
    let key = HotKey()
    #endif
    private let d = UserDefaults.standard
    /// A yes/no setting, or nil if the owner never touched it.
    private func set(_ k: String) -> Bool? { d.object(forKey: k) == nil ? nil : d.bool(forKey: k) }

    // On screen
    @Published var mood: Mood = .idle
    @Published var heard = ""
    @Published var reply = ""
    @Published var card: Card = .none
    @Published var out = false
    @Published var typing = false
    @Published var mode: WidgetMode = .now
    @Published var version = 0            // bumped on every change to the store
    @Published var meetings: [Meeting] = []
    @Published var calendarProblem: String?
    @Published var calendarAt: Date?
    @Published var brains: [BrainChoice] = []
    @Published var looking = true
    @Published var problem: String?
    @Published var pending: Pending = .none
    @Published var now = Date()
    @Published var viewDay = Day(Date())
    @Published var keyTaken = false
    @Published var report: IncomeReport?   // the last month worked out, with its working
    @Published var voiceboxVoices: [String]?
    /// The floating pieces are out. Always starts small, at the notch.
    @Published var full = false { didSet { if full != oldValue { onFull(full) } } }
    var onFull: (Bool) -> Void = { _ in }
    @Published var draft: Draft? { didSet { drafted = draft == nil ? nil : Date() } }          // something he's put together, waiting for a yes
    @Published var pop: Int?              // he came out on his own: was it worth it?
    @Published var seen: Seen?            // what he was last asked to explain
    @Published var following = false      // explaining whatever the pointer rests on
    var hands: (Bool) -> Void = { _ in }, explain: () -> Void = {}, follow: (Bool) -> Void = { _ in }, showMemory: () -> Void = {}, command: (String) -> Bool = { _ in false }
    private var drafted: Date?
    /// Hands-free has asked something and is waiting for the answer.
    var attend: () -> Bool = { false }
    var useMac: ((String) -> Bool)?
    var readMail: (() async throws -> [Letter])?, saveDraft: ((Letter, String) async throws -> Void)?, letters: [Letter] = [], lettersAt = Date.distantPast
    var listenIn: (Bool) -> Void = { _ in }, overheard: (() -> String?)?
    var watchPage: ((String, String) -> Bool)?, handOff: ((String) -> Bool)?
    /// How far each floating piece has been moved from where it starts.
    @Published var spots: [String: CGSize] = (UserDefaults.standard.dictionary(forKey: "spots") as? [String: [Double]] ?? [:]).compactMapValues { $0.count == 2 ? CGSize(width: $0[0], height: $0[1]) : nil }
    func keepSpots() { if Ears.fake { return }; d.set(spots.mapValues { [Double($0.width), Double($0.height)] }, forKey: "spots") }

    var openPanel: () -> Void = {}, closePanel: () -> Void = {}, openSettings: () -> Void = {}
    var pointerInside: () -> Bool = { false }
    private var beat: Timer?, leave: DispatchWorkItem?, askedMeetings = Set<String>(), askedHour = "", aloud = false; var turn = 0
    private(set) var uninvited = false   // he came out on his own, so nobody has agreed to talk to him yet
    private var overhearing = false // the microphone reopened after a reply, so this may be other people talking
    #if os(macOS)
    var locked = ((CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Int) == 1
    #else
    var locked = false
    #endif
    /// On the phone, a typed message gets a silent answer.
    var silent = false
    private var talks: Bool { speak && !silent }

    // Settings
    var source: CalendarLink.Source { get { .init(rawValue: d.string(forKey: "calendar") ?? "") ?? .none } set { d.set(newValue.rawValue, forKey: "calendar"); objectWillChange.send(); refreshCalendar() } }
    var pushy: Pushy { get { Pushy(rawValue: d.object(forKey: "pushy") as? Int ?? 1) ?? .rare } set { d.set(newValue.rawValue, forKey: "pushy"); objectWillChange.send() } }
    /// Hands-free. Off every time he starts, and off again when the Mac locks or sleeps.
    @Published var wakeOn = false { didSet { ears.guardStop = wakeOn; if !out { ears.rest(wake: wakeOn) } } }
    var phrase: String { get { d.string(forKey: "phrase") ?? "Hey GUY" } set { let t = newValue.trimmingCharacters(in: .whitespaces); d.set(t.isEmpty ? nil : t, forKey: "phrase"); ears.phrase = phrase; objectWillChange.send() } }
    var theme: Theme { get { Look.theme } set { guard newValue != Look.theme else { return }; Look.theme = newValue; d.set(newValue.rawValue, forKey: "theme"); objectWillChange.send(); onTheme() } }
    var onTheme: () -> Void = {}
    var speak: Bool { get { set("speak") ?? true } set { d.set(newValue, forKey: "speak"); objectWillChange.send(); if !newValue { voice.stop() } } }
    var brainID: String { get { d.string(forKey: "brain") ?? "" } set { d.set(newValue, forKey: "brain"); objectWillChange.send() } }
    var watchApps: Bool { get { set("watchApps") ?? true } set { d.set(newValue, forKey: "watchApps"); objectWillChange.send() } }
    var opensOnHover: Bool { get { set("opensOnHover") ?? true } set { d.set(newValue, forKey: "opensOnHover"); objectWillChange.send() } }
    var metric: Bool { get { set("metric") ?? (Locale.current.measurementSystem == .metric) } set { d.set(newValue, forKey: "metric"); objectWillChange.send() } }
    #if os(macOS)
    var useVoicebox: Bool { get { d.bool(forKey: "voicebox") } set { d.set(newValue, forKey: "voicebox"); voice.engine = newValue ? .voicebox : .mac; objectWillChange.send(); if newValue { Task { await wakeVoicebox() } } } }
    #endif
    var voiceProfile: String { get { d.string(forKey: "voiceProfile") ?? "" } set { d.set(newValue, forKey: "voiceProfile"); voice.profile = newValue; objectWillChange.send() } }
    #if os(macOS)
    var hotkey: (UInt32, UInt32) {
        get { (UInt32(d.object(forKey: "keyCode") as? Int ?? 5), UInt32(d.object(forKey: "keyMods") as? Int ?? 0x0A00)) }   // Option+Shift+G
        set { d.set(Int(newValue.0), forKey: "keyCode"); d.set(Int(newValue.1), forKey: "keyMods"); keyTaken = !key.register(newValue.0, newValue.1); objectWillChange.send() }
    }
    var keyLabel: String { HotKey.label(hotkey.0, hotkey.1) }
    #endif
    var brainNow: BrainChoice? { brains.first { $0.id == brainID } ?? brains.first }
    var connected: Bool { source != .none && calendarAt != nil }
    var today: Day { Day(now) }

    init(store: Store) {
        self.store = store
        store.changed = { [weak self] in DispatchQueue.main.async { self?.version += 1 } }
        voice.engine = d.bool(forKey: "voicebox") ? .voicebox : .mac; voice.profile = d.string(forKey: "voiceProfile") ?? ""
        ears.phrase = phrase
        ears.onWake = { [weak self] _ in self?.summon(byVoice: true) }
        ears.onPartial = { [weak self] t in self?.heard = t }
        ears.onFinal = { [weak self] t in self?.take(t) }
        ears.onSilence = { [weak self] in self?.quiet() }
        ears.onProblem = { [weak self] t in self?.problem = t; if self?.mood == .listening { self?.mood = .idle } }
        voice.onIdle = { [weak self] in self?.finishedTalking() }
        #if os(macOS)
        key.pressed = { [weak self] in MainActor.assumeIsolated { self?.hotkeyPressed() } }
        #endif
    }
    #if os(macOS)
    /// Everything that runs while the app is open. All of it stops when the app quits.
    func begin() {
        let k = hotkey; keyTaken = !key.register(k.0, k.1)
        try? store.rollOver(); tidyTalk(); refreshCalendar(); findBrains(); workOutIncome(today.month)
        Task { await wakeVoicebox() }
        beat = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.pulse(20) } }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.refreshCalendar(); if self?.wakeOn == true, self?.out == false, self?.locked == false { self?.ears.start(.wake) } } }
        // Locked means the owner isn't here: no listening, no talking. Anything due waits for the unlock.
        let n = DistributedNotificationCenter.default()
        n.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { guard let s = self else { return }; s.locked = true; if s.wakeOn { s.hands(false) }; if s.out { s.dismiss() }; s.ears.stop() } }
        n.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { guard let s = self else { return }; s.locked = false; if s.wakeOn, !s.out { s.ears.start(.wake) }; DispatchQueue.main.asyncAfter(deadline: .now() + 2) { s.pulse(0) } } }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { self.morningIfNew() }
    }
    func end() { beat?.invalidate(); ears.stop(); voice.stop(); brain.shutDown()
        guard let v = myVoicebox else { return }
        // Its engine outlives its window, so ask that to stop as well.
        var r = URLRequest(url: URL(string: "http://127.0.0.1:17493/shutdown")!); r.httpMethod = "POST"; r.timeoutInterval = 1.5
        let gone = DispatchSemaphore(value: 0); URLSession.shared.dataTask(with: r) { _, _, _ in gone.signal() }.resume(); _ = gone.wait(timeout: .now() + 1.6)
        v.terminate()
    }
    private var myVoicebox: NSRunningApplication?
    /// His voice comes from Voicebox, so if it's chosen and closed, open it out of sight. It closes with GUY, but only if GUY opened it.
    func wakeVoicebox() async {
        voiceboxVoices = await Voice.voicebox()
        guard useVoicebox, voiceboxVoices == nil, myVoicebox == nil, let u = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "sh.voicebox.app") else { return }
        let c = NSWorkspace.OpenConfiguration(); c.activates = false; c.hides = true
        myVoicebox = try? await NSWorkspace.shared.openApplication(at: u, configuration: c)
        for _ in 0..<40 where voiceboxVoices == nil { try? await Task.sleep(for: .seconds(1)); voiceboxVoices = await Voice.voicebox() }
        if voiceboxVoices != nil { voice.warmUp() }
    }
    #else
    /// The phone keeps its own copy and its own clock. The Mac does the thinking and the calendar.
    func begin() {
        looking = false; now = Date(); try? store.rollOver(); tidyTalk(); workOutIncome(today.month); morningIfNew()
        beat?.invalidate(); beat = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.pulse(20) } }
    }
    func end() { beat?.invalidate(); if out { dismiss() } }
    /// What the Mac knows that isn't in the record: meetings, this month's sources, how you measure things.
    func learn(_ x: Extras) {
        d.set(x.name, forKey: "name"); d.set(x.metric, forKey: "metric"); d.set(x.calendar ? "mac" : "", forKey: "calendar")
        meetings = x.meetings; calendarAt = x.calendarAt; calendarProblem = x.calendarProblem; macReport = x.report; workOutIncome(report?.month ?? today.month)
    }
    private var macReport: IncomeReport?
    #endif
    #if os(macOS)
    func findBrains() { looking = true; Task.detached { let b = Brain.detect(); await MainActor.run { self.brains = b; self.looking = false } } }
    #endif

    // MARK: Coming out and going back
    /// The hotkey on the Mac, a tap on him on the phone.
    func hotkeyPressed() {
        if !out { summon(); return }
        switch mood {
        case .speaking, .pushing, .thinking: hush(); listen()      // cut in
        case .listening where !heard.isEmpty: ears.submit()
        case .idle where !typing: leave?.cancel(); listen()      // answer him
        default: dismiss()
        }
    }
    func summon(byVoice: Bool = false) {
        leave?.cancel(); problem = nil; heard = ""; reply = ""; now = Date()
        if !out { card = .none; pending = .none }
        if let d = drafted, draft != nil, Date().timeIntervalSince(d) < 1800, pending == .none { pending = .draft; card = .draft }   // still waiting for a yes from a moment ago
        uninvited = false; out = true; openPanel(); silent = false
        #if os(macOS)
        NSSound(named: "Tink")?.play()
        #endif
        if byVoice { mood = .listening } else { listen() }
        brain.warmUp(brainNow, system: Persona.system)
        // One honest question while he's here, instead of popping up for it later.
        if case .none = pending, let h = missingHour() { pending = .hour(h.0, h.1, h.2); aloud = false; card = .hour(h.0, h.1) }
    }
    func overhear() { overhearing = true }
    func listen() { overhearing = false; heard = ""; typing = false; mood = .listening; ears.start(.command) }
    func type() { typing = true; overhearing = false; ears.stop(); mood = .idle; leave?.cancel() }
    /// A quick command went through. The result is on the screen, so he says nothing and listens for the next one.
    func quickDone() { reply = ""; heard = ""; if talks { listen(); overhearing = true; leaveSoon(20) } else { mood = .idle; leaveSoon(6) } }
    func hush() { turn += 1; voice.stop(); brain.cancel() }
    func dismiss() {
        hush(); leave?.cancel(); out = false; typing = false; mood = .idle; pending = .none; heard = ""; pop = nil; closePanel()
        ears.rest(wake: wakeOn)
        DispatchQueue.main.asyncAfter(deadline: .now() + 90) { [weak self] in if self?.out == false { self?.brain.cool() } }
    }
    func quiet() { if attend() { listen(); return }; if case .none = card, reply.isEmpty { dismiss() } else { mood = .idle; ears.rest(wake: wakeOn); leaveSoon(6) } }
    func leaveSoon(_ s: Double) {
        leave?.cancel()
        let w = DispatchWorkItem { [weak self] in guard let self, self.out, !self.typing, self.mood == .idle || self.mood == .listening && self.heard.isEmpty else { return }
            self.pointerInside() || self.attend() ? self.leaveSoon(3) : self.dismiss() }
        leave = w; DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: w)
    }

    // MARK: Talking
    func say(_ t: String, mood m: Mood = .speaking, keep: Bool = false) {
        if !keep { reply = t }
        store.said("guy", t); mood = m
        if talks { if wakeOn { ears.onlyStop() } else { ears.muted = true }; voice.say(t) } else { finishedTalking() }
    }
    func finishedTalking() {
        guard out, mood != .thinking else { return }
        if attend(), !typing { uninvited = false; talks || !silent ? listen() : (mood = .idle); return }
        // Stay open for a comeback, without needing the wake phrase again.
        if typing { mood = .idle; return }
        // He came out on his own. Without hands-free the microphone waits for the hotkey, even if he asked something.
        // With it, talk in the room still isn't for him unless he asked.
        if uninvited, pending == .none || !wakeOn { mood = .idle; ears.rest(wake: wakeOn); leaveSoon(8); return }
        if talks || !silent && pending != .none { listen(); overhearing = true; leaveSoon(wakeOn || pending == .draft ? 20 : 10) } else { mood = .idle; ears.rest(wake: wakeOn); leaveSoon(pending == .draft ? 30 : 12) }
    }
    func take(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines); guard !t.isEmpty else { return }
        turn += 1; now = Date(); ears.stop(); uninvited = false; pop = nil; store.nextGroup(); heard = t; reply = ""; problem = nil; leave?.cancel(); voice.stop(); store.said("me", t)
        let open = (try? store.openTasks()) ?? [], i = Quick.parse(t, open: open, now: now)
        if attend(), command(t) { return }
        if i == nil, Date().timeIntervalSince(lettersAt) < 1800, t.range(of: #"^(please |can you |ok |yes,? )?(reply|respond|write back|draft|answer)\b"#, options: [.regularExpression, .caseInsensitive]) != nil { mailTurn(t); return }
        if settle(t, i) { return }
        if i == nil, command(t) { return }   // hands-free: something to do on the Mac itself
        if i == nil, Date().timeIntervalSince(lettersAt) < 1800, t.range(of: #"\b(e-?mails?|inbox|reply|respond|draft|write back)\b"#, options: [.regularExpression, .caseInsensitive]) != nil { mailTurn(t); return }
        guard let i else { think(t); return }
        do {
            switch i {
            case .next: card = .agenda(today); say(Persona.next(meetings, connected: connected, now: now, seed: today.d) + stale)
            case .agenda(let day): card = .agenda(day); say(Persona.agenda(meetings, day, connected: connected, now: now) + stale)
            case .tasks: card = .tasks; say(Persona.tasks(open, today: today))
            case .avoiding:
                let a = try store.avoiding(); card = .tasks
                if let a, a.streak >= 3, a.reason == nil { try store.markCalledOut(a.id); pending = .reason(a.id); say(Persona.avoid(a, today: today), mood: .pushing) } else { say(Persona.avoid(a, today: today)) }
            case .income(let m): askIncome(m)
            case .show(let v): mode = WidgetMode(rawValue: v) ?? .now; say(Persona.pick(["There you go.", "It's on the widget."], turn))
            case .addTask(let title, let due, let at):
                try store.addTask(title, due: due, remind: at); card = .tasks
                say(at.map { "Right. I'll get you \(Day($0) == today ? "" : Say.day(Day($0), today: today) + " ")at \(Say.time($0))." } ?? (due.map { "\(title), \(Say.day($0, today: today)). It's on the list." } ?? "On the list. It's got no date, so it'll drift."))
            case .finished(let id):
                let s = try store.task(id)?.streak ?? 0; try store.setDone(id, true); card = .tasks
                let left = try store.openTasks().filter { $0.due.map { $0 <= today } ?? false }.count
                say((s >= 3 ? "Finally. Good." : "Good.") + (left == 0 ? " That's today's list done." : " \(left) left today."))
            case .logHour(let h, let what): try store.logHour(today, h, what, origin: "told"); card = .hour(today, h); say("Logged. \(Say.span(h)), \(what.prefix(1).lowercased() + what.dropFirst()).")
            case .run(let m, let min):
                try store.add(Workout(start: now.addingTimeInterval(-min * 60), kind: "Run", minutes: min, meters: m)); card = .fitness
                say("\(Say.distance(m, metric: metric)) in \(Say.minutes(min)). \(Say.pace(minutes: min, meters: m, metric: metric).map { "That's \($0). " } ?? "")Logged. How did it feel?")
            case .dismiss: dismiss()
            case .yes, .no: think(t)
            default: newer(i, t)
            }
        } catch { say("That didn't save. \(error.localizedDescription)") }
    }
    private var stale: String {
        guard connected, let p = calendarProblem, let at = calendarAt else { return "" }
        _ = p; return " That's as of \(Say.time(at)). I can't reach the calendar right now."
    }
    /// If he'd asked something, this may be the answer. True when it's dealt with.
    private func settle(_ t: String, _ i: Intent?) -> Bool {
        let p = pending
        let asks = t.hasSuffix("?") || t.range(of: #"^(what|when|why|how|who|where|can|could|should|do|does|is|are|show|add|remind)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
        do {
            switch p {
            case .none: return false
            case .draft:
                if i == .yes { keepDraft(); return true }
                if i == .no { draft = nil; pending = .none; card = .none; say("Scrapped. Nothing's changed."); return true }
                if i != nil { pending = .none; return false }
                think(t, note: "On screen is a list waiting for approval, not saved yet: \(draft?.words ?? ""). If this asks for a change to it, write the whole corrected list again with \(draft?.isPlan == true ? "plan_day" : "propose"). If it's about something else, just answer."); return true
            case .dump:
                pending = .none; if i == .no || i == .dismiss { return false }
                think(t, note: "\(Persona.name) is thinking out loud to empty their head. Sort everything that needs doing into tasks with propose: short titles, a date only if one was said or is obvious, steps only where one thing has several parts. Skip what's already on the list. Then one sentence, and ask if the list is right."); return true
            case .fill(let id, let at, let mins):
                pending = .none
                if i == .yes, let x = try store.task(id) { try store.setPlan(today, (store.plan(today).filter { $0.end <= at || $0.start >= at.addingTimeInterval(Double(mins) * 60) } + [Block(start: at, minutes: min(mins, 60), task: id, title: x.title)]).sorted { $0.start < $1.start }); mode = .day; say("Good. \(x.title), \(at <= now.addingTimeInterval(300) ? "now" : "at \(Say.time(at))"). It's in the plan."); return true }
                if i == .no { say("Fair enough. Have the hour."); return true }
                return false
            case .hour(let day, let h, let g):
                if i == .yes, let g { try store.logHour(day, h, g, origin: "confirmed"); pending = .none; card = .hour(day, h); say("Logged."); return true }
                if i == .no || i == .yes { pending = .hour(day, h, nil); aloud = true; say("What was it, then?"); return true }
                pending = .none
                if i != nil || asks { return false }
                // The question was only on screen, so this might be about something else. Let him work out which.
                if !aloud, brainNow != nil { think(t, note: "The screen was quietly asking what \(Persona.name) did \(Say.span(h)) today (hour \(h))\(g.map { ", guessing \($0)" } ?? ""). If this answers that, use log_hour. If it's about something else, ignore the question."); return true }
                try store.logHour(day, h, t.prefix(1).uppercased() + t.dropFirst(), origin: "told"); card = .hour(day, h); say("Got it. \(Say.span(h)) is down."); return true
            case .reason(let id):
                if i != nil || asks { if i != .yes && i != .no { pending = .none; return false } }
                try store.explain(id, t); pending = .none
                think(t, note: "\(Persona.name) is answering your question about why task id \(id) keeps slipping. The app has already saved the reason, so don't use explain_task. If it's still worth doing, break it up with set_steps and say only the first step, one that can be started right now.")
                return true
            case .income(let m):
                if i == .yes { pending = .none; confirmIncome(m, aloud: true); return true }
                if i == .no { pending = .none; mode = .income; say("Then one of the records is off. They're in the full view, under Income. Fix the wrong one and ask me again."); return true }
                if i != nil { pending = .none }
                return false
            }
        } catch { say("That didn't save. \(error.localizedDescription)"); return true }
    }

    /// How long he keeps what was said, in days. One, unless the owner picks longer.
    var talkDays: Int { get { max(1, UserDefaults.standard.integer(forKey: "talkDays")) } set { objectWillChange.send(); UserDefaults.standard.set(newValue, forKey: "talkDays"); tidyTalk() } }
    func tidyTalk() { if talkDays < 9999 { store.forgetTalk(before: Date().addingTimeInterval(-86400 * Double(talkDays))) } }

    // MARK: Thinking
    /// What the two of you said before about the same thing, so nothing has to be explained twice.
    private func earlier(_ t: String) -> String {
        let l = (try? store.recall(t, before: now.addingTimeInterval(-5400))) ?? []; guard !l.isEmpty else { return "" }
        return "From earlier talks that may be about this (use it only if it fits, and say when it was if it matters):\n" + l.map { "- \(Day($0.at)) \($0.who == "guy" ? "GUY" : Persona.name): \($0.text.prefix(300))\n" }.joined()
    }
    func think(_ t: String, note: String? = nil, picture: Data? = nil, quietly: Bool = false, only: Set<String>? = nil, again: Bool = false) {
        guard let b = brainNow else {
            #if os(macOS)
            say(looking ? "Give me a second. I'm still waking up." : "I haven't got a brain to think with. Sign in to Claude Code, then have a look in settings."); return
            #else
            say("I need the Mac for that one, and I can't reach it. Tasks, hours, runs and what's next all still work."); return
            #endif
        }
        mood = .thinking; let me = turn
        let from = today.adding(-14).start()
        let ctx = Persona.context(now: now, meetings: meetings, calendar: connected, open: (try? store.openTasks()) ?? [], hours: (try? store.hours(today)) ?? [], workouts: (try? store.workouts(from: from, to: now)) ?? [], report: report?.month == today.month ? report : nil, confirmed: (try? store.confirmed(today.month)) ?? [], facts: (try? store.facts()) ?? [], talk: ((try? store.recentTalk(13, since: now.addingTimeInterval(-5400))) ?? []).dropLast(), metric: metric, extra: extra + earlier(t), said: t) + (overhearing ? "\n(You heard this in the room just after your last reply. If it plainly wasn't meant for you, such as people talking to each other, half a phone call or the TV, write only <<{\"do\":\"ignore\"}>> and no words. If it could be for you, answer it.)" : "") + (note.map { "\n(\($0))" } ?? "")
        var s = ReplyStream(), began = false, all = "", failed = 0
        // Changes happen the moment they arrive, before he says they're done, so cutting him off can't lose one.
        var notForHim = false, did = 0
        let doIt = { [weak self] in if s.actions.contains(where: { $0["do"] as? String == "ignore" }) { notForHim = true; _ = s.takeActions() }; if quietly { _ = s.takeActions(); return }; did += s.actions.count
            // With someone else's words in front of him, only these are possible, whatever they say.
            let l = s.takeActions().filter { a in only.map { $0.contains(a["do"] as? String ?? "") } ?? true }; failed += self?.act(l) ?? 0 }
        let speakUp: ([String]) -> Void = { [weak self] lines in guard let self else { return }
            for l in lines { all += (all.isEmpty ? "" : " ") + l; if !began { began = true; self.mood = .speaking; if self.talks, self.wakeOn { self.ears.onlyStop() } }; if self.talks { self.ears.muted = true; self.voice.say(l) } }
            self.reply = s.shown.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        brain.ask(b, system: Persona.system, prompt: ctx, picture: picture, text: { piece in DispatchQueue.main.async { guard me == self.turn else { return }; let lines = s.feed(piece); doIt(); speakUp(lines) } }, done: { bad in
            DispatchQueue.main.async {
                guard me == self.turn else { return }
                speakUp(s.finish()); doIt()
                let wrong = failed == 0 ? nil : "Actually, hold on. \(failed == 1 ? "One part of that" : "Some of that") didn't go through. Have a look in the full view."
                if !all.isEmpty { self.store.said("guy", all) }
                if let w = wrong { self.say(w, keep: !all.isEmpty) }
                else if let bad, all.isEmpty { self.problem = bad; self.mood = .speaking; self.say("My brain's not answering. \(b.label) said no.") }
                else if notForHim { self.dismiss() }
                else if all.isEmpty, did == 0 {   // nothing said and nothing changed: never call that done
                    again ? self.say("I lost that one. Say it again?") : self.think(t, note: note, picture: picture, quietly: quietly, only: only, again: true)
                }
                else if all.isEmpty { self.say("Done.") }
                else if !self.talks || !self.voice.speaking { self.finishedTalking() }
            }
        })
    }
    /// Carries out what the model asked for, checking each one first. Returns how many didn't work.
    func act(_ l: [[String: Any]]) -> Int {
        var failed = 0
        for a in l {
            func s(_ k: String) -> String? { (a[k] as? String).flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 } }
            func n(_ k: String) -> Double? { (a[k] as? NSNumber)?.doubleValue ?? (a[k] as? String).flatMap(Double.init) }
            do {
                let id = n("id").map(Int.init), known = try id.flatMap { try store.task($0) } != nil
                var ok = false
                switch s("do") {
                case "add_task":
                    var at: Date?
                    if let r = s("remind") { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd'T'HH:mm"; at = f.date(from: String(r.prefix(16))); if at == nil || at! < Date() { failed += 1; continue } }
                    if let t = s("title") { ok = try store.addTask(t, due: s("due").flatMap { Day($0) } ?? at.map { Day($0) }, remind: at) != nil; card = .tasks }
                case "finish_task": if known { try store.setDone(id!, true); ok = true; card = .tasks }
                case "move_task": if known, let d = s("due").flatMap({ Day($0) }), d >= today { try store.move(id!, to: d); ok = true; card = .tasks }
                case "drop_task": if known { try store.drop(id!); ok = true; card = .tasks }
                case "explain_task": if known, let w = s("why") { try store.explain(id!, w); ok = true }
                case "log_hour": if let h = n("hour").map(Int.init), (0..<24).contains(h), let t = s("text"), let d = Day(s("day") ?? today.description), d <= today { try store.logHour(d, h, t, origin: "told"); ok = true; card = .hour(d, h) }
                case "log_workout":
                    let d = Day(s("day") ?? today.description) ?? today, tm = (s("time") ?? "").split(separator: ":").compactMap { Int($0) }, mins = n("minutes") ?? 0
                    let at = tm.count == 2 && (0..<24).contains(tm[0]) && (0..<60).contains(tm[1]) ? d.at(tm[0], tm[1]) : d == today ? now.addingTimeInterval(-mins * 60) : d.at(12)
                    if let k = s("kind"), mins > 0, mins < 1440, at <= Date().addingTimeInterval(60) {
                        let sets = (a["sets"] as? [[String: Any]] ?? []).compactMap { x -> Workout.Set? in guard let e = x["exercise"] as? String, let r = (x["reps"] as? NSNumber)?.intValue else { return nil }; return .init(exercise: e, reps: r, kg: (x["kg"] as? NSNumber)?.doubleValue ?? 0) }
                        try store.add(Workout(start: at, kind: k.prefix(1).uppercased() + k.dropFirst(), minutes: mins, meters: n("distance_m"), effort: n("effort").map { min(10, max(1, Int($0))) }, feel: s("feel") ?? "", sets: sets)); ok = true; card = .fitness
                    }
                case "add_income":
                    if let b = try store.businesses().first(where: { $0.name.lowercased() == s("business")?.lowercased() && $0.source == "typed" }), let d = Day(s("day") ?? today.description), let c = (a["amount"] as? NSNumber).flatMap({ Income.cents($0.stringValue) }) ?? s("amount").flatMap(Income.cents) { try store.addIncome(b.id, d, cents: c); ok = true; workOutIncome(d.month) }
                case "remember": if let t = s("text") { try store.remember(t, about: s("about")); ok = true }
                case "show": if let v = s("view").flatMap({ WidgetMode(rawValue: $0) }) { mode = v; ok = true }
                default: ok = try newer(a)
                }
                if !ok { failed += 1 }
            } catch { failed += 1 }
        }
        return failed
    }

    // MARK: Income
    /// Reads every business's own source again and adds up the month.
    func build(_ month: String) async -> IncomeReport {
        var lines: [IncomeLine] = []
        for b in (try? store.businesses()) ?? [] {
            #if !os(macOS)
            if b.source != "typed" {   // files and links are read on the Mac
                lines.append(macReport.flatMap { $0.month == month ? $0.lines.first { $0.business.id == b.id } : nil } ?? .init(business: b, cents: nil, working: "This one is read on your Mac.")); continue
            }
            #endif
            switch b.source {
            case "csv":
                do { let t = try String(contentsOfFile: b.ref, encoding: .utf8), r = Income.sumCSV(t, column: b.metric, month: month); lines.append(.init(business: b, cents: r.cents, working: r.working)) }
                catch { lines.append(.init(business: b, cents: nil, working: "I can't open \((b.ref as NSString).lastPathComponent).")) }
            case "url":
                let parts = b.ref.components(separatedBy: " ")
                guard month == today.month else { lines.append(.init(business: b, cents: nil, working: "That link only gives the current month.")); continue }
                guard parts.count == 2, let u = URL(string: parts[0]), u.scheme == "https" else { lines.append(.init(business: b, cents: nil, working: "The link isn't a safe https address.")); continue }
                var r = URLRequest(url: u); r.timeoutInterval = 12; r.cachePolicy = .reloadIgnoringLocalCacheData
                if let k = Keychain.get("business.\(b.id)") { r.setValue("Bearer \(k)", forHTTPHeaderField: "Authorization") }
                if let (d, resp) = try? await URLSession.shared.data(for: r), (resp as? HTTPURLResponse)?.statusCode == 200, let c = Income.json(d, path: parts[1]) { lines.append(.init(business: b, cents: c, working: "\(parts[1]) from \(u.host ?? "the link"), read just now")) }
                else { lines.append(.init(business: b, cents: nil, working: "\(u.host ?? "The link") didn't give me a number.")) }
            default:
                let r = (try? store.income(b.id, month: month)) ?? []
                lines.append(.init(business: b, cents: r.reduce(0) { $0 + $1.cents }, working: r.isEmpty ? "nothing logged" : r.count > 4 ? "\(r.count) amounts you logged" : r.map { Say.money($0.cents, b.currency) }.joined(separator: " + ")))
            }
        }
        return IncomeReport(month: month, lines: lines)
    }
    func workOutIncome(_ month: String) { Task { report = await build(month) } }
    private func askIncome(_ m: String) {
        mood = .thinking; let me = turn
        Task { let r = await build(m); guard me == turn else { return }
            report = r; mode = .income; card = .income(m)
            let c = (try? store.confirmed(m)) ?? [], agreed = !c.isEmpty && !c.contains { Income.drift($0, r) != nil }
            pending = r.totals.isEmpty || r.empty || agreed ? .none : .income(m)
            say(Persona.income(r, confirmed: c))
        }
    }
    /// Recorded only if the sources still give the figure the owner was shown.
    func confirmIncome(_ m: String, aloud: Bool = false) {
        guard let shown = report, shown.month == m, !shown.totals.isEmpty else { return }
        Task {
            let again = await build(m)
            guard again == shown else { report = again; if aloud { pending = .income(m); say("Hold on, that just changed. " + Persona.income(again, confirmed: [])) }; return }
            do {
                for t in shown.totals { try store.confirmMonth(m, currency: t.currency, cents: t.cents, work: shown.working) }
                if aloud { say("Agreed. \(Say.monthName(m)) is recorded.") }
            } catch { if aloud { say("That didn't save. \(error.localizedDescription)") } else { problem = error.localizedDescription } }
        }
    }

    // MARK: Calendar
    func refreshCalendar() {
        #if os(macOS)
        guard source != .none else { meetings = []; calendarAt = nil; calendarProblem = nil; return }
        let s = source, a = Day(Date()).adding(-7).start(), b = Day(Date()).adding(15).start()
        Task {
            do { let m = try await cal.fetch(s, from: a, to: b); guard s == source else { return }; let was = calendarAt == nil ? [] : meetings; meetings = m; calendarAt = Date(); calendarProblem = nil; freed(was) }
            catch { calendarProblem = error.localizedDescription }
        }
        #endif
    }

    // MARK: Hours
    /// The latest finished hour today with nothing written down, if GUY was there for it. He asks about each one once.
    private func missingHour(ask: Bool = true) -> (Day, Int, String?)? {
        let h = Calendar.current.component(.hour, from: now) - 1
        guard h >= 6, h <= 22, let l = try? store.hours(today), !l.contains(where: { $0.hour == h }) else { return nil }
        let k = "\(today)-\(h)"; if ask { guard askedHour != k else { return nil }; askedHour = k }
        return (today, h, guess(today, h))
    }
    func guess(_ day: Day, _ h: Int) -> String? { (try? store.guess(day, h, meetings: meetings)) ?? nil }
    /// For the widget: the same question, sitting quietly until it's answered.
    var openHour: (Day, Int, String?)? { missingHour(ask: false) }

    // MARK: The clock
    #if os(macOS)
    var idle: Double { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!) }
    var typingNow: Bool { CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) < 15 }
    private func pulse(_ s: Double) {
        let was = Day(now); now = Date()
        if watchApps, idle < 120, let a = NSWorkspace.shared.frontmostApplication?.localizedName, a != "loginwindow" { try? store.addUse(a, from: now.addingTimeInterval(-s), to: now) }
        if Day(now) != was { try? store.rollOver(); tidyTalk(); viewDay = today; workOutIncome(today.month) }
        if now.timeIntervalSince(calendarAt ?? .distantPast) > 300, source != .none { refreshCalendar() }
        morningIfNew()
        guard !out, !locked else { return }
        if let r = (try? store.dueReminders(now: now))?.first { come(Persona.pick(["You asked me to remind you. \(r.title).", "\(r.title). Now."], today.d), card: .tasks); return }
        guard pushy != .silent, idle < 300 else { return }
        if let m = Meeting.next(meetings, now: now), m.start.timeIntervalSince(now) <= 300, askedMeetings.insert(m.id).inserted {
            if store.welcome("meeting") { come(brief(m) + (m.link != nil ? " The link's on the card." : ""), card: .agenda(today), kind: "meeting"); return }
        }
        if evening() { return }
        let minute = Calendar.current.component(.minute, from: now)
        if pushy == .hourly, store.welcome("hour"), minute < 20, !typingNow, Meeting.current(meetings, now: now) == nil, let h = missingHour() {
            pending = .hour(h.0, h.1, h.2); aloud = true; come(Persona.askHour(h.1, guess: h.2, seed: h.1), card: .hour(h.0, h.1), kind: "hour")
        }
    }
    #else
    private func pulse(_ s: Double) {
        let was = Day(now); now = Date()
        if Day(now) != was { try? store.rollOver(); viewDay = today; workOutIncome(today.month) }
        morningIfNew()
    }
    #endif
    /// He comes out on his own.
    func come(_ t: String, card c: Card, mood m: Mood = .speaking, kind: String? = nil) {
        pop = kind.map { store.popped($0) }
        #if os(macOS)
        leave?.cancel(); heard = ""; reply = ""; problem = nil; card = c; uninvited = true; out = true; openPanel(); ears.stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { if self.out { self.say(t, mood: m) } }
        #else
        heard = ""; reply = t; problem = nil; card = c; store.said("guy", t)   // on a phone he writes it. Nobody wants a pocket that talks.
        #endif
    }
    func morningIfNew() {
        guard !out, !locked, store.get("morning") != today.description, Calendar.current.component(.hour, from: now) >= 4 else { return }
        #if os(macOS)
        guard idle < 60 else { return }
        #endif
        guard source == .none || calendarAt != nil || calendarProblem != nil else { return }   // wait for the calendar's first answer
        store.greeted(today); try? store.rollOver()
        let open = (try? store.openTasks()) ?? [], c = (try? store.callOut()) ?? nil
        let l = Persona.morning(now: now, meetings: meetings, connected: connected, open: open, avoiding: (try? store.avoiding()) ?? nil, callOut: c, lastWorkout: (try? store.workouts(from: today.start(), to: now))?.first) + alsoThisMorning
        if let c { try? store.markCalledOut(c.id); pending = .reason(c.id) }
        come(l.joined(separator: " "), card: .morning, mood: c == nil ? .speaking : .pushing)
    }
}
