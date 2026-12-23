import SwiftUI

/// The tide under the score of Trends: put it under the ring so that its upper edge only just touches it, in the middle of the
/// screen: it reaches both edges by itself. It has faded out at its lower edge. The fainter tides further down the page come with `.livingGround(.trends)`.
struct LivingTide: View {
    var height: CGFloat = CGFloat(LivingSea.scoreHeight)

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            // Out to the edges of the screen, whatever margins it stands in.
            .overlay {
                LivingSeaView(seed: 0, returning: false, strength: 1, tall: LivingSea.scoreHeight)
                    .frame(width: UIScreen.main.bounds.width, height: height)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
