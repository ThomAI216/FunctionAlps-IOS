import SwiftUI

/// The tide under the score of Trends: put it under the ring so that its upper edge only just touches it, across the whole width of the
/// screen. It has faded out at its lower edge. The fainter tides further down the page come with `.livingGround(.trends)`.
struct LivingTide: View {
    var height: CGFloat = CGFloat(LivingSea.scoreHeight)

    var body: some View {
        LivingSeaView(seed: 0, returning: false, strength: 1, tall: LivingSea.scoreHeight)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
