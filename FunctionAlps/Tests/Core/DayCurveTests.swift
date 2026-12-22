import Foundation
import Testing
@testable import FunctionAlps

/// How a signal moves during one day.
struct DayCurveTests {
    private let nine = Date(timeIntervalSince1970: 1_788_339_600)
    private func entry(_ step: Int, _ minutes: Double, _ kind: SignalKind = .energy) -> DayEntry { DayEntry(kind: kind, step: step, at: nine.addingTimeInterval(minutes * 60)) }

    @Test func aLaterSlideIsANewEntry() {
        let day = [entry(5, 300), entry(8, 0), entry(3, 100, .mood)]
        #expect(DayCurve.trail(day, .energy).map(\.step) == [8, 5])
        #expect(DayCurve.trail(day, .mood).map(\.step) == [3])
        #expect(DayCurve.trail(day, .focus).isEmpty)
    }

    @Test func aQuickSecondSlideCorrectsTheFirst() {
        #expect(DayCurve.trail([entry(8, 0), entry(6, 2), entry(7, 4), entry(5, 300)], .energy) == [entry(7, 4), entry(5, 300)])
        // corrected back to where it was: nothing moved
        #expect(DayCurve.trail([entry(8, 0), entry(6, 60), entry(8, 61)], .energy) == [entry(8, 0)])
    }

    @Test func theSameAnswerIsNotRepeated() {
        #expect(DayCurve.trail([entry(8, 0), entry(8, 120), entry(5, 240)], .energy).map(\.step) == [8, 5])
    }

    @Test func rowsKeepTheirOwnNamesAndComeBack() {
        for kind in DayCurve.kinds {
            let one = entry(4, 0, kind)
            #expect(DayCurve.event(one).dimension == kind.rawValue + "_now" && DayCurve.event(one).value == 40)
            #expect(DayCurve.entries([DayCurve.event(one)]) == [one])
        }
        #expect(DayCurve.entries([CheckinEvent(dimension: "energy", value: 70, ts: nine)]).isEmpty)
        #expect(!DayCurve.kinds.contains(.sleep))
    }

    @Test func theDailyCheckinOpensOnTheMornings() {
        let morning = CheckinMoment(slot: .morning, submittedAt: nine, energyMind: 60, stressScore: 30)
        #expect(CheckinSheet.carried(morning: morning, feeling: DayFeeling(day: "2026-09-02", mood: 70)) == [.mood: 7, .focus: 6, .stress: 3])
        #expect(CheckinSheet.carried(morning: nil, feeling: nil).isEmpty)
    }
}
