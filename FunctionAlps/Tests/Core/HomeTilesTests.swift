import Foundation
import Testing
@testable import FunctionAlps

@Suite("HomeTiles")
struct HomeTilesTests {
    private let en = Locale(identifier: "en_US")
    private func day(_ d: String, energy: Int? = nil, gut: Int? = nil) -> HomeTilesInput.Day {
        .init(day: d, energy: energy, gut: gut)
    }
    private func tile(_ kind: HomeTile.Kind, _ input: HomeTilesInput) -> HomeTile {
        HomeTiles.build(input, locale: en).first { $0.kind == kind }!
    }

    @Test func sixTilesInOrder() {
        let tiles = HomeTiles.build(HomeTilesInput(today: "2026-12-19"), locale: en)
        #expect(tiles.map(\.kind) == [.energy, .sleep, .digestion, .actions, .supplements, .steps])
    }

    @Test func emptyInputShowsNoNumbers() {
        for t in HomeTiles.build(HomeTilesInput(today: "2026-12-19"), locale: en) {
            #expect(t.value == nil)
            #expect(t.isEmpty)
            #expect(!t.caption.isEmpty)
        }
    }

    @Test func energyConvertsToTenScale() {
        let i = HomeTilesInput(today: "2026-12-19", checkinHistory: [day("2026-12-18", energy: 40), day("2026-12-19", energy: 74)])
        let t = tile(.energy, i)
        #expect(t.value == "7")
        #expect(t.unit == "/10")
        #expect(t.chart == .line(points: [4.0, 7.4], range: 0...10))
    }

    @Test func energyLineNeedsTwoPoints() {
        let one = HomeTilesInput(today: "2026-12-19", checkinHistory: [day("2026-12-19", energy: 80)])
        #expect(tile(.energy, one).value == "8")
        #expect(tile(.energy, one).chart == nil)
        // Days without energy are skipped when drawing.
        let gaps = HomeTilesInput(today: "2026-12-19", checkinHistory: [day("2026-12-17", energy: 50), day("2026-12-18"), day("2026-12-19", energy: 60)])
        #expect(tile(.energy, gaps).chart == .line(points: [5.0, 6.0], range: 0...10))
    }

    @Test func energyMissingToday() {
        let i = HomeTilesInput(today: "2026-12-19", checkinHistory: [day("2026-12-17", energy: 50), day("2026-12-18", energy: 60)])
        let t = tile(.energy, i)
        #expect(t.value == nil)
        #expect(t.caption == "No check-in yet")
    }

