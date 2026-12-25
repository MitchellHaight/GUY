import XCTest
@testable import GuyCore

final class SyncTests: XCTestCase {
    var mac: Store!, phone: Store!, t = Day(Date())
    override func setUpWithError() throws { mac = try Store(path: ":memory:"); phone = try Store(path: ":memory:"); phone.journal = true }
    /// One round trip through JSON, the way it goes over the air.
    func sync(loseAnswer: Bool = false) throws {
        let ops = try JSONDecoder().decode([Op].self, from: JSONEncoder().encode(phone.outbox())), ids = try mac.apply(ops)
        let s = try JSONDecoder().decode(Snapshot.self, from: JSONEncoder().encode(mac.snapshot(Extras())))
        if !loseAnswer { try phone.adopt(s, acked: ids) }
    }
    func same() throws { XCTAssertEqual(try mac.snapshot(Extras()), try phone.snapshot(Extras())) }

    func testMacThingsReachThePhone() throws {
        try mac.addTask("Call the bank", due: t); try mac.logHour(t, 9, "Editing", origin: "told"); try mac.remember("Trains at 6")
        try mac.add(Workout(start: Date(), kind: "Lift", minutes: 40, effort: 7, sets: [.init(exercise: "Squat", reps: 5, kg: 100), .init(exercise: "Squat", reps: 3, kg: 110.5)]))
        let b = try mac.addBusiness(name: "Shop"); try mac.addIncome(b, t, cents: 120_050); try mac.confirmMonth(t.month, currency: "USD", cents: 120_050, work: "$1,200.50")
        try sync(); try same()
        XCTAssertEqual(try phone.openTasks().map(\.title), ["Call the bank"]); XCTAssertEqual(try phone.workouts(from: .distantPast, to: .distantFuture)[0].sets.map(\.kg), [100, 110.5])
        XCTAssertTrue(try phone.outbox().isEmpty)
    }
    func testOfflineWorkArrivesOnceEvenIfTheAnswerIsLost() throws {
        try mac.addTask("From the Mac", due: t); try sync()
        let id = try phone.addTask("Made on the train", due: t)!; try phone.setDone(id, true); try phone.rename(phone.openTasks()[0].id, "Renamed on the phone")
        try phone.logHour(t, 8, "Train", origin: "told"); let b = try phone.addBusiness(name: "Stall"); try phone.addIncome(b, t, cents: 4500)
        try sync(loseAnswer: true); XCTAssertEqual(try phone.outbox().count, 6)
        try sync(); try same()
        XCTAssertEqual(try mac.openTasks().map(\.title), ["Renamed on the phone"]); XCTAssertEqual(try mac.doneTasks(on: t).map(\.title), ["Made on the train"])
        XCTAssertEqual(try mac.income(b, month: t.month).map(\.cents), [4500]); XCTAssertTrue(try phone.outbox().isEmpty)
    }
    func testAPushOnThePhoneCountsOnTheMac() throws {
        let id = try mac.addTask("Sort the garage", due: t)!; try sync(); try phone.move(id, to: t.adding(1)); try sync()
        XCTAssertEqual(try mac.task(id)?.streak, 1); XCTAssertEqual(try mac.task(id)?.due, t.adding(1)); try same()
    }
    func testANewSnapshotDoesNotWipeUnsentWork() throws {
        try mac.addTask("One", due: t); try sync(); try phone.addTask("Two", due: t); try mac.addTask("Three", due: t)
        try phone.adopt(mac.snapshot(Extras()), acked: [])   // the Mac spoke first
        XCTAssertEqual(Set(try phone.openTasks().map(\.title)), ["One", "Two", "Three"]); try sync(); XCTAssertEqual(try mac.openTasks().count, 3); try same()
    }
    func testTheLaterWordWins() throws {
        try phone.logHour(t, 10, "Old, from the phone", origin: "told", now: Date().addingTimeInterval(-600)); try mac.logHour(t, 10, "Newer, from the Mac", origin: "told")
        try sync(); XCTAssertEqual(try phone.hours(t).map(\.text), ["Newer, from the Mac"]); try same()
    }
    func testAChangeTheMacCannotMakeDoesNotBlockTheRest() throws {
        let w = try mac.add(Workout(start: Date(), kind: "Run", minutes: 20)); try sync(); try mac.deleteWorkout(w)
        _ = try mac.apply([Op(id: "a", change: "addSet", args: [.int(Int64(w)), .text("Squat"), .int(5), .real(1)]), Op(id: "b", change: "DROP TABLE tasks", args: []), Op(id: "c", change: "remember", args: [.real(1), .text("Still here")])])
        XCTAssertEqual(try mac.facts(), ["Still here"]); XCTAssertTrue(try mac.openTasks().isEmpty)
    }
    func testPrivatePlacesStayOnTheMac() throws {
        _ = try mac.addBusiness(name: "Shop", source: "csv", ref: "/private/export.csv", metric: "Net")
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(mac.snapshot(Extras())), as: UTF8.self).contains("export.csv")); XCTAssertEqual(try mac.businesses()[0].ref, "/private/export.csv")
    }
    func testPairingCode() {
        let k = Pairing.newKey(); XCTAssertEqual(k.count, 32); XCTAssertEqual(Pairing.key("  " + Pairing.link(k) + "\n"), k); XCTAssertNil(Pairing.key("guy://pair?k=short")); XCTAssertNil(Pairing.key("https://example.com"))
    }
}
