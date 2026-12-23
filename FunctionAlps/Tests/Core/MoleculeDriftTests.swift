import Foundation
import Testing
@testable import FunctionAlps

/// The floating molecules: all of them there, inside the field, clear of each other and of the words, and the same each time.
@Suite("Molecule drift")
struct MoleculeDriftTests {
    private typealias Layout = MoleculeDriftLayout

    private static let casts: [MoleculeDriftCast] = [.everything, .group(.vitamins), .group(.minerals), .group(.fattyAcids), .family(.aminoAcids), .family(.carotenoids), .family(.compounds), .family(.carbs), .family(.fats)]

    private func field(_ width: Double) -> Layout.Field {
        let size = CGSize(width: width, height: 410)
        let title = CGRect(x: 0, y: 44, width: width * 0.86, height: 92)
        let number = CGRect(x: 0, y: 366, width: width * 0.6, height: 44)
        return Layout.Field(size: size, clear: CGRect(x: 4, y: 140, width: width - 8, height: 220), words: [title, number])
    }

    /// Stand-ins, so the layout is tested without the drawings: long chains and square tiles at every depth.
    private var mixed: [Layout.Item] {
        (0..<18).map { i in
            let depth: Layout.Depth = i < 4 ? .near : (i < 10 ? .mid : .far)
            let tile = i % 3 == 0
            return Layout.Item(key: "m\(i)", depth: depth, width: tile ? 0.44 : 1.05, aspect: tile ? 0.88 : 3.4, isElement: tile)
        }
    }

    @Test("Everything is placed, inside, and nothing touches anything else", arguments: [320.0, 375, 393, 440])
    func placed(width: Double) {
        let field = field(width)
        let spots = Layout.arrange(mixed, in: field)
        #expect(spots.count == mixed.count)
        for (i, spot) in spots.enumerated() {
            let own = Layout.circles(spot)
            for circle in own {
                #expect(Double(circle.center.x) - circle.radius >= 0 && Double(circle.center.x) + circle.radius <= width, "\(spot.key)")
                #expect(Double(circle.center.y) - circle.radius >= 0 && Double(circle.center.y) + circle.radius <= 410, "\(spot.key)")
                #expect(!field.words.contains { $0.contains(circle.center) }, "\(spot.key) runs under the words")
            }
            for other in spots.dropFirst(i + 1) {
                #expect(gap(own, Layout.circles(other)) >= spot.depth.reach + other.depth.reach, "\(spot.key) and \(other.key)")
            }
        }
        #expect(spots.filter { $0.depth == .near }.allSatisfy { field.clear.contains($0.center) })
        #expect(spots.allSatisfy { $0.opacity >= 0.25 && $0.opacity <= 0.72 })
    }

    @Test("The same field gives the same places")
    func repeatable() {
        #expect(Layout.arrange(mixed, in: field(393)) == Layout.arrange(mixed, in: field(393)))
    }

    @Test("No room, nobody, no crash")
    func empty() {
        #expect(Layout.arrange([], in: field(393)).isEmpty)
        #expect(Layout.arrange(mixed, in: Layout.Field(size: .zero, clear: .zero)).isEmpty)
    }

    @Test("Each page floats all of its nutrients, and each drawing once")
    func casts() {
        // The first page floats something of every family: vitamins, minerals, omegas, amino acids, carotenoids, the other compounds.
        let every = MoleculeDriftCast.everything.items.map(\.key)
        #expect(every.count == 22 && Set(every).count == every.count)
        #expect(Set(every).isSuperset(of: ["folate", "iron", "epa", "tryptophan_g", "leucine_g", "beta_carotene_mcg", "lycopene_mcg", "caffeine_mg", "betaine_mg"]))
        for group in NutrientCatalog.GroupKey.allCases {
            let keys = MoleculeDriftCast.group(group).items.map(\.key)
            #expect(Set(keys) == Set(NutrientCatalog.nutrients(in: group).map(\.key)).subtracting(["omega3"]))
            #expect(Set(keys).count == keys.count)
        }
        for cast in Self.casts {
            #expect(Layout.arrange(cast.items, in: field(320)).count == cast.items.count)
        }
    }

    private func gap(_ a: [(center: CGPoint, radius: Double)], _ b: [(center: CGPoint, radius: Double)]) -> Double {
        var least = Double.greatestFiniteMagnitude
        for p in a {
            for q in b {
                let dx = Double(p.center.x - q.center.x), dy = Double(p.center.y - q.center.y)
                least = min(least, (dx * dx + dy * dy).squareRoot() - p.radius - q.radius)
            }
        }
        return least
    }
}

@MainActor
@Suite("Old links")
struct OldLinkTests {
    /// The scores page was removed on 2026-12-23; notifications sent before still carry its link.
    @Test("functionalps://scores opens Trends")
    func scores() throws {
        let router = AppRouter()
        router.open(try #require(URL(string: "functionalps://scores")))
        #expect(router.tab == .trends && router.trendsPath.isEmpty)
    }

    @Test("A supplement's pill lets out many: small ones in the room that is left, none on another, only what is in it")
    func crowd() {
        for cast in [MoleculeDriftCast.supplements(["magnesium", "omega3", "vitamin_d3"]), .inside(["magnesium", "vitamin_c"])] {
            let main = Layout.arrange(cast.items, in: field(393))
            let small = Layout.sprinkle(cast.crowd, among: main, in: field(393))
            #expect(main.count + small.count >= 26)
            let circles = (main + small).map { Layout.circles($0) }
            for (i, a) in circles.enumerated() {
                for b in circles.dropFirst(i + 1) {
                    #expect(!a.contains { one in b.contains { hypot(one.center.x - $0.center.x, one.center.y - $0.center.y) < one.radius + $0.radius } })
                }
            }
        }
        #expect(Set(MoleculeDriftCast.inside(["magnesium", "vitamin_c"]).crowd.map(\.key)) == ["magnesium", "vitamin_c"])
        #expect(MoleculeDriftCast.everything.crowd.isEmpty)
    }
}
