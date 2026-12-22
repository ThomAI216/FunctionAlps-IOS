import Foundation
import Testing
@testable import FunctionAlps

@Suite("Signal palette follows the score")
struct SignalPaletteTests {
    private func rgb(_ hexes: [UInt32]) -> [SignalRGB] { hexes.map { SignalRGB(hex: $0) } }

    @Test func threeAndBelowIsTheLowPaletteExactly() {
        for score in [1.0, 2, 3] {
            let field = SignalPalette.field(.focus, score: score, dark: false)
            #expect(field.edges == rgb([0x5C2348, 0x8A2038, 0xBE2A28, 0xE8543C]))
            #expect(field.glows == rgb([0xFF7A58, 0x9A2C5C, 0x8C1420]))
        }
    }

    @Test func fiveIsOkayAndNineIsGood() {
        let okay = SignalPalette.field(.energy, score: 5, dark: false)
        #expect(okay.edges == rgb([0xFFA22A, 0xFA8E1E, 0xFFBE58]))
        #expect(okay.glows == rgb([0xAE4400, 0xA43004, 0xBE5004, 0xF48A18]))
        let good = SignalPalette.field(.energy, score: 9, dark: false)
        #expect(good.edges == rgb([0xFFD02E, 0xFFC81F, 0xFFE678]))
        #expect(good.glows == rgb([0x985200, 0xC07A00, 0xD08C06, 0xFFC824]))
    }

    @Test func darkIsEightTenthsAndTheLineLightens() {
        let dark = SignalPalette.field(.mood, score: 5, dark: true)
        #expect(dark.edges.first == SignalRGB(hex: 0xF2688E).scaled(0.8))
        let line = SignalPalette.line(.sleep, score: 5, light: false)
        #expect(line.from == SignalRGB(hex: 0x5A3FB0))
        #expect(line.to == SignalRGB(hex: 0xB45AB4))
        #expect(SignalPalette.line(.sleep, score: 5, light: true).from == SignalRGB(hex: 0x5A3FB0).lightened(0.24))
    }

    @Test func badNeverRisesWithTheScore() {
        let values = stride(from: 1.0, through: 10.0, by: 0.25).map { SignalPalette.bad($0) }
        #expect(zip(values, values.dropFirst()).allSatisfy { $0 >= $1 })
        #expect(values.first == 1)
        #expect(values.last == 0)
    }

    @Test func glideStaysBetweenZeroAndOne() {
        for seed in 0..<80 {
            for step in 0..<200 {
                let value = SignalPalette.glide(Double(seed), Double(step) * 0.137)
                #expect(value >= 0 && value <= 1)
            }
        }
    }
}
