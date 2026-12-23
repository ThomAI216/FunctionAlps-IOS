import SwiftUI

/// A product's picture, read through the member's own session from the private bucket. Without one, or until it is there, a small
/// white capsule on the blue of the supplements. Decorative: the name stands beside it.
struct ProductPhoto: View {
    let path: String?
    var size: CGFloat = 64
    @Environment(AppDependencies.self) private var dependencies
    @State private var url: URL?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        ZStack {
            capsule
            if let url {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.25))) { phase in
                    if let image = phase.image {
                        // Packs are photographed on white: the whole of it, never cropped.
                        image.resizable().scaledToFit().padding(size * 0.06).frame(width: size, height: size).background(Color.white)
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay { shape.strokeBorder(HomeTheme.day.ink.opacity(0.06), lineWidth: 1) }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: path) {
            url = nil
            guard let path = SupplementPageBlocks.trimmed(path) else { return }
            url = await dependencies.supplements.photoURL(path: path)
        }
    }

    private var capsule: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x0C5784), Color(hex: 0x117CA2)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Canvas { context, box in
                let length: Double = Double(box.width) * 0.56
                PillDrawing(PillOpening(center: CGPoint(x: box.width / 2, y: box.height / 2), length: length)).outline(in: context)
            }
        }
    }
}
