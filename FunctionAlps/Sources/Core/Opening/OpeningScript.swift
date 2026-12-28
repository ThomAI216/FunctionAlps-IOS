import Foundation

/// The app's opening (owner, 2026-12-28, approved moving mockup): loose dots gather into the weaving orb, the orb goes to Orbi's place and
/// asks, and Home puts itself together around it. Pure: the moments of each kind of opening, in seconds.
struct OpeningScript: Sendable, Equatable {
    enum Style: String, Sendable, CaseIterable {
        /// The first opening of a day ("First light"): the hour's light comes up around the orb, the mountain leaves its mist, the day's circle
        /// takes its colours, and only then Orbi asks.
        case light
        /// Any later start that day: the orb is already weaving.
        case back
        /// Signed in a moment ago: the sign-in page's orb goes over to Home.
        case crossing
        /// Reduce Motion or VoiceOver: a still orb, then Home.
        case fade
    }

    /// What of Home arrives by itself.
    enum Piece: Sendable, CaseIterable { case mountain, greeting, ring, cards, bar, ask, tell }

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
        case .light:
            OpeningScript(style: style, gather: Span(start: 0.9, length: 1.4), least: 1.5, orb: 262, uncover: Span(start: 0, length: 2),
                          tone: Span(start: 0.3, length: 0.9), glide: Span(start: 0.85, length: 1.05), end: 2.25, open: 1.6)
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
        case (.light, .mountain): Span(start: 0.5, length: 1.7)
        case (.light, .greeting): Span(start: 1.25, length: 0.8)
        case (.light, .ring): Span(start: 1.55, length: 0.7)
        case (.light, .cards): Span(start: 1.45, length: 0.9)
        case (.light, .bar): Span(start: 1.7, length: 0.7)
        // After the day's circle, and slowly: he takes his time.
        case (.light, .ask): Span(start: 3.6, length: 1.9)
        case (.light, .tell): Span(start: 5.1, length: 1)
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
        case (.back, .tell): Span(start: 0.93, length: 0.8)
        case (.crossing, .tell): Span(start: 1.8, length: 1)
        case (.fade, _): Span(start: 0, length: 0.1)
        }
    }

    /// Seconds after the landing when the wave starts across the day's circle: the card stands by then, all of it still grey.
    var circle: Double? { style == .light ? 2.2 : nil }

    // MARK: Which one

    /// `lastDay`: the day the long opening was last shown, `YYYY-MM-DD`.
    static func style(today: String, lastDay: String?, still: Bool, largeText: Bool) -> Style {
        if still { return .fade }
        // With very large words Home's top is another shape, and the day stands far below.
        if largeText { return .back }
        return lastDay == today ? .back : .light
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
