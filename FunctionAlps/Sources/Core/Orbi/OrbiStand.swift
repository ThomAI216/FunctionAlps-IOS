import Foundation

/// The page Orbi has: its size inside the safe area, and what the clock takes at the top.
struct OrbiRoom: Equatable, Sendable {
    let width: Double
    let height: Double
    /// The safe area over the page.
    let top: Double
    /// The whole screen, keyboard or not.
    let screen: Double
    /// Very large type: the words come first.
    var largeType = false
}

/// Where the one globe stands (owner, 2026-12-24: "bigger, really going up to the limit at the top"): at the upper edge of the screen, a little over it, as large
/// as the two buttons beside him allow. While something is open in the conversation he waits in the lower right corner.
enum OrbiStand: Equatable, Sendable {
    /// The opening, and while he listens or thinks.
    case full
    /// His sentence or his question alone.
    case words
    /// With cards under it.
    case cards
    /// They read further down, or write.
    case small
    /// The check-in just saved: its strokes go round him.
    case ring
    /// Something is open: small, lower right.
    case aside

    struct Spot: Equatable, Sendable {
        let size: Double
        /// His middle, in the page (the safe area's corner is 0, 0).
        let x: Double
        let y: Double
        /// The points reach this far from his middle.
        var reach: Double { size * OrbiStand.share }
    }

    /// The sphere's radius for a globe of size 1 (`FAOrbMath.radius / box`).
    static let share = 0.479
    /// How far he goes over the upper edge.
    static let beyond = 8.0
    /// The buttons: round, their size, from the side, from the top of the safe area.
    static let button = 44.0, side = 4.0, under = 4.0
    /// Between him and a button's 44 points; its sign keeps a margin of its own inside them.
    static let air = 0.0
    static let corner = 84.0

    /// The largest sphere that begins at the upper edge and touches neither button.
    static func largest(_ room: OrbiRoom) -> Double {
        let half = button / 2, gap = half + air
        let across = room.width / 2 - side - half
        let down = room.top + under + half + beyond
        let radius = (down * down + across * across - gap * gap) / (2 * (down + gap))
        return max(120, min(radius / share, room.width * 0.92, room.screen * 0.42))
    }

    func spot(in room: OrbiRoom) -> Spot {
        let middle = room.width / 2, most = Self.largest(room)
        func high(_ size: Double) -> Spot { Spot(size: size, x: middle, y: size * Self.share - Self.beyond - room.top) }
        switch self {
        case .full: return high(room.largeType ? min(most, 190) : most)
        case .words: return high(room.largeType ? min(most, 150) : most * 0.82)
        case .cards: return high(room.largeType ? min(most, 120) : max(150, min(212, most * 0.62)))
        case .ring:
            let outer = most * Self.share
            return Spot(size: outer * 1.24, x: middle, y: outer - Self.beyond - room.top)
        case .small: return Spot(size: 84, x: middle, y: Self.under + Self.button / 2)
        case .aside: return Spot(size: Self.corner, x: room.width - 12 - Self.corner / 2, y: room.height - 6 - Self.corner / 2)
        }
    }

    /// Where the words begin.
    func below(in room: OrbiRoom) -> Double {
        let spot = spot(in: room)
        switch self {
        case .ring: return spot.y + Self.largest(room) * Self.share + 14
        case .small, .aside: return Self.under + Self.button + 26
        case .full, .words, .cards: return max(Self.under + Self.button + 8, spot.y + spot.reach + 8)
        }
    }

    /// The turn on the page: large while nothing competes with him.
    static func standing(cards: Int, waiting: Bool, words: Int, photo: Bool, ring: Bool, fixed: Bool) -> OrbiStand {
        if ring { return .ring }
        if photo || fixed { return .cards }
        if waiting { return .full }
        return cards > 0 || words > 160 ? .cards : .words
    }

    /// How far the newest turn has moved from its place: he makes room once they read on, and comes back when they do. Nil = as he was.
    static func away(by distance: Double) -> Bool? {
        let far = abs(distance)
        return far > 56 ? true : far < 16 ? false : nil
    }
}
