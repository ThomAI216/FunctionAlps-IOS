import SwiftUI
import UIKit

/// The pictures that are on the screen or a slide away, read and unpacked off the main thread. Every other one is let go.
@MainActor
@Observable
final class DrinkPictures {
    private(set) var images: [String: UIImage] = [:]
    @ObservationIgnored private var wanted: Set<String> = []
    @ObservationIgnored private var reading: Set<String> = []

    /// The first one first, and only then the others: the drink in the middle does not wait for its neighbours, nor for its other levels.
    func want(_ files: [String]) {
        wanted = Set(files)
        if images.contains(where: { !wanted.contains($0.key) }) { images = images.filter { wanted.contains($0.key) } }
        let missing = files.filter { images[$0] == nil && !reading.contains($0) }
        guard let first = missing.first else { return }
        reading.formUnion(missing)
        Task {
            await take(first)
            for file in missing.dropFirst() { Task { await take(file) } }
        }
    }

    private func take(_ file: String) async {
        let image = wanted.contains(file) ? await Self.read(file) : nil
        reading.remove(file)
        if let image, wanted.contains(file) { images[file] = image }
    }

    private nonisolated static func read(_ file: String) async -> UIImage? {
        guard let path = Bundle.main.path(forResource: file, ofType: "webp"), let image = UIImage(contentsOfFile: path) else { return nil }
        return await image.byPreparingForDisplay() ?? image
    }
}

/// One drink in its vessel at a level: always one picture, the nearest. Under the finger the next one comes over it in a tenth of a second.
struct DrinkPicture: View {
    let look: DrinkLooks.Look
    let place: Double
    let images: [String: UIImage]
    /// The whole picture's height.
    let height: CGFloat

    /// The one before stays whole until the new one covers it, then it is gone: the glass never turns pale between two.
    private static var step: AnyTransition { .asymmetric(insertion: .opacity, removal: .opacity.animation(.linear(duration: 0.01).delay(0.1))) }

    var body: some View {
        let picture = look.nearest(place) { images[$0.file] != nil }
        ZStack {
            if let picture, let image = images[picture.file] {
                shadow
                Image(uiImage: image).resizable().id(picture.file).transition(Self.step)
            }
        }
        .animation(.linear(duration: 0.1), value: picture?.file)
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
}
