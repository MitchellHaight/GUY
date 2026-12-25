import Foundation
import NaturalLanguage

/// Kokoro has a British voice, but Voicebox always hands it American pronunciations: "bath" like "math", a hard r in "car".
/// This looks each word up in a British dictionary and writes the sounds into the text, the way Kokoro reads them: [bath](/bˈɑːθ/).
/// Words it doesn't know are left alone.
public struct British {
    private var words: [String: [String: String]] = [:]
    /// Lines of "word<tab>sounds", or "word<tab>DEFAULT=sounds|VERB=sounds" where it depends on how the word is used.
    public init(_ file: String) {
        for l in file.split(separator: "\n") {
            guard let t = l.firstIndex(of: "\t") else { continue }
            let v = l[l.index(after: t)...]; var d: [String: String] = [:]
            if v.contains("=") { for p in v.split(separator: "|") { let k = p.split(separator: "=", maxSplits: 1); if k.count == 2 { d[String(k[0])] = String(k[1]) } } } else { d["DEFAULT"] = String(v) }
            words[String(l[..<t])] = d
        }
    }
    public init?(url: URL?) { guard let u = url, let s = try? String(contentsOf: u, encoding: .utf8) else { return nil }; self.init(s) }
    public var count: Int { words.count }

    /// These change with the word after them, and the voice already does that part well.
    private static let leave: Set<String> = ["a", "an", "the", "to", "i", "am", "in", "by", "used", "vs"]
    private static let vowels = Set("ɑɐɒaæɛɜəɪiɔʊuʌAIOQWYᵊ")

