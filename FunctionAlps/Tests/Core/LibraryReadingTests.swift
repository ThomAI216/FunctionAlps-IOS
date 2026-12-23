import Foundation
import Testing
@testable import FunctionAlps

@Suite("Library — the read it opens on, and reading time")
struct LibraryReadingTests {
    private func read(_ slug: String, day: Int? = nil, locked: Bool = false) -> LibraryArticle {
        let tags: [String] = day.map { ["foundation-track", "day:\($0)"] } ?? []
        return LibraryArticle(slug: slug, title: slug, tags: tags, locked: locked)
    }

    private var library: [LibraryArticle] {
        [read("a", day: 1), read("b", day: 2), read("c", day: 2), read("d", day: 3), read("free")]
    }

    private func lead(today: Int?, read slugs: Set<String>, habits: [LibraryHabitRead] = []) -> LibraryReading.Lead? {
        let groups = FoundationLibraryLogic.dayGroups(articles: library, today: today, readSlugs: slugs)
        return LibraryReading.lead(groups: groups, habitReads: habits, articles: library, readSlugs: slugs)
    }

    @Test func onTheTrackItIsTodaysFirstUnreadRead() {
        #expect(lead(today: 2, read: []) == LibraryReading.Lead(article: read("b", day: 2), isToday: true))
        #expect(lead(today: 2, read: ["b"]) == LibraryReading.Lead(article: read("c", day: 2), isToday: true))
        // All read: the day's own read stays, never tomorrow's.
        #expect(lead(today: 2, read: ["b", "c"]) == LibraryReading.Lead(article: read("b", day: 2), isToday: true))
    }

    @Test func offTheTrackItIsTheNextOneToReadThenAHabitsThenTheRest() {
        #expect(lead(today: nil, read: ["a"]) == LibraryReading.Lead(article: read("b", day: 2), isToday: false))
        let track: Set<String> = ["a", "b", "c", "d"]
        let habit = LibraryHabitRead(article: read("walk"), habitTitle: "Walk")
        #expect(lead(today: nil, read: track, habits: [habit])?.article.slug == "walk")
        #expect(lead(today: nil, read: track)?.article.slug == "free")
        #expect(lead(today: nil, read: track.union(["free"])) == nil)
    }

    @Test func theReadingTimeIsThePracticesElseCounted() {
        let text = Array(repeating: "word", count: 590).joined(separator: " ")
        #expect(LibraryReading.minutes(tagged: 4, body: text) == 4)
        #expect(LibraryReading.minutes(tagged: nil, body: text) == 3)
        #expect(LibraryReading.minutes(tagged: nil, body: "Two words") == 1)
        #expect(LibraryReading.minutes(tagged: nil, body: nil) == nil)
        #expect(LibraryReading.minutes(tagged: nil, body: "") == nil)
    }

    @Test func referencesAndPicturesAreNotReadingTime() {
        #expect(LibraryReading.words(in: "One two\n\n![a long description here](https://x/y.png)\n\n- three\n- four\n\n## References\n\n1. Many more words here") == 4)
    }
}
