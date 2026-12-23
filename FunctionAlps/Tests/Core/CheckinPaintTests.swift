import Foundation
import Testing
@testable import FunctionAlps

/// The check-in on Home's ground: the same hour gives the same look, and its words can be read at every one.
@Suite("CheckinPaint: the check-in on Home's ground")
struct CheckinPaintTests {
    private let hours: [Double] = stride(from: 0.0, to: 24.0, by: 0.25).map { $0 }
    private let white = SignalRGB(r: 1, g: 1, b: 1)
    private let ink = SignalRGB(hex: 0x14231F)
    /// The hardest places of the drawn ground for the words of that half of the day: a lit cloud in the early evening, the shade at noon.
    private let brightEvening = SignalRGB(hex: 0xB672A9)
    private let darkDay = SignalRGB(hex: 0x6AA8E3)

    private func over(_ top: SignalRGB, _ share: Double, _ ground: SignalRGB) -> SignalRGB { ground.mixed(with: top, share) }

    private func words(_ dark: Bool) -> SignalRGB { dark ? white : ink }

    private func reads(_ dark: Bool, on ground: SignalRGB) -> Bool {
        let main = words(dark)
        let soft = over(main, CheckinTone.soft(dark: dark), ground)
        return MealInk.contrast(main, ground) >= 4.5 && MealInk.contrast(soft, ground) >= 4.5
    }

    /// The page's glass over its own dark.
    private func pane(_ paint: CheckinPaint, under: Double, on ground: SignalRGB) -> SignalRGB {
        let foot = CheckinTone.foot(hour: paint.hour, dark: paint.dark)
        return over(white, paint.dark ? 0.13 : 0.5, over(foot, under, ground))
    }

    @Test("Light or dark is the page's word, never the clock's own")
    func followsThePage() {
        for hour in hours {
            let paint = CheckinPaint(hour: hour)
            #expect(paint.page == .home(hour: hour))
            #expect(paint.dark == paint.page.dark)
            #expect(paint.theme == HomeTheme(dark: paint.page.dark))
        }
    }

    @Test("The foot is light by day, dark in the evening, and never jumps inside either")
    func foot() {
        for dark in [false, true] {
            let mine = hours.filter { CheckinPaint(hour: $0).dark == dark && (!dark || $0 > 12) }
            for (one, next) in zip(mine, mine.dropFirst()) {
                let a = CheckinTone.foot(hour: one, dark: dark)
                let b = CheckinTone.foot(hour: next, dark: dark)
                #expect(abs(a.r - b.r) < 0.05 && abs(a.g - b.g) < 0.05 && abs(a.b - b.b) < 0.05)
            }
        }
        // After midnight the night goes on.
        #expect(CheckinTone.foot(hour: 2, dark: true) == CheckinTone.foot(hour: 23.9, dark: true))
        for hour in hours {
            let dark = CheckinPaint(hour: hour).dark
            #expect(reads(dark, on: CheckinTone.foot(hour: hour, dark: dark)))
        }
    }

    @Test("Words read on the ground, on a pane, on a waiting card and in the dock, at every hour")
    func everyHour() {
        for hour in hours {
            let paint = CheckinPaint(hour: hour)
            let dark = paint.dark
            let ground = dark ? brightEvening : darkDay
            let foot = CheckinTone.foot(hour: hour, dark: dark)
            // Half of the hush is still there where its soft edge begins.
            #expect(reads(dark, on: dark ? over(foot, CheckinTone.hush * 0.6, ground) : ground))
            let still = pane(paint, under: CheckinTone.under(dark: dark), on: ground)
            #expect(reads(dark, on: still))
            for kind in SignalKind.allCases {
                let hint = SignalPalette.hint(kind)
                #expect(reads(dark, on: over(hint.color, hint.alpha * CheckinTone.hint(dark: dark), still)), "\(kind) at \(hour)")
            }
            // The dock, whatever card scrolls behind it.
            for behind in [white, SignalRGB(r: 0, g: 0, b: 0)] { #expect(reads(dark, on: pane(paint, under: CheckinTone.firm, on: behind))) }
        }
    }

    @Test("A waiting card writes in the page's ink, an answered one in white, and Orbi's page keeps its own")
    func cardInk() {
        let day = CheckinPaint(hour: 12)
        #expect(CheckinCardInk(kind: .mood, waiting: true, dark: false, paint: day).main == day.ink)
        #expect(CheckinCardInk(kind: .mood, waiting: false, dark: false, paint: day).main == .white)
        #expect(CheckinCardInk(kind: .mood, waiting: true, dark: false).main != day.ink)
    }
}
