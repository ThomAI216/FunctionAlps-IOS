import Testing
import UIKit
@testable import FunctionAlps

// The FAMark asset (the orb since 2026-12; the live views draw `FAOrbMark`) still ships as a square TEMPLATE image,
// so anything that tints it takes the colour asked for instead of its own pixels.
@Suite("Brand mark — the tintable FunctionAlps logo")
struct BrandMarkTests {
    @Test func theMarkShipsAsATemplateImage() throws {
        let mark = try #require(UIImage(named: "FAMark", in: Bundle(for: HabitsService.self), compatibleWith: nil))
        #expect(mark.renderingMode == .alwaysTemplate)
        #expect(mark.size.width == mark.size.height)   // square, so it sits centred in the round thumb
    }
}

// FAOrbMark draws the website's WaveLogo maths: the same dot count, back-to-front order, inside the box.
@Suite("Orb mark — the WaveLogo maths")
struct OrbMathTests {
    @Test func dotCountsMatchTheWebsite() {
        #expect(FAOrbMath.wave(t: FAOrbMath.t0, detail: .medium).count == 7 * 44)
        #expect(FAOrbMath.wave(t: FAOrbMath.t0, detail: .master).count == 11 * 80)
    }

    @Test func dotsAreDrawnBackToFront() {
        let dots = FAOrbMath.wave(t: 3.2)
        #expect(zip(dots, dots.dropFirst()).allSatisfy { $0.z <= $1.z })
    }

    @Test func dotsStayInsideTheBox() {
        for t in [FAOrbMath.t0, 1.0, 7.5] {
            for p in FAOrbMath.wave(t: t) {
                #expect(abs(p.x) + p.r <= FAOrbMath.box / 2)
                #expect(abs(p.y) + p.r <= FAOrbMath.box / 2)
                #expect(p.a >= 0.4 && p.a <= 1.0)
            }
        }
    }

    @Test func theOrbMoves() {
        #expect(FAOrbMath.wave(t: 1) != FAOrbMath.wave(t: 2))
    }
}
