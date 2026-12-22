import Foundation
import Testing
@testable import FunctionAlps

@Suite("The cards' grounds breathe with their instruments")
struct SignalBreathTests {
    /// Seconds one breath takes, once settled at a score.
    private func period(_ kind: SignalKind, _ score: Double) -> Double {
        var breath = SignalBreath(kind: kind, score: score, at: 0)
        let from = breath.phase
        for i in 1...900 { breath.advance(kind: kind, score: score, to: Double(i) / 15) }
        return 60 / ((breath.phase - from) / (2 * Double.pi))
    }

    @Test func aLowScoreBreathesFasterThanAGoodOne() {
        for kind in SignalKind.allCases {
            #expect(period(kind, 2) < period(kind, 5))
            #expect(period(kind, 5) < period(kind, 9))
        }
    }

    @Test func energyIsFullestAsItsLightCrossesTheMiddle() {
        // The light is half-way when (t · 0.3) mod 1.7 = 0.85.
        var breath = SignalBreath(kind: .energy, score: 9, at: 0)
        let middle = 0.85 / 0.3
        var t = 0.0
        while t + 0.05 < middle { t += 0.05; breath.advance(kind: .energy, score: 9, to: t) }
        breath.advance(kind: .energy, score: 9, to: middle)
        #expect(breath.swing() > 0.99)
    }

    @Test func slidingNeverMakesItJump() {
        var breath = SignalBreath(kind: .mood, score: 9, at: 5000)
        var before = breath.swing()
        for i in 1...600 {
            breath.advance(kind: .mood, score: i % 60 < 30 ? 1 : 10, to: 5000 + Double(i) / 15)
            #expect(abs(breath.swing() - before) < 0.25)
            before = breath.swing()
        }
    }

    @Test func calmAgainItFindsTheInstrumentsBeat() {
        var breath = SignalBreath(kind: .sleep, score: 1, at: 0)
        var t = 0.0
        while t < 10 { t += 0.1; breath.advance(kind: .sleep, score: 1, to: t) }
        while t < 40 { t += 0.1; breath.advance(kind: .sleep, score: 9, to: t) }
        #expect(abs(breath.swing() + cos(t * SignalBreath.pace(.sleep))) < 0.05)
    }
}

@Suite("A short night reddens the sleep card")
struct ShortNightTests {
    private func reddest(_ score: Double) -> SignalRGB { SignalPalette.field(.sleep, score: score, dark: false).edges[1] }

    @Test func underFiveHoursIsRedHoweverRestedTheyFeel() {
        for hours in [4.75, 4, 3, 2, 1, 0] { #expect(SignalPalette.nightScore(10, hours: hours) <= 3.1) }
        #expect(SignalPalette.nightScore(9, hours: 7) == 9)
        #expect(SignalPalette.nightScore(9, hours: nil) == 9)
    }

    @Test func shorterIsNeverBetter() {
        let scores = stride(from: 0.0, through: 9, by: 0.25).map { SignalPalette.nightScore(8, hours: $0) }
        #expect(zip(scores, scores.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(scores.first == 1)
    }

    @Test func anHourIsRedderThanFour() {
        let four = reddest(SignalPalette.nightScore(8, hours: 4)), one = reddest(SignalPalette.nightScore(8, hours: 1))
        #expect(one.g < four.g && one.b < four.b)
        #expect(one == SignalRGB(hex: 0xC80A1C))
    }
}
