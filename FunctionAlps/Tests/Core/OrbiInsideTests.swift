import Foundation
import Testing
@testable import FunctionAlps

/// What unfolds inside the conversation, and how much is proposed at once (docs/orbi.md, "The page").
@Suite("Orbi's page: what is open inside it")
struct OrbiInsideTests {
    private func talk(_ words: String, _ reply: OrbiReply, _ conversation: inout OrbiConversation) -> [OrbiWork] {
        conversation.said(words)
        return conversation.received(reply)
    }

    @Test("What he answers meanwhile is a line beside him; before that, nothing")
    func line() {
        var conversation = OrbiConversation()
        _ = talk("NSDR, 10 minutes", OrbiReply(say: "Here it is."), &conversation)
        let since = conversation.exchanges.last?.id
        #expect(conversation.line(since: since) == nil)
        conversation.said("And tomorrow?")
        #expect(conversation.line(since: since) == nil)
        _ = conversation.received(OrbiReply(say: "Tomorrow too.", ask: "At what time?"))
        #expect(conversation.line(since: since) == "Tomorrow too. At what time?")
    }

    @Test("Asked for by name it begins, once; offered, it waits for a tap")
    func starts() throws {
        var conversation = OrbiConversation()
        let url = try #require(URL(string: "https://example.test/rest.mp4"))
        for start in [false, true] {
            let ref = try #require(talk("NSDR", OrbiReply(acts: [OrbiAct(type: .play)]), &conversation).first?.ref)
            #expect(conversation.toStart([]) == nil)
            conversation.set(ref, state: .done, result: .play(OrbiPlay(kind: .nsdr, id: "n", title: "NSDR", start: start), .video(url, title: "NSDR")))
            #expect(conversation.toStart([])?.ref == (start ? ref : nil))
            #expect(conversation.toStart([ref]) == nil)
        }
    }

    @Test("One thing is one card, two are two; the rest waits")
    func pile() {
        func card(_ ref: String, _ result: OrbiResult) -> OrbiCard { OrbiCard(ref: ref, act: OrbiAct(type: .tips), state: .done, result: result) }
        let five: [OrbiTip] = Array(OrbiTip.allCases.prefix(5))
        #expect(OrbiPile.shown([card("a", .tips(five))]) == ["a": 2])
        #expect(OrbiPile.shown([card("a", .tips(Array(five.prefix(1)))), card("b", .tips(five)), card("c", .tips(five))]) == ["a": 1, "b": 1, "c": 0])
        // What was written is no proposal: it is never held back.
        #expect(OrbiPile.shown([card("a", .drinks(name: "Coffee", ml: 120, count: 1))]).isEmpty)
        #expect(OrbiPile.proposed([card("a", .tips(five))]) == 5)
        #expect(OrbiPile.shown([card("a", .tips(five))], most: .max) == ["a": 5])
    }

    @Test("Once they speak the answers to tap are gone, and his question stays in what was said")
    func choices() {
        var conversation = OrbiConversation()
        let ask = OrbiAsk("Where are you now?", choices: [.init(key: "bed", label: "In bed")], step: 1, of: 3)
        _ = talk("I want to wind down", OrbiReply(asks: ask, topic: "wind_down"), &conversation)
        #expect(conversation.exchanges.last?.words?.asks?.choices.count == 1)
        conversation.said("In bed")
        #expect(conversation.exchanges.first?.words?.asks?.choices.isEmpty == true)
        #expect(conversation.history.contains { $0.text == "Where are you now?" })
    }

    @Test("A sound has no picture; a YouTube address is YouTube's own player; a minute is long enough to say how it was")
    func media() throws {
        let sound = OrbiMedia(title: "", url: try #require(URL(string: "https://example.test/nidra.m4a")))
        let tube = OrbiMedia(title: "", url: try #require(URL(string: "https://www.youtube.com/watch?v=aaaaaaaaaaa")))
        #expect(sound.isSound && sound.youtubeID == nil && !tube.isSound && tube.youtubeID == "aaaaaaaaaaa")
        let at = Date(timeIntervalSince1970: 1000)
        let opened = OrbiOpened(id: 1, resource: .media(sound), ref: nil, starts: true, at: at)
        #expect(!opened.lasted(now: at.addingTimeInterval(20)) && opened.lasted(now: at.addingTimeInterval(61)))
    }
}
