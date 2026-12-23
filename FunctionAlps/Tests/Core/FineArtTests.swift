import Testing
@testable import FunctionAlps

// The pure maths under the orb drawings: the website's lattice, its seeds and the cube's quarter turns.
@Suite("Fine art — the orb maths")
struct FineArtTests {
    private func radius(_ p: SIMD3<Double>) -> Double {
        FineOrbMath.dot(p, p).squareRoot()
    }

    private func coordinates(_ p: SIMD3<Double>) -> [Double] {
        [p.x, p.y, p.z]
    }

    @Test func latticePointsLieOnTheUnitSphere() {
        #expect(FineOrbMath.lattice.count > 900)
        #expect(FineOrbMath.lattice.allSatisfy { abs(radius($0) - 1) < 1e-9 })
    }

    @Test func aQuarterTurnOfASliceKeepsTheRadius() {
        for move in 0..<12 {
            let turn = FineOrbMath.turn(move)
            for p in FineOrbMath.lattice where turn.contains(p) {
                let turned = turn.rotate(p, by: turn.direction * Double.pi / 2)
                #expect(abs(radius(turned) - radius(p)) < 1e-9)
            }
        }
    }

    @Test func everyMoveLandsBackOnTheLattice() {
        for move in 0..<12 {
            let turn = FineOrbMath.turn(move)
            let slice = FineOrbMath.lattice.indices.filter { turn.contains(FineOrbMath.lattice[$0]) }
            let plan = FineOrbMath.plans[move]
            #expect(plan.count == slice.count)
            let landed: Set<[Double]> = Set(plan.values.map(coordinates))
            let places: Set<[Double]> = Set(slice.map { coordinates(FineOrbMath.lattice[$0]) })
            #expect(landed == places)
        }
    }

    @Test func seedsAreTheSameEveryTime() {
        let count = FineOrbMath.lattice.count
        #expect(FineOrbMath.makeSeeds(count: count) == FineOrbMath.seeds)
        #expect(FineOrbMath.seeds.allSatisfy { $0.rr >= 0.5 && $0.rr <= 1.05 })
    }

    @Test func eachToolOfTheWebsiteKeepsOneAnchor() {
        #expect(FineOrbMath.anchors.count == 11)
    }
}
