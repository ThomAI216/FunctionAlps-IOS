import Foundation
import Testing
@testable import FunctionAlps

/// The living ground (docs/LIVING_GROUND.md): the right side of the day, no jump between two minutes, words that read at every hour, and
/// drawings that stand where they stood yesterday.
@Suite("Living ground")
struct LivingGroundTests {
    /// Every five minutes of a day.
    private static let hours: [Double] = stride(from: 0, to: 24, by: 1.0 / 12).map { $0 }

    @Test func lightFromHalfPastFiveUntilTwentyFourPastFive() {
        #expect([0, 3, 5.4, 17.4, 18, 23.9].allSatisfy { LivingPage.home(hour: $0).dark })
        #expect([5.5, 6.4, 9, 12, 17, 17.39].allSatisfy { !LivingPage.home(hour: $0).dark })
        #expect(LivingPage.trends.dark && LivingPage.library.dark && LivingPage.food.dark)
    }

    @Test func homeWearsTheLookOfItsGround() {
        for hour in Self.hours {
            let page = LivingPage.home(hour: hour)
            #expect(HomeTheme.on(page).dark == page.dark)
            #expect((LivingSky.at(hour).night > 0) == page.dark)
        }
    }

    private static func far(_ a: SignalRGB, _ b: SignalRGB) -> Double { max(abs(a.r - b.r), abs(a.g - b.g), abs(a.b - b.b)) }

    @Test func theColoursNeverJumpExceptAtTheTwoSwitches() {
        for (before, now) in zip(Self.hours, Self.hours.dropFirst()) where LivingHour.isDark(before) == LivingHour.isDark(now) {
            let a = LivingSky.at(before), b = LivingSky.at(now)
            let steps = [Self.far(a.deep, b.deep), Self.far(a.middle, b.middle), Self.far(a.low, b.low), Self.far(a.light, b.light),
                         Self.far(a.corner, b.corner), Self.far(a.veil, b.veil), Self.far(a.shade, b.shade), Self.far(a.tint, b.tint), Self.far(a.foot, b.foot),
                         abs(a.night - b.night), abs(a.clouds - b.clouds), abs(a.stars - b.stars), abs(a.veils - b.veils)]
            #expect(steps.allSatisfy { $0 < 0.07 }, "\(before)")
        }
        // Midnight is no switch either.
        #expect(LivingSky.at(0).deep == LivingSky.at(24).deep)
    }

    @Test func theHoursHaveTheirCloudsAndStars() {
        #expect(LivingSky.at(6.5).clouds == 1)
        #expect(LivingSky.at(8).clouds == 0)
        #expect(LivingSky.at(12.5).patches == 1.25)
        #expect(LivingSky.at(12.5).stars == 0)
        // The early evening has the fewest of both.
        #expect(LivingSky.at(18.6).clouds < LivingSky.at(21.5).clouds)
        #expect(LivingSky.at(18.6).stars < LivingSky.at(21.5).stars)
    }

    @Test func wordsReadAtEveryHour() {
        for hour in Self.hours {
            let page = LivingPage.home(hour: hour), sky = LivingSky.at(hour)
            // The slope, the shade by day and the light by night at the most they are ever mixed in.
            let worst = page.dark ? sky.low.mixed(with: sky.light, 0.4) : sky.middle.mixed(with: sky.shade, 0.7)
            for ground in [sky.deep, sky.middle, sky.low, worst] {
                #expect(MealInk.contrast(page.inkTone, ground) >= 4.5, "\(hour)")
                let quiet = page.dark ? ground.mixed(with: page.inkTone, LivingPage.mutedShare) : page.mutedTone
                #expect(MealInk.contrast(quiet, ground) >= 4.5, "\(hour)")
            }
        }
    }

    @Test func theSheetOfTheLibraryIsAlwaysTheSame() {
        let net = LivingNet.sheet
        #expect(net == LivingNet())
        #expect(net.points.count == LivingNet.rows * LivingNet.columns)
        #expect(Set(net.links).count == net.links.count)
        #expect(net.links.allSatisfy { $0.a < $0.b && $0.b < net.points.count })
        // Three each, shared by two: never fewer than half of that, never more.
        #expect(net.links.count >= net.points.count * 3 / 2 && net.links.count <= net.points.count * 3)
        // It breathes, it does not travel: every point stays near its place.
        let one = net.places(at: 0, strength: 1, seed: 0, titled: true), two = net.places(at: 600, strength: 1, seed: 0, titled: true)
        #expect(zip(one, two).allSatisfy { abs($0.x - $1.x) <= 14.01 && $0.y.isFinite && $1.strength >= 0 && $1.strength <= 1 })
    }

    /// Low Power Mode froze every ground until 2026-12-24.
    @Test func lowPowerSlowsItDownAndNeverStopsIt() {
        for interval in [LivingPace.usual, 1.0 / 8, 1.0 / 5] {
            #expect(LivingPace.interval(interval, saving: false) == interval)
            let slow: Double = LivingPace.interval(interval, saving: true)
            #expect(slow >= interval && slow <= max(interval, LivingPace.slowest))
        }
        #expect(LivingPace.interval(LivingPace.usual, saving: true) == LivingPace.slowest)
    }

