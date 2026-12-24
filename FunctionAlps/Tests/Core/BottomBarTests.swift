import CoreGraphics
import Testing
@testable import FunctionAlps

@Suite("Bottom bar")
struct BottomBarTests {
    /// From the smallest phone to the largest, and an iPad.
    private static let widths: [CGFloat] = [320, 375, 390, 393, 402, 430, 440, 834, 1032]

    @Test("The signs stand side by side from Orbi to the edge, wide enough for a finger")
    func layout() {
        for width in Self.widths {
            let layout = BarLayout(width: width)
            for place in BarLayout.Place.allCases {
                #expect(layout.wide(place) >= 44)
                #expect(abs(layout.x(place)) + layout.wide(place) / 2 <= width / 2)
            }
            // No dead ground: Orbi, the inner sign and the outer one touch.
            #expect(abs(layout.x(.right) - layout.inner / 2 - BarLayout.orbi / 2) < 0.01)
            #expect(abs((layout.x(.farRight) - layout.outer / 2) - (layout.x(.right) + layout.inner / 2)) < 0.01)
            #expect(layout.x(.left) == -layout.x(.right) && layout.x(.farLeft) == -layout.x(.farRight))
        }
    }

    @Test("The page has faded out before the signs, and its last card stands clear of the fade")
    func fade() {
        let signs: CGFloat = LivingFoot.middle + BarLayout.sign / 2 + 10
        #expect(LivingFoot.gone >= signs)
        #expect(LivingFoot.whole > LivingFoot.gone && FASpacing.navBarClearance >= LivingFoot.whole)
        #expect(FASpacing.tabBarInset >= LivingFoot.creamWhole)
        #expect(LivingFoot.creamWhole >= LivingFoot.middle + BarLayout.orbi / 2)
    }

    @Test("Every dot of the Library's orb is connected")
    func connected() {
        let reached = Set(ConnectedOrb.threads.flatMap { [$0.0, $0.1] })
        #expect(reached.count == ConnectedOrb.points.count)
    }
}
