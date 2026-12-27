import SwiftUI

/// Home's two looks: light by day, dark from 17:24 until 5:30. When they change is the living ground's to say (`LivingPage.dark`).
struct HomeTheme: Equatable, Sendable {
    let dark: Bool

    static let day = HomeTheme(dark: false)
    static let night = HomeTheme(dark: true)

    static func on(_ page: LivingPage) -> HomeTheme { page.dark ? .night : .day }
    /// The look of this moment.
    static var now: HomeTheme { on(HomeClock.page()) }

    var ink: Color { dark ? Color(hex: 0xF6F4EE) : Color(hex: 0x1A1A16) }
    var ink2: Color { dark ? Color(hex: 0xDCE3DD) : Color(hex: 0x2A3B34) }
    var muted: Color { dark ? Color(hex: 0xA7B0AA) : Color(hex: 0x4F5A54) }
    var green: Color { dark ? Color(hex: 0xA9DDB6) : Color(hex: 0x2E5438) }
    /// A small button, a chosen chip. Never green (owner, 2026-12-27); the large ones are `LivingButtonStyle` and `ButtonGlass`.
    var button: Color { dark ? Color.white : Color(hex: 0x23231F) }
    /// Words and signs on `button`.
    var onButton: Color { dark ? Color(hex: 0x1A1A16) : Color.white }
    var play: Color { dark ? Color(hex: 0x3B774D) : Color(hex: 0x1A1A16) }
    var streak: Color { dark ? Color(hex: 0xF5B27A) : Color(hex: 0x77542B) }
    var tint: Color { dark ? Color(hex: 0xC4DECC) : Color(hex: 0x2E5438) }
    var sheetTop: Color { dark ? Color(hex: 0x101214) : Color(hex: 0xFAF7F2) }
    var sheetBottom: Color { dark ? Color(hex: 0x07080A) : Color(hex: 0xEAF2EC) }
    var chip: Color { Color.white.opacity(dark ? 0.07 : 0.8) }
    var pill: Color { dark ? Color(hex: 0x22252A, opacity: 0.94) : Color.white.opacity(0.94) }
    var statPill: Color { dark ? Color(hex: 0x16181C, opacity: 0.72) : Color.white.opacity(0.86) }

    func tone(_ kind: SignalKind, _ value: Int, light: Bool? = nil) -> (from: Color, to: Color) {
        let line = SignalPalette.line(kind, score: Double(value), light: light ?? dark)
        return (Color(line.from), Color(line.to))
    }
}

/// The page's one glass surface: a soft white pane by day, a lit charcoal one in the evening.
struct HomeGlass: ViewModifier {
    let theme: HomeTheme
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background {
                if theme.dark {
                    shape.fill(LinearGradient(colors: [Color(hex: 0x1B1E23), Color(hex: 0x121417)], startPoint: .topLeading, endPoint: .bottomTrailing))
                } else {
                    shape.fill(LinearGradient(colors: [Color.white.opacity(0.92), Color.white.opacity(0.58)], startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color.white.opacity(theme.dark ? 0.14 : 0.9), lineWidth: 1) }
            .shadow(color: Color(hex: 0x16301F, opacity: theme.dark ? 0 : 0.16), radius: 16, y: 10)
    }
}

/// Says whether a view is near the screen, so a moving drawing rests while it is scrolled away. The geometry speaks only when the answer
/// changes: a page that comes back stands where it stood, so the last answer is given again then. Without that, a drawing that puts
/// itself to rest in `onDisappear` stayed still after another tab or page, until it was scrolled away and back.
struct OnScreenModifier: ViewModifier {
    @Binding var visible: Bool
    /// The last answer; nil before the first.
    @State private var last: Bool?

    func body(content: Content) -> some View {
        content.onGeometryChange(for: Bool.self) { proxy in
            let frame = proxy.frame(in: .global)
            return frame.maxY > -40 && frame.minY < 1100
        } action: { near in
            last = near
            visible = near
        }
        .onAppear { if let last { visible = last } }
    }
}
