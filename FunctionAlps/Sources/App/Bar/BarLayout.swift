import CoreGraphics

/// Where the signs of the bottom bar stand on a screen this wide: side by side from Orbi to the edge, no dead ground between them. The
/// outer two are wider: "Bibliothèque" is the longest name. Pure.
struct BarLayout: Equatable, Sendable {
    enum Place: CaseIterable, Sendable { case farLeft, left, right, farRight }

    static let orbi: CGFloat = 92
    static let sign: CGFloat = 36
    /// How tall a sign and its name are to the finger.
    static let target: CGFloat = 78
    /// How strong the names of the other pages are.
    static let faded: Double = 0.66

    let inner: CGFloat
    let outer: CGFloat

    init(width: CGFloat) {
        let room: CGFloat = max(0, width / 2 - Self.orbi / 2 - 4)
        inner = min(76, room * 0.46)
        outer = min(92, room * 0.54)
    }

    func wide(_ place: Place) -> CGFloat {
        switch place {
        case .farLeft, .farRight: outer
        case .left, .right: inner
        }
    }

    /// From the middle of the screen to the middle of the sign.
    func x(_ place: Place) -> CGFloat {
        let near: CGFloat = Self.orbi / 2 + inner / 2
        let far: CGFloat = Self.orbi / 2 + inner + outer / 2
        switch place {
        case .farLeft: return -far
        case .left: return -near
        case .right: return near
        case .farRight: return far
        }
    }
}
