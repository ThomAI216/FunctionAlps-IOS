import SwiftUI

/// The tide under the score of Trends: put it under the ring so that its upper edge only just touches it, in the middle of the
/// screen: it runs past both edges by itself. It has faded out at its lower edge. The fainter tides further down the page come with `.livingGround(.trends)`.
struct LivingTide: View {
    var height: CGFloat = CGFloat(LivingSea.scoreHeight)

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            // Past the edges of the screen, whatever margins it stands in and however wide the phone is.
            .overlay {
                LivingSeaView(seed: 0, returning: false, strength: 1, tall: LivingSea.scoreHeight)
                    .frame(width: UIScreen.main.bounds.width * CGFloat(1 + 2 * LivingSea.spill / LivingPlan.width), height: height)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
