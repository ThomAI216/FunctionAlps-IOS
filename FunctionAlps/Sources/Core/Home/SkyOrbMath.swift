import Foundation

/// The night slider's moon and sun, as dots on a slowly turning sphere (a unit circle; the front half only).
enum SkyOrbMath {
    struct Dot: Equatable, Sendable { let x: Double, y: Double, z: Double }

    static func sphere(count: Int, turn: Double) -> [Dot] {
        (0..<max(0, count)).compactMap { i -> Dot? in
            let y: Double = 1 - 2 * (Double(i) + 0.5) / Double(count)
            let ring: Double = (1 - y * y).squareRoot()
            let angle: Double = (Double(i) * 2.399963 + turn).truncatingRemainder(dividingBy: 2 * Double.pi)
            let z: Double = ring * sin(angle)
            return z >= 0 ? Dot(x: ring * cos(angle), y: y, z: z) : nil
        }
    }

    /// How lit a dot is: 1 on the crescent (the left edge), 0 in the shadow, soft between.
    static func crescent(x: Double, y: Double) -> Double {
        let dx: Double = x - 0.48, dy: Double = y + 0.16
        let far: Double = (dx * dx + dy * dy).squareRoot()
        return min(1, max(0, (far - 0.82) / 0.12))
    }
}
