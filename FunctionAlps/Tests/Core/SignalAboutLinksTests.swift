import Testing
@testable import FunctionAlps

/// Where the About pages lead (owner, 2026-12-23).
@Suite("About pages — signal links")
struct SignalAboutLinksTests {
    @Test func aPublishedSignalOpensItsExplanationElseItsDays() {
        #expect(SignalAboutLinks.route(to: .sleep, published: true) == .signalAbout("sleep"))
        #expect(SignalAboutLinks.route(to: .stress, published: false) == .trendSignal(.stress))
    }

    @Test func theOthersAreTheFiveInTheRingsOrder() {
        #expect(SignalAboutLinks.others(than: .energy) == [.sleep, .mood, .focus, .digestion, .stress])
        #expect(SignalAboutLinks.others(than: .score).count == 6)
    }

    @Test @MainActor func theWayBackNamesThePageItCameFrom() {
        #expect(SignalAboutBack.name(nil) == nil)
        #expect(SignalAboutBack.name(.trendPatterns) == nil)
        #expect(SignalAboutBack.name(.signalAbout("score")) != nil)
        #expect(SignalAboutBack.name(.signalAbout("sleep")) == SignalText.title(.sleep))
    }
}
