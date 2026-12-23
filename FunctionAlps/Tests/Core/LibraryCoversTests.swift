import Foundation
import Testing
@testable import FunctionAlps

/// Which cover a read, a lesson or a track gets (owner, 2026-12-23).
@Suite("Library — the covers")
struct LibraryCoversTests {
    private func read(_ slug: String, _ tags: [String] = [], title: String? = nil) -> LibraryArticle {
        LibraryArticle(slug: slug, title: title ?? slug, tags: tags)
    }

    @Test func eachPillarHasItsThemeAndItsDrawing() {
        func cover(_ tag: String) -> LibraryCover { LibraryCovers.cover(for: read("a-read", [tag])) }
        #expect(cover("sommeil") == LibraryCover(theme: .sleep, art: .sleep))
        #expect(cover("energie") == LibraryCover(theme: .energy, art: .energy))
        #expect(cover("stress") == LibraryCover(theme: .stress, art: .stress))
        #expect(cover("intestin") == LibraryCover(theme: .digestion, art: .digestion))
        #expect(cover("nutrition") == LibraryCover(theme: .nutrition, art: .nutrition))
        #expect(cover("pillar:mouvement") == LibraryCover(theme: .movement, art: .movement))
        #expect(cover("breathing") == LibraryCover(theme: .breathing, art: .breathing))
        #expect(cover("focus") == LibraryCover(theme: .focus, art: .focus))
        #expect(cover("hormones") == LibraryCover(theme: .mood, art: .mood))
    }

    @Test func aNarrowerSubjectWinsOverThePillar() {
        let sleep = ["sommeil"]
        #expect(LibraryCovers.cover(for: read("light-sets-your-body-clock", sleep)) == LibraryCover(theme: .daylight, art: .daylight))
        #expect(LibraryCovers.cover(for: read("caffeine-and-your-sleep", sleep)) == LibraryCover(theme: .caffeine, art: .fading))
        #expect(LibraryCovers.cover(for: read("the-3-2-1-rule", sleep)) == LibraryCover(theme: .sleep, art: .countdown))
        #expect(LibraryCovers.cover(for: read("the-5-minute-walk-after-eating", ["nutrition"])) == LibraryCover(theme: .digestion, art: .steps))
        #expect(LibraryCovers.cover(for: read("three-good-things", ["stress"])) == LibraryCover(theme: .mood, art: .goodThings))
        #expect(LibraryCovers.cover(for: read("breathe-the-time-you-give-yourself", ["stress"])).theme == .breathing)
        // A light meal is not daylight.
        #expect(LibraryCovers.cover(for: read("a-light-dinner", ["nutrition"])).theme == .nutrition)
    }

    @Test func aFrenchTitleSaysTheSameWhenTheSlugSaysNothing() {
        #expect(LibraryCovers.cover(slug: "lecture-12", title: "La lumière règle votre horloge") == LibraryCover(theme: .daylight, art: .daylight))
        #expect(LibraryCovers.cover(slug: "lecture-13", title: "La règle 3‑2‑1", topic: "sommeil").art == .countdown)
        #expect(LibraryCovers.cover(slug: "lecture-14", title: "Cinq minutes de marche après le repas").theme == .digestion)
    }

    @Test func aReadWithoutThemeStandsOnTheGreenAndNeverChanges() {
        let one = LibraryCovers.cover(for: read("introduction-to-functional-health"))
        #expect(one.theme == .foundations)
        #expect(one == LibraryCovers.cover(for: read("introduction-to-functional-health")))
        #expect(LibraryCovers.stable("a") == LibraryCovers.stable("a"))
        #expect(LibraryCovers.stable("a") != LibraryCovers.stable("b"))
    }

    @Test func neighboursNeverShareADrawing() {
        for tag in ["sommeil", "energie", "stress", "intestin", "nutrition", "mouvement", "hormones", "inflammation", "breath", "focus", "light", "social", "unknown"] {
            let arts = LibraryCovers.covers(for: (0..<5).map { read("read-\($0)", [tag]) }).map(\.art)
            #expect(arts.count == 5)
            #expect(zip(arts, arts.dropFirst()).allSatisfy { $0 != $1 }, "\(tag)")
        }
    }

