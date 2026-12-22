import SwiftUI

/// Home's three deep cards, the same day and night: the actions in green, the food in warm black, the workout from navy to orange.
struct HomeDeepCard: ViewModifier {
    enum Look { case actions, food, workout }
    let look: Look

    private struct Glow { let color: UInt32; let alpha: Double; let x: Double; let y: Double; let w: Double; let h: Double }

    private var ground: LinearGradient {
        switch look {
        case .actions: LinearGradient(colors: [Color(hex: 0x173F3A), Color(hex: 0x1F5138), Color(hex: 0x37714A)], startPoint: UnitPoint(x: 0.4, y: 0), endPoint: UnitPoint(x: 0.6, y: 1))
        case .food: LinearGradient(colors: [Color(hex: 0x1A1815), Color(hex: 0x2E2A20)], startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8))
        case .workout: LinearGradient(colors: [Color(hex: 0x1C2434), Color(hex: 0x3A3440)], startPoint: UnitPoint(x: 0.1, y: 0), endPoint: UnitPoint(x: 0.9, y: 1))
        }
    }

    private var glows: [Glow] {
        switch look {
        case .actions: [Glow(color: 0x96C478, alpha: 0.5, x: 0.88, y: 0.96, w: 0.92, h: 1.2), Glow(color: 0x3C8C8C, alpha: 0.42, x: 0.14, y: 0.08, w: 1, h: 1.2)]
        case .food: [Glow(color: 0x78603A, alpha: 0.5, x: 0.96, y: 0.04, w: 1, h: 1.4), Glow(color: 0x465C36, alpha: 0.55, x: 0.84, y: 1, w: 1, h: 1.2)]
        case .workout: [Glow(color: 0xF4742C, alpha: 0.75, x: 0.92, y: 0.9, w: 0.88, h: 1.6), Glow(color: 0x6078AA, alpha: 0.5, x: 0.4, y: 0, w: 1, h: 1.2)]
        }
    }

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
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
            .clipShape(shape)
            .contentShape(shape)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.34), Color.white.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            }
    }
}
