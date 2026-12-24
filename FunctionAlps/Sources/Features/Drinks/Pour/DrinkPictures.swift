import SwiftUI
import UIKit

/// The pictures that are on the screen or a slide away, read and unpacked off the main thread. Every other one is let go.
@MainActor
@Observable
final class DrinkPictures {
    private(set) var images: [String: UIImage] = [:]
    @ObservationIgnored private var wanted: Set<String> = []
    @ObservationIgnored private var reading: Set<String> = []

    /// The first ones first: the drink in the middle does not wait for its neighbours.
    func want(_ files: [String]) {
        wanted = Set(files)
        if images.contains(where: { !wanted.contains($0.key) }) { images = images.filter { wanted.contains($0.key) } }
        for file in files where images[file] == nil && !reading.contains(file) {
            reading.insert(file)
            Task {
                let image = await Self.read(file)
                reading.remove(file)
                if let image, wanted.contains(file) { images[file] = image }
            }
        }
    }

    private nonisolated static func read(_ file: String) async -> UIImage? {
        guard let path = Bundle.main.path(forResource: file, ofType: "webp"), let image = UIImage(contentsOfFile: path) else { return nil }
        return await image.byPreparingForDisplay() ?? image
    }
}

/// One drink in its vessel at a level: two pictures laid over each other while the finger is between them.
struct DrinkPicture: View {
    let look: DrinkLooks.Look
    let place: Double
    let images: [String: UIImage]
    /// The whole picture's height.
    let height: CGFloat

    var body: some View {
        ZStack {
            if let around = look.around(place) {
                if images[around.low.file] != nil { shadow }
                layer(around.low, 1)
                if let high = around.high { layer(high, around.share) }
            }
        }
        .frame(width: height * CGFloat(look.aspect), height: height)
        .accessibilityHidden(true)
    }

    /// The renders come without one: a soft contact shadow under the foot, so that the glass stands and does not float.
    private var shadow: some View {
        let wide: CGFloat = height * CGFloat(look.half) * 2.7
        return Ellipse()
            .fill(EllipticalGradient(colors: [Color.black.opacity(0.42), Color.black.opacity(0.16), Color.black.opacity(0)], center: .center))
            .frame(width: wide, height: wide * 0.3)
            .offset(y: height * CGFloat(look.base - 0.515))
    }

    @ViewBuilder
    private func layer(_ picture: DrinkLooks.Picture, _ share: Double) -> some View {
        if let image = images[picture.file] {
            Image(uiImage: image).resizable().opacity(share).transition(.opacity)
        }
    }
}
