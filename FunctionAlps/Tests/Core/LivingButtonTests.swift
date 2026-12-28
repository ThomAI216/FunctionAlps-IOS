import Foundation
import Testing
@testable import FunctionAlps

struct LivingButtonTests {
    private let space = ButtonDotsMath.Space(width: 366, height: 56, words: 100)

    @Test func bothDrawingsHaveDotsAtAnyMoment() {
        for kind in ButtonDots.allCases {
            for second in stride(from: 0.0, to: 30, by: 1.7) {
                let dots = ButtonDotsMath.dots(kind, at: FAOrbMath.moment(second), in: space)
                #expect(dots.count > 60)
                #expect(dots.allSatisfy { $0.a > 0 && $0.a <= 1 && $0.r > 0 && $0.r < 3 })
            }
        }
    }

    /// The words are read on the glass, not through the dots.
    @Test func theWordsStayFree() {
        for kind in ButtonDots.allCases {
            for second in stride(from: 0.0, to: 30, by: 1.7) {
                let dots = ButtonDotsMath.dots(kind, at: FAOrbMath.moment(second), in: space)
                let onWords = dots.filter { $0.x > space.wordsStart && $0.x < space.wordsEnd }
                #expect(onWords.allSatisfy { $0.a <= ButtonDotsMath.behindWords + 0.001 })
            }
        }
    }

    @Test func theDotsMove() {
        for kind in ButtonDots.allCases {
            let now = ButtonDotsMath.dots(kind, at: 1, in: space)
            let later = ButtonDotsMath.dots(kind, at: 1.2, in: space)
            #expect(now != later)
        }
    }

    @Test func nothingWithoutASize() {
        let none = ButtonDotsMath.Space(width: 0, height: 0, words: 0)
        for kind in ButtonDots.allCases { #expect(ButtonDotsMath.dots(kind, at: 1, in: none).isEmpty) }
    }

    @Test func chanceGivesBoth() {
        let drawn = (0..<200).map { _ in ButtonDots.any() }
        for kind in ButtonDots.allCases { #expect(drawn.contains(kind)) }
    }

    @Test func eachGroundHasItsTone() {
        #expect(ButtonTone.on(.food) == .food)
        #expect(ButtonTone.on(.trends) == .trends)
        #expect(ButtonTone.on(.library) == .library)
        #expect(ButtonTone.on(.home(hour: 21)) == .home)
        #expect(ButtonTone.on(nil) == .neutral)
    }
}
