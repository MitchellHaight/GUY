import AppKit
import Carbon.HIToolbox
import CryptoKit
import EventKit
import Foundation
import GuyCore
import Network

/// A key that works in every app. Same system call as Clatt's.
final class HotKey {
    private var ref: EventHotKeyRef?, handler: EventHandlerRef?
    var pressed: () -> Void = {}
    private static var count: UInt32 = 0
    private let id: UInt32 = { count += 1; return count }()
    static func label(_ code: UInt32, _ mods: UInt32) -> String {
        var s = ""; if mods & UInt32(controlKey) != 0 { s += "⌃" }; if mods & UInt32(optionKey) != 0 { s += "⌥" }; if mods & UInt32(shiftKey) != 0 { s += "⇧" }; if mods & UInt32(cmdKey) != 0 { s += "⌘" }
        let names: [Int: String] = [kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab"]
        if let n = names[Int(code)] { return s + n }
        let src = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().takeRetainedValue()
        guard let p = TISGetInputSourceProperty(src, kTISPropertyUnicodeKeyLayoutData) else { return s + "?" }
        let d = Unmanaged<CFData>.fromOpaque(p).takeUnretainedValue() as Data; var dead: UInt32 = 0, n = 0, c = [UniChar](repeating: 0, count: 4)
        d.withUnsafeBytes { _ = UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(code), UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &n, &c) }
        return s + String(utf16CodeUnits: c, count: n).uppercased()
    }
    /// False when another app already owns the combination.
    func register(_ code: UInt32, _ mods: UInt32) -> Bool {
        if let r = ref { UnregisterEventHotKey(r); ref = nil }
        if handler == nil {
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            InstallEventHandler(GetApplicationEventTarget(), { _, e, me in
                let k = Unmanaged<HotKey>.fromOpaque(me!).takeUnretainedValue(); var i = EventHotKeyID()
                GetEventParameter(e, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &i)
                guard i.id == k.id else { return OSStatus(eventNotHandledErr) }; k.pressed(); return noErr }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
        }
        return RegisterEventHotKey(code, mods, EventHotKeyID(signature: 0x4755_5931, id: id), GetApplicationEventTarget(), 0, &ref) == noErr && ref != nil
    }
}

/// The owner's meetings: straight from Google, or through the Mac's own Calendar if the Google account is already there.
@MainActor final class CalendarLink {
    enum Source: String { case none, google, mac }
    private let ek = EKEventStore()
    private var token: (value: String, until: Date)?
    private var listener: NWListener?

    func fetch(_ s: Source, from a: Date, to b: Date) async throws -> [Meeting] {
        switch s {
        case .none: return []
        case .mac:
            guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { throw DBError(description: "Calendar access is off. Turn GUY on under System Settings, Privacy & Security, Calendars.") }
            return ek.events(matching: ek.predicateForEvents(withStart: a, end: b, calendars: nil)).filter { e in
                e.status != .canceled && e.attendees?.first { $0.isCurrentUser }?.participantStatus != .declined
            }.map { Meeting(id: $0.calendarItemIdentifier + "\($0.startDate.timeIntervalSince1970)", title: $0.title ?? "Untitled event", start: $0.startDate, end: $0.endDate, allDay: $0.isAllDay, place: $0.location, link: $0.url, people: $0.attendees?.filter { !$0.isCurrentUser && $0.participantType != .room && $0.participantType != .resource }.map { $0.name ?? $0.url.absoluteString.replacingOccurrences(of: "mailto:", with: "") }) }.sorted { $0.start < $1.start }
        case .google:
            let cals = try await get("users/me/calendarList", [URLQueryItem(name: "maxResults", value: "250")])
            let ids = ((try JSONSerialization.jsonObject(with: cals) as? [String: Any])?["items"] as? [[String: Any]] ?? []).filter { $0["selected"] as? Bool == true || $0["primary"] as? Bool == true }.compactMap { $0["id"] as? String }
            let iso = ISO8601DateFormatter(); var out: [Meeting] = [], seen = Set<String>()
            for id in ids {
                var page: String?
                repeat {
                    var q = [URLQueryItem(name: "timeMin", value: iso.string(from: a)), URLQueryItem(name: "timeMax", value: iso.string(from: b)), URLQueryItem(name: "singleEvents", value: "true"), URLQueryItem(name: "orderBy", value: "startTime"), URLQueryItem(name: "maxResults", value: "250")]
                    if let p = page { q.append(URLQueryItem(name: "pageToken", value: p)) }
                    let r = try Meeting.google(try await get("calendars/\(id.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!)/events", q))
                    out += r.items.filter { seen.insert($0.id).inserted }; page = r.next
                } while page != nil
            }
            return out.sorted { $0.start < $1.start }
        }
    }
    func askMac() async -> String? {
        do { return try await ek.requestFullAccessToEvents() ? nil : "Calendar access wasn't given." } catch { return error.localizedDescription }
    }
    var macHasGoogle: Bool { ek.sources.contains { $0.sourceType == .calDAV && ($0.title.lowercased().contains("google") || $0.title.lowercased().contains("gmail")) } }

