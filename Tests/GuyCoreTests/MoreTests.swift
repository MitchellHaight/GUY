import XCTest
@testable import GuyCore

final class MoreTests: XCTestCase {
    let today = Day(y: 2026, m: 12, d: 24)   // a Thursday
    func store() throws -> Store { try Store(path: ":memory:") }
    func later(_ s: Store) { s.kept = .distantPast }   // as if some time had passed since the last change

    func testUndoPutsEachKindOfChangeBack() throws {
        let s = try store(); let id = try s.addTask("Call the bank", due: today)!
        later(s); try s.setDone(id, true); XCTAssertEqual(try s.undoLast(), "the tick"); XCTAssertNil(try s.task(id)!.done)
        later(s); try s.move(id, to: today.adding(1), today: today); XCTAssertEqual(try s.task(id, today: today)!.pushes, 1)
        XCTAssertNotNil(try s.undoLast()); XCTAssertEqual(try s.task(id, today: today)!.due, today); XCTAssertEqual(try s.task(id, today: today)!.pushes, 0)
        later(s); try s.logHour(today, 9, "Email", origin: "told"); later(s); try s.logHour(today, 9, "Invoices", origin: "told")
        _ = try s.undoLast(); XCTAssertEqual(try s.hours(today).map(\.text), ["Email"]); _ = try s.undoLast(); XCTAssertTrue(try s.hours(today).isEmpty)
        later(s); let w = try s.add(Workout(start: today.at(7), kind: "Gym", minutes: 40, sets: [.init(exercise: "Squat", reps: 5, kg: 80), .init(exercise: "Squat", reps: 5, kg: 85)]))
        later(s); try s.deleteWorkout(w); _ = try s.undoLast(); XCTAssertEqual(try s.workouts(from: today.start(), to: today.adding(1).start()).first?.sets.count, 2)
        _ = try s.undoLast(); XCTAssertTrue(try s.workouts(from: today.start(), to: today.adding(1).start()).isEmpty)
        _ = try s.undoLast(); XCTAssertTrue(try s.openTasks().isEmpty); XCTAssertNil(try s.undoLast())
    }
    func testChangesMadeTogetherAreTakenBackTogether() throws {
        let s = try store(); try s.addTask("A"); try s.addTask("B"); XCTAssertNotNil(try s.undoLast()); XCTAssertTrue(try s.openTasks().isEmpty)
    }
    func testUndoingANewTaskThatHasSteps() throws {
        let s = try store(); let id = try s.addTask("Move house")!; later(s); try s.setSteps(id, ["Boxes", " ", "Van"]); XCTAssertEqual(try s.steps(id).map(\.title), ["Boxes", "Van"])
        try s.stepDone(try s.steps(id)[0].id, true); XCTAssertTrue(try s.steps(id)[0].done)
        _ = try s.undoLast(); XCTAssertTrue(try s.steps(id).isEmpty); _ = try s.undoLast(); XCTAssertTrue(try s.openTasks().isEmpty)
    }
    func testBillsRepeatAndKeepTheirDay() throws {
        let s = try store(); let b = try s.addBill("Rent", cents: 90000, currency: "CAD", due: Day(y: 2027, m: 1, d: 31), every: "month")!
        XCTAssertTrue(try s.dueBills(today: Day(y: 2027, m: 1, d: 27)).isEmpty); XCTAssertEqual(try s.dueBills(today: Day(y: 2027, m: 1, d: 28)).count, 1)
        try s.paid(b, today: Day(y: 2027, m: 1, d: 30)); XCTAssertEqual(try s.bills()[0].due, Day(y: 2027, m: 2, d: 28))
        try s.paid(b, today: Day(y: 2027, m: 2, d: 28)); XCTAssertEqual(try s.bills()[0].due, Day(y: 2027, m: 3, d: 31))
        try s.paid(b, today: Day(y: 2027, m: 6, d: 5)); XCTAssertEqual(try s.bills()[0].due, Day(y: 2027, m: 6, d: 30), "catches up past months it missed")
        let o = try s.addBill("Passport", cents: nil, due: today)!; try s.paid(o, today: today); XCTAssertEqual(try s.bills().count, 1)
    }
    func testAHabitSlipsWhenTheWeekCantFitIt() throws {
        let s = try store(); var c = Calendar.current; c.firstWeekday = 2
        let g = try s.addGoal("Stretch", per: "week", target: 5, now: today.adding(-20).at(9))!, x = try s.goals()[0]
        XCTAssertTrue(try s.pace(x, now: today.at(12), cal: c).slipping, "none by Thursday")
        for i in 1...3 { try s.mark(g, today.adding(-i), 1) }
        let p = try s.pace(x, now: today.at(12), cal: c); XCTAssertEqual(p.have, 3); XCTAssertFalse(p.slipping); XCTAssertEqual(p.words, "3 of 5, 4 days left")
        try s.mark(g, today, 1); try s.mark(g, today, 1); XCTAssertEqual(try s.pace(x, now: today.at(12), cal: c).words, "Done for this week")
    }
    func testAGoalCanCountRealRuns() throws {
        let s = try store(); try s.addGoal("Run", per: "week", target: 20, unit: "km", auto: "run", now: today.adding(-20).at(9))
        try s.add(Workout(start: today.at(6), kind: "Run", minutes: 30, meters: 5000)); try s.add(Workout(start: today.at(7), kind: "Gym", minutes: 30))
        XCTAssertEqual(try s.pace(try s.goals()[0], now: today.at(12)).have, 5)
    }
    func testANewHabitIsntLateOnDayOne() throws {
        let s = try store(); try s.addGoal("Read", per: "week", target: 7, now: today.at(9)); XCTAssertFalse(try s.pace(try s.goals()[0], now: today.at(12)).slipping)
    }
    func testThePlanGoesRoundMeetings() throws {
        let s = try store(); try s.addTask("Old", due: today.adding(-4)); try s.addTask("New", due: today); try s.addTask("Someday"); try s.rollOver(today: today)
        let m = [Meeting(id: "1", title: "Standup", start: today.at(9, 30), end: today.at(10)), Meeting(id: "2", title: "Lunch", start: today.at(10, 40), end: today.at(16))]
        let p = Planner.day(try s.openTasks(today: today), m, now: today.at(8, 58))
        XCTAssertEqual(p.map(\.title), ["Old", "New", "Someday"]); XCTAssertEqual(p[0].start, today.at(10, 5), "half an hour doesn't fit before 9:25"); XCTAssertEqual(p[1].start, today.at(16, 5))
        for b in p { for x in m { XCTAssertEqual(x.overlap(b.start, b.end), 0) } }
        XCTAssertTrue(Planner.day(try s.openTasks(today: today), [], now: today.at(20, 50)).isEmpty)
    }
    func testACancelledMeetingFreesItsTime() {
        let a = Meeting(id: "1", title: "Review", start: today.at(14), end: today.at(15)), b = Meeting(id: "2", title: "Call", start: today.at(14, 30), end: today.at(15))
        XCTAssertEqual(Planner.freed([a], [], at: today.at(13))?.1, 60); XCTAssertEqual(Planner.freed([a, b], [b], at: today.at(13))?.1, 30)
        XCTAssertNil(Planner.freed([a], [a], at: today.at(13))); XCTAssertNil(Planner.freed([a], [], at: today.at(14, 45))); XCTAssertNil(Planner.freed([a], [], at: today.at(16)))
    }
    func testHeStopsComingOutForWhatYouDontWant() throws {
        let s = try store(); XCTAssertTrue(s.welcome("evening")); s.rate(s.popped("evening"), useful: false); XCTAssertTrue(s.welcome("evening"), "one bad one isn't a pattern")
        s.rate(s.popped("evening"), useful: false); XCTAssertFalse(s.welcome("evening")); XCTAssertTrue(s.welcome("meeting")); s.forgive("evening"); XCTAssertTrue(s.welcome("evening"))
    }
    func testMemoryCanBeFixedAndLookedUpByPerson() throws {
        let s = try store(); try s.remember("Hates morning calls", about: "Sam Lee"); try s.remember("Parks on level 2")
        XCTAssertEqual(try s.about(["sam.lee@example.com"]).map(\.text), ["Hates morning calls"]); var f = try s.memory().first { $0.about == nil }!
        f.text = "Parks on level 3"; try s.fix(f); XCTAssertEqual(try s.facts(), ["Sam Lee: Hates morning calls", "Parks on level 3"]); _ = try s.undoLast()
    }
    func testThePhoneGetsTheNewThings() throws {
        let mac = try store(), phone = try store(); phone.journal = true
        try mac.addGoal("Read", per: "day", target: 1); let t = try mac.addTask("Move")!; try mac.setSteps(t, ["Boxes"]); try phone.adopt(try mac.snapshot(Extras()), acked: [])
        XCTAssertEqual(try phone.goals(), try mac.goals()); XCTAssertEqual(try phone.steps(t).count, 1)
        try phone.mark(try phone.goals()[0].id, today, 1); try phone.night(today, minutes: 400, pulse: 55); try phone.setSteps(t, ["Boxes", "Van"]); _ = try mac.apply(try phone.outbox())
        XCTAssertEqual(try mac.steps(t).map(\.title), ["Boxes", "Van"]); XCTAssertEqual(try mac.nights(3, today: today).first?.minutes, 400)
    }
}
