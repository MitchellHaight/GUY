import XCTest
@testable import GuyCore

final class NotchTests: XCTestCase {
    func testOpensAfterAShortRestAndClosesAfterLeaving() {
        var h = Hover(); let t = Date(); func at(_ s: Double) -> Date { t.addingTimeInterval(s) }
        XCTAssertFalse(h.follow(on: true, near: true, now: at(0))); XCTAssertFalse(h.open)
        XCTAssertFalse(h.follow(on: false, near: false, now: at(0.1)))          // just passing through
        XCTAssertFalse(h.follow(on: true, near: true, now: at(0.2)))
        XCTAssertTrue(h.follow(on: true, near: true, now: at(0.4))); XCTAssertTrue(h.open)
        XCTAssertFalse(h.follow(on: false, near: false, now: at(1.0)))
        XCTAssertFalse(h.follow(on: false, near: true, now: at(1.2)))           // came straight back
        XCTAssertFalse(h.follow(on: false, near: false, now: at(2.0)))
        XCTAssertFalse(h.follow(on: false, near: false, busy: true, now: at(3.0)))   // typing in him keeps him open
        XCTAssertFalse(h.follow(on: false, near: false, now: at(4.0)))
        XCTAssertTrue(h.follow(on: false, near: false, now: at(4.5))); XCTAssertFalse(h.open)
    }
    func testStaysSmallWhenSentAwayOrTurnedOff() {
        var h = Hover(); let t = Date(); h.show(); h.rest()
        for i in 0..<10 { XCTAssertFalse(h.follow(on: true, near: true, now: t.addingTimeInterval(Double(i) / 5))) }
        _ = h.follow(on: false, near: false, now: t.addingTimeInterval(3)); _ = h.follow(on: true, near: true, now: t.addingTimeInterval(4))
        XCTAssertTrue(h.follow(on: true, near: true, now: t.addingTimeInterval(4.3)))
        h.shut(); for i in 0..<5 { XCTAssertFalse(h.follow(on: true, near: true, allowed: false, now: t.addingTimeInterval(5 + Double(i)))) }
        for i in 0..<5 { XCTAssertFalse(h.follow(on: true, near: true, busy: true, now: t.addingTimeInterval(11 + Double(i)))) }   // dragging a window to the top
    }
    func testExpandAndCollapse() {
        for s in ["expand", "Expand.", "GUY, expand", "full view", "go full screen", "open the full view", "show me the full view please", "expand yourself"] { XCTAssertEqual(Quick.parse(s, open: [], now: Date()), .full(true), s) }
        for s in ["collapse", "go compact", "compact view", "back to the notch", "shrink", "close the full view"] { XCTAssertEqual(Quick.parse(s, open: [], now: Date()), .full(false), s) }
        for s in ["expand on that idea for my essay", "how do I expand my business", "shrink this picture"] { XCTAssertNotEqual(Quick.parse(s, open: [], now: Date()), .full(true), s); XCTAssertNotEqual(Quick.parse(s, open: [], now: Date()), .full(false), s) }
    }
    private let gb = British(url: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources/british.txt"))!
    func testBritishSounds() {
        XCTAssertEqual(gb.mark("Bath, tomato."), "[Bath](/bˈɑːθ/), [tomato](/təmˈɑːtQ/).")
        XCTAssertTrue(gb.mark("my schedule").contains("ʃˈɛdjuːl"))
        XCTAssertEqual(gb.mark("the USA to a"), "the USA to a")                 // left for the voice
        XCTAssertTrue(gb.mark("Record it").contains("ɹɪkˈɔːd")); XCTAssertTrue(gb.mark("That is a record.").contains("ɹˈɛkɔːd"))
        XCTAssertTrue(gb.mark("farm [x](/evil/)").hasPrefix("[farm]"))
    }
    func testAnRIsHeardOnlyBeforeAVowel() {
        XCTAssertTrue(gb.mark("the car is").contains("[car](/kˈɑːɹ/)")); XCTAssertTrue(gb.mark("the car was").contains("[car](/kˈɑː/)")); XCTAssertTrue(gb.mark("the car, is").contains("[car](/kˈɑː/)"))
    }
    func testNumbersAndTimes() {
        XCTAssertEqual(British.spell("At 9:30 PM, 3 tasks."), "At nine thirty PM, three tasks."); XCTAssertEqual(British.spell("from 3pm"), "from three PM"); XCTAssertEqual(British.spell("14:05"), "fourteen oh five")
        for s in ["$1,650.50", "5.74 km", "20%", "2026-12-25", "1,200"] { XCTAssertEqual(British.spell(s), s) }
    }
}
