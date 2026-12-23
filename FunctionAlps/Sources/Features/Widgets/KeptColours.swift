import SwiftUI
import UIKit
import WidgetKit

/// On a clear or tinted Home Screen the system paints a widget in one colour; a picture can keep its own. Everywhere else the drawing
/// stands as it is (the Lock Screen's `.vibrant` too).
struct KeptColours<Drawing: View>: View {
    private let size: CGSize
    private let drawing: Drawing

    @Environment(\.widgetRenderingMode) private var rendering
    @Environment(\.displayScale) private var displayScale

    init(size: CGSize, @ViewBuilder drawing: () -> Drawing) {
        self.size = size
        self.drawing = drawing()
    }

    var body: some View {
        if rendering == .accented, let picture = picture() {
            kept(picture)
        } else {
            drawing
        }
    }

    @ViewBuilder
    private func kept(_ picture: UIImage) -> some View {
        if #available(iOS 18.0, *) {
            Image(uiImage: picture)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: size.width, height: size.height)
        } else {
            drawing
        }
    }

    @MainActor
    private func picture() -> UIImage? {
        guard size.width > 1, size.height > 1 else { return nil }
        let renderer = ImageRenderer(content: drawing)
        renderer.scale = displayScale
        return renderer.uiImage
    }
}
