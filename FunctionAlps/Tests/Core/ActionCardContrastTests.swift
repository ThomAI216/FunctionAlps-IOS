import Foundation
import Testing
@testable import FunctionAlps

/// White words hold 4.5:1 anywhere on an action's card, "To do" included: the same colours as `CoverGround` with the card's lighting.
@Suite("Actions: white on every card")
struct ActionCardContrastTests {
    private typealias Ground = CoverTheme.Ground
    private let white = SignalRGB(hex: 0xFFFFFF)

    private func light(_ x: Double, _ y: Double, at cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) -> Double {
        let dx: Double = (x - cx) / rx
        let dy: Double = (y - cy) / ry
        return max(0, 1 - (dx * dx + dy * dy).squareRoot())
    }

    private func color(_ ground: Ground, _ x: Double, _ y: Double) -> SignalRGB {
        let card = CoverGround.Lighting.card
        let along = SignalRGB(r: Double(card.to.x - card.from.x), g: Double(card.to.y - card.from.y), b: 0)
        let length: Double = along.r * along.r + along.g * along.g
        let u: Double = min(1, max(0, ((x - Double(card.from.x)) * along.r + (y - Double(card.from.y)) * along.g) / length))
        var out = SignalRGB(hex: ground.base[3])
        for i in 0..<3 where u >= Ground.stops[i] && u <= Ground.stops[i + 1] {
            let share: Double = (u - Ground.stops[i]) / (Ground.stops[i + 1] - Ground.stops[i])
            out = SignalRGB(hex: ground.base[i]).mixed(with: SignalRGB(hex: ground.base[i + 1]), share)
        }
        let bright = SignalRGB(hex: ground.light)
        out = out.mixed(with: SignalRGB(hex: Ground.shadeColor), card.shade * max(0, (y - Ground.shadeFrom) / (1 - Ground.shadeFrom)))
        out = out.mixed(with: bright, card.lamp * light(x, y, at: 0.88, 0.16, 0.62, 0.52))
        out = out.mixed(with: SignalRGB(hex: ground.breath), card.breathing * light(x, y, at: 0.06, 0.1, 0.54, 0.5))
        return out.mixed(with: bright, card.corner * light(x, y, at: 0.92, 0.06, 0.5, 0.46))
    }

    @Test func wordsAreReadableEverywhere() {
        for signal in ActionSignal.allCases {
            var worst: Double = 21, pill: Double = 21
            for i in 0...20 {
                for j in 0...20 {
                    let x: Double = Double(i) / 20, y: Double = Double(j) / 20
                    let under = color(signal.theme.ground, x, y)
                    worst = min(worst, MealInk.contrast(white, under))
                    // The pill stands at the lower left.
                    if x <= 0.5, y >= 0.5 { pill = min(pill, MealInk.contrast(white, under.mixed(with: white, ActionTickPill.glass))) }
                }
            }
            #expect(worst >= 4.5, "\(signal) \(worst)")
            #expect(pill >= 4.5, "\(signal) pill \(pill)")
        }
    }
}
