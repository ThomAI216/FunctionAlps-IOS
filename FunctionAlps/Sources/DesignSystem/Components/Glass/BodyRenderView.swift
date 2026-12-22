import SwiftUI
import UIKit

/// The rendered anatomy (`WorkoutBodyFigure`) on a soft white glow, named for VoiceOver.
struct BodyRenderView: View {
    let side: BodySide
    let primary: [String]
    let secondary: [String]

    init(side: BodySide, primary: [String], secondary: [String]) {
        self.side = side
        self.primary = primary
        self.secondary = secondary
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.white.opacity(0.7), Color.white.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: 160))
            WorkoutBodyFigure(side: side, primary: primary, secondary: secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let sideName = side == .front
            ? String(localized: "body.render.front", defaultValue: "front")
            : String(localized: "body.render.back", defaultValue: "back")
        let names = primary.map(BodyMap.label).joined(separator: ", ")
        return String(localized: "body.render.label", defaultValue: "Body, \(sideName), highlighted: \(names)")
    }
}
