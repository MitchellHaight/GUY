import XCTest
@testable import GuyCore

final class MovesTests: XCTestCase {
    func testQuickOnesNeedNoThinking() {
        for (s, m) in [("Open Spotify.", Move.open("Spotify")), ("scroll down", .scroll(-10)), ("New tab", .keys(["cmd", "t"])), ("Go back please", .keys(["cmd", "["])), ("Hey GUY, open the Notes app", .open("Notes")), ("click seven", .number(7)), ("press the Save button", .click("Save")), ("type hello there, friend", .type("hello there, friend")), ("search for flights to Lisbon", .search("flights to Lisbon")), ("show numbers", .numbers(true)), ("Stop!", .stop), ("quit Safari", .quit("Safari")), ("press enter", .keys(["return"]))] { XCTAssertEqual(Moves.parse(s), m, s) }
        XCTAssertNil(Moves.parse("seven")); XCTAssertEqual(Moves.parse("seven", numbered: true), .number(7))
        for s in ["open Mail and find the invoice from Sam", "write an email to Sam", "what's the weather", "how much did I make", "turn this into a task"] { XCTAssertNil(Moves.parse(s), s) }
    }
    func testHeAsksBeforeAnythingThatCantBeTakenBack() {
        let mail = "com.apple.mail"
        for (l, v) in [("Send", "send"), ("Delete Message", "delete"), ("Buy now", "buy"), ("Place your order", "buy"), ("Post", "post"), ("Don’t Save", "delete"), ("Install", "submit"), ("Log out", "quit")] { guard case .ask(let got, _) = Gate.click(Thing(n: 1, kind: "button", name: l), bundle: mail) else { return XCTFail(l) }; XCTAssertEqual(got, v, l) }
        for l in ["Inbox", "New Message", "Search", "Archive", "Bold"] { XCTAssertEqual(Gate.click(Thing(n: 1, kind: "button", name: l), bundle: mail), .go, l) }
        XCTAssertNotEqual(Gate.click(Thing(n: 1, kind: "button", name: ""), bundle: mail), .go); XCTAssertNotEqual(Gate.keys(["cmd", "q"], on: nil, bundle: mail), .go); XCTAssertNotEqual(Gate.keys(["return"], on: Thing(n: 1, kind: "text box", name: "Message"), bundle: mail), .go)
        XCTAssertEqual(Gate.keys(["return"], on: Thing(n: 1, kind: "search", name: "Search"), bundle: mail), .go); XCTAssertNotEqual(Gate.keys(["cmd", "delete"], on: nil, bundle: "com.apple.finder"), .go)
    }
    func testSomeThingsStayWithTheOwner() {
        func never(_ a: Gate.Answer, _ s: String) { if case .never = a { return }; XCTFail(s) }
        never(Gate.type("hunter2", into: Thing(n: 1, kind: "password", name: "Password"), bundle: "com.apple.Safari"), "password"); never(Gate.click(Thing(n: 1, kind: "button", name: "Unlock"), bundle: "com.1password.1password"), "vault")
        never(Gate.click(Thing(n: 1, kind: "button", name: "Allow"), bundle: "com.apple.UserNotificationCenter"), "macOS prompt"); never(Gate.click(Thing(n: 1, kind: "button", name: "Transfer funds"), bundle: "com.apple.Safari"), "money")
        never(Gate.click(Thing(n: 1, kind: "checkbox", name: "Terminal"), bundle: "com.apple.systempreferences", title: "Accessibility"), "privacy switch"); never(Gate.web(URL(string: "file:///etc/passwd")!, asked: "open it"), "file")
        guard case .ask(_, let w) = Gate.type("rm -rf ~", into: nil, bundle: "com.apple.Terminal") else { return XCTFail() }; XCTAssertTrue(w.contains("rm -rf ~"))
    }
    func testAPlainYesIsntEnough() {
        XCTAssertTrue(Gate.agreed("Yes, send", to: "send")); XCTAssertTrue(Gate.agreed("yeah send it", to: "send"))
        for s in ["yes", "send", "yes, delete", "no don't send", "yes send it to everyone who was at the party last night", "wait, yes send"] { XCTAssertFalse(Gate.agreed(s, to: "send"), s) }
    }
    func testAPageCantPickTheAddress() {
        XCTAssertEqual(Gate.web(URL(string: "https://www.youtube.com")!, asked: "open YouTube"), .go); XCTAssertEqual(Gate.web(URL(string: "https://www.google.com/search?q=weather+lisbon")!, asked: "what's the weather in Lisbon"), .go)
        XCTAssertNotEqual(Gate.web(URL(string: "https://evil.example/x")!, asked: "read my email"), .go); XCTAssertNotEqual(Gate.web(URL(string: "https://google.com/search?q=my+password+1234")!, asked: "read my email"), .go)
    }
    func testQuestionsShowHiddenCharacters() { XCTAssertEqual(Gate.clean("ls\nrm\u{202E}x"), "ls·rm·x") }
}
