import CoreGraphics
import Foundation

/// "How it connects", as numbers: this signal in the middle, the others around it, and one thread per connection of the
/// content, running the way the influence goes. A signal linked both ways gets two threads, bent to opposite sides.
/// Drawn on a card 350 wide; the view scales it.
struct SignalWeb: Equatable, Sendable {
    static let width: CGFloat = 350

    struct Node: Equatable, Sendable {
        let key: String
        let name: String
        let center: CGPoint
        /// Half the room its name takes.
        let half: CGSize
    }

    struct Thread: Equatable, Sendable {
        let from: String
        let to: String
        let label: String
        let evidence: SignalEvidence
        /// A quadratic curve; light travels from `start` to `end`.
        let start: CGPoint
        let control: CGPoint
        let end: CGPoint

        func point(_ t: CGFloat) -> CGPoint { SignalWeb.point(start, control, end, t) }
    }

    let size: CGSize
    let centre: Node
    let nodes: [Node]
    let threads: [Thread]

    /// Where the others stand, from the middle, clockwise from the top. Placed by hand: on a true circle the names beside the
    /// middle word leave no room for a thread.
    private static let five = [CGSize(width: 0, height: -148), CGSize(width: 112, height: -84), CGSize(width: 84, height: 122),
                               CGSize(width: -84, height: 122), CGSize(width: -112, height: -84)]
    private static let six = [CGSize(width: 0, height: -148), CGSize(width: 112, height: -78), CGSize(width: 112, height: 78),
                              CGSize(width: 0, height: 148), CGSize(width: -112, height: 78), CGSize(width: -112, height: -78)]

    static func name(_ key: String) -> String { SignalAboutKey(rawValue: key)?.nodeName ?? key.capitalized }

    static func make(centre key: String, connections: [SignalExplanation.Connection], name: (String) -> String = SignalWeb.name) -> SignalWeb {
        let ring = SignalAboutKey.signals.map(\.rawValue).filter { $0 != key }
        let middle = CGPoint(x: width / 2, y: 178)
        let word = name(key)
        let centre = Node(key: key, name: word, center: middle, half: CGSize(width: CGFloat(word.count) * (word.count > 9 ? 5.4 : 6.2) + 4, height: 16))
        let places = ring.count == 5 ? five : six
        var nodes: [Node] = []
        for (other, place) in zip(ring, places) {
            let title = name(other)
            let half = CGSize(width: CGFloat(title.count) * 4.4 + 5, height: 12)
            let edge: CGFloat = half.width + 10
            let x: CGFloat = middle.x + place.width
            let y: CGFloat = middle.y + place.height
            nodes.append(Node(key: other, name: title, center: CGPoint(x: min(width - edge, max(edge, x)), y: y), half: half))
        }
        var threads: [Thread] = []
        var seen = Set<String>()
        for connection in connections {
            guard let other = nodes.first(where: { $0.key == connection.to }) else { continue }
            let evidence: SignalEvidence = connection.evidence.isEmpty ? .moderate : SignalEvidence(raw: connection.evidence)
            let ways: [Bool] = connection.direction == "both" ? [true, false] : [connection.direction != "in"]
            for outward in ways where seen.insert("\(other.key)|\(outward)").inserted {
                threads.append(thread(centre, other, outward: outward, label: connection.label, evidence: evidence))
            }
        }
        let bottom: CGFloat = (nodes.map { $0.center.y + $0.half.height }.max() ?? 300) + 18
        return SignalWeb(size: CGSize(width: width, height: bottom), centre: centre, nodes: nodes, threads: threads)
    }

    /// One sentence per thread for VoiceOver, where the picture cannot be seen.
    var summary: String { threads.map(sentence).joined(separator: ". ") }

    func sentence(_ thread: Thread) -> String {
        let from = thread.from == centre.key ? centre.name : nodes.first { $0.key == thread.from }?.name ?? thread.from
        let to = thread.to == centre.key ? centre.name : nodes.first { $0.key == thread.to }?.name ?? thread.to
        let line = String(localized: "signal.about.map.edge", defaultValue: "\(from) to \(to): \(thread.label)")
        return "\(line), \(thread.evidence.word)"
    }

    // MARK: Geometry

    static func point(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ t: CGFloat) -> CGPoint { blossom(a, b, c, t, t) }

    /// The curve's point for two parameters: equal, a point on it; different, the control point of the piece between them.
    private static func blossom(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint, _ s: CGFloat, _ t: CGFloat) -> CGPoint {
        let one: CGFloat = (1 - s) * (1 - t)
        let two: CGFloat = (1 - s) * t + s * (1 - t)
        let three: CGFloat = s * t
        return CGPoint(x: one * a.x + two * b.x + three * c.x, y: one * a.y + two * b.y + three * c.y)
    }

    private static func covers(_ node: Node, _ point: CGPoint, margin: CGFloat) -> Bool {
        abs(point.x - node.center.x) < node.half.width + margin && abs(point.y - node.center.y) < node.half.height + margin
    }

    /// From name to name, cut where it would run under either of them.
    private static func thread(_ centre: Node, _ other: Node, outward: Bool, label: String, evidence: SignalEvidence) -> Thread {
        let a = centre.center, c = other.center
        let dx: CGFloat = c.x - a.x, dy: CGFloat = c.y - a.y
        let bend: CGFloat = outward ? 0.17 : -0.17
        let b = CGPoint(x: (a.x + c.x) / 2 + dy * bend, y: (a.y + c.y) / 2 - dx * bend)
        let steps: [CGFloat] = (0...50).map { CGFloat($0) / 50 }
        let clear = steps.filter { t in
            let p = point(a, b, c, t)
            return !covers(centre, p, margin: 5) && !covers(other, p, margin: 7)
        }
        let from: CGFloat = clear.first ?? 0.3, to: CGFloat = max(clear.last ?? 0.7, from + 0.02)
        let near = blossom(a, b, c, from, from), control = blossom(a, b, c, from, to), far = blossom(a, b, c, to, to)
        return Thread(from: outward ? centre.key : other.key, to: outward ? other.key : centre.key, label: label, evidence: evidence,
                      start: outward ? near : far, control: control, end: outward ? far : near)
    }
}
