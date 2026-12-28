import Foundation

/// The app's opening (owner, 2026-12-28, approved moving mockup): loose dots gather into the weaving orb, the orb goes to Orbi's place and
/// asks, and Home puts itself together around it. Pure: the moments of each kind of opening, in seconds.
struct OpeningScript: Sendable, Equatable {
    enum Style: String, Sendable, CaseIterable {
        /// The first opening of a day: the mountain is built from dots.
        case dots
        /// Any later start that day: the orb is already weaving.
        case back
        /// Signed in a moment ago: the sign-in page's orb goes over to Home.
        case crossing
        /// Reduce Motion or VoiceOver: a still orb, then Home.
        case fade
    }

    /// What of Home arrives by itself.
    enum Piece: Sendable, CaseIterable { case mountain, greeting, ring, ask, cards, bar }

    /// From when, for how long.
    struct Span: Sendable, Equatable {
        let start: Double
        let length: Double
        func part(_ t: Double) -> Double { FineMath.clamp((t - start) / length) }
    }

    let style: Style
    /// Seconds from the opening's start.
    let gather: Span
    /// Home is never uncovered before this.
    let least: Double
    /// The orb's width before it goes to its place, on a screen 402 wide.
    let orb: Double

    // From here on: seconds since the landing began, which is when Home stood ready.
    let uncover: Span
    let tone: Span
    let glide: Span
    /// All is in place, the overlay goes.
    let end: Double
    /// From here a touch is for Home.
    let open: Double

    /// Longer than this and the overlay gives way to whatever is under it.
    static let longest: Double = 9

    static func of(_ style: Style) -> OpeningScript {
        switch style {
        case .dots:
            OpeningScript(style: style, gather: Span(start: 0.8, length: 1.3), least: 2.05, orb: 250, uncover: Span(start: 0, length: 1.9),
                          tone: Span(start: 0.35, length: 0.9), glide: Span(start: 0.95, length: 1), end: 3.65, open: 2.5)
        case .back:
            OpeningScript(style: style, gather: Span(start: -9, length: 0.1), least: 0.45, orb: 150, uncover: Span(start: 0, length: 0.5),
                          tone: Span(start: 0, length: 0.5), glide: Span(start: 0.03, length: 0.75), end: 1.7, open: 0.8)
        case .crossing:
            OpeningScript(style: style, gather: Span(start: -9, length: 0.1), least: 0.3, orb: 226, uncover: Span(start: 0.15, length: 0.5),
                          tone: Span(start: 0.5, length: 0.9), glide: Span(start: 0.3, length: 1.2), end: 2.6, open: 1.6)
        case .fade:
            OpeningScript(style: style, gather: Span(start: -9, length: 0.1), least: 0.3, orb: 150, uncover: Span(start: 0, length: 0.4),
                          tone: Span(start: 0, length: 0.4), glide: Span(start: 9, length: 1), end: 0.4, open: 0)
        }
    }

    /// When a piece of Home comes, and how long it takes.
    func arrival(_ piece: Piece) -> Span {
        switch (style, piece) {
        case (.dots, .mountain): Span(start: 1.25, length: 0.8)
        case (.dots, .greeting): Span(start: 1.75, length: 0.8)
        case (.dots, .ring): Span(start: 1.9, length: 0.7)
        case (.dots, .ask): Span(start: 1.65, length: 1)
        case (.dots, .cards): Span(start: 2, length: 0.5)
        case (.dots, .bar): Span(start: 1.65, length: 0.7)
        case (.back, .mountain): Span(start: 0, length: 0.5)
        case (.back, .greeting): Span(start: 0.28, length: 0.7)
        case (.back, .ring): Span(start: 0.43, length: 0.6)
        case (.back, .ask): Span(start: 0.43, length: 0.8)
        case (.back, .cards): Span(start: 0.38, length: 0.8)
        case (.back, .bar): Span(start: 0.38, length: 0.6)
        case (.crossing, .mountain): Span(start: 0, length: 0.1)
        case (.crossing, .greeting): Span(start: 1, length: 0.8)
        case (.crossing, .ring): Span(start: 1.25, length: 0.7)
        case (.crossing, .ask): Span(start: 1.3, length: 1)
        case (.crossing, .cards): Span(start: 1.15, length: 0.85)
        case (.crossing, .bar): Span(start: 1.3, length: 0.7)
        case (.fade, _): Span(start: 0, length: 0.1)
        }
    }

    // MARK: Which one

    /// `lastDay`: the day the long opening was last shown, `YYYY-MM-DD`.
    static func style(today: String, lastDay: String?, still: Bool, largeText: Bool) -> Style {
        if still { return .fade }
        // With very large words Home's top is another shape: the mountain is not built there.
        if largeText { return .back }
        return lastDay == today ? .back : .dots
    }

    /// What to do now, `since` seconds after the start.
    enum Step: Sendable, Equatable { case wait, land, giveWay, finish }

    /// `stands`: seconds since Home has been there with its content, nil before. `landed`: seconds since the landing began.
    func step(since: Double, stands: Double?, placed: Bool, landed: Double?) -> Step {
        if let landed { return landed >= end || landed < 0 ? .finish : .wait }
        if let stands, since >= least, placed || stands > 0.6 { return placed ? .land : .giveWay }
        return since > Self.longest || since < 0 ? .giveWay : .wait
    }
}
