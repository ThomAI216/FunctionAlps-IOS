import SwiftUI
import UIKit

/// The rendered anatomy: a base image per side, each secondary muscle over it at 45 %, each primary muscle at full
/// strength, on a soft white glow. Images are `body_<side>_base` and `body_<side>_<key>` in the bundled media
/// (`FAMedia`); a missing image is skipped, never a crash.
struct BodyRenderView: View {
    let side: BodySide
    let primary: [String]
    let secondary: [String]

    init(side: BodySide, primary: [String], secondary: [String]) {
        self.side = side
        self.primary = primary
        self.secondary = secondary
    }

    private func layer(_ key: String, opacity: Double) -> some View {
        Group {
            if let image = Self.load("body_\(side.rawValue)_\(key)") {
                Image(uiImage: image).resizable().scaledToFit().opacity(opacity)
            }
        }
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.white.opacity(0.7), Color.white.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: 160))
            layer("base", opacity: 1)
            ForEach(secondary, id: \.self) { layer($0, opacity: 0.45) }
            ForEach(primary, id: \.self) { layer($0, opacity: 1) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private static func load(_ name: String) -> UIImage? {
        FAMedia.image(name, ext: "webp") ?? FAMedia.image(name, ext: "png")
    }

    private var accessibilityText: String {
        let sideName = side == .front
            ? String(localized: "body.render.front", defaultValue: "front")
            : String(localized: "body.render.back", defaultValue: "back")
        let names = primary.map(BodyMap.label).joined(separator: ", ")
        return String(localized: "body.render.label", defaultValue: "Body, \(sideName), highlighted: \(names)")
    }
}
