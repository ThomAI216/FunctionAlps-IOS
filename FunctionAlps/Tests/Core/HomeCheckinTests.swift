import Foundation
import Testing
@testable import FunctionAlps

/// Home's check-in card: when it asks, and what it says of the days before.
@Suite("Home check-in card")
struct HomeCheckinTests {
    private let day = "2026-12-25"

    private func row(_ day: String) -> DailyCheckin {
        DailyCheckin(day: day, functionalCompletedAt: Date(), gutCompletedAt: nil, energy: nil, mood: nil, sleep: nil, calmness: nil, gutOverall: nil)
    }

    private func today(_ slots: [MomentSlot] = [], past: [String] = []) -> TodaySnapshot {
        TodaySnapshot(day: day, meals: [], checkin: nil, unreadClinicianMessages: 0,
                      moments: slots.map { CheckinMoment(slot: $0, submittedAt: Date(), energyBody: 60) }, history: past.map(row))
    }

    @Test("The morning asks from the start of the day, the evening from six, and nobody in between or at night")
    func hours() {
        let asked = (0..<24).map { HomeCheckin.due(hour: $0) { _ in false } }
        #expect(asked[0..<4].allSatisfy { $0 == nil })
        #expect(asked[4..<14].allSatisfy { $0 == .morning })
        #expect(asked[14..<18].allSatisfy { $0 == nil })
        #expect(asked[18..<24].allSatisfy { $0 == .evening })
    }

    @Test("It goes when it is done, and a morning told does not take the evening's away")
    func done() {
        #expect(HomeCheckin(today: today([.morning]), hour: 9) == nil)
        #expect(HomeCheckin(today: today([.morning]), hour: 19)?.slot == .evening)
        #expect(HomeCheckin(today: today([.evening]), hour: 19) == nil)
        #expect(HomeCheckin(today: today([.morning, .evening]), hour: 23) == nil)
    }

    @Test("What it opens is the check-in of the same hour")
    func sameAsThePage() {
        for hour in 0..<24 {
            if let slot = HomeCheckin.due(hour: hour, done: { _ in false }) { #expect(slot == MomentSlot.current(hour: hour)) }
        }
    }

    @Test("Seven days, today last: a missed one stays dark, a morning fills half of today")
    func week() throws {
        let card = try #require(HomeCheckin(today: today([.morning], past: ["2026-12-24", "2026-12-23", "2026-12-20"]), hour: 19))
        let told: [HomeCheckin.Told] = [.nothing, .whole, .nothing, .nothing, .whole, .whole, .part]
        #expect(card.week.map(\.told) == told)
        #expect(card.week.last?.id == day)
        #expect(card.streak == 3 && card.toldToday)
    }

    @Test("The days in a row count up to yesterday until today has one, and a long row is not counted")
    func rows() throws {
        let past = (1...13).map { String(format: "2026-12-%02d", 25 - $0) }
        let none = try #require(HomeCheckin(today: today(), hour: 8)), two = try #require(HomeCheckin(today: today(past: Array(past.prefix(2))), hour: 8))
        let one = try #require(HomeCheckin(today: today(past: Array(past.prefix(1))), hour: 8)), long = try #require(HomeCheckin(today: today(past: past), hour: 8))
        #expect(none.streak == 0)
        #expect(one.streak == 1)
        #expect(two.streak == 2)
        #expect(long.streak == 13)
        #expect(two.row.contains("2") && two.row.contains("3"))
        #expect(!long.row.contains("13"))
        #expect(Set([none.row, one.row, two.row, long.row]).count == 4)
    }

    @Test("The words on Trends' button stand out on every signal's colour, at every score")
    func button() {
        for kind in TrendSignal.allCases.map(\.kind) {
            for score in 1...10 {
                let color = TrendCheckinButton.color(kind, score: Double(score))
                #expect(MealInk.contrast(TrendCheckinButton.ink(on: color), color) >= 4.1)
            }
        }
        #expect(TrendCheckinButton.color(nil, score: 3) == SignalRGB(r: 1, g: 1, b: 1))
    }
}
