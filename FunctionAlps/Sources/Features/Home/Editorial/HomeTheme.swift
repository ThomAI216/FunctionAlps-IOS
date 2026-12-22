import SwiftUI

/// Home's two looks (approved mockup, 2026-12-22): cream and sage by day, near-black in the evening.
struct HomeTheme: Equatable, Sendable {
    let dark: Bool

    static let day = HomeTheme(dark: false)
    static let night = HomeTheme(dark: true)

    var ink: Color { dark ? Color(hex: 0xF6F4EE) : Color(hex: 0x1A1A16) }
    var ink2: Color { dark ? Color(hex: 0xDCE3DD) : Color(hex: 0x2A3B34) }
    var muted: Color { dark ? Color(hex: 0xA7B0AA) : Color(hex: 0x4F5A54) }
    var green: Color { dark ? Color(hex: 0xA9DDB6) : Color(hex: 0x2E5438) }
    var button: Color { dark ? Color(hex: 0x3B774D) : Color(hex: 0x2E5438) }
    var play: Color { dark ? Color(hex: 0x3B774D) : Color(hex: 0x1A1A16) }
    var streak: Color { dark ? Color(hex: 0xF5B27A) : Color(hex: 0x77542B) }
    var tint: Color { dark ? Color(hex: 0xC4DECC) : Color(hex: 0x2E5438) }
    var sheetTop: Color { dark ? Color(hex: 0x101214) : Color(hex: 0xFAF7F2) }
    var sheetBottom: Color { dark ? Color(hex: 0x07080A) : Color(hex: 0xEAF2EC) }
    var chip: Color { Color.white.opacity(dark ? 0.07 : 0.8) }
    var pill: Color { dark ? Color(hex: 0x22252A, opacity: 0.94) : Color.white.opacity(0.94) }
    var statPill: Color { dark ? Color(hex: 0x16181C, opacity: 0.72) : Color.white.opacity(0.86) }

    /// A signal's line, from → to; the lines on the page keep their good colours, the ring and sliders follow the answer.
    func line(_ kind: SignalKind) -> (from: Color, to: Color, middle: Double) {
        switch kind {
        case .sleep: dark ? (Color(hex: 0x5F83FF), Color(hex: 0xC08BFF), 0.6) : (Color(hex: 0x2C55CC), Color(hex: 0x9B5FE0), 0.6)
        case .mood: dark ? (Color(hex: 0x9273FF), Color(hex: 0xFF7DB6), 0.6) : (Color(hex: 0x6A48D8), Color(hex: 0xEE4F96), 0.6)
        case .energy: dark ? (Color(hex: 0xFF7A2E), Color(hex: 0xFFD647), 0.34) : (Color(hex: 0xE4520C), Color(hex: 0xF7B614), 0.34)
        case .focus: dark ? (Color(hex: 0x7F92FF), Color(hex: 0xFF9448), 0.6) : (Color(hex: 0x4C62C4), Color(hex: 0xF5742A), 0.6)
        case .digestion: dark ? (Color(hex: 0x5FD69A), Color(hex: 0xFFB25A), 1) : (Color(hex: 0x2F9A6C), Color(hex: 0xF09A3C), 1)
        }
    }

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

/// Says whether a view is near the screen, so a moving drawing rests while it is scrolled away.
struct OnScreenModifier: ViewModifier {
    @Binding var visible: Bool

    func body(content: Content) -> some View {
        content.onGeometryChange(for: Bool.self) { proxy in
            let frame = proxy.frame(in: .global)
            return frame.maxY > -40 && frame.minY < 1100
        } action: { near in
            visible = near
        }
    }
}

/// The words the page writes for the five signals.
enum SignalText {
    static func title(_ kind: SignalKind) -> String {
        switch kind {
        case .sleep: String(localized: "trends.signal.sleep", defaultValue: "Sleep")
        case .mood: String(localized: "trends.signal.mood", defaultValue: "Mood")
        case .energy: String(localized: "trends.signal.energy", defaultValue: "Energy")
        case .focus: String(localized: "trends.signal.focus", defaultValue: "Focus")
        case .digestion: String(localized: "trends.signal.digestion", defaultValue: "Digestion")
        }
    }

    /// The word for an answer of 1…10: the check-in sliders' own words, five per signal.
    static func word(_ kind: SignalKind, _ value: Int) -> String {
        let words: [String]
        switch kind {
        case .sleep:
            words = [String(localized: "w.wrecked", defaultValue: "Wrecked"), String(localized: "w.groggy", defaultValue: "Groggy"), okay,
                     String(localized: "w.rested", defaultValue: "Rested"), String(localized: "w.restored", defaultValue: "Restored")]
        case .mood:
            words = [low, String(localized: "w.down", defaultValue: "Down"), okay, good, String(localized: "w.bright", defaultValue: "Bright")]
        case .energy:
            words = [String(localized: "w.drained", defaultValue: "Drained"), low, String(localized: "w.steady", defaultValue: "Steady"), good,
                     String(localized: "w.buzzing", defaultValue: "Buzzing")]
        case .focus:
            words = [String(localized: "w.foggy", defaultValue: "Foggy"), String(localized: "w.hazy", defaultValue: "Hazy"), okay,
                     String(localized: "w.clear", defaultValue: "Clear"), String(localized: "w.sharp", defaultValue: "Sharp")]
        case .digestion:
            words = [String(localized: "w.upset", defaultValue: "Upset"), String(localized: "w.unsettled", defaultValue: "Unsettled"), okay, good,
                     String(localized: "w.settled", defaultValue: "Settled")]
        }
        return words[FeelingValues.wordIndex(value)]
    }

    static func feeling(_ average: Double) -> String {
        if average >= 8.5 { return String(localized: "feeling.w.great", defaultValue: "Great") }
        if average >= 7 { return String(localized: "feeling.w.good", defaultValue: "Good") }
        if average >= 5 { return String(localized: "feeling.w.okay", defaultValue: "Okay") }
        return String(localized: "feeling.w.low", defaultValue: "Low")
    }

    static func average(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }

    private static var okay: String { String(localized: "w.okay", defaultValue: "Okay") }
    private static var low: String { String(localized: "w.low", defaultValue: "Low") }
    private static var good: String { String(localized: "w.good", defaultValue: "Good") }
}
