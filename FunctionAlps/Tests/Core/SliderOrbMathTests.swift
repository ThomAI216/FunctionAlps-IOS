import Foundation
import Testing
@testable import FunctionAlps

@Suite("The slider's orb")
struct SliderOrbMathTests {
    @Test("Every dot has its own place, and the settled ball is round")
    func seats() {
        let seats = SliderOrbMath.seats
        #expect((120...150).contains(seats.count))
        #expect(seats.allSatisfy { abs($0.rest.length - 1) < 0.0001 })
        #expect(Set(seats.map { "\($0.strand)-\($0.angle)" }).count == seats.count)
        #expect(SliderOrbMath.dots(time: 4, settled: 1).allSatisfy { abs(($0.x * $0.x + $0.y * $0.y + $0.z * $0.z) - 1) < 0.0001 })
    }

    @Test("Waiting it keeps moving; settled it holds still")
    func moves() {
        #expect(SliderOrbMath.dots(time: 0, settled: 0) != SliderOrbMath.dots(time: 1, settled: 0))
        let a = SliderOrbMath.dots(time: 0, settled: 1).map(\.x).sorted(), b = SliderOrbMath.dots(time: 1, settled: 1).map(\.x).sorted()
        #expect(zip(a, b).allSatisfy { abs($0 - $1) < 0.0001 })
    }

    @Test("The light runs from the top to the bottom, then rests")
    func light() {
        #expect(SliderOrbMath.light(height: 0.9, age: 0.35) > 0.8)
        #expect(SliderOrbMath.light(height: -0.9, age: 0.35) < 0.01)
        #expect(SliderOrbMath.light(height: -0.9, age: 1.65) > 0.8)
        #expect(SliderOrbMath.light(height: 0, age: 2.5) == 0)
    }

    @Test("Its colour follows the score: reddish when low, the card's own when good")
    func colour() {
        for kind in SignalKind.allCases {
            let low = SignalPalette.shine(kind, score: 2, lift: 0)
            #expect(low.r > low.g && low.r > low.b)
            #expect(low != SignalPalette.shine(kind, score: 9, lift: 0))
        }
        let good = SignalPalette.shine(.digestion, score: 9, lift: 0)
        #expect(good.g > good.r)
    }
}