    @Test func theTideStartsAtItsUpperEdgeAndHasGoneAtItsLowerOne() {
        for time in [0.0, 7, 40, 1_900] {
            let dots = LivingSea.dots(at: time, seed: 0, returning: false, strength: 1)
            #expect(!dots.isEmpty)
            #expect(dots.filter { $0.strength > 0.02 }.allSatisfy { $0.y > 0 && $0.y < LivingSea.scoreHeight && $0.strength <= 1 })
        }
    }

    /// The owner saw where the tide ended (2026-12-24): every row runs past both edges, as dense as it was.
    @Test func theTideHasNoEndAtTheSides() {
        for returning in [false, true] {
            let dots = LivingSea.dots(at: 40, seed: 9.3, returning: returning, strength: 1)
            var from = 0, rows = 0
            for i in dots.indices {
                // The next one begins again at the left.
                guard i == dots.count - 1 || dots[i + 1].x < dots[i].x else { continue }
                let row = dots[from...i]
                rows += 1
                from = i + 1
                #expect(row.first.map { $0.x < -12 && $0.x >= -LivingSea.spill } == true)
                #expect(row.last.map { $0.x > LivingPlan.width + 12 && $0.x <= LivingPlan.width + LivingSea.spill } == true)
                #expect(zip(row, row.dropFirst()).allSatisfy { $1.x - $0.x < 26 })
            }
            #expect(rows > 10)
        }
    }

    @Test func everyPageHasItsDrawingsAllTheWayDown() {
        #expect(LivingPlan.regions(.home(hour: 12), length: 3_000).isEmpty)
        #expect(LivingPlan.regions(.library, length: 900).count == 1)
        #expect(LivingPlan.regions(.trends, length: 4_000).count == 8)
        // The curve and the score's own tide stand above the first that comes back.
        #expect(LivingPlan.regions(.trends, length: 4_000).allSatisfy { $0.top >= 840 })
        for page in [LivingPage.home(hour: 21), .library, .trends, .food] {
            let regions = LivingPlan.regions(page, length: 4_000)
            #expect(Set(regions.map(\.id)).count == regions.count)
            #expect(regions.allSatisfy { $0.top < 4_000 })
        }
    }

    @Test func foodKeepsQuietBehindItsTitle() {
        #expect(LivingMeal.calm(120, 120) < 0.1)
        #expect(LivingMeal.calm(340, 120) == 1)
        #expect(LivingMeal.calm(120, 900) == 0.5)
        #expect(LivingMeal.specks(tile: 2) == LivingMeal.specks(tile: 2))
        // Every cluster and every molecule stands on one tile, once.
        let limit: Double = 8.0 * Double(LivingMeal.tile)
        var clusters = 0, molecules = 0
        for tile in 0..<8 {
            clusters += LivingMeal.clusters(tile: tile).count
            molecules += LivingMeal.molecules(tile: tile).count
        }
        var clustersThere = 0, moleculesThere = 0
        for index in 0..<160 {
            if Double(LivingMeal.cluster(index).y) < limit { clustersThere += 1 }
            if Double(LivingMeal.molecule(index).y) < limit { moleculesThere += 1 }
        }
        #expect(clusters == clustersThere)
        #expect(molecules == moleculesThere)
    }

    /// Owner, 2027-01-02: more molecules in the cloud, fainter, floating up and down, flickering, each with its own fade.
    @Test func smallMoleculesFloatWithFoodsDots() {
        for key in LivingMeal.small { #expect(NutrientStructures.skeletons[key] != nil, "\(key)") }
        for tile in 0..<6 {
            let all = LivingMeal.floaters(tile: tile), large = LivingMeal.largeAround(tile: tile)
            #expect(all == LivingMeal.floaters(tile: tile))
            #expect(all.count >= 15 && all.count <= 40, "\(tile): \(all.count)")
            #expect(Set(all.map(\.fade)).count == LivingMeal.Fade.allCases.count)
            for one in all {
                var low: Double = 1, high: Double = 0, top: Double = .infinity, foot: Double = -.infinity
                for second in 0..<120 {
                    let now = LivingMeal.float(one, tile: tile, among: large, at: Double(second))
                    low = min(low, now.strength); high = max(high, now.strength)
                    top = min(top, now.y); foot = max(foot, now.y)
                    // Always behind the words, and inside what the tile draws.
                    #expect(now.strength >= 0 && now.strength <= 0.62)
                    #expect(now.y > -40 && now.y < LivingMeal.tile + 2 * LivingMeal.margin + 40)
                }
                #expect(foot - top > 8)
                #expect(high >= low)
            }
        }
        // Each fade goes its own way: one goes out, one never does, one is bright only for a moment.
        let light: (LivingMeal.Fade) -> [Double] = { fade in (0..<600).map { fade.light(at: Double($0) / 5, chance: 0.4) } }
        #expect(light(.comeAndGo).min() == 0)
        #expect((light(.breathe).min() ?? 0) > 0.2)
        #expect(light(.shine).filter { $0 > 0.8 }.count < 150)
        for fade in LivingMeal.Fade.allCases { #expect(light(fade).allSatisfy { $0 >= 0 && $0 <= 1.0001 }) }
    }
}
