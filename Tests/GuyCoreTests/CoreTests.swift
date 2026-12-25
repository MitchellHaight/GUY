import XCTest
@testable import GuyCore

final class CoreTests: XCTestCase {
    let today = Day(y: 2026, m: 12, d: 24)   // a Thursday
    func store() throws -> Store { try Store(path: ":memory:") }

    // MARK: tasks
    func testThreeDaysPushedIsCalledOutOnceADay() throws {
        let s = try store(); let id = try s.addTask("Call the bank", due: today.adding(-3))!
        try s.rollOver(today: today)
        XCTAssertEqual(try s.task(id, today: today)!.streak, 3); XCTAssertEqual(try s.task(id, today: today)!.due, today)
        XCTAssertEqual(try s.callOut(today: today)?.id, id)
        try s.markCalledOut(id, today: today)
        XCTAssertNil(try s.callOut(today: today))
        XCTAssertEqual(try s.callOut(today: today.adding(1))?.id, id)
    }
    func testTwoDaysIsNotCalledOut() throws {
        let s = try store(); try s.addTask("Call the bank", due: today.adding(-2)); try s.rollOver(today: today)
        XCTAssertNil(try s.callOut(today: today)); XCTAssertEqual(try s.avoiding(today: today)?.streak, 2)
    }
    func testAReasonBuysThreeMorePushes() throws {
        let s = try store(); let id = try s.addTask("Call the bank", due: today.adding(-3))!; try s.rollOver(today: today)
        try s.explain(id, "Waiting on a form", today: today)
        XCTAssertNil(try s.callOut(today: today))
        try s.rollOver(today: today.adding(2)); XCTAssertNil(try s.callOut(today: today.adding(2)))
        try s.rollOver(today: today.adding(3)); XCTAssertEqual(try s.callOut(today: today.adding(3))?.id, id)
    }
    func testStreakBreaksWhenADayPassesWithoutAPush() {
        XCTAssertEqual(Store.streak([-1, -2, -4].map { today.adding($0) }, today: today), 2)
        XCTAssertEqual(Store.streak([-2, -3, -4].map { today.adding($0) }, today: today), 0)
        XCTAssertEqual(Store.streak([], today: today), 0)
    }
    func testMovingLaterIsAPushAndMovingCloserIsNot() throws {
        let s = try store(); let a = try s.addTask("A", due: today)!, b = try s.addTask("B", due: today.adding(3))!
        try s.move(a, to: today.adding(1), today: today); try s.move(b, to: today, today: today)
        XCTAssertEqual(try s.task(a, today: today)!.streak, 1); XCTAssertEqual(try s.task(b, today: today)!.pushes, 0)
        try s.move(a, to: today, today: today); try s.move(a, to: today.adding(1), today: today)
        XCTAssertEqual(try s.task(a, today: today)!.pushes, 1, "the same day only counts once")
    }
    func testImportSkipsWhatIsAlreadyHere() throws {
        let s = try store()
        XCTAssertNotNil(try s.addTask("Milk", source: "notes", sourceID: "n1/0")); XCTAssertNil(try s.addTask("Milk", source: "notes", sourceID: "n1/0"))
        XCTAssertNil(try s.addTask("   ")); XCTAssertEqual(try s.openTasks(today: today).count, 1)
    }
    func testReminderFiresOnce() throws {
        let s = try store(); let t = today.at(17); try s.addTask("Bins", due: today, remind: t)
        XCTAssertTrue(try s.dueReminders(now: t.addingTimeInterval(-1)).isEmpty)
        XCTAssertEqual(try s.dueReminders(now: t).count, 1); XCTAssertTrue(try s.dueReminders(now: t).isEmpty)
    }

    // MARK: hours
    func testHourLogCanBeCorrectedAndCleared() throws {
        let s = try store(); try s.logHour(today, 14, "Email", origin: "confirmed"); try s.logHour(today, 14, "Invoices", origin: "told")
        XCTAssertEqual(try s.hours(today).map(\.text), ["Invoices"]); try s.logHour(today, 14, " ", origin: "told"); XCTAssertTrue(try s.hours(today).isEmpty)
    }
    func testGuessComesFromRealUseOrAMeeting() throws {
        let s = try store(); XCTAssertNil(try s.guess(today, 14))
        try s.addUse("Xcode", from: today.at(13, 30), to: today.at(14, 40)); try s.addUse("Safari", from: today.at(14, 40), to: today.at(14, 45))
        XCTAssertEqual(try s.guess(today, 14), "Xcode"); XCTAssertEqual(try s.guess(today, 13), "Xcode")
        let u = try s.db.rows("SELECT SUM(seconds) t FROM app_use"); XCTAssertEqual(u[0].d("t"), 75 * 60, accuracy: 0.01)
        XCTAssertEqual(try s.guess(today, 14, meetings: [Meeting(id: "1", title: "Dentist", start: today.at(14, 30), end: today.at(15))]), "Dentist")
        try s.addUse("Mail", from: today.at(9), to: today.at(9, 5)); XCTAssertNil(try s.guess(today, 9))
    }

