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
                layer(around.low, 1)
                if let high = around.high { layer(high, around.share) }
            }
        }
        .frame(width: height * CGFloat(look.aspect), height: height)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func layer(_ picture: DrinkLooks.Picture, _ share: Double) -> some View {
        if let image = images[picture.file] {
            Image(uiImage: image).resizable().opacity(share).transition(.opacity)
        }
    }
}
