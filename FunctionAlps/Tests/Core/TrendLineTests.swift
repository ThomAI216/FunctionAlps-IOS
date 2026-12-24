import Foundation
import Testing
@testable import FunctionAlps

/// The curves and day lists of the Trends page (approved mockup, 2026-12-22): Home's numbers and words, never a guess for a day not logged.
@Suite("Trends lines — Home's numbers, the runs of days, the signal the page opens")
struct TrendLineTests {
    private let today = "2026-11-10"

    private func checkin(_ day: Int, energy: Int? = nil, calm: Int? = nil, gut: Int? = nil) -> DailyCheckin {
        DailyCheckin(day: "2026-11-\(day < 10 ? "0" : "")\(day)", functionalCompletedAt: nil, gutCompletedAt: nil, energy: energy, mood: nil, sleep: nil, calmness: calm, gutOverall: gut)
    }

    private func page(_ checkins: [DailyCheckin], moments: [String: [CheckinMoment]] = [:], window: TrendWindow = .week) -> TrendsEngine.Page {
        var raw = TrendsRaw(today: today)
        raw.checkins = checkins
        raw.momentsByDay = moments
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return TrendsEngine.page(raw, window: window, calendar: calendar)
    }

    private func line(_ values: [Double?], unit: TrendLine.Unit = .outOfTen) -> TrendLine {
        TrendLine(days: values.indices.map { "2026-11-0\($0 + 1)" }, values: values, scores: values, unit: unit, average: nil, previousAverage: nil)
    }

