import Foundation

public struct BrainChoice: Identifiable, Equatable, Hashable {
    public enum Kind: String { case claude, codex, opencode, ollama }
    public let kind: Kind; public let model: String; public let path: String; public let label: String
    public init(kind: Kind, model: String, path: String, label: String) { self.kind = kind; self.model = model; self.path = path; self.label = label }
    public var id: String { "\(kind.rawValue):\(model)" }
    /// True when nothing leaves this Mac.
    public var local: Bool { kind == .ollama }
}

#if os(macOS)
/// Finds the models on this Mac and talks to them. No API keys: each tool uses the sign-in it already has.
public final class Brain {
    public init() {}
    private var warm: (choice: BrainChoice, proc: Process, input: FileHandle, sink: Sink)?
    private var live: Process?
    private let q = DispatchQueue(label: "guy.brain")

    final class Sink { var buf = Data(); var line: ((String) -> Void)?; var held: [String] = []; var ended = false; var onEnd: (() -> Void)?; let lock = NSLock() }

    static func tool(_ name: String) -> String? {
        let h = NSHomeDirectory()
        return ["\(h)/.local/bin/", "\(h)/.opencode/bin/", "/opt/homebrew/bin/", "/usr/local/bin/", "\(h)/.npm-global/bin/", "\(h)/.bun/bin/"].map { $0 + name }
            .first { FileManager.default.isExecutableFile(atPath: $0) }
    }
    static func output(_ path: String, _ args: [String], timeout: Double = 8) -> (Int32, String) {
        let p = Process(), o = Pipe(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args; p.standardOutput = o; p.standardError = o; p.standardInput = FileHandle.nullDevice
        p.currentDirectoryURL = room()
        guard (try? p.run()) != nil else { return (-1, "") }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { if p.isRunning { p.terminate() } }
        let d = o.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit()
        return (p.terminationStatus, String(decoding: d, as: UTF8.self))
    }
    /// An empty folder to run in, so no project's files or instructions reach GUY's replies.
    public static func room() -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent("guy-brain"); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u
    }

