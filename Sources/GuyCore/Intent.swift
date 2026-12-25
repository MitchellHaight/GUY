import Foundation

/// Things GUY can answer straight from the owner's data, with no model and no wait.
public enum Intent: Equatable {
    case next, agenda(Day), tasks, avoiding, income(String), show(String), yes, no, dismiss
    case undo, dump, plan, wrap, goals, bills, mail, listenIn(Bool), whatSaid, memory, explain, more, follow(Bool), handsFree(Bool), full(Bool)
    case addTask(String, Day?, Date?), finished(Int), logHour(Int, String), run(meters: Double, minutes: Double)
}

public enum Wake {
    /// Looks for "Hey GUY" and returns what came after it. "Hey guys" doesn't count.
    /// `settled` is false while the words could still change ("hey guy" may be about to become "hey guys").
    public static func match(_ heard: String, phrase: String = "hey guy", settled: Bool = true) -> String? {
        let words = phrase.lowercased().split(separator: " ").map { NSRegularExpression.escapedPattern(for: String($0)) }
        guard var last = words.last else { return nil }
        if last == "guy" { last = "(?:guy|gai|gye)" }
        let lead = words.dropLast().map { $0 == "hey" ? "(?:hey|hay)" : $0 }
        let pat = #"(?:^|[^a-z'])"# + (lead + [last]).joined(separator: #"[\s,.!]+"#) + #"(?![a-z'’])"#
        guard let re = try? NSRegularExpression(pattern: pat, options: .caseInsensitive) else { return nil }
        let ns = heard as NSString
        guard let m = re.matches(in: heard, range: NSRange(location: 0, length: ns.length)).last else { return nil }
        let rest = ns.substring(from: m.range.upperBound).trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?").union(.whitespacesAndNewlines))
        if rest.isEmpty && !settled { return nil }
        return rest.isEmpty ? "" : ns.substring(from: m.range.upperBound).trimmingCharacters(in: CharacterSet(charactersIn: " ,.!").union(.whitespacesAndNewlines))
    }
}