    @Test("Every signal has its card, and the way back")
    func kinds() {
        for signal in TrendSignal.allCases { #expect(TrendSignal(signal.kind) == signal) }
        #expect(TrendSignal(.motivation) == nil)
    }

    @Test("Stress draws as tension but keeps its calm colours; digestion draws out of 100")
    func readings() {
        let p = page([checkin(9, calm: 80, gut: 60), checkin(10, calm: 30, gut: 72)])
        let stress = p.line(.stress)
        #expect(stress.values.suffix(2) == [3, 8])
        #expect(stress.scores.suffix(2) == [8, 3])
        #expect(stress.average == 5.5)
        #expect(p.line(.digestion).values.suffix(2) == [60, 70])
        #expect(p.line(.digestion).unit == .outOfHundred)
        #expect(p.ringValues[.stress] == 3)
        #expect(p.ringValues[.energy] == nil)
    }

    @Test("The score's own line has no signal colours")
    func scoreLine() {
        let l = page([checkin(10, energy: 70)]).line(nil)
        #expect(l.values.last == 70)
        #expect(l.scores.allSatisfy { $0 == nil })
    }

    @Test("Days not logged split the line instead of being filled")
    func runs() {
        #expect(line([3, 4, nil, 5, nil, nil, 6]).runs == [[0, 1], [3], [6]])
        #expect(line([nil, nil]).runs.isEmpty)
        #expect(line([nil, 4, nil]).last == 1)
    }

    @Test("VoiceOver reads the logged days with their figures: none is written under the curve of the score")
    func spoken() {
        let days = line([3, nil, 7]), nights = line([nil, 7.2], unit: .hours)
        #expect(days.spoken.hasPrefix(days.averageLine))
        #expect(days.spoken.contains(TrendsFormat.dayLabel("2026-11-01") + ": 3"))
        #expect(days.spoken.contains(TrendsFormat.dayLabel("2026-11-03") + ": 7"))
        #expect(!days.spoken.contains(TrendsFormat.dayLabel("2026-11-02")))
        #expect(nights.spoken.hasSuffix(nights.dayText(7.2) + " h"))
        #expect(line([nil, nil]).spoken == line([nil, nil]).averageLine)
    }

    @Test("The average beside the days follows the days chosen, seven until another is picked")
    func averagePerWindow() {
        #expect(TrendWindow.usual == .week)
        // Ten days: the last seven at 80, the three before them at 30.
        let logged = (1...10).map { checkin($0, energy: $0 > 3 ? 80 : 30) }
        let week = page(logged).line(.energy), fortnight = page(logged, window: .fortnight).line(.energy)
        #expect(week.average == 8 && week.previousAverage == 3)
        #expect(fortnight.average == 6.5)
        #expect(week.average.map(week.averageText) != fortnight.average.map(fortnight.averageText))
    }

    @Test("An opened signal takes about 80 % of the height it had at first, whatever its days, most of it for the curve; one step is clearly seen")
    func openedHeight() {
        let lively = line([3, 5, 4, 9, 6, 7, 8]), quiet = line([7, 8, 7, 7, 8, 7, 7]), one = line([nil, nil, nil, nil, nil, nil, 6])
        for line in [lively, quiet, one] {
            for lines in 1...2 {
                let height = TrendStack.height(line, lines: lines)
                #expect(height > TrendStack.first * 0.75 && height < TrendStack.first * 0.85)
                #expect(TrendStack.curve > height / 2)
            }
            // The days' own room is what is left between the two.
            let room = TrendStack.curve - TrendStack.over(line) - TrendStack.foot(line)
            #expect(abs(room - TrendStack.lively * CGFloat(line.liveliness)) < 0.001)
        }
        // A quiet stretch stands in the middle, not on the floor.
        #expect(TrendStack.foot(quiet) > TrendStack.foot(lively) && TrendStack.over(quiet) > TrendStack.over(lively))
        #expect(lively.share(3) == 0 && lively.share(9) == 1 && lively.liveliness == 1)
        #expect(quiet.liveliness == 0.5 && one.liveliness == 0 && one.share(6) == 0)
        #expect(line([60, 80], unit: .outOfHundred).liveliness == 0.75)
        #expect(TrendStack.lively * CGFloat(quiet.liveliness) > 50)
        #expect(line([nil, nil]).liveliness == 0)
        #expect(TrendStack.height(line([nil]), lines: 2) < TrendStack.height(one, lines: 2))
    }

    @Test("A day's colour says how good it was, in its card's own tones: the lower the redder")
    func tones() {
        /// How far from red on the colour circle, in degrees: 0 to 180.
        func fromRed(_ c: SignalRGB) -> Double {
            abs(atan2(3.0.squareRoot() * (c.g - c.b), 2 * c.r - c.g - c.b)) * 180 / Double.pi
        }
        for signal in TrendSignal.allCases {
            let low = TrendLine.tone(signal.kind, score: 2), okay = TrendLine.tone(signal.kind, score: 5), good = TrendLine.tone(signal.kind, score: 9)
            #expect(low != okay && okay != good, "\(signal)")
            #expect(fromRed(low) < fromRed(good) - 10, "\(signal)")
            #expect(low.r > low.g && low.r > low.b, "\(signal)")
        }
        // Bright enough already: exactly the colour of the ring and of the card's line.
        #expect(TrendLine.tone(.energy, score: 9) == SignalPalette.line(.energy, score: 9, light: false).to)
        #expect(TrendLine.tone(.energy, score: 5) == SignalPalette.line(.energy, score: 5, light: false).to)
    }

    @Test("A tense day is drawn high and red, a calm one low and blue")
    func stressTones() {
        let stress = page([checkin(9, calm: 90), checkin(10, calm: 20)]).line(.stress)
        #expect(stress.values.suffix(2) == [2, 9])
        let tones = stress.scores.suffix(2).compactMap { $0 }.map { TrendLine.tone(.stress, score: $0) }
        #expect(tones.count == 2)
        #expect(tones[0].b > tones[0].r)
        #expect(tones[1].r > tones[1].b)
    }

    @Test("Out of 10 always draws on 1 to 10; the others sit a little inside their own days")
    func ranges() {
        #expect(line([5, 5]).range == 1...10)
        #expect(line([60, 70], unit: .outOfHundred).range == 56...74)
        #expect(line([7, 11], unit: .hours).range == 4...11)
        #expect(line([nil], unit: .outOfHundred).range == 1...10)
    }

    @Test("The curve never passes the days it goes through")
    func slopes() {
        let ys: [Double] = [10, 60, 62, 20, 20, 90]
        let slopes = TrendLine.slopes(ys)
        for i in 1..<ys.count {
            let low = min(ys[i - 1], ys[i]) - 1e-9, high = max(ys[i - 1], ys[i]) + 1e-9
            #expect((low...high).contains(ys[i - 1] + slopes[i - 1] / 3))
            #expect((low...high).contains(ys[i] - slopes[i] / 3))
        }
    }

    @Test("The page opens the signal that fell most, and none when nothing fell")
    func fallen() {
        let steady = (4...10).map { checkin($0, energy: 60, calm: 60) }
        #expect(TrendsEngine.fallen(page(steady).seriesBySignal) == nil)
        let falling = (4...10).map { checkin($0, energy: $0 > 7 ? 50 : 80, calm: $0 > 7 ? 20 : 90) }
        #expect(TrendsEngine.fallen(page(falling).seriesBySignal) == .stress)
    }

    @Test("Day by day: newest first, only days with something, Home's number and word")
    func signalDays() {
        var evening = CheckinMoment(slot: .evening, submittedAt: Date(timeIntervalSince1970: 0))
        evening.pills = ["source": ["work"]]
        let days = page([checkin(8, calm: 80), checkin(10, calm: 30)], moments: [today: [evening]]).signalDays(.stress)
        #expect(days.map(\.day) == ["2026-11-10", "2026-11-08"])
        #expect(days[0].reading == "8" && days[0].word == SignalText.word(.stress, 3))
        #expect(days[0].notes.count == 1)
        #expect(days[1].notes.isEmpty)
    }
}
