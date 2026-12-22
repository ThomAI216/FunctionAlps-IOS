import Foundation
import Testing
@testable import FunctionAlps

@Suite("The moon and the sun on the night slider")
struct SkyOrbMathTests {
    @Test("Dots stay on the ball, about half of them in front, wherever it has turned to")
    func sphere() {
        for turn in stride(from: 0.0, through: 12, by: 0.7) {
            let dots = SkyOrbMath.sphere(count: 170, turn: turn)
            #expect((75...95).contains(dots.count))
            #expect(dots.allSatisfy { $0.x * $0.x + $0.y * $0.y <= 1.0001 && $0.z >= 0 })
        }
    }

    @Test("The moon is a crescent: lit on its left edge, dark at its centre and right")
    func crescent() {
        #expect(SkyOrbMath.crescent(x: -0.95, y: 0) == 1)
        #expect(SkyOrbMath.crescent(x: 0, y: 0) == 0)
        #expect(SkyOrbMath.crescent(x: 0.9, y: 0) == 0)
    }
}
