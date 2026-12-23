import SwiftUI

/// The moving tide of points under the score's ring, its highest crest at the top of its frame. A stand-in: the ground's own file replaces it.
struct LivingTide: View {
    var height: CGFloat

    var body: some View {
        Color.clear.frame(height: height).allowsHitTesting(false).accessibilityHidden(true)
    }
}
