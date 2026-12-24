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
                let seen = PaneDepth.seen(over: SignalRGB(hex: hex), page: page, depth: PaneDepth.deep)
                #expect(MealInk.contrast(Self.muted(on: seen), seen) >= 4.5)
            }
        }
    }

    @Test("The curve's pane, clearer, reads where it stands: at the top of Trends")
    func curve() {
        let seen = PaneDepth.seen(over: SignalRGB(hex: 0x3C6BA9), page: .trends, depth: PaneDepth.clear)
        #expect(MealInk.contrast(Self.muted(on: seen), seen) >= 4.5)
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

    @Test("The tide starts under the ring's foot, so the score stays free")
    func tide() {
        let top: CGFloat = TrendsTop.room + TrendsTop.strip - TrendsTop.tide
        #expect(top > TrendsTop.foot)
        #expect(TrendsTop.foot < TrendsTop.room)
    }
}
