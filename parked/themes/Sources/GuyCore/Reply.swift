import Foundation

/// Splits a streaming reply into what GUY shows, whole sentences to speak, and actions for the app.
/// The model writes actions as <<{"do":"add_task","title":"..."}>>.
public struct ReplyStream {
    public private(set) var shown = ""
    public private(set) var actions: [[String: Any]] = []
    private var raw = "", unsaid = ""
    public init() {}
    /// Hands over the actions that have arrived since last time.
    public mutating func takeActions() -> [[String: Any]] { defer { actions = [] }; return actions }

    public mutating func feed(_ chunk: String) -> [String] {
        raw += chunk
        while true {
            if let a = raw.range(of: "<<") {
                emit(String(raw[..<a.lowerBound])); raw = String(raw[a.lowerBound...])
                guard let b = raw.range(of: ">>") else { return sentences(false) }
                let body = raw[raw.index(raw.startIndex, offsetBy: 2)..<b.lowerBound]
                if let j = try? JSONSerialization.jsonObject(with: Data(body.utf8)) as? [String: Any] { actions.append(j) }
                raw = String(raw[b.upperBound...])
            } else if let t = raw.range(of: #"</?[A-Za-z_]"#, options: .regularExpression) {
                // A stray tag is never something to say. Drop it, and what's inside it.
                emit(String(raw[..<t.lowerBound])); raw = String(raw[t.lowerBound...])
                guard let e = raw.firstIndex(of: ">") else { return sentences(false) }
                let name = raw.dropFirst().prefix { $0.isLetter || $0 == "_" }
                if raw.hasPrefix("</") || raw[..<e].hasSuffix("/") { raw = String(raw[raw.index(after: e)...]); continue }
                guard let c = raw.range(of: "</\(name)>") else { return sentences(false) }
                raw = String(raw[c.upperBound...])
            } else {
                let keep = raw.hasSuffix("<") ? 1 : 0
                emit(String(raw.dropLast(keep))); raw = String(raw.suffix(keep))
                return sentences(false)
            }
        }
    }
    /// Whatever's left once the reply ends. A half-written action is thrown away.
    public mutating func finish() -> [String] {
        if raw.range(of: #"^<[<A-Za-z_/]"#, options: .regularExpression) == nil { emit(raw) }
        raw = ""
        return sentences(true)
    }
    private mutating func emit(_ s: String) {
        let c = s.replacingOccurrences(of: #"[*_`#]"#, with: "", options: .regularExpression)
        shown += c; unsaid += c
    }
    private mutating func sentences(_ all: Bool) -> [String] {
        var out: [String] = []
        while let r = unsaid.range(of: #"^[\s\S]*?(?:[.!?…]["')\]]?(?=\s)|\n)"#, options: .regularExpression) {
            // "at 3 p.m. today" and "Mr. Stark" aren't sentence ends
            let s = String(unsaid[r])
            if s.range(of: #"(?:\b(?:mr|mrs|ms|dr|st|vs|e\.g|i\.e|a\.m|p\.m)\.)$"#, options: [.regularExpression, .caseInsensitive]) != nil {
                guard let more = unsaid.range(of: #"^[\s\S]*?[.!?…]["')\]]?(?=\s)"#, options: .regularExpression, range: r.upperBound..<unsaid.endIndex) else { break }
                let j = String(unsaid[..<more.upperBound]); unsaid = String(unsaid[more.upperBound...]); out.append(j); continue
            }
            unsaid = String(unsaid[r.upperBound...]); out.append(s)
        }
        if all { out.append(unsaid); unsaid = "" }
        return out.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { $0.contains { $0.isLetter || $0.isNumber } }
    }
}