    // MARK: Google sign-in, for a desktop app: the browser comes back to this Mac, and the token goes to the Keychain
    private func get(_ path: String, _ q: [URLQueryItem]) async throws -> Data {
        var c = URLComponents(string: "https://www.googleapis.com/calendar/v3/" + path)!; c.percentEncodedPath = "/calendar/v3/" + path; c.queryItems = q
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var r = URLRequest(url: c.url!); r.timeoutInterval = 15; r.setValue("Bearer \(try await access())", forHTTPHeaderField: "Authorization")
        let (d, resp) = try await URLSession.shared.data(for: r), code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { token = nil }
        guard code == 200 else { throw DBError(description: code == 401 ? "Google signed me out. Connect the calendar again in settings." : "Google Calendar answered with error \(code).") }
        return d
    }
    private func access() async throws -> String {
        if let t = token, t.until > Date().addingTimeInterval(60) { return t.value }
        guard let r = Keychain.get("google.refresh"), let id = Keychain.get("google.id"), let s = Keychain.get("google.secret") else { throw DBError(description: "Google Calendar isn't connected.") }
        return try await exchange(["grant_type": "refresh_token", "refresh_token": r, "client_id": id, "client_secret": s])
    }
    private func exchange(_ f: [String: String]) async throws -> String {
        var r = URLRequest(url: URL(string: "https://oauth2.googleapis.com/token")!); r.httpMethod = "POST"; r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let ok = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        r.httpBody = Data(f.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: ok)!)" }.joined(separator: "&").utf8)
        let (d, _) = try await URLSession.shared.data(for: r); let j = try JSONSerialization.jsonObject(with: d) as? [String: Any] ?? [:]
        guard let t = j["access_token"] as? String else { throw DBError(description: j["error"] as? String == "invalid_grant" ? "Google signed me out. Connect the calendar again in settings." : "Google refused: \(j["error_description"] as? String ?? j["error"] as? String ?? "no reason given")") }
        token = (t, Date().addingTimeInterval(j["expires_in"] as? Double ?? 3000))
        if let n = j["refresh_token"] as? String, !Keychain.set("google.refresh", n) { throw DBError(description: "The Keychain wouldn't save the Google sign-in.") }
        return t
    }
    // MARK: Gmail. It reads the inbox and saves drafts. Nothing in this app can send.
    private func gmail(_ path: String, _ q: [URLQueryItem] = [], post: Data? = nil) async throws -> Data {
        var c = URLComponents(string: "https://gmail.googleapis.com/gmail/v1/users/me/" + path)!; c.queryItems = q.isEmpty ? nil : q
        var r = URLRequest(url: c.url!); r.timeoutInterval = 20; r.setValue("Bearer \(try await access())", forHTTPHeaderField: "Authorization"); if let post { r.httpMethod = "POST"; r.httpBody = post; r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (d, resp) = try await URLSession.shared.data(for: r), code = (resp as? HTTPURLResponse)?.statusCode ?? 0; if code == 401 { token = nil }
        guard code == 200 else { throw DBError(description: code == 401 ? "Google signed me out. Connect email again in settings." : code == 403 ? "Google won't let me in. Check that the Gmail API is turned on and that you ticked both email boxes." : "Gmail answered with error \(code).") }; return d
    }
    func inbox() async throws -> [Letter] {
        let j = try JSONSerialization.jsonObject(with: try await gmail("messages", [.init(name: "q", value: "in:inbox newer_than:3d -category:promotions -category:social"), .init(name: "maxResults", value: "15")])) as? [String: Any]
        var out: [Letter] = []; for m in j?["messages"] as? [[String: Any]] ?? [] { if let i = m["id"] as? String, let l = Letter(gmail: try await gmail("messages/\(i)", [.init(name: "format", value: "full")])) { out.append(l) } }; return out
    }
    func save(_ l: Letter, _ words: String) async throws { _ = try await gmail("drafts", post: l.draft(words)) }

    func signIn(id: String, secret: String, mail: Bool = false) async throws {
        func rnd() -> String { Data((0..<32).map { _ in UInt8.random(in: 0...255) }).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
        let verifier = rnd(), state = rnd()
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        listener?.cancel()
        let p = NWParameters.tcp; p.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let l = try NWListener(using: p); listener = l; defer { l.cancel(); listener = nil }
        let port: UInt16 = try await withCheckedThrowingContinuation { c in
            var done = false
            l.newConnectionHandler = { $0.cancel() }
            l.stateUpdateHandler = { s in guard !done else { return }; if case .ready = s { done = true; c.resume(returning: l.port!.rawValue) } else if case .failed(let e) = s { done = true; c.resume(throwing: e) } }
            l.start(queue: .main)
        }
        let back = "http://127.0.0.1:\(port)"
        var u = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        u.queryItems = ["client_id": id, "redirect_uri": back, "response_type": "code", "scope": "https://www.googleapis.com/auth/calendar.readonly" + (mail ? " https://www.googleapis.com/auth/gmail.readonly https://www.googleapis.com/auth/gmail.compose" : ""), "access_type": "offline", "prompt": "consent", "state": state, "code_challenge": challenge, "code_challenge_method": "S256"].map { URLQueryItem(name: $0.key, value: $0.value) }
        let code: String = try await withCheckedThrowingContinuation { c in
            var done = false
            func end(_ r: Result<String, Error>) { guard !done else { return }; done = true; c.resume(with: r) }
            l.newConnectionHandler = { n in
                n.start(queue: .main)
                n.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { d, _, _, _ in
                    let path = String(decoding: d ?? Data(), as: UTF8.self).split(separator: " ").dropFirst().first.map(String.init) ?? "", q = URLComponents(string: back + path)?.queryItems ?? []
                    let v = { (k: String) in q.first { $0.name == k }?.value }
                    guard v("state") == state else { n.cancel(); return }
                    let good = v("code") != nil, page = "<meta charset=utf-8><body style='font:20px system-ui;background:#07151b;color:#eefafa;display:grid;place-items:center;height:90vh'>\(good ? "Connected. You can close this tab." : "Google didn't connect. Go back to GUY and try again.")"
                    n.send(content: Data("HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(page.utf8.count)\r\nConnection: close\r\n\r\n\(page)".utf8), completion: .contentProcessed { _ in n.cancel() })
                    end(v("code").map(Result.success) ?? .failure(DBError(description: "Google sign-in was cancelled.")))
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 300) { end(.failure(DBError(description: "Google sign-in timed out."))) }
            NSWorkspace.shared.open(u.url!)
        }
        _ = try await exchange(["grant_type": "authorization_code", "code": code, "redirect_uri": back, "client_id": id, "client_secret": secret, "code_verifier": verifier])
        guard Keychain.set("google.id", id), Keychain.set("google.secret", secret) else { throw DBError(description: "The Keychain wouldn't save the Google sign-in.") }
    }
    func signOut() { token = nil; ["google.refresh", "google.id", "google.secret"].forEach { Keychain.set($0, nil) } }
}

/// Reads the Notes app. There is no code here that writes to it.
enum NotesApp {
    struct Note: Identifiable, Hashable { let id: String, name: String, folder: String }
    private static func run(_ src: String) throws -> NSAppleEventDescriptor {
        var e: NSDictionary?
        guard let r = NSAppleScript(source: src)?.executeAndReturnError(&e), e == nil else {
            throw DBError(description: (e?[NSAppleScript.errorNumber] as? Int) == -1743 ? "macOS is blocking me from reading Notes. Turn on Notes for GUY under System Settings, Privacy & Security, Automation." : "Notes didn't answer. \(e?[NSAppleScript.errorMessage] as? String ?? "")")
        }
        return r
    }
    private static let q = DispatchQueue(label: "guy.notes")   // AppleScript objects stay on one thread
    private static func off<T>(_ f: @escaping () throws -> T) async throws -> T { try await withCheckedThrowingContinuation { c in q.async { c.resume(with: Result(catching: f)) } } }

    static func list() async throws -> [Note] {
        try await off {
            let r = try run("""
            set out to {}
            tell application "Notes"
              repeat with f in folders
                if name of f is not "Recently Deleted" then
                  set ids to id of notes of f
                  set nms to name of notes of f
                  repeat with i from 1 to count of ids
                    set end of out to {item i of ids, item i of nms, name of f}
                  end repeat
                end if
              end repeat
            end tell
            return out
            """)
            var seen = Set<String>()
            return (0..<max(0, r.numberOfItems)).compactMap { i in
                guard let x = r.atIndex(i + 1), let id = x.atIndex(1)?.stringValue, seen.insert(id).inserted else { return nil }
                return Note(id: id, name: x.atIndex(2)?.stringValue ?? "Untitled", folder: x.atIndex(3)?.stringValue ?? "")
            }
        }
    }
    static func lines(_ n: Note) async throws -> [String] {
        guard n.id.range(of: #"^x-coredata://[\w\-/]+$"#, options: .regularExpression) != nil else { throw DBError(description: "I can't open that note.") }
        let html = try await off { try run("tell application \"Notes\"\nif password protected of note id \"\(n.id)\" then return \"\"\nreturn body of note id \"\(n.id)\"\nend tell").stringValue ?? "" }
        return split(html, title: n.name)
    }
    static func split(_ html: String, title: String) -> [String] {
        var s = html.replacingOccurrences(of: #"(?i)<br\s*/?>|</(div|li|h[1-6]|p|tr)>|<li[^>]*>"#, with: "\n", options: .regularExpression).replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        for (a, b) in [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")] { s = s.replacingOccurrences(of: a, with: b) }
        var l = s.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"^(?:[-•*◦☐]|\[ ?\]|\d+[.)])\s+"#, with: "", options: .regularExpression) }.filter { !$0.isEmpty }
        if l.first == title { l.removeFirst() }
        return l
    }
}
