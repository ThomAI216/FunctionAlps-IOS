import CoreGraphics
import Foundation
import Testing
@testable import FunctionAlps

/// The app's opening: it always ends, it lands on the real orbs, and the mountain it builds is the one that stands on Home.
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
        #expect(OpeningScript.style(today: "2026-12-28", lastDay: nil, still: false, largeText: false) == .dots)
        #expect(OpeningScript.style(today: "2026-12-28", lastDay: "2026-12-27", still: false, largeText: false) == .dots)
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
        for piece in OpeningScript.Piece.allCases { #expect(script.arrival(piece).start < script.end) }
        #expect(script.style == .fade || script.glide.start + script.glide.length + 0.18 <= script.end)
    }

    @Test("At the end the drawn orbs are the real ones, dot on dot and colour on colour", arguments: [0.0, 1.0])
    func lands(light: Double) {
        let end = OpeningScript.of(.dots).end, since = 2.05 + end
        let seen = marks(.dots, since: since, landed: end, light: light)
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
        var last = marks(.dots, since: 0, landed: nil), t = 0.0
        while t < 5.7 {
            t += 1.0 / 120
            let next = marks(.dots, since: t, landed: t >= 2.05 ? t - 2.05 : nil)
            for (a, b) in zip(last, next) {
                #expect(b.x.isFinite && b.y.isFinite && b.alpha >= 0 && b.radius > 0)
                #expect(hypot(a.x - b.x, a.y - b.y) < 40)
            }
            last = next
        }
    }

    @Test("Each grain ends at its place, in the picture's own colours, and fades where the picture melts")
    func grains() {
        let place = MountainGrains.Place(mountain: .dawn, width: 402, extra: 0, hour: 12.5)
        var pixels = [UInt8](repeating: 255, count: 402 * 440 * 4)
        for i in stride(from: 0, to: pixels.count, by: 4) { pixels[i] = 200; pixels[i + 1] = 100; pixels[i + 2] = 50 }
        let made = MountainGrains.make(place, pixels: pixels, width: 402, height: 440)
        #expect(made.grains.count > 1500)
        #expect(made.tones.count < 40)   // one colour under a shade that goes out
        let centre = OpeningOrb(x: 201, y: 400, side: 250)
        for grain in made.grains.prefix(200) {
            #expect(MountainGrains.seen(grain, from: centre, time: 0, length: 1.7) == nil)
            let end = MountainGrains.seen(grain, from: centre, time: 1.9, length: 1.7)
            #expect(abs((end?.x ?? 0) - grain.x) < 1e-6 && abs((end?.y ?? 0) - grain.y) < 1e-6)
        }
        #expect((made.grains.last?.share ?? 1) < 0.1)
    }

    @Test("The card is drawn along its upper edge and its sides, never past the screen")
    func outline() {
        let card = CGRect(x: 12, y: 524, width: 378, height: 2400)
        let marks = OpeningDots.outline(card, floor: 874, from: OpeningOrb(x: 120, y: 449, side: 1), time: 9, start: 0, length: 0.8)
        #expect(marks.count == 150)
        #expect(marks.allSatisfy { $0.x >= 11.9 && $0.x <= 390.1 && $0.y >= 523.9 && $0.y <= 874.1 })
        #expect(OpeningDots.outline(card.offsetBy(dx: 0, dy: 900), floor: 874, from: centreless, time: 9, start: 0, length: 0.8).isEmpty)
    }

    private var centreless: OpeningOrb { OpeningOrb(x: 0, y: 0, side: 1) }
}
