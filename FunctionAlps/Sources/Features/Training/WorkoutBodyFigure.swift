import SwiftUI
import UIKit

/// The rendered body without the glow `BodyRenderView` puts behind it: the base image of one side with the lit muscles
/// over it, the helping ones faded. For the dark hero and the exercise thumbnails. Purely decorative: the muscles are
/// named in text elsewhere. A missing image is skipped.
struct WorkoutBodyFigure: View {
    let side: BodySide
    let primary: [String]
    let secondary: [String]

    /// Width over height of the `body_<side>_<key>` images.
    static let aspect: CGFloat = 511.0 / 1100.0

    /// Where each muscle sits in those images, as a fraction of their height from the top.
    private static let heights: [String: CGFloat] = [
        "neck": 0.16, "traps": 0.23, "upper_back": 0.23, "front_delts": 0.23, "side_delts": 0.23, "rear_delts": 0.24,
        "chest": 0.26, "biceps": 0.3, "triceps": 0.3, "lower_back": 0.36, "lats": 0.35, "abs": 0.4, "obliques": 0.39,
        "abductors": 0.48, "glutes": 0.52, "hip_flexors": 0.52, "quads": 0.63, "forearms": 0.5, "adductors": 0.62,
        "hamstrings": 0.66, "calves": 0.81, "tibialis": 0.85,
    ]

    /// The middle of the lit muscles (the chest area when none is known).
    static func focus(_ muscles: [String]) -> CGFloat {
        let found: [CGFloat] = muscles.compactMap { heights[$0] }
        guard !found.isEmpty else { return 0.32 }
        return found.reduce(0, +) / CGFloat(found.count)
    }

    var body: some View {
        ZStack {
            layer("base", opacity: 1)
            ForEach(secondary, id: \.self) { layer($0, opacity: 0.45) }
            ForEach(primary, id: \.self) { layer($0, opacity: 1) }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func layer(_ key: String, opacity: Double) -> some View {
        if let image = FAMedia.image("body_\(side.rawValue)_\(key)") {
            Image(uiImage: image).resizable().scaledToFit().opacity(opacity)
        }
    }
}