    func sounds(_ w: String, _ tag: NLTag?) -> String? {
        let l = w.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
        if let d = words[w] ?? words[l] {
            switch tag { case .verb?: if let v = d["VERB"] ?? d["VBP"] { return v }; case .noun?: if let v = d["NOUN"] { return v }; case .adjective?: if let v = d["ADJ"] { return v }; case .adverb?: if let v = d["ADV"] { return v }; default: break }
            return d["DEFAULT"]
        }
        // Endings the dictionary leaves out.
        func base(_ n: Int, _ add: String = "") -> String? { let b = l.dropLast(n) + add; return b.count > 1 ? words[String(b)]?["DEFAULT"] : nil }
        func s(_ b: String) -> String { guard let e = b.last else { return b }; return b + ("ptkfθ".contains(e) ? "s" : "szʃʒʧʤ".contains(e) ? "ɪz" : "z") }
        func d(_ b: String) -> String { guard let e = b.last else { return b }; return b + (e == "t" || e == "d" ? "ɪd" : "pkfθʃsʧ".contains(e) ? "t" : "d") }
        func link(_ b: String, _ from: String) -> String { from.hasSuffix("r") || from.hasSuffix("re") ? b + "ɹ" : b }   // "car", but "carring" keeps its r
        if l.hasSuffix("'s"), let b = base(2) { return s(b) }
        if l.hasSuffix("ies"), let b = base(3, "y") { return b + "z" }
        if l.hasSuffix("s"), !l.hasSuffix("ss"), !l.hasSuffix("'s") { if let b = base(1) { return s(b) }; if l.hasSuffix("es"), let b = base(2) { return s(b) } }
        if l.hasSuffix("ied"), let b = base(3, "y") { return b + "d" }
        if l.hasSuffix("ed") { if let b = base(1) ?? base(2) { return d(b) }; if l.count > 5, l.dropLast(2).last == l.dropLast(3).last, let b = base(3) { return d(b) } }
        if l.hasSuffix("ing") { for (n, add) in [(3, ""), (3, "e")] { if let b = base(n, add) { return link(b, String(l.dropLast(n)) + add) + "ɪŋ" } }; if l.count > 6, l.dropLast(3).last == l.dropLast(4).last, let b = base(4) { return link(b, String(l.dropLast(4))) + "ɪŋ" } }
        return nil
    }
    /// Whether a word that's said the same in both starts with a vowel sound, going by its spelling.
    private static func opens(_ w: String) -> Bool { "aeio".contains(w.first ?? "t") && !w.hasPrefix("one") && !w.hasPrefix("once") && !w.hasPrefix("eu") || ["up", "us", "under", "until", "hour", "honest"].contains(w) }
    /// The text with British sounds written in.
    public func mark(_ text: String) -> String {
        let t = Self.spell(text.replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")), tagger = NLTagger(tagSchemes: [.lexicalClass]); tagger.string = t
        guard let re = try? NSRegularExpression(pattern: #"\p{L}+(?:['’]\p{L}+)*"#) else { return text }
        struct Bit { let r: NSRange, w: String; var p: String? }
        let ns = t as NSString
        var bits = re.matches(in: t, range: NSRange(location: 0, length: ns.length)).map { m -> Bit in
            let w = ns.substring(with: m.range)
            // Initials are read out letter by letter, which is the same in both.
            guard !Self.leave.contains(w.lowercased()), !(w.count > 1 && w == w.uppercased()), let r = Range(m.range, in: t) else { return Bit(r: m.range, w: w, p: nil) }
            // "Record it": a short order is easy to mistake for a noun.
            let order = t[r.upperBound...].range(of: #"^ (it|that|this|them|the|your|my)\b"#, options: .regularExpression) != nil && !t[..<r.lowerBound].contains { $0.isLetter }
            return Bit(r: m.range, w: w, p: sounds(w, order ? .verb : tagger.tag(at: r.lowerBound, unit: .word, scheme: .lexicalClass).0))
        }
        // An r at the end of a word is only heard when a vowel follows straight on: "for a while", "better off".
        for i in bits.indices.dropLast() { guard let p = bits[i].p, let e = p.last, e == "ː" || e == "ə", bits[i].w.lowercased().hasSuffix("r") || bits[i].w.lowercased().hasSuffix("re") else { continue }
            let gap = NSRange(location: bits[i].r.upperBound, length: bits[i + 1].r.location - bits[i].r.upperBound), n = bits[i + 1]
            let first = n.p?.first { !"ˈˌ".contains($0) } ?? (Self.opens(n.w.lowercased()) ? "a" : "t")
            if ns.substring(with: gap) == " ", Self.vowels.contains(first) { bits[i].p = p + "ɹ" } }
        var out = "", at = 0
        for b in bits { out += ns.substring(with: NSRange(location: at, length: b.r.location - at)); out += b.p.map { "[\(b.w)](/\($0)/)" } ?? b.w; at = b.r.upperBound }
        return out + ns.substring(from: at)
    }
    /// Plain numbers and clock times as words, so they get British sounds too. Anything less plain is left for the voice.
    static func spell(_ t: String) -> String {
        func say(_ n: Int) -> String { let f = NumberFormatter(); f.numberStyle = .spellOut; f.locale = Locale(identifier: "en_GB"); return f.string(from: NSNumber(value: n))?.replacingOccurrences(of: "-", with: " ") ?? "\(n)" }
        var s = t
        func swap(_ p: String, _ f: ([String]) -> String?) {
            guard let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive) else { return }
            for m in re.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() { guard let r = Range(m.range, in: s) else { continue }
                if let x = f((0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]) } ?? "" }) { s.replaceSubrange(r, with: x) } }
        }
        swap(#"(?<![\d.,:$£€])(\d{1,2}):(\d\d) ?(am|pm)?\b(?![.,:]?\d)"#) { g in guard let h = Int(g[1]), let m = Int(g[2]), h < 24, m < 60 else { return nil }; return say(h) + (m == 0 ? (g[3].isEmpty ? " o'clock" : "") : m < 10 ? " oh " + say(m) : " " + say(m)) + (g[3].isEmpty ? "" : " " + g[3].uppercased()) }
        swap(#"(?<![\d.,:$£€\p{L}-])(\d{1,2}) ?(am|pm)\b"#) { g in Int(g[1]).map { say($0) + " " + g[2].uppercased() } }
        swap(#"(?<![\d.,:$£€\p{L}/-])(\d{1,3})(?![\d\p{L}%/:-]|[.,]\d)"#) { g in Int(g[1]).map(say) }
        return s
    }
}
