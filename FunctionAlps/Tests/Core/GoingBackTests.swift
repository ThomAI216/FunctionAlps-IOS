import CoreGraphics
import Testing
@testable import FunctionAlps

/// Back by the bar's own sign, and by a finger from the left edge.
@MainActor
@Suite("Going back")
struct GoingBackTests {
    @Test("The sign of the page one is on leads to its first page, then says so")
    func again() {
        let router = AppRouter()
        router.tab = .home
        router.homePath = [.feel, .settings]
        #expect(router.backToRoot())
        #expect(router.homePath.isEmpty && router.tab == .home)
        #expect(!router.backToRoot())
    }

    @Test("Another tab's pages stay where they were")
    func others() {
        let router = AppRouter()
        router.foodPath = [.settings]
        router.tab = .trends
        router.trendsPath = [.settings]
        router.backToRoot()
        #expect(router.trendsPath.isEmpty && router.foodPath == [.settings])
    }

    @Test("From a first page the finger goes one tab to the left, and stops at Home")
    func left() {
        let router = AppRouter()
        router.tab = .library
        router.toTheLeft(); #expect(router.tab == .food)
        router.toTheLeft(); #expect(router.tab == .trends)
        router.toTheLeft(); #expect(router.tab == .home)
        router.toTheLeft(); #expect(router.tab == .home)
        router.tab = .food
        router.foodPath = [.settings]
        router.toTheLeft(); #expect(router.tab == .food)
    }

    @Test("Only a finger from the edge, going right rather than down, and far or quick enough")
    func finger() {
        #expect(EdgeSwipe.goesBack(from: 20, speed: CGPoint(x: 300, y: 40)))
        #expect(!EdgeSwipe.goesBack(from: 60, speed: CGPoint(x: 300, y: 40)))
        #expect(!EdgeSwipe.goesBack(from: 20, speed: CGPoint(x: 100, y: 200)))
        #expect(!EdgeSwipe.goesBack(from: 20, speed: CGPoint(x: -300, y: 0)))
        #expect(EdgeSwipe.counts(moved: 60, speed: 0) && EdgeSwipe.counts(moved: 20, speed: 900) && !EdgeSwipe.counts(moved: 20, speed: 100))
    }
}