    @Test func theSleepTrackIsTheApprovedPicture() {
        let titles = ["Your sleep architecture", "The evening ramp", "Light, timing, temperature", "When sleep breaks", "Keep it"]
        let named = titles.enumerated().map { (slug: "demo-sleep-repair-\($0.offset + 1)", title: $0.element) }
        let covers = LibraryCovers.lessons(named, in: .sleep)
        #expect(covers.map(\.art) == [.night, .descent, .daylight, .broken, .keep])
        #expect(covers.allSatisfy { $0.theme == .sleep })
        #expect(LibraryCovers.track(slug: "sleep-repair", title: "Sleep Repair", pillar: "sommeil") == LibraryCover(theme: .sleep, art: .sleep))
    }

    @Test func lessonsWithoutWordsShareOutTheDrawings() {
        for theme in CoverTheme.allCases {
            let arts = LibraryCovers.lessons((0..<9).map { (slug: "l-\($0)", title: "Part \($0)") }, in: theme).map(\.art)
            #expect(arts.count == 9)
            #expect(zip(arts, arts.dropFirst()).allSatisfy { $0 != $1 }, "\(theme)")
            #expect(Set(arts.prefix(4)).count == 4, "\(theme)")
        }
        #expect(LibraryCovers.lessons([], in: .sleep).isEmpty)
    }
}

/// White words hold 4.5:1 anywhere on a cover: the same run of colour, shade and lights as `CoverGround`, sampled over a card.
@Suite("Covers — white on every ground")
struct CoverThemeTests {
    private struct Ink {
        var r: Double, g: Double, b: Double

        init(_ hex: UInt32) {
            r = Double((hex >> 16) & 0xFF) / 255
            g = Double((hex >> 8) & 0xFF) / 255
            b = Double(hex & 0xFF) / 255
        }

        func mixed(_ other: Ink, _ share: Double) -> Ink {
            var out = self
            out.r += (other.r - r) * share
            out.g += (other.g - g) * share
            out.b += (other.b - b) * share
            return out
        }

        var luminance: Double {
            func line(_ v: Double) -> Double { v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
            let red: Double = 0.2126 * line(r)
            let green: Double = 0.7152 * line(g)
            let blue: Double = 0.0722 * line(b)
            return red + green + blue
        }
    }

    private typealias Ground = CoverTheme.Ground

    private func light(_ x: Double, _ y: Double, at cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) -> Double {
        let dx: Double = (x - cx) / rx
        let dy: Double = (y - cy) / ry
        return max(0, 1 - (dx * dx + dy * dy).squareRoot())
    }

    private func ink(_ ground: Ground, _ x: Double, _ y: Double) -> Ink {
        var color = Ink(ground.base[3])
        for i in 0..<3 where y >= Ground.stops[i] && y <= Ground.stops[i + 1] {
            let share: Double = (y - Ground.stops[i]) / (Ground.stops[i + 1] - Ground.stops[i])
            color = Ink(ground.base[i]).mixed(Ink(ground.base[i + 1]), share)
        }
        let shade: Double = Ground.shade * max(0, (y - Ground.shadeFrom) / (1 - Ground.shadeFrom))
        color = color.mixed(Ink(Ground.shadeColor), shade)
        color = color.mixed(Ink(ground.light), Ground.lamp * light(x, y, at: 0.5, 0.4, 0.62, 0.52))
        color = color.mixed(Ink(ground.breath), Ground.breathing * light(x, y, at: 0.06, 0.1, 0.54, 0.5))
        return color.mixed(Ink(ground.light), Ground.corner * light(x, y, at: 0.92, 0.06, 0.5, 0.46))
    }

    @Test func whiteIsReadableEverywhere() {
        for theme in CoverTheme.allCases {
            var worst: Double = 21
            for i in 0...20 {
                for j in 0...20 {
                    let color = ink(theme.ground, Double(i) / 20, Double(j) / 20)
                    worst = min(worst, 1.05 / (color.luminance + 0.05))
                }
            }
            #expect(worst >= 4.5, "\(theme) \(worst)")
        }
    }
}
