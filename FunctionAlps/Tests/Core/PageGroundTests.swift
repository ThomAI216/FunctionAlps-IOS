import CoreGraphics
import Testing
@testable import FunctionAlps

/// The pages on their own colours (owner, 2026-12-23): Trends navy, Food red into orange, the Library green.
@Suite("Pages on their own ground")
struct PageGroundTests {
    /// The lightest and the darkest places of each ground, read off the approved pictures.
    private static let places: [(page: LivingPage, colours: [UInt32])] = [
        (.trends, [0x081440, 0x315490, 0x5FA0DA]),
        (.food, [0x4C0F1E, 0xB44B26, 0xD9722F]),
        (.library, [0x031A15, 0x145239, 0x2D7055]),
    ]

    private static func muted(on ground: SignalRGB) -> SignalRGB { ground.mixed(with: SignalRGB(r: 1, g: 1, b: 1), 0.88) }

    @Test("Small words read on a pane wherever it stands on the page")
    func panes() {
        for (page, colours) in Self.places {
            for hex in colours {
                let seen = PaneDepth.seen(over: SignalRGB(hex: hex), page: page)
                #expect(MealInk.contrast(Self.muted(on: seen), seen) >= 4.5)
            }
        }
    }

    @Test("On the day's card, on Food and on Trends, small words read and the five drawings stand out in their own colours")
    func greyPane() {
        for (page, colours) in Self.places where page != .library {
            for hex in colours {
                let seen = PaneDepth.seen(over: SignalRGB(hex: hex), page: page, grey: true)
                #expect(MealInk.contrast(Self.muted(on: seen), seen) >= 4.5)
                for kind in FuelShare.Kind.allCases { #expect(MealInk.contrast(kind.line(on: nil), seen) >= 3) }
            }
        }
    }

    @Test("The curve stands straight on the ground at the top of Trends: its days read, the choice above it is faded but seen")
    func curve() {
        let ground = SignalRGB(hex: 0x3C6BA9), white = SignalRGB(r: 1, g: 1, b: 1)
        #expect(MealInk.contrast(ground.mixed(with: white, LivingPage.mutedShare), ground) >= 4.5)
        #expect(MealInk.contrast(ground.mixed(with: white, TrendWindowPicker.chosen), ground) >= 4.5)
        #expect(MealInk.contrast(ground.mixed(with: white, TrendWindowPicker.faded), ground) >= 3)
    }

    @Test("A signal's curve floats: small words read on the breath of navy behind it, which is no deeper than that takes")
    func openedSignal() {
        let white = SignalRGB(r: 1, g: 1, b: 1), deep = SignalRGB(hex: LivingPage.trends.deepTone)
        var least: Double = 21
        for hex in Self.places.filter({ $0.page == .trends }).flatMap(\.colours) {
            let seen = SignalRGB(hex: hex).mixed(with: deep, TrendDusk.share)
            least = min(least, MealInk.contrast(seen.mixed(with: white, LivingPage.mutedShare), seen))
            #expect(MealInk.contrast(seen.mixed(with: white, TrendWindowPicker.faded), seen) >= 3)
        }
        #expect(least >= 4.5 && least < 4.7)
    }

    @Test("A day of any score stands out from the dark close around the line, opened under its card and at the top of the page")
    func colouredLine() {
        let deep = SignalRGB(hex: LivingPage.trends.deepTone)
        // The blur leaves a little over eight tenths of the dark at the line's edge.
        let close: Double = TrendDusk.halo * 0.82
        let opened = SignalRGB(hex: 0x5FA0DA).mixed(with: deep, TrendDusk.share), top = SignalRGB(hex: 0x3C6BA9)
        for ground in [opened, top].map({ $0.mixed(with: deep, close) }) {
            for signal in TrendSignal.allCases {
                for score in 1...10 { #expect(MealInk.contrast(TrendLine.tone(signal.kind, score: Double(score)), ground) >= 2.9, "\(signal) \(score)") }
            }
        }
    }

    @Test("The bar is white wherever the page has its own ground, Home by day too, and dark on cream")
    func bar() {
        let grounds: [PageGround] = [.night, .page(.trends), .page(.food), .page(.library), .page(.home(hour: 12)), .page(.home(hour: 21))]
        #expect(!PageGround.cream.whiteSigns)
        #expect(grounds.allSatisfy { $0.whiteSigns })
    }

    @Test("The bar follows the place: the page's colour on the four main pages, cream on what they open")
    func places() {
        #expect(PageGround.of(tab: .trends, atRoot: true, darkHome: false, home: nil) == .page(.trends))
        #expect(PageGround.of(tab: .food, atRoot: true, darkHome: false, home: nil) == .page(.food))
        #expect(PageGround.of(tab: .library, atRoot: true, darkHome: false, home: nil) == .page(.library))
        for tab in [AppRouter.Tab.trends, .food, .library, .profile] {
            #expect(PageGround.of(tab: tab, atRoot: false, darkHome: false, home: nil) == .cream)
        }
        // Home on the ground of its hour, and cream while it is still being read.
        let noon = LivingPage.home(hour: 12), night = LivingPage.home(hour: 21)
        #expect(PageGround.of(tab: .home, atRoot: true, darkHome: false, home: noon) == .page(noon))
        #expect(PageGround.of(tab: .home, atRoot: true, darkHome: true, home: night) == .page(night))
        #expect(PageGround.of(tab: .home, atRoot: true, darkHome: false, home: nil) == .cream)
        // The drinks page is one deep colour, wherever it was opened from.
        #expect(PageGround.of(tab: .food, atRoot: false, darkHome: false, home: nil, onDrinks: true) == .drinks)
        #expect(PageGround.drinks.whiteSigns && PageGround.drinks.dark)
        // The check-in opened from any tab in the evening.
        #expect(PageGround.of(tab: .trends, atRoot: false, darkHome: true, home: nil) == .night)
    }

    @Test("White signs only where the ground is dark")
    func dark() {
        #expect([PageGround.night, .page(.trends), .page(.food), .page(.library)].allSatisfy { $0.dark })
        #expect(!PageGround.cream.dark && !PageGround.page(.home(hour: 12)).dark && PageGround.page(.home(hour: 21)).dark)
    }

    @Test("The ring's six colours stand out on navy at every score, and a bright one is left alone")
    func ring() {
        let navy = SignalRGB(hex: 0x26457A)
        for kind in FeelingValues.order {
            for score in 1...10 {
                let line = SignalPalette.line(kind, score: Double(score), standingOn: navy)
                #expect(MealInk.contrast(line.from, navy) >= 3)
                #expect(MealInk.contrast(line.to, navy) >= 3)
            }
        }
        #expect(SignalPalette.line(.energy, score: 9, standingOn: navy).to == SignalPalette.line(.energy, score: 9, light: false).to)
    }
}