    /// Strongest first. Slow (it asks each tool), so call it off the main thread.
    public static func detect() -> [BrainChoice] {
        var out: [BrainChoice] = []
        if let c = tool("claude") {
            let (_, s) = output(c, ["auth", "status"])
            if !s.contains("\"loggedIn\": false") {
                out += [BrainChoice(kind: .claude, model: "best", path: c, label: "Claude (strongest available)"), BrainChoice(kind: .claude, model: "sonnet", path: c, label: "Claude Sonnet"), BrainChoice(kind: .claude, model: "haiku", path: c, label: "Claude Haiku (quickest)")]
            }
        }
        if let c = tool("codex"), output(c, ["login", "status"]).0 == 0 { out.append(BrainChoice(kind: .codex, model: "", path: c, label: "Codex")) }
        if let c = tool("opencode") {
            let ids = output(c, ["models"], timeout: 12).1.split(separator: "\n").map(String.init).filter { $0.range(of: #"^[\w.-]+/[\w./:-]+$"#, options: .regularExpression) != nil }
            out += ids.sorted { ($0.hasPrefix("github") ? 0 : 1, $0) < ($1.hasPrefix("github") ? 0 : 1, $1) }.map { BrainChoice(kind: .opencode, model: $0, path: c, label: "OpenCode: \($0)") }
        }
        if let d = try? Data(contentsOf: URL(string: "http://127.0.0.1:11434/api/tags")!), let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let ms = j["models"] as? [[String: Any]] {
            out += ms.sorted { ($0["size"] as? Double ?? 0) > ($1["size"] as? Double ?? 0) }.compactMap { $0["name"] as? String }.map { BrainChoice(kind: .ollama, model: $0, path: "", label: "\($0) (stays on this Mac)") }
        }
        return out
    }

    // MARK: Claude Code, started early so the first word comes sooner
    private func startClaude(_ c: BrainChoice, system: String) -> (Process, FileHandle, Sink)? {
        let p = Process(), i = Pipe(), o = Pipe(), s = Sink()
        p.executableURL = URL(fileURLWithPath: c.path); p.currentDirectoryURL = Self.room()
        p.arguments = ["-p", "--model", c.model, "--input-format", "stream-json", "--output-format", "stream-json", "--include-partial-messages", "--verbose",
                       "--tools", "", "--strict-mcp-config", "--setting-sources", "", "--no-session-persistence", "--system-prompt", system]
        p.standardInput = i; p.standardOutput = o; p.standardError = FileHandle.nullDevice
        Self.pump(o, s)
        guard (try? p.run()) != nil else { return nil }
        return (p, i.fileHandleForWriting, s)
    }
    static func pump(_ o: Pipe, _ s: Sink) {
        o.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            s.lock.lock(); defer { s.lock.unlock() }
            if d.isEmpty { h.readabilityHandler = nil; s.ended = true; s.onEnd?(); return }
            s.buf.append(d)
            while let n = s.buf.firstIndex(of: 10) {
                let l = String(decoding: s.buf[s.buf.startIndex..<n], as: UTF8.self); s.buf.removeSubrange(s.buf.startIndex...n)
                if let f = s.line { f(l) } else { s.held.append(l) }
            }
        }
    }
    /// Call when the owner starts talking.
    public func warmUp(_ c: BrainChoice?, system: String) {
        q.async { [self] in
            guard let c, c.kind == .claude, warm.map({ $0.choice != c || !$0.proc.isRunning }) ?? true else { return }
            warm?.proc.terminate()
            warm = startClaude(c, system: system).map { (c, $0.0, $0.1, $0.2) }
        }
    }
    /// Lets the waiting process go once the conversation is over.
    public func cool() { q.async { self.warm?.proc.terminate(); self.warm = nil } }
    public func cancel() { q.async { self.live?.terminate(); self.live = nil } }
    public func shutDown() { q.sync { live?.terminate(); warm?.proc.terminate(); live = nil; warm = nil } }

    /// Streams a reply. `text` gets pieces as they arrive; `done` gets nil, or what went wrong in plain words.
    public func ask(_ c: BrainChoice, system: String, prompt: String, picture: Data? = nil, text: @escaping (String) -> Void, done: @escaping (String?) -> Void) {
        q.async { [self] in
            live?.terminate()
            switch c.kind {
            case .ollama: Task { await Self.ollama(c, system, prompt, picture, text, done) }
            case .claude:
                var got = warm; warm = nil
                if got == nil || got!.choice != c || !got!.proc.isRunning { got?.proc.terminate(); got = startClaude(c, system: system).map { (c, $0.0, $0.1, $0.2) } }
                guard let w = got else { done("Claude Code wouldn't start."); return }
                live = w.proc
                let msg: [String: Any] = ["type": "user", "message": ["role": "user", "content": picture.map { [["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": $0.base64EncodedString()]], ["type": "text", "text": prompt]] as Any } ?? prompt]]
                read(w.sink, w.proc, claude: true, text, done)
                // A process that died while warming up would otherwise stop the whole app with SIGPIPE.
                do { try w.input.write(contentsOf: try JSONSerialization.data(withJSONObject: msg) + Data("\n".utf8)); try w.input.close() } catch { w.proc.terminate() }
                warm = startClaude(c, system: system).map { (c, $0.0, $0.1, $0.2) }   // ready for the next thing the owner says
            case .codex, .opencode:
                if picture != nil { done("\(c.label) can't look at pictures from here."); return }
                let p = Process(), o = Pipe(), s = Sink(); p.executableURL = URL(fileURLWithPath: c.path); p.currentDirectoryURL = Self.room()
                let all = system + "\n\n" + prompt
                p.arguments = c.kind == .codex ? ["exec", "--json", "--sandbox", "read-only", "--skip-git-repo-check", "--ephemeral", all] : ["run", "--format", "json", "--model", c.model, all]
                p.standardInput = FileHandle.nullDevice; p.standardOutput = o; p.standardError = FileHandle.nullDevice
                Self.pump(o, s); read(s, p, claude: false, text, done)
                do { try p.run(); live = p } catch { done("\(c.label) wouldn't start.") }
            }
        }
    }
    private func read(_ s: Sink, _ p: Process, claude: Bool, _ text: @escaping (String) -> Void, _ done: @escaping (String?) -> Void) {
        var any = false, over = false, problem: String?
        let line: (String) -> Void = { l in
            guard let j = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any] else { return }
            if claude {
                if let e = j["event"] as? [String: Any], let d = e["delta"] as? [String: Any], d["type"] as? String == "text_delta", let t = d["text"] as? String { any = true; text(t) }
                if j["type"] as? String == "result" {
                    if j["is_error"] as? Bool == true || !any { problem = (j["result"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(200)) } ?? "Claude sent nothing back." }
                    if !over { over = true; done(problem) }
                }
            } else if let t = Self.piece(j) { any = true; text(t) }
            else if j["type"] as? String == "error" { problem = "That model returned an error." }
        }
        s.lock.lock()
        s.held.forEach(line); s.held = []; s.line = line
        s.onEnd = { if !over { over = true; done(problem ?? (any ? nil : "It stopped before answering.")) } }
        let ended = s.ended
        s.lock.unlock()
        if ended { s.onEnd?() }
    }
    static func piece(_ j: [String: Any]) -> String? {
        if j["type"] as? String == "text", let p = j["part"] as? [String: Any] { return p["text"] as? String }                                       // OpenCode
        if j["type"] as? String == "item.completed", let i = j["item"] as? [String: Any], i["type"] as? String == "agent_message" { return i["text"] as? String }  // Codex
        return nil
    }
    static func ollama(_ c: BrainChoice, _ system: String, _ prompt: String, _ picture: Data?, _ text: (String) -> Void, _ done: (String?) -> Void) async {
        var r = URLRequest(url: URL(string: "http://127.0.0.1:11434/api/chat")!); r.httpMethod = "POST"; r.timeoutInterval = 120
        r.httpBody = try? JSONSerialization.data(withJSONObject: ["model": c.model, "stream": true, "think": false, "messages": [["role": "system", "content": system], ["role": "user", "content": picture.map { [["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": $0.base64EncodedString()]], ["type": "text", "text": prompt]] as Any } ?? prompt]]] as [String: Any])
        do {
            let (b, resp) = try await URLSession.shared.bytes(for: r)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { done("Ollama couldn't run \(c.model)."); return }
            for try await l in b.lines { if let j = try? JSONSerialization.jsonObject(with: Data(l.utf8)) as? [String: Any], let m = j["message"] as? [String: Any], let t = m["content"] as? String, !t.isEmpty { text(t) } }
            done(nil)
        } catch { done("I couldn't reach Ollama.") }
    }
}
#else
/// On the phone the thinking happens on the owner's Mac, over the paired link.
public final class Brain {
    public init() {}
    public var send: (_ prompt: String, _ text: @escaping (String) -> Void, _ done: @escaping (String?) -> Void) -> Void = { _, _, d in d("The Mac isn't connected.") }
    public var hush: () -> Void = {}, warm: () -> Void = {}
    public func warmUp(_ c: BrainChoice?, system: String) { if c != nil { warm() } }
    public func cool() {}
    public func cancel() { hush() }
    public func ask(_ c: BrainChoice, system: String, prompt: String, picture: Data? = nil, text: @escaping (String) -> Void, done: @escaping (String?) -> Void) { send(prompt, text, done) }
}
#endif
