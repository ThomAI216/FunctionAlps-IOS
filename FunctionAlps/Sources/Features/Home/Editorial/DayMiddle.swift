import SwiftUI

/// What stands in the middle of the day's circle: the drawing of the moment, or Orbi when nothing is due. `size`: the circle's free middle.
struct DayMiddle: View {
    let art: FineArtKind?
    let size: CGFloat

    var body: some View {
        Group {
            if let art {
                // The night's and the digestion's drawings lie flat.
                FineArt(art).frame(width: size * 0.7, height: size * (art == .sleep || art == .gut ? 0.38 : 0.64))
            } else {
                FAOrbMark(size: size * 0.6, tone: .white)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
