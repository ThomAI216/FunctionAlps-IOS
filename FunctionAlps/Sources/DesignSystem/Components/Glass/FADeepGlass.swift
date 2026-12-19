import SwiftUI

/// The "light, deeper glass" card (owner, 2026-12-19): a white gradient over a thin material, a bright rim, an inner
/// top highlight and a mint glow along the bottom edge. No nested Liquid Glass; the depth is drawn, not refracted.
struct FADeepGlass: ViewModifier {
    var cornerRadius: CGFloat = 28
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background { surface(shape) }
            .overlay { rim(shape) }
            .shadow(color: FAColor.forestDark.opacity(0.28), radius: 22, y: 18)
            .shadow(color: FAColor.forestDark.opacity(0.06), radius: 3, y: 2)
    }

    @ViewBuilder
    private func surface(_ shape: RoundedRectangle) -> some View {
        if reduceTransparency {
            shape.fill(FAColor.warm)
        } else {
            ZStack {
                shape.fill(.ultraThinMaterial)
                shape.fill(LinearGradient(colors: [Color.white.opacity(0.66), Color.white.opacity(0.30)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
                // Inner top highlight.
                shape.fill(LinearGradient(stops: [.init(color: Color.white.opacity(0.35), location: 0),
                                                  .init(color: Color.white.opacity(0), location: 0.30)],
                                          startPoint: .top, endPoint: .bottom))
                // Mint glow along the bottom edge.
                GeometryReader { geo in
                    Ellipse()
                        .fill(RadialGradient(colors: [Color(hex: 0x96D6BE, opacity: 0.5), Color(hex: 0x96D6BE, opacity: 0)],
                                             center: .center, startRadius: 0, endRadius: geo.size.width * 0.5))
                        .frame(width: geo.size.width * 1.1, height: geo.size.height * 0.7)
                        .position(x: geo.size.width / 2, y: geo.size.height)
                }
                .clipShape(shape)
            }
        }
    }

    private func rim(_ shape: RoundedRectangle) -> some View {
        shape
            .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.95), Color.white.opacity(0.45)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            .allowsHitTesting(false)
    }
}

/// The deep forest card: forest → forest-dark at 150°, a soft green highlight at the top-left, a faint rim.
struct FAHeroGlass: ViewModifier {
    var cornerRadius: CGFloat = 30

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background {
                ZStack {
                    shape.fill(LinearGradient(colors: [FAColor.forest, FAColor.forestDark],
                                              startPoint: UnitPoint(x: 0.25, y: 0), endPoint: UnitPoint(x: 0.75, y: 1)))
                    GeometryReader { geo in
                        Circle()
                            .fill(RadialGradient(colors: [Color(hex: 0x78C896, opacity: 0.35), Color(hex: 0x78C896, opacity: 0)],
                                                 center: .center, startRadius: 0, endRadius: geo.size.width * 0.5))
                            .frame(width: geo.size.width, height: geo.size.width)
                            .position(x: geo.size.width * 0.1, y: geo.size.height * 0.05)
                    }
                    .clipShape(shape)
                    shape.fill(LinearGradient(stops: [.init(color: Color.white.opacity(0.25), location: 0),
                                                      .init(color: Color.white.opacity(0), location: 0.2)],
                                              startPoint: .top, endPoint: .bottom))
                }
            }
            .overlay { shape.strokeBorder(Color.white.opacity(0.18), lineWidth: 1).allowsHitTesting(false) }
            .shadow(color: FAColor.forestDark.opacity(0.35), radius: 24, y: 16)
    }
}

extension View {
    func faDeepGlass(cornerRadius: CGFloat = 28) -> some View {
        modifier(FADeepGlass(cornerRadius: cornerRadius))
    }

    func faHeroGlass(cornerRadius: CGFloat = 30) -> some View {
        modifier(FAHeroGlass(cornerRadius: cornerRadius))
    }
}
