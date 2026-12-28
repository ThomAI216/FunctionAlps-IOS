import Foundation
import Testing
import UIKit
@testable import FunctionAlps

/// The "Your day" widgets: what lies behind them, and which lines they show.
@Suite("The day's widgets")
struct DayWidgetTests {
    private let day = YourDaySnapshot(date: "2026-12-28", wake: 405, bed: 1380, stops: [
        .init(kind: .meal, name: "Lunch", minute: 770, length: 30, done: true),
        .init(kind: .move, name: "Movement break", minute: 1063, length: 30),
        .init(kind: .meal, name: "Dinner", minute: 1170, length: 35),
    ], actions: [
        .init(id: "habit.light", name: "Daylight", minute: 465, timed: true, done: true),
        .init(id: "habit.walk", name: "Walk", minute: 840, timed: true, done: false),
        .init(id: "habit.rest", name: "Deep rest", minute: 1290, timed: true, done: false),
    ])

    @Test("Every background is there, in both shapes; northern lights only at night")
    func scenery() {
        for date in 1...28 {
            for minute in stride(from: 0, to: 1440, by: 60) {
                let key = String(format: "2026-02-%02d", date)
                let pick = DayScenery.pick(day: key, minute: minute)
                #expect(pick == DayScenery.pick(day: key, minute: minute))
                #expect(pick.kind != .clouds)
                if pick.kind == .aurora { #expect(pick.light == .night) }
                for tall in [true, false] {
                    let name = pick.picture(tall: tall) ?? ""
                    #expect(UIImage(named: name) != nil, "\(name)")
                }
            }
        }
    }

    @Test("One light after the other never has the same drawing, and all of them come round")
    func turns() {
        var seen = Set<DayScenery.Kind>()
        for date in 1...28 {
            let key = String(format: "2026-03-%02d", date)
            let kinds = [360, 600, 900, 1100, 1300].map { DayScenery.pick(day: key, minute: $0, clouds: true).kind }
            for (a, b) in zip(kinds.dropLast(), kinds.dropFirst()) { #expect(a != b) }
            seen.formUnion(kinds)
        }
        #expect(seen == Set(DayScenery.Kind.allCases))
    }

    @Test("The list: this moment, what comes, what is still open, what is done")
    func items() {
        let list = day.items(at: 1063, limit: 9)
        #expect(list.map(\.name) == ["Movement break", "Dinner", "Deep rest", "Walk", "Daylight"])
        #expect(list.map(\.done) == [false, false, false, false, true])
        #expect(day.items(at: 1063, limit: 3).count == 3)
        // Only the member's own actions can be ticked, never a meal.
        #expect(list.filter(\.canTick).map(\.name) == ["Deep rest", "Walk", "Daylight"])
        #expect(day.items(at: 120, limit: 3).isEmpty)
        #expect(abs((day.share ?? 0) - 1.0 / 3) < 0.001)
    }

    @Test("The names the phone knows the widgets by never change")
    func kinds() { #expect(YourDayKind.all == ["YourDay", "YourDayArc"]) }
}
