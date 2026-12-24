import Foundation
import Testing
@testable import FunctionAlps

@Suite("Walks and activities, found without logging")
struct WalkFinderTests {
    private let meals: [WalkFinder.MealTime] = [.init(meal: "breakfast", minute: 450), .init(meal: "lunch", minute: 750), .init(meal: "dinner", minute: 1170)]

    private func steps(_ from: Int, _ count: Int, _ each: Int = 500) -> [WalkFinder.Bucket] {
        (0..<count).map { WalkFinder.Bucket(minute: from + $0 * 5, steps: each) }
    }

    @Test("Twenty minutes after lunch is a walk after lunch, with its steps")
    func afterLunch() {
        let walks = WalkFinder.walks(steps(785, 4) + steps(900, 3, 60), meals: meals)
        #expect(walks == [FoundWalk(start: 785, minutes: 20, steps: 2000, kind: .walk, after: .lunch)])
        #expect(WalkFinder.answers(walks[0]).count == 2)
    }

    @Test("Away from a meal it takes ten minutes; right after one, five are enough")
    func short() {
        #expect(WalkFinder.walks(steps(960, 1), meals: meals).isEmpty)
        #expect(WalkFinder.walks(steps(1190, 1), meals: meals).first?.after == .dinner)
    }

    @Test("A hike with rests is one long walk; a run is not a walk")
    func long() {
        let out = WalkFinder.walks(steps(840, 12) + steps(915, 12), meals: meals)
        #expect(out.count == 1 && out[0].minutes == 135 && out[0].isLong)
        #expect(WalkFinder.walks(steps(960, 5, 820), meals: meals).first?.kind == .run)
    }

    @Test("What a watch or a ring recorded wins over the steps and borrows them; the same outing stands once")
    func recorded() {
        let hike = FoundWalk(start: 600, minutes: 120, steps: 0, kind: .hike), ring = FoundWalk(start: 605, minutes: 110, steps: 0, kind: .walk)
        let ride = FoundWalk(start: 1000, minutes: 40, steps: 0, kind: .ride)
        let out = WalkFinder.day(steps(600, 24), recorded: [hike, ring, ride], meals: meals)
        #expect(out.map(\.kind) == [.hike, .ride])
        #expect(out[0].steps == 12_000 && out[1].steps == 0)
    }

    @Test("Without steps, a ring's activity is enough")
    func ringOnly() {
        let row = WearableActivityRow(startTs: "2026-12-23T09:00:00+00:00", endTs: "2026-12-23T10:30:00+00:00", valueText: "hiking")
        let found = row.found(on: ISO8601.parse("2026-12-23T00:00:00Z")!)
        #expect(found == FoundWalk(start: 540, minutes: 90, steps: 0, kind: .hike))
        #expect(WearableActivityRow(startTs: "2026-12-23T09:00:00Z", endTs: nil, valueText: "walking").found(on: Date()) == nil)
        #expect(WalkFinder.kind("withings_category_12") == .other && WalkFinder.kind("Trail Running") == .run)
    }

    @Test("On the day it is orange, stays lit once passed, and a planned session is not drawn twice")
    func onTheDay() {
        let day = DialDay(.standard(weekday: 3))
        let walk = FoundWalk(start: 785, minutes: 20, steps: 2000, after: .lunch)
        let more = LiveDay.day(day, facts: DayFacts(), walks: [walk], now: 0)
        #expect(more.moments.count == day.moments.count + 1)
        #expect(more.moments.contains { $0.counted && $0.kind == .training })
        #expect(LiveDay.day(day, facts: DayFacts(), walks: [walk, FoundWalk(start: 790, minutes: 10, steps: 900)], now: 0) == more)
    }

    @Test("A walk that happened is never the widget's next thing")
    func widget() {
        let day = YourDaySnapshot(date: "2026-12-23", wake: 420, bed: 1365, stops: [.init(kind: .move, name: "Walk after lunch", minute: 785, length: 20, done: true)], actions: [])
        #expect(YourDayNow(day, at: 790).headRow == nil)
        #expect(day.on("2026-12-24").stops.isEmpty)
    }
}
