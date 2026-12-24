import Foundation
import Testing
@testable import FunctionAlps

/// The night sky: it drifts, breathes and glints, and never jumps.
@Suite("The stars")
struct LivingStarsTests {
    private static let stars = LivingStars.stars(tile: 1, sky: .at(22), mountain: false)

    @Test func moreAsTheNightComesAndEachKeepsItsPlace() {
        let early = LivingStars.stars(tile: 2, sky: .at(18.6), mountain: true), late = LivingStars.stars(tile: 2, sky: .at(21.5), mountain: true)
        #expect(!early.isEmpty && early.count * 3 < late.count)
        let places = Set(late.map { [$0.x, $0.y] })
        #expect(early.allSatisfy { places.contains([$0.x, $0.y]) })
        #expect(LivingStars.stars(tile: 2, sky: .at(12), mountain: true).isEmpty)
    }

    @Test func aFewPointsAMinuteTheLargeOnesATouchFaster() {
        let small: Double = LivingStars.span(large: false) * 60 / LivingStars.turn
        let large: Double = LivingStars.span(large: true) * 60 / LivingStars.turn
        #expect(small > 3 && large > small && large < 10)
    }

    /// A star leaves and comes back out of sight, and the hour of the clock ends where it began.
    @Test func nothingJumps() {
        let edge: Double = LivingPlan.width + LivingStars.margin
        for star in Self.stars {
            var before: Double = LivingStars.place(star, at: 0)
            var fair = true
            for step in 1...1_800 {
                let now: Double = LivingStars.place(star, at: Double(step) * 2)
                if abs(now - before) > 1, before > 0 || now < edge - 1 { fair = false }
                if now < -LivingStars.margin - 0.001 { fair = false }
                before = now
            }
            #expect(fair)
            #expect(abs(LivingStars.place(star, at: LivingStars.turn) - LivingStars.place(star, at: 0)) < 0.001)
            #expect(star.breaths == star.breaths.rounded())
        }
        let first = LivingStars.lights(Self.stars, tile: 1, mountain: false, at: 0.001)
        let last = LivingStars.lights(Self.stars, tile: 1, mountain: false, at: 3_599.999)
        #expect(first.count == last.count)
        #expect(zip(first, last).allSatisfy { abs($0.strength - $1.strength) < 0.01 })
    }

    @Test func nowAndThenOneLargeStarGlintsSoftly() {
        var before: (star: Int, strength: Double)?
        var seen = 0, lit = 0
        var soft = true
        for step in 0..<14_400 {
            let now = LivingStars.glint(Self.stars, tile: 1, at: Double(step) / 12 + 0.01)
            if let now {
                lit += 1
                if !Self.stars[now.star].large || now.strength < 0 || now.strength > 1 { soft = false }
                if let last = before {
                    if last.star != now.star || abs(last.strength - now.strength) > 0.12 { soft = false }
                } else {
                    seen += 1
                    if now.strength > 0.05 { soft = false }
                }
            }
            before = now
        }
        #expect(soft)
        // Twenty minutes: about one in twelve seconds, and dark most of the time.
        #expect(seen > 60 && seen <= 101 && lit < 14_400 / 4)
        #expect(LivingStars.glint(Self.stars, tile: 1, at: LivingTime.still) == nil)
    }
}
