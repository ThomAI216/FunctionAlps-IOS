import Foundation
import Testing
@testable import FunctionAlps

@Suite("Your day, the widget")
struct YourDayNowTests {
    private let day = YourDaySnapshot(date: "2026-12-23", wake: 420, bed: 1365, stops: [
        .init(kind: .meal, name: "Breakfast", minute: 450, length: 30),
        .init(kind: .meal, name: "Lunch", minute: 750, length: 30),
        .init(kind: .move, name: "Strength", minute: 1060, length: 45),
        .init(kind: .meal, name: "Dinner", minute: 1170, length: 30),
    ], actions: [
        .init(id: "light", name: "Daylight", minute: 435, timed: true, done: false),
        .init(id: "water", name: "Water", minute: 500, timed: true, done: true),
        .init(id: "calm", name: "Breaths", minute: 1290, timed: true, done: false),
        .init(id: "walk", name: "Walk", minute: 800, timed: false, done: false),
    ])

    private func name(_ now: YourDayNow) -> String? {
        if case .row(let row, _, _) = now.head { return row.name }
        return nil
    }

    @Test("In the morning, breakfast is the thing of the moment")
    func morning() {
        let now = YourDayNow(day, at: 440)
        #expect(name(now) == "Breakfast")
        #expect(now.head.art == .food)
        #expect(now.part == .morning)
        #expect(now.rows.first?.name == "Daylight")
        #expect(!now.rows.contains { $0.name == "Water" })
    }

    @Test("What was missed goes out, what is left stays in order")
    func missed() {
        let now = YourDayNow(day, at: 940)
        #expect(name(now) == "Walk")
        #expect(now.rows.map(\.name) == ["Strength", "Dinner", "Breaths"])
        #expect(now.left == 425)
        #expect(YourDayNow(day, at: 960).rows.map(\.name) == ["Dinner", "Breaths"])
    }

    @Test("Training is announced before it begins, with its own drawing")
    func training() {
        let now = YourDayNow(day, at: 1000)
        #expect(now.head == .row(.init(id: "move-1060", name: "Strength", minute: 1060, isMeal: false, art: .move), isNow: false, wait: 60))
    }

    @Test("A walk has its own drawing")
    func walk() {
        let one = YourDaySnapshot(date: "2026-12-23", wake: 420, bed: 1365, stops: [.init(kind: .move, name: "Walk", minute: 790, length: 20, art: .walk)], actions: [])
        #expect(YourDayNow(one, at: 795).head.art == .walk)
    }

    @Test("The plan has the place while nothing is due, bed when it is near")
    func planAndBed() {
        var free = day
        free.plan = .init(title: "Steady energy", week: 5)
        #expect(YourDayNow(free, at: 620).head == .plan(.init(title: "Steady energy", week: 5)))
        #expect(YourDayNow(free, at: 1280).head.art == nil)          // the breaths, due now, come first
        #expect(YourDayNow(free, at: 1355).head == .bed(wait: 10))
    }

    @Test("A thing without its own time never shows one")
    func loose() {
        #expect(YourDayNow(day, at: 1000).rows.first { $0.id == "walk" } == nil)
        if case .row(let row, _, _) = YourDayNow(day, at: 940).head { #expect(row.minute == nil) } else { Issue.record("no row") }
    }

    @Test("At night the ring counts to waking up")
    func night() {
        let now = YourDayNow(day, at: 1400)
        #expect(now.part == .night)
        #expect(now.head == .night)
        #expect(now.left == 460)
        #expect(YourDayNow(day, at: 60).left == 360)
    }

    @Test("A bed time after midnight is still the same day")
    func late() {
        let owl = YourDaySnapshot(date: "2026-12-23", wake: 540, bed: 60, stops: [.init(kind: .meal, name: "Dinner", minute: 1260, length: 30)], actions: [])
        let now = YourDayNow(owl, at: 10)
        #expect(now.part == .evening)
        #expect(now.left == 50)
        #expect(now.head == .bed(wait: 50))
    }

    @Test("Yesterday's ticks and actions do not come along")
    func nextDay() {
        #expect(day.on("2026-12-24").actions.isEmpty)
        #expect(day.on("2026-12-24").stops == day.stops)
        #expect(day.on("2026-12-23") == day)
    }

    @Test("An action ticked on the widget leaves its place to the next; another day's tick changes nothing")
    func ticked() {
        let two = YourDaySnapshot(date: "2026-12-23", wake: 420, bed: 1365, stops: [], actions: [
            .init(id: "habit.a", name: "Daylight", minute: 440, timed: true, done: false),
            .init(id: "habit.b", name: "Water", minute: 500, timed: true, done: false),
        ])
        #expect(YourDayNow(two, at: 440).headRow?.id == "habit.a")
        let after = two.ticked([.init(row: "habit.a", done: true, day: "2026-12-23")])
        #expect(YourDayNow(after, at: 440).headRow?.id == "habit.b")
        #expect(two.ticked([.init(row: "habit.a", done: true, day: "2026-12-22")]) == two)
    }

    @Test("A meal nobody logged is out after its own time, one that was logged is never next")
    func mealsAreTrue() {
        let lunch = YourDaySnapshot.Stop(kind: .meal, name: "Lunch", minute: 750, length: 30, open: 45), eaten = YourDaySnapshot.Stop(kind: .meal, name: "Lunch", minute: 750, length: 30, done: true)
        func day(_ stop: YourDaySnapshot.Stop) -> YourDaySnapshot { YourDaySnapshot(date: "2026-12-24", wake: 570, bed: 1410, stops: [stop], actions: []) }
        #expect(YourDayNow(day(lunch), at: 795).headRow?.name == "Lunch")
        #expect(YourDayNow(day(lunch), at: 796).head == .rest)
        #expect(YourDayNow(day(eaten), at: 760).head == .rest)
        #expect(YourDayNow.light(minute: 750, length: 30, now: 800, wake: 570, open: 45) == .past)
    }

    @Test("Tomorrow begins with the usual day: last night and what was eaten stay behind")
    func usualTomorrow() throws {
        var today = YourDaySnapshot(date: "2026-12-24", wake: 570, bed: 1410, stops: [.init(kind: .meal, name: "Snack", minute: 640, length: 15, done: true)], actions: [])
        today.night = NightRing(start: 300, end: 570, bed: 1410)
        today.usual = .init(wake: 420, bed: 1410, stops: day.stops)
        let next = today.on("2026-12-25")
        #expect(next.wake == 420 && next.night == nil && next.stops == day.stops)
        #expect(try JSONDecoder().decode(YourDaySnapshot.self, from: JSONEncoder().encode(today)) == today)
        // One written by the build before.
        let old = Data(#"{"date":"2026-12-24","wake":420,"bed":1410,"stops":[{"kind":"meal","name":"Lunch","minute":750,"length":30}],"actions":[]}"#.utf8)
        #expect(try JSONDecoder().decode(YourDaySnapshot.self, from: old).night == nil)
    }

    @Test("The picture changes every five minutes")
    func steps() {
        #expect(YourDayNow.minutes(from: 440, count: 3) == [440, 445, 450])
    }
}