public enum Quick {
    static func m(_ s: String, _ p: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive), let r = re.firstMatch(in: s, range: NSRange(location: 0, length: (s as NSString).length)) else { return nil }
        return (0..<r.numberOfRanges).map { r.range(at: $0).location == NSNotFound ? "" : (s as NSString).substring(with: r.range(at: $0)) }
    }
    static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    static let months = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]

    /// "tomorrow", "friday", "today" as a day. A weekday means the next one to come.
    public static func day(_ w: String, today: Day) -> Day? {
        let s = w.lowercased().trimmingCharacters(in: .whitespaces)
        if s == "today" || s == "tonight" { return today }
        if s == "tomorrow" { return today.adding(1) }
        guard let i = weekdays.firstIndex(of: s) else { return nil }
        let now = Calendar.current.component(.weekday, from: today.start()) - 1
        return today.adding((i - now + 6) % 7 + 1)
    }
    /// "3pm", "2:55 pm", "15:30". A bare "3" is the next 3 o'clock to come.
    public static func clock(_ s: String, on d: Day, after now: Date) -> Date? {
        guard let g = m(s, #"^\s*(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)?\s*$"#), var h = Int(g[1]), h < 24 else { return nil }
        let mi = Int(g[2]) ?? 0; guard mi < 60 else { return nil }
        let ap = g[3].lowercased().first
        if ap != nil { guard (1...12).contains(h) else { return nil }; h = h % 12 + (ap == "p" ? 12 : 0) }
        let t = d.at(h, mi)
        if ap == nil, h <= 12, t <= now, d == Day(now) { let u = d.at(h % 12 + 12, mi); return u > now ? u : nil }
        return t
    }

    public static func parse(_ raw: String, open: [TaskItem], now: Date = Date()) -> Intent? {
        let today = Day(now)
        var s = raw.replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .!?,").union(.whitespacesAndNewlines))
        if let r = s.range(of: #"^(?:(?:hey|okay|ok|yo) )?guy,? +(?=\S)"#, options: [.regularExpression, .caseInsensitive]) { s.removeSubrange(r) }   // "GUY, expand"
        let q = s.lowercased()
        if m(q, #"^(yes|yeah|yep|yup|correct|right|that's right|sounds right|confirm|confirmed|do it|sure|ok|okay)( please| that's right| that's correct)?$"#) != nil { return .yes }
        if m(q, #"^(no|nope|nah|wrong|not right|that's wrong)$"#) != nil { return .no }
        if m(q, #"^(never ?mind|dismiss|go away|stop|that's all|that's it|thanks|thank you|bye|good ?night|close)( guy| man| bro)?$"#) != nil { return .dismiss }
        if m(q, #"^(undo|undo (that|it|the last one|your last change)|take (that|it) back|put (that|it) back|scratch that|reverse that)( please)?$"#) != nil { return .undo }
        if m(q, #"^(?:(?:let me |i need (?:to|a) |start a |do a |can i )?brain ?dump(?: something)?|let me (?:dump|ramble|think out loud)|get (?:this|it all) out of my head)$"#) != nil { return .dump }
        if m(q, #"^(?:(?:can you |let's |help me )?(?:re)?plan (?:out )?(?:my|the|today|my whole) ?(?:day|afternoon|evening|morning|today)?|what's (?:my|the) plan(?: for today| today)?|show (?:me )?(?:my|the) plan)$"#) != nil { return .plan }
        if m(q, #"^(?:(?:let's |do (?:the |my )?)?(?:evening |daily )?wrap ?-?up(?: (?:the|my) day)?|wrap up (?:the|my) day|how did (?:today|i) (?:go|do)(?: today)?|how was (?:my|today))$"#) != nil { return .wrap }
        if m(q, #"^(?:(?:show|show me|what are|how are|how's|check) )?(?:my |the )?(?:goals|habits|goals and habits)(?: (?:going|looking|doing))?$"#) != nil { return .goals }
        if m(q, #"^(?:(?:show|show me|what are|what's|which) )?(?:my |the )?(?:bills|renewals|bills and renewals)(?: (?:are )?(?:due|coming up))?$"#) != nil { return .bills }
        if m(q, #"^(?:(?:can you )?(?:check|read|go through|look at|sort)(?: me)?(?: through)? my (?:e-?mails?|inbox|mail)|(?:is there )?anything (?:new |important )?in my (?:e-?mails?|inbox|mail)|what's in my (?:e-?mails?|inbox|mail)|(?:any|do i have any) (?:new )?(?:e-?mails?|mail))$"#) != nil { return .mail }
        if m(q, #"^(?:listen (?:in|along)(?: (?:to|on) (?:this|the|my) (?:video|call|meeting|lecture|podcast))?|listen to (?:this|the|my) (?:video|call|meeting|lecture|podcast)|follow (?:this|the|my) (?:video|call|meeting|lecture|podcast))$"#) != nil { return .listenIn(true) }
        if m(q, #"^(?:stop listening(?: (?:in|along|to (?:this|the) (?:video|call|meeting|lecture|podcast)))?)$"#) != nil { return .listenIn(false) }
        if m(q, #"^(?:(?:wait,? )?what did (?:they|he|she) (?:just )?say|what was that|what(?:'s| is) (?:he|she|they)(?:'re)? (?:talking about|on about|saying)|catch me up|what did i (?:just )?miss)$"#) != nil { return .whatSaid }
        if m(q, #"^(?:expand|expand (?:yourself|it|everything|the view|to (?:the )?full (?:view|screen))|(?:go |open |show (?:me )?)?(?:the |your )?(?:full|big) (?:view|screen)|open up|go (?:big|full))(?: please)?$"#) != nil { return .full(true) }
        if m(q, #"^(?:collapse|collapse (?:yourself|it|everything|the view)|(?:go |back to )?(?:the )?(?:compact|small)(?: (?:view|mode))?|shrink(?: (?:yourself|down))?|(?:go )?back (?:to|into|in) the notch|close (?:the )?full (?:view|screen)|exit (?:the )?full (?:view|screen))(?: please)?$"#) != nil { return .full(false) }
        if m(q, #"^(?:what do you (?:remember|know)(?: about me)?|(?:show|show me|open) (?:your|my) memory)$"#) != nil { return .memory }
        if m(q, #"^(?:what(?:'s| is|s) (?:this|that)(?: (?:thing|on (?:my|the) screen|here|mean|error|chart))?|what (?:am i looking at|does (?:this|that|it) (?:mean|do|say))|explain (?:this|that|it|what i'm looking at|what this is|my screen|what's on my screen)(?: to me)?|help me understand (?:this|that))$"#) != nil { return .explain }
        if m(q, #"^(?:explain (?:things )?as i go|keep explaining|explain (?:everything|as we go))$"#) != nil { return .follow(true) }
        if m(q, #"^(?:stop explaining|that's enough explaining|quit explaining)$"#) != nil { return .follow(false) }
        if let g = m(q, #"^(?:turn )?hands[- ]?free(?: mode)? (on|off)$|^turn (on|off) hands[- ]?free(?: mode)?$|^(?:go )?hands[- ]?free$"#) { return .handsFree(g[1] != "off" && g[2] != "off") }
        if m(q, #"^(more|tell me more|go on|want more|more please|keep going)$"#) != nil { return .more }
        if m(q, #"^(so )?(what's|whats|what is|what do i have) (up )?next( on (my|the) (calendar|schedule))?( today)?$|^(what's|when's|when is|what is) my next (meeting|call|event)$"#) != nil { return .next }
        if let g = m(q, #"^(?:what's|whats|what is|show me|show|read me) (?:on )?(?:my )?(?:calendar|schedule|day|agenda|meetings)(?: look like)?(?: for| on)?(?: (today|tomorrow|\w+day))?$|^what do i have (?:on )?(today|tomorrow|\w+day)$"#) {
            let w = g[1].isEmpty ? g[2] : g[1]
            if w.isEmpty { return .agenda(today) }
            return day(w, today: today).map { .agenda($0) }
        }
        if m(q, #"^(what's|whats|what is|what are|show me|show|read me) (on )?my (tasks?|to-?dos?|to do|to-?do list|to do list|list)( today| for today)?$"#) != nil { return .tasks }
        if m(q, #"^what (am i|have i been) (avoiding|putting off|dodging)$"#) != nil { return .avoiding }
        if let g = m(q, #"^how much (?:money )?(?:did i make|have i made|did we make|am i making)(?: (this month|last month|so far)| in (\w+))?(?: so far)?$"#) {
            if g[1] == "last month" { return .income(Day(y: today.y, m: today.m, d: 1).adding(-1).month) }
            if !g[2].isEmpty {
                guard let i = months.firstIndex(of: g[2]) else { return nil }
                return .income(String(format: "%04d-%02d", i + 1 > today.m ? today.y - 1 : today.y, i + 1))
            }
            return .income(today.month)
        }
        if let g = m(q, #"^(?:show|show me|open|pull up)(?: my| the)? (income|money|business(?:es)?|workouts?|fitness|runs?|hours|time log|log|hourly log|home)$"#) {
            let w = g[1]
            return .show(w.hasPrefix("in") || w.hasPrefix("mon") || w.hasPrefix("bus") ? "income" : w.hasPrefix("wo") || w.hasPrefix("fit") || w.hasPrefix("run") ? "fitness" : w == "home" ? "now" : "day")
        }
        if let g = m(s, #"^remind me (?:in (\d+|an?) (minutes?|mins?|hours?) )?to (.+?)(?: in (\d+|an?|half an) (minutes?|mins?|hours?))?$"#), !(g[1].isEmpty && g[4].isEmpty) {
            let n = g[1].isEmpty ? g[4] : g[1], u = (g[1].isEmpty ? g[5] : g[2]).lowercased()
            let k = n.lowercased() == "half an" ? 0.5 : Double(n) ?? 1
            return .addTask(cap(g[3]), today, now.addingTimeInterval(k * (u.hasPrefix("h") ? 3600 : 60)))
        }
        if let g = m(s, #"^remind me (?:(today|tonight|tomorrow|\w+day) )?(?:at ([\d:]+ ?(?:[ap]\.?m\.?)?) )?to (.+?)(?: (?:on )?(today|tonight|tomorrow|(?:mon|tues|wednes|thurs|fri|satur|sun)day))?(?: at ([\d:]+ ?(?:[ap]\.?m\.?)?))?(?: (today|tomorrow))?$"#) {
            let dw = [g[1], g[4], g[6]].first { !$0.isEmpty } ?? "", tw = g[2].isEmpty ? g[5] : g[2]
            let d = dw.isEmpty ? nil : day(dw, today: today)
            if !dw.isEmpty && d == nil { return nil }
            if tw.isEmpty { return .addTask(cap(g[3]), d ?? today, nil) }
            var at = clock(tw, on: d ?? today, after: now)
            if let a = at, a <= now, d == nil { at = clock(tw, on: today.adding(1), after: now) }
            guard let a = at else { return nil }
            return .addTask(cap(g[3]), Day(a), a)
        }
        if let g = m(s, #"^(?:add|put)(?: a)?(?: new)?(?: task| to-?do)?(?: to| called|:)? (.+?)(?: (?:to|on) (?:my |the )?(?:list|tasks|to-?dos?|to-?do list))?(?: (?:for |on )?(today|tomorrow|(?:mon|tues|wednes|thurs|fri|satur|sun)day))?$"#),
           q.contains("task") || q.contains("list") || q.contains("to-do") || q.contains("todo"), !g[1].lowercased().contains("business") {
            return .addTask(cap(g[1]), day(g[2], today: today), nil)
        }
        // "Add call the bank tomorrow": a day on the end makes it a task, unless it sounds like something else.
        if let g = m(s, #"^add (.+?) (?:for |on )?(today|tomorrow|(?:mon|tues|wednes|thurs|fri|satur|sun)day)$"#),
           m(q, #"\b(business|project|meeting|event|calendar|workout|run|ran|ride|swim|lift|gym|income|sale|dollars?|bucks|\$?\d+)\b"#) == nil { return .addTask(cap(g[1]), day(g[2], today: today), nil) }
        if let g = m(q, #"^(?:i'm |i am |i )?(?:done with|finished|did|completed|knocked out|mark) (?:the |my )?(.+?)(?: (?:as )?done| off)?$"#), let t = find(g[1], open) { return .finished(t.id) }
        if let g = m(s, #"^(?:from |between )?(\d{1,2}) ?([ap]m)? (?:to|and|-) ?(\d{1,2}) ?([ap]m)?,? (?:i was |i did |i |was )?(.+)$"#), let a = Int(g[1]), let b = Int(g[3]), (1...12).contains(a), b == a % 12 + 1 {
            let bpm = g[4].lowercased(), apm = g[2].lowercased()
            var h = a % 12
            if apm == "pm" || (apm.isEmpty && bpm == "pm" && b != 12) || (apm.isEmpty && bpm == "am" && b == 12) { h += 12 }
            else if apm.isEmpty && bpm.isEmpty && Calendar.current.component(.hour, from: now) > h + 12 { h += 12 }   // the latest one that's over
            return .logHour(h, cap(g[5]))
        }
        if let g = m(q, #"^(?:i |just |i just )?(?:ran|run|did|log|logged)(?: a)? (\d+(?:\.\d+)?) ?(k|km|kilometers?|mi|miles?)(?: run)? (?:in|for) (\d+)(?::(\d{2})| minutes?| mins?)?(?: (?:and )?(\d{1,2}) seconds?)?$"#),
           let d = Double(g[1]), let mi = Double(g[3]) {
            return .run(meters: d * (g[2].hasPrefix("k") ? 1000 : 1609.344), minutes: mi + (Double(g[4]) ?? Double(g[5]) ?? 0) / 60)
        }
        return nil
    }
    static func cap(_ s: String) -> String { let t = s.trimmingCharacters(in: .whitespaces); return t.prefix(1).uppercased() + t.dropFirst() }

    /// The one open task these words clearly mean. Nil when none or several fit.
    public static func find(_ words: String, _ open: [TaskItem]) -> TaskItem? {
        let stop: Set<String> = ["the", "a", "an", "my", "to", "and", "of", "for", "with", "that", "it", "on", "in"]
        func w(_ s: String) -> Set<String> { Set(s.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)).subtracting(stop) }
        let want = w(words); guard !want.isEmpty else { return nil }
        let hits = open.map { ($0, Double(want.intersection(w($0.title)).count) / Double(want.count)) }.filter { $0.1 >= 0.6 }.sorted { $0.1 > $1.1 }
        guard let a = hits.first else { return nil }
        return hits.count > 1 && hits[1].1 == a.1 ? nil : a.0
    }
}