    @Test func energyKeepsLastFourteen() {
        let rows = (1...20).map { day(String(format: "2026-12-%02d", $0), energy: $0 * 5) }
        let i = HomeTilesInput(today: "2026-12-20", checkinHistory: rows)
        if case .line(let pts, _)? = tile(.energy, i).chart { #expect(pts.count == 14) } else { Issue.record("no line") }
    }

    @Test func sleepHoursAndBars() {
        let i = HomeTilesInput(today: "2026-12-19", sleepNights: [6.5, 7.0, 7.2], lastNightSleepHours: 7.2)
        let t = tile(.sleep, i)
        #expect(t.value == "7.2")
        #expect(t.chart == .bars(values: [6.5, 7.0, 7.2], highlight: 2))
        let one = HomeTilesInput(today: "2026-12-19", sleepNights: [7.0], lastNightSleepHours: 7.0)
        #expect(tile(.sleep, one).chart == nil)
        #expect(tile(.sleep, HomeTilesInput(today: "2026-12-19")).caption == "No sleep recorded yet")
    }

    @Test func digestionGauge() {
        let i = HomeTilesInput(today: "2026-12-19", checkinHistory: [day("2026-12-19", gut: 64)])
        let t = tile(.digestion, i)
        #expect(t.value == "64")
        #expect(t.unit == "/100")
        #expect(t.chart == .gauge(fraction: 0.64))
        #expect(tile(.digestion, HomeTilesInput(today: "2026-12-19")).chart == nil)
    }

    @Test func actionsCountsStreakAndDotCap() {
        var i = HomeTilesInput(today: "2026-12-19", routineDone: 3, routineTotal: 5, routineStreak: 4)
        var t = tile(.actions, i)
        #expect(t.value == "3")
        #expect(t.unit == "/5")
        #expect(t.caption == "4-day streak")
        #expect(t.chart == .dots(filled: 3, total: 5))
        i.routineStreak = 1
        #expect(tile(.actions, i).caption == "Today's routine")
        i = HomeTilesInput(today: "2026-12-19", routineDone: 15, routineTotal: 20)
        t = tile(.actions, i)
        #expect(t.value == "15")
        #expect(t.chart == .dots(filled: 12, total: 12))
        let none = tile(.actions, HomeTilesInput(today: "2026-12-19", routineDone: 0, routineTotal: 0))
        #expect(none.value == nil)
        #expect(none.caption == "No actions today")
    }

    @Test func supplementCountsAndPills() {
        let s: [HomeTilesInput.SupplementTick] = [
            .init(momentId: "morning", label: "Morning", taken: true),
            .init(momentId: "morning", label: "Morning", taken: false),
            .init(momentId: "evening", label: "Evening", taken: true),
        ]
        let t = tile(.supplements, HomeTilesInput(today: "2026-12-19", supplements: s))
        #expect(t.value == "2")
        #expect(t.unit == "/3")
        #expect(t.chart == .pills([MetricPill(id: "morning", label: "Morning", done: false), MetricPill(id: "evening", label: "Evening", done: true)]))
        let none = tile(.supplements, HomeTilesInput(today: "2026-12-19"))
        #expect(none.value == nil)
        #expect(none.caption == "Nothing to take today")
    }

    @Test func stepsFormattingAndWeek() {
        let week: [Double?] = [1000, nil, 3000, 4000, 5000, 6000, 6420]
        let i = HomeTilesInput(today: "2026-12-19", stepsToday: 6420, stepsWeek: week, weekdayIndex: 6)
        let t = tile(.steps, i)
        #expect(t.value == "6,420")
        #expect(t.unit == nil)
        #expect(t.chart == .week(values: [1000, 0, 3000, 4000, 5000, 6000, 6420], labels: ["M", "T", "W", "T", "F", "S", "S"], highlight: 6))
        let short = HomeTilesInput(today: "2026-12-19", stepsToday: 100, stepsWeek: [1, 2])
        #expect(tile(.steps, short).chart == nil)
        #expect(tile(.steps, HomeTilesInput(today: "2026-12-19")).caption == "Connect Apple Health")
    }

    @Test func accessibilityLabels() {
        let i = HomeTilesInput(today: "2026-12-19", checkinHistory: [day("2026-12-19", energy: 70)])
        #expect(tile(.energy, i).accessibilityLabel == "Energy, 7 out of 10. Last 14 days of check-ins")
        #expect(tile(.digestion, HomeTilesInput(today: "2026-12-19")).accessibilityLabel == "Digestion, no data. No check-in yet")
    }

    @Test func mappingFromCheckins() {
        let a = DailyCheckin(day: "2026-12-18", functionalCompletedAt: nil, gutCompletedAt: nil, energy: 55, mood: nil, sleep: 60, calmness: nil, gutOverall: 70)
        let t = DailyCheckin(day: "2026-12-19", functionalCompletedAt: nil, gutCompletedAt: nil, energy: 80, mood: nil, sleep: nil, calmness: nil, gutOverall: nil)
        let days = HomeTilesInput.days(from: [a], today: t)
        #expect(days == [.init(day: "2026-12-18", energy: 55, gut: 70), .init(day: "2026-12-19", energy: 80, gut: nil)])
        // Today already in history is not duplicated.
        #expect(HomeTilesInput.days(from: [a, t], today: t).count == 2)
    }

    @Test func mappingFromSupplementRows() {
        let row = SupplementLogic.Row(supplementId: "s1", name: "Mg", dose: nil, moment: .evening, taken: true, isCurrent: false)
        let ticks = HomeTilesInput.supplements(from: [row])
        #expect(ticks == [.init(momentId: "evening", label: SupplementMoment.evening.displayName, taken: true)])
    }

    @Test func weekdayIndexIsMondayFirst() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let monday = cal.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 12))!
        let sunday = cal.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 12))!
        #expect(HomeTilesInput.weekdayIndex(of: monday, calendar: cal) == 0)
        #expect(HomeTilesInput.weekdayIndex(of: sunday, calendar: cal) == 6)
    }
}
