import Testing
@testable import FunctionAlps

@Suite("Library — one drawing per topic")
struct LibraryTopicArtTests {
    @Test func eachTopicHasItsDrawing() {
        #expect(LibraryTopicArt.art(for: "sommeil") == .sleep)
        #expect(LibraryTopicArt.art(for: "Sleep") == .sleep)
        #expect(LibraryTopicArt.art(for: "breathing") == .breath)
        #expect(LibraryTopicArt.art(for: "nutrition") == .molecule)
        #expect(LibraryTopicArt.art(for: "movement") == .move)
        #expect(LibraryTopicArt.art(for: "stress") == .mind)
        #expect(LibraryTopicArt.art(for: "energy") == .sun)
    }

    @Test func theRestGetTheVoiceLines() {
        #expect(LibraryTopicArt.art(for: "hormones") == .voice)
        #expect(LibraryTopicArt.art(for: "intestin") == .voice)
        #expect(LibraryTopicArt.art(for: nil) == .voice)
    }
}
