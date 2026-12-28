import SwiftUI

/// Home's deep cards, the same day and night: the planned meal in warm brown, the workout from navy to orange, the check-in as dawn or as
/// the night coming in.
struct HomeDeepCard: ViewModifier {
    enum Look { case recipe, workout, dawn, dusk }
    let look: Look

    private struct Glow { let color: UInt32; let alpha: Double; let x: Double; let y: Double; let w: Double; let h: Double }

    private var ground: LinearGradient {
        switch look {
        case .recipe: LinearGradient(stops: [.init(color: Color(hex: 0x1D1813), location: 0), .init(color: Color(hex: 0x2F261B), location: 0.6), .init(color: Color(hex: 0x3A3122), location: 1)], startPoint: UnitPoint(x: 0.4, y: 0), endPoint: UnitPoint(x: 0.6, y: 1))
        case .workout: LinearGradient(colors: [Color(hex: 0x1C2434), Color(hex: 0x3A3440)], startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1))
        case .dawn: LinearGradient(colors: [Color(hex: 0x4A1E46), Color(hex: 0x8A2F48), Color(hex: 0xB4502E)], startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1))
        case .dusk: LinearGradient(colors: [Color(hex: 0x0E1338), Color(hex: 0x22266A), Color(hex: 0x43307E)], startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1))
        }
    }

    private var glows: [Glow] {
        switch look {
        case .recipe: [Glow(color: 0x966830, alpha: 0.55, x: 0.96, y: 0.08, w: 1.2, h: 1.2), Glow(color: 0x605C2C, alpha: 0.6, x: 0.88, y: 1.04, w: 1.24, h: 1.2), Glow(color: 0x70381A, alpha: 0.42, x: 0, y: 1, w: 1, h: 1.2)]
        case .workout: [Glow(color: 0xF4742C, alpha: 0.75, x: 0.92, y: 0.9, w: 0.88, h: 1.6), Glow(color: 0x6078AA, alpha: 0.5, x: 0.4, y: 0, w: 1, h: 1.2)]
        case .dawn: [Glow(color: 0xFF9A3C, alpha: 0.6, x: 0.86, y: 0.24, w: 0.9, h: 1.1), Glow(color: 0x6A2A78, alpha: 0.5, x: 0, y: 1, w: 1, h: 1.1)]
        case .dusk: [Glow(color: 0x8C6CFF, alpha: 0.55, x: 0.86, y: 0.24, w: 0.9, h: 1.1), Glow(color: 0x1C5AA8, alpha: 0.45, x: 0, y: 1, w: 1, h: 1.1)]
        }
    }

    func body(content: Content) -> some View {
        content
            .foregroundStyle(Color.white)
            .background {
                ground.overlay {
                    GeometryReader { geo in
                        ForEach(Array(glows.enumerated()), id: \.offset) { _, glow in
                            EllipticalGradient(colors: [Color(hex: glow.color, opacity: glow.alpha), Color(hex: glow.color, opacity: 0)], center: .center)
                                .frame(width: geo.size.width * glow.w, height: geo.size.height * glow.h)
                                .position(x: geo.size.width * glow.x, y: geo.size.height * glow.y)
                        }
                    }
                }
                .clipped()
                // Clipping hides the glows outside the card but they still take touches: they covered the bottom of the card above.
                .allowsHitTesting(false)
            }
            .modifier(DeepCardRim())
    }
}

/// The round corners and the light rim of a deep card.
struct DeepCardRim: ViewModifier {
    var radius: CGFloat = 36

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .clipShape(shape)
            .contentShape(shape)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.34), Color.white.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}
