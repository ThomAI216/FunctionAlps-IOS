import CoreGraphics
import Foundation

/// One drawing step of a parsed SVG path, in the SVG's own coordinates. Everything is absolute and arcs are already
/// cubic curves, so the drawing code needs four cases only. Sendable (plain values), so parsed paths can sit in a
/// `static let` under Swift 6 strict concurrency; SwiftUI's `Path` is built from these at draw time.
enum PathSegment: Sendable, Equatable {
    case move(CGPoint)
    case line(CGPoint)
    case quad(control: CGPoint, to: CGPoint)
    case cubic(control1: CGPoint, control2: CGPoint, to: CGPoint)
    case close
}

/// A minimal SVG path-data parser: `M m L l H h V v C c S s Q q T t A a Z z`, implicit command repetition, the compact
/// number forms SVG optimisers write (`.5.3`, `-1.2-3`, `1e-3`) and arcs whose two flags are single digits with no
/// separator (`a1.71 1.71 0 012.89 1.12`). Pure and tested; it exists for the muscle map, whose artwork is path data.
enum SVGPath {
    static func parse(_ d: String) -> [PathSegment] {
        var scanner = Cursor(Array(d.unicodeScalars))
        var out: [PathSegment] = []
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        // The previous curve's control point, for the smooth commands S and T (nil when the last command was not a curve).
        var lastCubicControl: CGPoint?
        var lastQuadControl: CGPoint?
        var command: Character?

        while true {
            scanner.skipSeparators()
            if scanner.atEnd { break }
            if let c = scanner.peekCommand() {
                command = c
                scanner.advance()
            } else if command == nil {
                break   // numbers with no command: malformed, stop with what we have
            } else if command == "M" { command = "L" }
            else if command == "m" { command = "l" }
            // (any other command repeats implicitly)
            guard let cmd = command else { break }
            let relative = cmd.isLowercase
            let base = relative ? current : .zero

            switch cmd {
            case "M", "m":
                guard let x = scanner.number(), let y = scanner.number() else { return out }
                current = CGPoint(x: base.x + x, y: base.y + y)
                subpathStart = current
                out.append(.move(current))
                lastCubicControl = nil; lastQuadControl = nil
            case "L", "l":
                guard let x = scanner.number(), let y = scanner.number() else { return out }
                current = CGPoint(x: base.x + x, y: base.y + y)
                out.append(.line(current))
                lastCubicControl = nil; lastQuadControl = nil
            case "H", "h":
                guard let x = scanner.number() else { return out }
                current = CGPoint(x: base.x + x, y: current.y)
                out.append(.line(current))
                lastCubicControl = nil; lastQuadControl = nil
            case "V", "v":
                guard let y = scanner.number() else { return out }
                current = CGPoint(x: current.x, y: base.y + y)
                out.append(.line(current))
                lastCubicControl = nil; lastQuadControl = nil
            case "C", "c":
                guard let x1 = scanner.number(), let y1 = scanner.number(), let x2 = scanner.number(), let y2 = scanner.number(),
                      let x = scanner.number(), let y = scanner.number() else { return out }
                let c1 = CGPoint(x: base.x + x1, y: base.y + y1), c2 = CGPoint(x: base.x + x2, y: base.y + y2)
                current = CGPoint(x: base.x + x, y: base.y + y)
                out.append(.cubic(control1: c1, control2: c2, to: current))
                lastCubicControl = c2; lastQuadControl = nil
            case "S", "s":
                guard let x2 = scanner.number(), let y2 = scanner.number(), let x = scanner.number(), let y = scanner.number() else { return out }
                let c1 = lastCubicControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                let c2 = CGPoint(x: base.x + x2, y: base.y + y2)
                current = CGPoint(x: base.x + x, y: base.y + y)
                out.append(.cubic(control1: c1, control2: c2, to: current))
                lastCubicControl = c2; lastQuadControl = nil
            case "Q", "q":
                guard let x1 = scanner.number(), let y1 = scanner.number(), let x = scanner.number(), let y = scanner.number() else { return out }
                let c = CGPoint(x: base.x + x1, y: base.y + y1)
                current = CGPoint(x: base.x + x, y: base.y + y)
                out.append(.quad(control: c, to: current))
                lastQuadControl = c; lastCubicControl = nil
            case "T", "t":
                guard let x = scanner.number(), let y = scanner.number() else { return out }
                let c = lastQuadControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                current = CGPoint(x: base.x + x, y: base.y + y)
                out.append(.quad(control: c, to: current))
                lastQuadControl = c; lastCubicControl = nil
            case "A", "a":
                guard let rx = scanner.number(), let ry = scanner.number(), let rotation = scanner.number(),
                      let large = scanner.flag(), let sweep = scanner.flag(),
                      let x = scanner.number(), let y = scanner.number() else { return out }
                let end = CGPoint(x: base.x + x, y: base.y + y)
                out.append(contentsOf: arc(from: current, to: end, rx: rx, ry: ry, rotationDegrees: rotation, largeArc: large, sweep: sweep))
                current = end
                lastCubicControl = nil; lastQuadControl = nil
            case "Z", "z":
                out.append(.close)
                current = subpathStart
                lastCubicControl = nil; lastQuadControl = nil
                // Z takes no numbers: the next token must be a command (or numbers repeating nothing, which we stop on).
                scanner.skipSeparators()
                if !scanner.atEnd, scanner.peekCommand() == nil { return out }
            default:
                return out   // unknown command
            }
        }
        return out
    }

