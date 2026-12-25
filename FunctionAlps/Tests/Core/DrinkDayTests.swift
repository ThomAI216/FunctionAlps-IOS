import Foundation
import Testing
@testable import FunctionAlps

/// The drinks page's sums: the day from four to four, the two courses, who stands where.
@Suite("The drinks page")
struct DrinkDayTests {
    private static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich") ?? .gmt
        return c
    }
    private let calendar = DrinkDayTests.calendar
    private let day = "2026-12-23"

    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 23) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    private func drink(_ id: String, _ key: String, _ at: Date, _ ml: Int = 200, mg: Double? = 0, g: Double? = 0, group: String = "water") -> Drink {
        Drink(id: id, key: key, label: nil, nameEn: key, nameFr: key, group: group, ml: ml, takenAt: at, caffeineMg: mg, sugarG: 0, alcoholG: g)
    }
    private func wine(_ id: String, _ at: Date) -> Drink { drink(id, "red_wine", at, 125, g: 13.3, group: "alcohol") }
    private func coffee(_ id: String, _ at: Date) -> Drink { drink(id, "espresso", at, 40, mg: 80, group: "coffee") }

    private func line(_ drinks: [Drink], before: [Drink] = [], now: Date? = nil, bed: String? = nil, kilos: Double? = nil) -> DrinkTimeline {
        DrinkTimeline(day: day, drinks: drinks, before: before, now: now ?? at(22, 18), bed: bed, kilos: kilos, calendar: calendar)
    }

    // MARK: The day

    @Test("A drink at 00:24 is of the evening before; the new day begins at four")
    func night() {
        #expect(DrinkNight.day(of: at(0, 24, day: 24), calendar: calendar) == "2026-12-23" && DrinkNight.day(of: at(3, 59, day: 24), calendar: calendar) == "2026-12-23")
        #expect(DrinkNight.day(of: at(4, day: 24), calendar: calendar) == "2026-12-24" && DrinkNight.day(of: at(23, 59), calendar: calendar) == "2026-12-23")
        #expect(DrinkNight.day(of: at(1, day: 1), calendar: calendar) == "2026-11-30")
        #expect(DrinkNight.minute(of: at(0, 24, day: 24), calendar: calendar) == 1464 && DrinkNight.minute(of: at(4), calendar: calendar) == 240)
        #expect(abs(DrinkNight.hours(at(0, 24, day: 24), on: day, calendar: calendar) - 24.4) < 0.001 && DrinkNight.hours(at(21), on: day, calendar: calendar) == 21)
    }

    @Test("A minute of the day is the right moment, also after midnight, and never ahead")
    func moment() {
        #expect(DrinkNight.date(day: day, minute: 1464, now: at(12, day: 24), calendar: calendar) == at(0, 24, day: 24))
        #expect(DrinkNight.date(day: day, minute: 450, now: at(12, day: 24), calendar: calendar) == at(7, 30))
        #expect(DrinkNight.date(day: day, minute: 1300, now: at(17, 20), calendar: calendar) == at(17, 20))
        for minute in stride(from: 240, to: 1680, by: 35) {
            let when = DrinkNight.date(day: day, minute: minute, now: .distantFuture, calendar: calendar)
            #expect(DrinkNight.day(of: when, calendar: calendar) == day && DrinkNight.minute(of: when, calendar: calendar) == minute)
        }
    }

    @Test("One that an older app wrote under the new day still stands on its line, at the left edge")
    func oldRow() {
        let old = line([wine("a", at(0, 24)), coffee("b", at(9))])
        #expect(old.start == 0 && old.groups.map(\.id) == ["a", "b"] && old.place(old.groups[0].hour) >= 0)
    }

    // MARK: Alcohol

    @Test("It goes at a steady pace, scaled by weight when it is known")
    func pace() {
        #expect(abs(AlcoholCourse.perHour(kilos: nil) - 7.35) < 0.001 && AlcoholCourse.perHour(kilos: 70) == AlcoholCourse.perHour(kilos: nil))
        #expect(AlcoholCourse.perHour(kilos: 50) < AlcoholCourse.perHour(kilos: 90) && AlcoholCourse.perHour(kilos: 2) == AlcoholCourse.perHour(kilos: 35))
        // Two glasses of wine are gone after their 26.6 g at that pace, near enough.
        let layers = AlcoholCourse.left([.init(hour: 20, grams: 13.3), .init(hour: 20.5, grams: 13.3)], from: 20, step: 0.05, count: 200, kilos: nil)
        let gone = (0..<200).first { index in index > 30 && layers[0][index] + layers[1][index] < 0.01 }
        #expect(abs(Double(gone ?? 0) * 0.05 - 26.6 / 7.35) < 0.3)
    }

    @Test("The first glass goes first, nothing is made or lost, and none falls below zero")
    func firstFirst() {
        let glasses = [AlcoholCourse.Glass(hour: 19, grams: 13), .init(hour: 20, grams: 20), .init(hour: 21, grams: 13)]
        let layers = AlcoholCourse.left(glasses, from: 19, step: 0.05, count: 240, kilos: nil)
        let ends = layers.map { layer in layer.lastIndex { $0 > 0.05 } ?? 0 }
        #expect(ends[0] < ends[1] && ends[1] < ends[2])
        var before = 0.0, drunk = 0.0
        for index in 0..<240 {
            let hour = 19 + Double(index) * 0.05, total = layers.reduce(0) { $0 + $1[index] }
            let taken = glasses.reduce(0) { $0 + $1.grams * AlcoholCourse.taken(after: hour - $1.hour) }
            #expect(layers.allSatisfy { $0[index] >= 0 })
            #expect(total <= before + taken - drunk + 0.0001 && total >= before + taken - drunk - 7.35 * 0.05 - 0.0001)
            before = total; drunk = taken
        }
    }

    @Test("The two courses stack: each drink has its layer, and the whole is their sum")
    func stacking() {
        let full = line([coffee("a", at(8, 30)), coffee("b", at(14)), drink("w", "water", at(9)), wine("c", at(19, 30)), wine("d", at(20, 30))])
        #expect(full.caffeine.map(\.id) == ["a", "b"] && full.alcohol.map(\.id) == ["c", "d"])
        func value(_ layers: [DrinkTimeline.Layer], _ hour: Double) -> Double { DrinkTimeline.total(layers)[Int(((hour - full.start) / DrinkTimeline.step).rounded())] }
        // Four hours after the first alone, half of it is left; then the second comes on top.
        #expect(abs(value(full.caffeine, 12.5) - 40) < 0.5 && abs(value(full.caffeine, 16) - (80 * pow(0.5, 7.5 / 4) + 80 * pow(0.5, 0.5))) < 0.5)
        #expect(value(full.alcohol, 19) == 0 && value(full.alcohol, 21.4) > value(full.alcohol, 20.4))
        #expect(full.until(full.groups[3].last) == full.until(full.groups[4].last) && full.half(full.groups[0].last) == "12:30")
        #expect(full.effect(full.groups[1].last) == .water(.like))
    }

    @Test("A lunch and an evening end each on their own; many last longer than the line, which grows")
    func ends() {
        let two = line([wine("a", at(12)), wine("b", at(20))])
        #expect(two.until(two.groups[0].last)?.hasPrefix("14") == true && two.until(two.groups[1].last)?.hasPrefix("22") == true && two.end == 30)
        let many = line((0..<9).map { wine("m\($0)", at(0, 24 + $0, day: 24)) }, now: at(9, day: 24))
        #expect(many.end > 36 && many.end.truncatingRemainder(dividingBy: 3) == 0 && many.now == 33 && many.labels.allSatisfy { $0 % 6 == 0 })
        #expect(many.alcohol.allSatisfy { ($0.values.last ?? 9) < AlcoholCourse.least })
        #expect(line([wine("a", at(12))], kilos: 45).until(wine("a", at(12))) ?? "" > line([wine("a", at(12))], kilos: 95).until(wine("a", at(12))) ?? "")
    }

    @Test("What is still there from the evening before is drawn this morning, without a glass")
    func fromBefore() {
        let late = (0..<6).map { wine("e\($0)", at(1, $0, day: 23)) }
        let morning = line([coffee("a", at(8))], before: late, now: at(9))
        #expect(morning.lastsFromBefore && morning.alcohol.allSatisfy(\.earlier) && morning.groups.map(\.id) == ["a"])
        #expect(!line([coffee("a", at(8))], before: [wine("x", at(19, day: 22))]).lastsFromBefore)
    }

    @Test("A glass that stands in both days' lists counts once: the wine does not last twice as long")
    func countedOnce() {
        let wines = [wine("a", at(19)), wine("b", at(20)), wine("c", at(21))]
        #expect(line(wines, before: wines) == line(wines))
        #expect(line(wines, before: wines).end == 30)
    }

    @Test("Where alcohol is drawn the sentence about driving is there, and nothing about alcohol where there is none")
    func note() {
        let both = DrinkEffectWords.note(caffeine: true, alcohol: true) ?? "", dry = DrinkEffectWords.note(caffeine: true, alcohol: false) ?? ""
        #expect(both.hasSuffix(DrinkEffectWords.driving) && !dry.contains(DrinkEffectWords.driving) && !dry.lowercased().contains("alco") && dry.contains("4"))
        #expect(DrinkEffectWords.note(caffeine: false, alcohol: false) == nil)
        let water = line([drink("w", "water", at(9)), drink("f", "beer_free", at(19), 330, g: 1, group: "alcohol")])
        #expect(water.alcohol.isEmpty && water.caffeine.isEmpty)
    }

    // MARK: The shelf

    @Test("The same drink within twenty minutes is one glass with a number; another drink between them does not part them")
    func grouping() {
        let groups = line([wine("a", at(21)), drink("w", "water", at(21, 5)), wine("b", at(21, 10)), wine("c", at(21, 20)), wine("d", at(21, 41))]).groups
        #expect(groups.map(\.count) == [3, 1, 1] && groups[0].last.id == "c" && groups[2].id == "d")
    }

    @Test("No glass stands on another, none leaves the card, and their order in a row holds, also on a full day")
    func shelf() {
        func check(_ wishes: [Double], _ wide: Double, width: Double = 364) {
            let widths = wishes.map { _ in wide }
            let plan = DrinkShelfPlan.place(at: wishes, widths: widths, width: width)
            #expect(plan.spots.count == wishes.count && DrinkShelfPlan.fits(plan.spots, widths.map { $0 * plan.scale }, width), "\(wishes.count)")
        }
        check([50, 180, 300], 26)
        check([0, 3, 362, 364], 40)
        check((0..<14).map { 40 + Double($0) * 20 }, 30)
        check((0..<18).map { 250 + Double($0) * 3 }, 30)
        check((0..<44).map { 20 + Double($0) * 7 }, 30)
        // With room, each stands exactly at its hour and in its size.
        let easy = DrinkShelfPlan.place(at: [50, 60, 180], widths: [26, 26, 26], width: 364)
        #expect(easy.spots == [.init(x: 50, row: 0), .init(x: 60, row: 1), .init(x: 180, row: 0)] && easy.scale == 1)
        #expect(DrinkShelfPlan.place(at: [], widths: [], width: 100).spots.isEmpty)
    }

    @Test("The counters: wine is no hydration, a decaf no caffeine, an alcohol-free beer no alcohol; what is not there has none")
    func counters() {
        let all = DrinkCounts([drink("w", "water", at(8), 250), coffee("a", at(9)), drink("d", "decaf_coffee", at(10), 40, mg: 0.4, group: "coffee"), drink("b", "beer", at(18), 330, g: 13, group: "alcohol"), wine("c", at(20))])
        #expect(all.water == .init(number: 4, dose: 660, key: "water") && all.caffeine == .init(number: 1, dose: 80, key: "espresso"))
        #expect(all.alcohol?.number == 2 && abs((all.alcohol?.dose ?? 0) - 26.3) < 0.001)
        let dry = DrinkCounts([drink("w", "water", at(8), 250), drink("f", "beer_free", at(19), 330, g: 1, group: "alcohol")])
        #expect(dry.caffeine == nil && dry.alcohol == nil && dry.water.number == 2)
        #expect(DrinkCounts([]).water.number == 0)
    }

    @Test("The night of a bedtime after midnight is that night's")
    func bed() {
        #expect(line([], bed: "23:30").bed == 23.5 && line([], bed: "00:30").bed == 24.5 && line([]).bed == nil)
    }
}
