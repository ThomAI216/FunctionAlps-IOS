import Testing
@testable import FunctionAlps

/// The next page comes from the side of its sign.
@Suite("From one page to another")
struct TabDriftTests {
    @Test func side() {
        #expect(TabDrift.side(from: .home, to: .trends) == 1)
        #expect(TabDrift.side(from: .library, to: .food) == -1)
        #expect(TabDrift.side(from: .food, to: .profile) == 1)
        #expect(TabDrift.side(from: .profile, to: .home) == -1)
    }

    @Test("Only the main pages' own grounds drift")
    func pages() {
        #expect(LivingPage.trends.tab == .trends)
        #expect(LivingPage.home(hour: 8).tab == .home)
        #expect(LivingPage.food.tab == .food)
        #expect(LivingPage.library.tab == .library)
    }
}
