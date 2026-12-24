import Foundation
import Testing
@testable import FunctionAlps

/// The foot of the screen under the bottom bar (`LivingFoot`): white names read there at every hour, on every ground, and the words of
/// the page still read where it begins to fade.
@Suite("The ground under the bottom bar")
struct LivingFootTests {
    private typealias Patch = (color: SignalRGB, most: Double)

    private static let white = SignalRGB(r: 1, g: 1, b: 1)
    private static let hours: [Double] = stride(from: 0, to: 24, by: 1.0 / 12).map { $0 }
    /// The home indicator's room on a phone without a button; without one the bar stands lower, where the ground is deeper.
    private static let inset: Double = 34

    /// The slope, each with its patches at the strongest the shader ever mixes them there, sunk as deep as it is at this height.
    private static func grounds(slope: [SignalRGB], patches: [Patch], foot: SignalRGB, up: Double) -> [SignalRGB] {
        let calm: Double = LivingFoot.calm(up), share: Double = LivingFoot.share(up)
        var all: [SignalRGB] = slope
        for place in slope {
            for patch in patches { all.append(place.mixed(with: patch.color, patch.most * calm)) }
        }
        return all.map { $0.mixed(with: foot, share) }
    }

    private static func home(_ hour: Double, up: Double) -> [SignalRGB] {
        let sky = LivingSky.at(hour)
        let light: Double = min(1, 0.34 + 0.5 * sky.patches)
        let patches: [Patch] = [(sky.light, light), (sky.shade, 0.62 * sky.patches), (sky.veil, sky.veils * sky.clouds)]
        return grounds(slope: [sky.deep, sky.middle, sky.low], patches: patches, foot: sky.foot, up: up)
    }

    private static func section(_ page: LivingPage, up: Double) -> [SignalRGB] {
        guard let tone = page.tone else { return [] }
        return grounds(slope: [tone.deep, tone.middle, tone.low], patches: [(tone.light, 0.6), (tone.deep, 0.8)], foot: tone.foot, up: up)
    }

    /// The names stand 10 to 24 points above the safe area; above them, up to the signs' upper edge, a drawing needs 3 to 1.
    private static let names: [Double] = [10, 16, 24]
    private static let signs: [Double] = [24, 40, 60]

    private static func holds(_ what: String, _ grounds: (Double) -> [SignalRGB]) {
        for up in names {
            for ground in grounds(inset + up) {
                #expect(MealInk.contrast(white, ground) >= 4.5, "\(what), \(up)")
                #expect(MealInk.contrast(ground.mixed(with: white, BarLayout.faded), ground) >= 3, "\(what), \(up)")
            }
        }
        for up in signs {
            for ground in grounds(inset + up) { #expect(MealInk.contrast(white, ground) >= 3, "\(what), \(up)") }
        }
    }

    @Test("White names read on Home at every hour")
    func hoursOfHome() {
        for hour in Self.hours { Self.holds("\(hour)") { up in Self.home(hour, up: up) } }
    }

    @Test("White names read on Trends, Food and the Library")
    func sections() {
        for page in [LivingPage.trends, .food, .library] { Self.holds("\(page)") { up in Self.section(page, up: up) } }
    }

    @Test("Home's dark words read down to where the page begins to fade")
    func words() {
        for hour in Self.hours where !LivingHour.isDark(hour) {
            let ink = LivingPage.home(hour: hour).inkTone
            for up in stride(from: Self.inset + Double(LivingFoot.whole), through: LivingFoot.room, by: 20) {
                for ground in Self.home(hour, up: up) { #expect(MealInk.contrast(ink, ground) >= 4.5, "\(hour), \(up)") }
            }
        }
    }

    @Test("It deepens without an edge, and only near the foot")
    func slope() {
        #expect(LivingFoot.share(LivingFoot.room) == 0 && LivingFoot.share(2_000) == 0)
        #expect(LivingFoot.share(0) == 1 && LivingFoot.share(-60) == 1)
        // About half a hundredth from one point to the next at most: no line anywhere.
        for up in 0..<600 { #expect(abs(LivingFoot.share(Double(up)) - LivingFoot.share(Double(up + 1))) <= 0.0051) }
    }

    @Test("Dark signs read on the pages that stay cream")
    func cream() {
        let ink = SignalRGB(hex: 0x1A1A16)
        for paper in [SignalRGB(hex: 0xFAF7F2), SignalRGB(hex: 0xEAF2EC)] {
            #expect(MealInk.contrast(paper.mixed(with: ink, BarLayout.faded), paper) >= 3)
        }
    }
}
