import Testing
@testable import FunctionAlps

@Suite("Bottom bar")
struct BottomBarTests {
    @Test("Large at the end of the page, small above it, and no flicker between")
    func end() {
        #expect(!PageScrollRule.atEnd(offset: 0, height: 800, content: 2000, was: false))
        #expect(PageScrollRule.atEnd(offset: 1160, height: 800, content: 2000, was: false))
        #expect(!PageScrollRule.atEnd(offset: 1120, height: 800, content: 2000, was: false))
        #expect(PageScrollRule.atEnd(offset: 1120, height: 800, content: 2000, was: true))
        #expect(!PageScrollRule.atEnd(offset: 1080, height: 800, content: 2000, was: true))
    }

    @Test("A page shorter than the screen is at its end")
    func short() {
        #expect(PageScrollRule.atEnd(offset: 0, height: 800, content: 500, was: false))
    }

    @Test("Every dot of the Library's orb is connected")
    func connected() {
        let reached = Set(ConnectedOrb.threads.flatMap { [$0.0, $0.1] })
        #expect(reached.count == ConnectedOrb.points.count)
    }
}
