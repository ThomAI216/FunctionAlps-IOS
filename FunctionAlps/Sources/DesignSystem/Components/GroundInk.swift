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

/// How much dark lies under a glass pane, so that small words read on it anywhere on the page, also where the ground is at its lightest.
enum PaneDepth {
    /// Of the page's own dark colour.
    static let deep: Double = 0.58
    /// Of a neutral grey, a touch deeper: things in several colours stand out on it, on the red of Food as on the blue of Trends.
    static let grey: Double = 0.7
    static let greyTone: UInt32 = 0x24262B

    static func tone(_ page: LivingPage, grey: Bool) -> UInt32 { grey ? greyTone : page.deepTone }
    static func share(grey: Bool) -> Double { grey ? Self.grey : deep }

    /// The colour the eye sees through a pane: the ground, the dark under the glass, the white of the glass (`LivingPage.glass`).
    static func seen(over ground: SignalRGB, page: LivingPage, grey: Bool = false) -> SignalRGB {
        let white = SignalRGB(r: 1, g: 1, b: 1)
        return ground.mixed(with: SignalRGB(hex: tone(page, grey: grey)), share(grey: grey)).mixed(with: white, page.dark ? 0.13 : 0.5)
    }
}

/// The glass pane with the page's own dark, or a neutral grey, under it, so that small words read on it. On cream it is nothing.
private struct GroundPane: ViewModifier {
    let radius: CGFloat
    let grey: Bool
    @Environment(\.livingPage) private var page

    func body(content: Content) -> some View {
        if let page {
            content
                .groundGlass(page, radius: radius)
                .background {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Color(hex: PaneDepth.tone(page, grey: grey), opacity: page.dark ? PaneDepth.share(grey: grey) : 0))
                }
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

    func groundPane(radius: CGFloat = 30, grey: Bool = false) -> some View { modifier(GroundPane(radius: radius, grey: grey)) }

    func groundShade() -> some View { modifier(GroundShade()) }
}
