import CoreGraphics
import Foundation
import Testing
@testable import FunctionAlps

/// The app's opening: it always ends, it lands on the real orbs, and the day's circle comes before Orbi's question.
@Suite("The opening")
struct OpeningTests {
    private let size = CGSize(width: 402, height: 874)
    private let orbi = OpeningOrb(x: 76, y: 449, side: 112)
    private let bar = OpeningOrb(x: 201, y: 800, side: 92)

    private func marks(_ style: OpeningScript.Style, since: Double, landed: Double?, light: Double = 0, bar: OpeningOrb? = nil) -> [OpeningMark] {
        let script = OpeningScript.of(style)
        let landing = landed.map { OpeningDots.Landing(orbi: orbi, bar: bar ?? self.bar, time: $0, glide: script.glide, tone: script.tone, light: light) }
        return OpeningDots.marks(since: since, clock: 700 + since, gather: script.gather, centre: OpeningOrb(x: 201, y: 400, side: script.orb), landing: landing, size: size)
    }

    @Test("The long opening comes once a day; large words and Reduce Motion have their own")
    func style() {
        #expect(OpeningScript.style(today: "2026-12-28", lastDay: nil, still: false, largeText: false) == .light)
        #expect(OpeningScript.style(today: "2026-12-28", lastDay: "2026-12-27", still: false, largeText: false) == .light)
        #expect(OpeningScript.style(today: "2026-12-28", lastDay: "2026-12-28", still: false, largeText: false) == .back)
        #expect(OpeningScript.style(today: "2026-12-28", lastDay: nil, still: false, largeText: true) == .back)
        #expect(OpeningScript.style(today: "2026-12-28", lastDay: nil, still: true, largeText: false) == .fade)
    }

    @Test("It waits for Home, and never for ever", arguments: OpeningScript.Style.allCases)
    func ends(style: OpeningScript.Style) {
        let script = OpeningScript.of(style)
        #expect(script.step(since: 0.1, stands: nil, placed: false, landed: nil) == .wait)
        #expect(script.step(since: script.least + 1, stands: nil, placed: false, landed: nil) == .wait)
        #expect(script.step(since: script.least + 0.01, stands: 0.1, placed: true, landed: nil) == .land)
        // Home is there and its orb never said where it stands.
        #expect(script.step(since: script.least + 1, stands: 0.7, placed: false, landed: nil) == .giveWay)
        #expect(script.step(since: OpeningScript.longest + 0.1, stands: nil, placed: false, landed: nil) == .giveWay)
        // The phone's clock was put back.
        #expect(script.step(since: -5, stands: nil, placed: false, landed: nil) == .giveWay)
        #expect(script.step(since: 20, stands: 9, placed: true, landed: -3) == .finish)
        #expect(script.step(since: 20, stands: 9, placed: true, landed: script.end) == .finish)
        #expect(script.open <= script.end)
    }

    @Test("Every piece of Home is there before the overlay goes", arguments: OpeningScript.Style.allCases)
    func pieces(style: OpeningScript.Style) {
        let script = OpeningScript.of(style)
        // On the day's first opening Orbi speaks when the overlay is long gone: his words come by themselves.
        for piece in OpeningScript.Piece.allCases where style != .light || (piece != .ask && piece != .tell) { #expect(script.arrival(piece).start < script.end) }
        #expect(script.style == .fade || script.glide.start + script.glide.length + 0.18 <= script.end)
    }

    @Test("At the end the drawn orbs are the real ones, dot on dot and colour on colour", arguments: [0.0, 1.0])
    func lands(light: Double) {
        let end = OpeningScript.of(.light).end, since = OpeningScript.of(.light).least + end
        let seen = marks(.light, since: since, landed: end, light: light)
        let ribbon = FAOrbMath.ribbon(t: FAOrbMath.moment(700 + since))
        #expect(seen.count == ribbon.count * 2)
        for (i, dot) in ribbon.enumerated() {
            for (mark, orb, white) in [(seen[i], orbi, light), (seen[i + ribbon.count], bar, 1)] {
                let k = orb.side / FAOrbMath.box
                #expect(abs(mark.x - orb.x - dot.x * k) < 1e-6)
                #expect(abs(mark.y - orb.y - dot.y * k) < 1e-6)
                #expect(abs(mark.radius - dot.r * k) < 1e-6)
                let shade = OpeningDots.shade(whiteness: dot.w, alpha: dot.a, light: white)
                #expect(abs(mark.alpha - shade.alpha) < 1e-9)
                #expect(mark.tone == shade.tone)
            }
        }
    }

    @Test("No dot is lost or jumps on the way")
    func smooth() {
        var last = marks(.light, since: 0, landed: nil), t = 0.0
        while t < 5.7 {
            t += 1.0 / 120
            let next = marks(.light, since: t, landed: t >= 1.5 ? t - 1.5 : nil)
            for (a, b) in zip(last, next) {
                #expect(b.x.isFinite && b.y.isFinite && b.alpha >= 0 && b.radius > 0)
                #expect(hypot(a.x - b.x, a.y - b.y) < 40)
            }
            last = next
        }
    }

    @Test("The circle waits whole and grey, takes its colours from left to right, and Orbi asks after it")
    func circle() throws {
        var goal = [DialMark](repeating: DialMark(red: 0.6, green: 0.4, blue: 0.9, alpha: 1, length: 0.12, width: 2, breath: 0), count: 96)
        goal[3].length = 0.2
        #expect(DialMark.waking(goal, time: nil).allSatisfy { $0 == DialMark.pill })
        #expect(DialMark.waking(goal, time: -1).allSatisfy { $0 == DialMark.pill })
        #expect(DialMark.waking(goal, time: DialMark.waveLength) == goal)
        // Half-way: the left side has its colour, the right one waits.
        let half = DialMark.waking(goal, time: 0.8)
        #expect(half[72].red < 0.95)
        #expect(half[24] == DialMark.pill)
        for step in 0...60 {
            for bar in DialMark.waking(goal, time: Double(step) * 0.04) { #expect(bar.length > 0 && bar.length < 0.3 && bar.width < 6 && bar.alpha <= 1) }
        }
        let script = OpeningScript.of(.light), start = try #require(script.circle)
        #expect(start > script.arrival(.cards).start)
        #expect(script.arrival(.ask).start > start + 1)
        #expect(OpeningScript.of(.back).circle == nil)
    }
}
