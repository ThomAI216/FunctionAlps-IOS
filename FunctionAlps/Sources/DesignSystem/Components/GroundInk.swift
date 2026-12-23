import SwiftUI

// What stands on a page's own ground (owner, 2026-12-23: Trends navy, Food red into orange, the Library green). The pieces the pages share
// read the ground from the environment: on a cream page there is none, and they keep the look they have there.

extension LivingPage {
    /// The page's own dark colour: the glass under the clock, the depth of a pane, the shade behind small words.
    var deepTone: UInt32 {
        switch self {
        case .home: 0x0F1548
        case .trends: 0x0A1643
        case .library: 0x031A15
        case .food: 0x4C0F1E
        }
    }

    /// What the page sinks into under the bottom bar.
    var barTone: UInt32 {
        switch self {
        case .home: 0x0F1548
        case .trends: 0x14387B
        case .library: 0x0E422E
        case .food: 0x7D261F
        }
    }
}

private struct LivingPageKey: EnvironmentKey {
    static let defaultValue: LivingPage? = nil
}

extension EnvironmentValues {
    /// The ground this stands on; nil on the cream pages and in every sheet.
    var livingPage: LivingPage? {
        get { self[LivingPageKey.self] }
        set { self[LivingPageKey.self] = newValue }
    }

    var groundInk: GroundInk { GroundInk(page: livingPage) }
}

/// The inks of a piece that stands on cream and on a ground.
struct GroundInk: Equatable, Sendable {
    let page: LivingPage?

    var onDark: Bool { page?.dark ?? false }
    var ink: Color { page?.ink ?? HomeTheme.day.ink }
    var ink2: Color { onDark ? Color.white : HomeTheme.day.ink2 }
    var muted: Color { page?.muted ?? HomeTheme.day.muted }
    /// A way on, in words or as an arrow.
    var way: Color { onDark ? Color.white : HomeTheme.day.green }
    /// Faint marks: the user gives the strength.
    var tint: Color { onDark ? Color.white : HomeTheme.day.tint }
    var hairline: Color { onDark ? Color.white.opacity(0.2) : HomeTheme.day.ink.opacity(0.08) }
    var orb: FAOrbMark.Tone { onDark ? FAOrbMark.Tone.white : FAOrbMark.Tone.brand }
    /// Cards stand 12 points from the edges of a ground, words 20.
    var inset: CGFloat { onDark ? 8 : 0 }
}

/// How much of the page's dark colour lies under a glass pane.
enum PaneDepth {
    /// A chart near the top, where the ground is dark by itself.
    static let clear: Double = 0.3
    /// Small words anywhere on the page, also where the ground is at its lightest.
    static let deep: Double = 0.58

    /// The colour the eye sees through a pane: the ground, the dark under the glass, the white of the glass (`LivingPage.glass`).
    static func seen(over ground: SignalRGB, page: LivingPage, depth: Double) -> SignalRGB {
        let white = SignalRGB(r: 1, g: 1, b: 1)
        return ground.mixed(with: SignalRGB(hex: page.deepTone), depth).mixed(with: white, page.dark ? 0.13 : 0.5)
    }
}

/// The glass pane with the page's own dark under it, so that small words read on it. On cream it is nothing.
private struct GroundPane: ViewModifier {
    let radius: CGFloat
    let depth: Double
    @Environment(\.livingPage) private var page

    func body(content: Content) -> some View {
        if let page {
            content
                .groundGlass(page, radius: radius)
                .background { RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color(hex: page.deepTone, opacity: page.dark ? depth : 0)) }
        } else {
            content
        }
    }
}

/// Words straight on a ground: a soft shade of the page's own dark behind them, for where the ground is light.
private struct GroundShade: ViewModifier {
    @Environment(\.livingPage) private var page

    func body(content: Content) -> some View {
        if let page, page.dark {
            content.shadow(color: Color(hex: page.deepTone, opacity: 0.6), radius: 5)
        } else {
            content
        }
    }
}

extension View {
    /// Everything inside takes the inks of this ground.
    func stands(on page: LivingPage) -> some View { environment(\.livingPage, page) }

    /// On what a page on a ground opens as a sheet: a sheet keeps its own look.
    func offGround() -> some View { environment(\.livingPage, nil) }

    func groundPane(radius: CGFloat = 30, depth: Double = PaneDepth.deep) -> some View { modifier(GroundPane(radius: radius, depth: depth)) }

    func groundShade() -> some View { modifier(GroundShade()) }
}
