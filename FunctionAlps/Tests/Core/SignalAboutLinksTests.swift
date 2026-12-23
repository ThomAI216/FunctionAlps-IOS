import Testing
@testable import FunctionAlps

/// Where the About pages lead and how a related read is drawn (owner, 2026-12-23).
@Suite("About pages — signal links and article covers")
struct SignalAboutLinksTests {
    private func read(_ slug: String, _ tags: [String]) -> LibraryArticle {
        LibraryArticle(slug: slug, title: slug, tags: tags)
    }

    @Test func aPublishedSignalOpensItsExplanationElseItsDays() {
        #expect(SignalAboutLinks.route(to: .sleep, published: true) == .signalAbout("sleep"))
        #expect(SignalAboutLinks.route(to: .stress, published: false) == .trendSignal(.stress))
    }

    @Test func theOthersAreTheFiveInTheRingsOrder() {
        #expect(SignalAboutLinks.others(than: .energy) == [.sleep, .mood, .focus, .digestion, .stress])
        #expect(SignalAboutLinks.others(than: .score).count == 6)
    }

    @Test func eachTopicHasItsColourAndDrawing() {
        func cover(_ tag: String) -> RelatedCover { RelatedCover.covers(for: [read(tag, [tag])])[0] }
        #expect(cover("sommeil") == RelatedCover(theme: .sleep, art: .sleep))
        #expect(cover("energie") == RelatedCover(theme: .energy, art: .charge))
        #expect(cover("stress") == RelatedCover(theme: .stress, art: .mind))
        #expect(cover("intestin") == RelatedCover(theme: .digestion, art: .gut))
        #expect(cover("nutrition") == RelatedCover(theme: .food, art: .cloud))
        #expect(cover("pillar:mouvement") == RelatedCover(theme: .move, art: .move))
        #expect(cover("breathing") == RelatedCover(theme: .breath, art: .breath))
        #expect(cover("unknown") == RelatedCover(theme: .other, art: .voice))
    }

    @Test func neighboursNeverShareADrawing() {
        for tag in ["sommeil", "energie", "stress", "intestin", "nutrition", "mouvement", "hormones", "inflammation", "breath", "focus", "light", "social", "unknown"] {
            let arts = RelatedCover.covers(for: (0..<4).map { read("r\($0)", [tag]) }).map(\.art)
            #expect(zip(arts, arts.dropFirst()).allSatisfy { $0 != $1 }, "\(tag)")
        }
    }

    @Test @MainActor func theWayBackNamesThePageItCameFrom() {
        #expect(SignalAboutBack.name(nil) == nil)
        #expect(SignalAboutBack.name(.trendPatterns) == nil)
        #expect(SignalAboutBack.name(.signalAbout("score")) != nil)
        #expect(SignalAboutBack.name(.signalAbout("sleep")) == SignalText.title(.sleep))
    }
}