    /// An SVG elliptical arc as cubic Béziers (endpoint → centre parametrisation, SVG 1.1 §F.6.5), at most a quarter
    /// turn per curve. Degenerate arcs follow the spec: a zero radius is a straight line, equal endpoints draw nothing.
    static func arc(from p0: CGPoint, to p1: CGPoint, rx rxIn: Double, ry ryIn: Double, rotationDegrees: Double,
                    largeArc: Bool, sweep: Bool) -> [PathSegment] {
        if p0 == p1 { return [] }
        var rx = abs(rxIn), ry = abs(ryIn)
        if rx == 0 || ry == 0 { return [.line(p1)] }

        let phi = rotationDegrees * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (Double(p0.x) - Double(p1.x)) / 2, dy = (Double(p0.y) - Double(p1.y)) / 2
        let x1p = cosPhi * dx + sinPhi * dy
        let y1p = -sinPhi * dx + cosPhi * dy

        // Scale the radii up when they cannot span the endpoints.
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 {
            let s = lambda.squareRoot()
            rx *= s; ry *= s
        }

        let rx2 = rx * rx, ry2 = ry * ry
        let numerator = rx2 * ry2 - rx2 * y1p * y1p - ry2 * x1p * x1p
        let denominator = rx2 * y1p * y1p + ry2 * x1p * x1p
        var coefficient = denominator == 0 ? 0 : (numerator / denominator)
        if coefficient < 0 { coefficient = 0 }
        coefficient = coefficient.squareRoot()
        if largeArc == sweep { coefficient = -coefficient }
        let cxp = coefficient * (rx * y1p / ry)
        let cyp = coefficient * (-(ry * x1p) / rx)

        let cx = cosPhi * cxp - sinPhi * cyp + (Double(p0.x) + Double(p1.x)) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (Double(p0.y) + Double(p1.y)) / 2

        func angle(_ ux: Double, _ uy: Double, _ vx: Double, _ vy: Double) -> Double {
            let dot = ux * vx + uy * vy
            let len = (ux * ux + uy * uy).squareRoot() * (vx * vx + vy * vy).squareRoot()
            var a = acos(max(-1, min(1, len == 0 ? 1 : dot / len)))
            if ux * vy - uy * vx < 0 { a = -a }
            return a
        }
        let theta1 = angle(1, 0, (x1p - cxp) / rx, (y1p - cyp) / ry)
        var delta = angle((x1p - cxp) / rx, (y1p - cyp) / ry, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
        if !sweep, delta > 0 { delta -= 2 * .pi }
        if sweep, delta < 0 { delta += 2 * .pi }

        let pieces = max(1, Int((abs(delta) / (.pi / 2) - 1e-9).rounded(.up)))   // the epsilon keeps an exact half turn at two pieces
        let step = delta / Double(pieces)
        let t = 4.0 / 3.0 * tan(step / 4)

        func point(_ ex: Double, _ ey: Double) -> CGPoint {
            // The unit-circle point (ex, ey) scaled, rotated and moved to the ellipse.
            CGPoint(x: cx + rx * ex * cosPhi - ry * ey * sinPhi, y: cy + rx * ex * sinPhi + ry * ey * cosPhi)
        }

        var segments: [PathSegment] = []
        var a1 = theta1
        for i in 0..<pieces {
            let a2 = a1 + step
            let c1x = cos(a1) - t * sin(a1), c1y = sin(a1) + t * cos(a1)
            let c2x = cos(a2) + t * sin(a2), c2y = sin(a2) - t * cos(a2)
            let end = i == pieces - 1 ? p1 : point(cos(a2), sin(a2))   // land exactly on the endpoint
            segments.append(.cubic(control1: point(c1x, c1y), control2: point(c2x, c2y), to: end))
            a1 = a2
        }
        return segments
    }

    /// The bounds of the points a segment list touches (control points included: a safe over-estimate for fitting).
    static func bounds(of segments: [PathSegment]) -> CGRect? {
        var minX = Double.infinity, minY = Double.infinity, maxX = -Double.infinity, maxY = -Double.infinity
        func add(_ p: CGPoint) {
            minX = min(minX, Double(p.x)); maxX = max(maxX, Double(p.x))
            minY = min(minY, Double(p.y)); maxY = max(maxY, Double(p.y))
        }
        for s in segments {
            switch s {
            case .move(let p), .line(let p): add(p)
            case .quad(let c, let p): add(c); add(p)
            case .cubic(let c1, let c2, let p): add(c1); add(c2); add(p)
            case .close: break
            }
        }
        guard minX.isFinite else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    // MARK: Scanner

    /// A cursor over the path text. Numbers follow SVG's grammar: sign, digits, one dot, digits, optional exponent; a
    /// second dot or a sign starts the next number.
    private struct Cursor {
        let chars: [Unicode.Scalar]
        var i = 0

        init(_ chars: [Unicode.Scalar]) { self.chars = chars }

        var atEnd: Bool { i >= chars.count }
        mutating func advance() { i += 1 }

        mutating func skipSeparators() {
            while i < chars.count, isSeparator(chars[i]) { i += 1 }
        }

        func isSeparator(_ c: Unicode.Scalar) -> Bool { c == " " || c == "," || c == "\n" || c == "\t" || c == "\r" }

        func peekCommand() -> Character? {
            guard i < chars.count else { return nil }
            let c = Character(chars[i])
            return "MmLlHhVvCcSsQqTtAaZz".contains(c) ? c : nil
        }

        mutating func number() -> Double? {
            skipSeparators()
            let start = i
            var j = i
            func isDigit(_ k: Int) -> Bool { k < chars.count && chars[k].value >= 48 && chars[k].value <= 57 }
            if j < chars.count, chars[j] == "+" || chars[j] == "-" { j += 1 }
            var digits = 0
            while isDigit(j) { j += 1; digits += 1 }
            if j < chars.count, chars[j] == "." {
                j += 1
                while isDigit(j) { j += 1; digits += 1 }
            }
            guard digits > 0 else { return nil }
            if j < chars.count, chars[j] == "e" || chars[j] == "E" {
                var k = j + 1
                if k < chars.count, chars[k] == "+" || chars[k] == "-" { k += 1 }
                if isDigit(k) {
                    while isDigit(k) { k += 1 }
                    j = k
                }
            }
            let text = String(String.UnicodeScalarView(chars[start..<j]))
            i = j
            return Double(text)
        }

        /// An arc flag: exactly one `0` or `1` character, which compact path data writes with no separator after it.
        mutating func flag() -> Bool? {
            skipSeparators()
            guard i < chars.count else { return nil }
            if chars[i] == "0" { i += 1; return false }
            if chars[i] == "1" { i += 1; return true }
            return nil
        }
    }
}