    // MARK: income
    func testAmounts() {
        for (t, c) in [("$1,234.50", 123450), ("1.234,50", 123450), ("(20.00)", -2000), ("-5", -500), ("1,200", 120000), ("0.1", 10), ("€99", 9900), (".5", 50)] { XCTAssertEqual(Income.cents(t), c, t) }
        for t in ["", "abc", "12 apples", "1.2.3"] { XCTAssertNil(Income.cents(t), t) }
    }
    func testCSVSumsOneMonthAndCountsWhatItCantRead() {
        let f = "Date,Description,Net\n2026-12-01,\"Shoot, half day\",\"1,200.00\"\n12/15/2026,Edit,300.10\n2026-11-30,Old,999\n2026-12-20,Bad,n/a\n"
        let r = Income.sumCSV(f, column: "Net", month: "2026-12")
        XCTAssertEqual(r.cents, 150010); XCTAssertEqual(r.working, "2 rows from the net column, and 1 I couldn't read")
        XCTAssertNil(Income.sumCSV("a,b\n1,2", column: "Net", month: "2026-12").cents)
    }
    func testJSONPath() {
        let d = Data(#"{"data":{"total":"1234.5","list":[{"net":70.07}]}}"#.utf8)
        XCTAssertEqual(Income.json(d, path: "data.total"), 123450); XCTAssertEqual(Income.json(d, path: "data.list.0.net"), 7007); XCTAssertNil(Income.json(d, path: "data.nope"))
    }
    func testCurrenciesAreNeverAddedTogetherAndDriftIsFlagged() {
        let a = Business(id: 1, name: "A", source: "typed", ref: "", metric: "Income", currency: "USD"), b = Business(id: 2, name: "B", source: "typed", ref: "", metric: "Income", currency: "GBP")
        let r = IncomeReport(month: "2026-12", lines: [.init(business: a, cents: 100, working: ""), .init(business: a, cents: 250, working: ""), .init(business: b, cents: 500, working: "")])
        XCTAssertEqual(r.totals.map(\.cents), [500, 350]); XCTAssertEqual(r.totals.map(\.currency), ["GBP", "USD"])
        XCTAssertNil(Income.drift(.init(month: "2026-12", currency: "USD", cents: 350, work: "", at: Date()), r))
        XCTAssertEqual(Income.drift(.init(month: "2026-12", currency: "USD", cents: 300, work: "", at: Date()), r), 350)
    }

    // MARK: calendar
    func testGoogleEvents() throws {
        let j = #"{"items":[{"id":"1","status":"confirmed","summary":"Standup","start":{"dateTime":"2026-12-24T15:00:00-05:00"},"end":{"dateTime":"2026-12-24T15:30:00-05:00"}},{"id":"2","status":"cancelled"},{"id":"3","status":"confirmed","summary":"No","start":{"dateTime":"2026-12-24T16:00:00Z"},"end":{"dateTime":"2026-12-24T17:00:00Z"},"attendees":[{"self":true,"responseStatus":"declined"}]},{"id":"4","status":"confirmed","start":{"date":"2026-12-25"},"end":{"date":"2026-12-26"}}],"nextPageToken":"p2"}"#
        let r = try Meeting.google(Data(j.utf8))
        XCTAssertEqual(r.items.map(\.title), ["Standup", "Untitled event"]); XCTAssertEqual(r.next, "p2"); XCTAssertTrue(r.items[1].allDay)
        XCTAssertEqual(r.items[0].start, ISO8601DateFormatter().date(from: "2026-12-24T20:00:00Z"))
    }
    func testNextMeeting() {
        let a = Meeting(id: "a", title: "Dentist", start: today.at(15), end: today.at(16)), b = Meeting(id: "b", title: "Gym", start: today.at(18), end: today.at(19)), h = Meeting(id: "h", title: "Holiday", start: today.start(), end: today.adding(1).start(), allDay: true)
        XCTAssertEqual(Persona.next([b, h, a], connected: true, now: today.at(14, 55)), "Dentist at 3pm, in 5 minutes.")
        XCTAssertEqual(Persona.next([b, a], connected: true, now: today.at(15, 10)), "You're meant to be in Dentist until 4pm. After that, Gym at 6pm.")
        XCTAssertTrue(Persona.next([], connected: false, now: today.at(9)).contains("can't see your calendar"))
    }

    // MARK: hearing
    func testWakePhrase() {
        XCTAssertEqual(Wake.match("Hey guy, what's next?"), "what's next?"); XCTAssertEqual(Wake.match("so anyway hey, guy"), ""); XCTAssertEqual(Wake.match("Hey Guy."), "")
        XCTAssertNil(Wake.match("Hey guys, welcome back")); XCTAssertNil(Wake.match("that guy over there")); XCTAssertNil(Wake.match("they guy")); XCTAssertNil(Wake.match("Hey guy's"))
        XCTAssertNil(Wake.match("Hey guy", settled: false)); XCTAssertEqual(Wake.match("Hey guy what", settled: false), "what")
        XCTAssertEqual(Wake.match("wake up jarvis show my tasks", phrase: "Wake up Jarvis"), "show my tasks")
    }
    func testQuickAnswers() {
        let now = today.at(14, 0), open = [TaskItem(id: 7, title: "Call the bank", created: now, source: "guy", streak: 0, pushes: 0), TaskItem(id: 8, title: "Email Dana the invoice", created: now, source: "guy", streak: 0, pushes: 0)]
        func p(_ s: String) -> Intent? { Quick.parse(s, open: open, now: now) }
        XCTAssertEqual(p("What's next?"), .next); XCTAssertEqual(p("what’s my next meeting"), .next); XCTAssertEqual(p("What's my day look like tomorrow?"), .agenda(today.adding(1)))
        XCTAssertEqual(p("what do I have Friday"), .agenda(today.adding(1))); XCTAssertEqual(p("show my to-do list"), .tasks)
        XCTAssertEqual(p("How much did I make?"), .income("2026-12")); XCTAssertEqual(p("how much did i make last month"), .income("2026-11")); XCTAssertEqual(p("how much money did I make in January"), .income("2026-01"))
        XCTAssertEqual(p("add buy milk to my list tomorrow"), .addTask("Buy milk", today.adding(1), nil)); XCTAssertEqual(p("Add a task to call Sam"), .addTask("Call Sam", nil, nil))
        XCTAssertEqual(p("remind me to call mum at 5pm"), .addTask("Call mum", today, today.at(17))); XCTAssertEqual(p("remind me to stretch in 20 minutes"), .addTask("Stretch", today, now.addingTimeInterval(1200)))
        XCTAssertEqual(p("remind me tomorrow at 9am to send the deck"), .addTask("Send the deck", today.adding(1), today.adding(1).at(9))); XCTAssertEqual(p("remind me to take the bins out at 3"), .addTask("Take the bins out", today, today.at(15)))
        XCTAssertEqual(p("I'm done with the bank"), .finished(7)); XCTAssertNil(p("I finished dinner"))
        XCTAssertEqual(p("From 1 to 2 I was editing the video"), .logHour(13, "Editing the video")); XCTAssertEqual(p("11 to 12 I did email"), .logHour(11, "Email")); XCTAssertEqual(p("2 to 3pm gym"), .logHour(14, "Gym"))
        XCTAssertEqual(p("I ran 5k in 26:30"), .run(meters: 5000, minutes: 26.5)); XCTAssertEqual(p("yeah"), .yes); XCTAssertEqual(p("never mind"), .dismiss)
        for s in ["what should I do about the bank", "add a business", "why am I so tired", "how much did I spend", "I ran out of milk", "what's my day job"] { XCTAssertNil(p(s), s) }
    }

    // MARK: replies
    func testReplyStreamSpeaksSentencesAndHidesActions() {
        var r = ReplyStream(), said: [String] = []
        for c in "Fine. It's at 3 p.m. today, so move. <<{\"do\":\"add_task\",\"title\":\"Go > now\"}>> Go on" { said += r.feed(String(c)) }
        said += r.finish()
        XCTAssertEqual(said, ["Fine.", "It's at 3 p.m. today, so move.", "Go on"]); XCTAssertEqual(r.actions.count, 1); XCTAssertEqual(r.actions[0]["title"] as? String, "Go > now")
        XCTAssertFalse(r.shown.contains("<<")); var h = ReplyStream(); _ = h.feed("Hi. <<{\"do\":"); XCTAssertEqual(h.finish(), []); XCTAssertTrue(h.actions.isEmpty)
    }
    func testMorningPushesOnWhatIsAvoided() throws {
        let s = try store(); try s.addTask("Call the bank", due: today.adding(-4)); try s.rollOver(today: today)
        let l = Persona.morning(now: today.at(7), meetings: [Meeting(id: "1", title: "Standup", start: today.at(9), end: today.at(10))], connected: true, open: try s.openTasks(today: today), avoiding: try s.avoiding(today: today), callOut: try s.callOut(today: today), lastWorkout: nil)
        XCTAssertTrue(l[0].hasPrefix("Morning")); XCTAssertTrue(l.contains { $0.contains("Standup at 9am") }); XCTAssertTrue(l.last!.contains("Call the bank") && l.last!.contains("4"))
    }
    func testWordsForTimeAndNumbers() {
        XCTAssertEqual(Say.span(14), "2 to 3pm"); XCTAssertEqual(Say.span(11), "11am to 12pm"); XCTAssertEqual(Say.span(23), "11pm to 12am")
        XCTAssertEqual(Say.pace(minutes: 25, meters: 5000, metric: true), "5:00 a km"); XCTAssertEqual(Say.distance(5000, metric: true), "5 km"); XCTAssertEqual(Say.distance(10000, metric: false), "6.21 mi")
        XCTAssertNil(Day("2026-02-31")); XCTAssertEqual(Say.money(120000), "$1,200"); XCTAssertEqual(Say.money(120050), "$1,200.50")
    }
    func testWorkoutVolume() throws {
        let s = try store(); let id = try s.add(Workout(start: today.at(6), kind: "Lift", minutes: 45, effort: 8, feel: "Strong", sets: [.init(exercise: "Squat", reps: 5, kg: 100), .init(exercise: "Squat", reps: 5, kg: 105)]))
        let w = try s.workouts(from: today.start(), to: today.adding(1).start()); XCTAssertEqual(w.first?.id, id); XCTAssertEqual(w.first?.volumeKg, 1025); XCTAssertEqual(w.first?.effort, 8)
        try s.deleteWorkout(id); XCTAssertEqual(try s.db.rows("SELECT * FROM sets").count, 0)
    }
    func testAddWithADayNeedsNoOtherWord() {
        let now = Day("2026-12-24")!.at(12)
        XCTAssertEqual(Quick.parse("Add call the bank tomorrow", open: [], now: now), .addTask("Call the bank", Day("2026-12-25"), nil))
        XCTAssertNil(Quick.parse("Add a 30 minute run today", open: [], now: now))
        XCTAssertNil(Quick.parse("Add a meeting with Sam tomorrow", open: [], now: now))
    }
    func testActionsAreHandedOverOnce() {
        var r = ReplyStream(); _ = r.feed(#"<<{"do":"finish_task","id":3}>>Done."#)
        XCTAssertEqual(r.takeActions().count, 1); XCTAssertEqual(r.takeActions().count, 0); XCTAssertEqual(r.finish(), ["Done."])
    }
    func testStrayTagsAreNeverSpoken() {
        var r = ReplyStream(), out: [String] = []
        for c in ["<reason", "ing>10</reas", "oning>Logged it. 5 < 6 ", "and that's fine."] { out += r.feed(c) }
        XCTAssertEqual(out + r.finish(), ["Logged it.", "5 < 6 and that's fine."])
        var q = ReplyStream(); XCTAssertEqual(q.feed("<effort>10</effort>") + q.finish(), [])
    }
    func testNothingLoggedIsNotAFigureToAgree() {
        let b = Business(id: 1, name: "Shop", source: "typed", ref: "", metric: "Income", currency: "CAD")
        let r = IncomeReport(month: "2026-12", lines: [IncomeLine(business: b, cents: 0, working: "nothing logged")])
        XCTAssertTrue(r.empty); XCTAssertFalse(Persona.income(r, confirmed: []).contains("match"))
    }
    func testSlashedDatesFollowTheFile() {
        let uk = Income.sumCSV("Date,Net\n03/12/2026,10\n25/12/2026,5", column: "Net", month: "2026-12"); XCTAssertEqual(uk.cents, 1500); XCTAssertFalse(uk.working.contains("March"))
        let us = Income.sumCSV("Date,Net\n12/03/2026,10\n12/25/2026,5", column: "Net", month: "2026-12"); XCTAssertEqual(us.cents, 1500)
        let either = Income.sumCSV("Date,Net\n12/03/2026,10", column: "Net", month: "2026-12"); XCTAssertEqual(either.cents, 1000); XCTAssertTrue(either.working.contains("March 12"))
        XCTAssertEqual(Income.cents("CA$1,200.50"), 120050); XCTAssertEqual(Income.cents("99 CAD"), 9900); XCTAssertEqual(Income.cents("US$5"), 500)
    }
}
