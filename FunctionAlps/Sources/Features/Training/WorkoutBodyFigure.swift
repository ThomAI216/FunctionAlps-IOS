import SwiftUI
import UIKit

/// Draws a lit body into one image, once, away from the main thread: the base of one side with its layers over it
/// (`BodyLayers`). A page shows several bodies of up to a dozen layers each; kept flat they cost one image each.
actor BodyFigureStore {
    static let shared = BodyFigureStore()
    private let memory = NSCache<NSString, UIImage>()

    init() { memory.countLimit = 24 }

    func image(side: BodySide, layers: [BodyLayer]) -> UIImage? {
        let names = layers.map { $0.imageName(side) }
        let key = (side.rawValue + "|" + names.joined(separator: "|")) as NSString
        if let hit = memory.object(forKey: key) { return hit }
        guard let base = FAMedia.image("body_\(side.rawValue)_base") else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let size = CGSize(width: base.size.width * base.scale, height: base.size.height * base.scale)
        let flat = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            let rect = CGRect(origin: .zero, size: size)
            base.draw(in: rect)
            for name in names { FAMedia.image(name)?.draw(in: rect) }
        }
        memory.setObject(flat, forKey: key)
        return flat
    }
}

/// The rendered body, its main muscles in orange and the helping ones in a lighter tone, each outlined. The plain body
/// shows first and the muscles light up as soon as they are drawn. Purely decorative: the muscles are named in text
/// elsewhere. A missing image is skipped.
struct WorkoutBodyFigure: View {
    let side: BodySide
    let primary: [String]
    let secondary: [String]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit: UIImage?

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

    private var layers: [BodyLayer] { BodyLayers.layers(side, primary: primary, secondary: secondary) }

    var body: some View {
        let layers = self.layers
        ZStack {
            if let lit {
                Image(uiImage: lit).resizable().scaledToFit().transition(.opacity)
            } else if let base = FAMedia.image("body_\(side.rawValue)_base") {
                Image(uiImage: base).resizable().scaledToFit()
            }
        }
        .task(id: layers) {
            guard let image = await BodyFigureStore.shared.image(side: side, layers: layers), !Task.isCancelled else { return }
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.35)) { lit = image }
        }
        .accessibilityHidden(true)
    }
}

/// The whole body lit from the front, with its back standing a step behind: for a workout that works most of it.
struct WorkoutBodyPair: View {
    let light: WorkoutLight
    /// The front figure's height; the pair is about 0.73 of it wide.
    let height: CGFloat
    /// The back in front, the front a step behind.
    var turned = false

    static func width(for height: CGFloat) -> CGFloat { height * 0.73 }

    var body: some View {
        ZStack(alignment: .bottom) {
            figure(turned ? .front : .back, height: height * 0.87).opacity(0.5)
                .frame(maxWidth: .infinity, alignment: .leading)
            figure(turned ? .back : .front, height: height)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(width: Self.width(for: height), height: height)
    }

    private func figure(_ side: BodySide, height: CGFloat) -> some View {
        WorkoutBodyFigure(side: side, primary: light.primary, secondary: light.secondary)
            .frame(width: height * WorkoutBodyFigure.aspect, height: height)
    }
}
