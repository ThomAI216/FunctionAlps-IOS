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

    @Test("Changed with a finger a card shows it at once; several taps are one change, and what he filled in from a habit is theirs then")
    func touched() {
        var change = OrbiAct(type: .drink, ref: "c1")
        change.count = 3
        #expect(OrbiTouched.result(.drinks(name: "Coffee", ml: 120, count: 2), change) == .drinks(name: "Coffee", ml: 120, count: 3))
        change.ml = 200
        #expect(OrbiTouched.result(.drinks(name: "Coffee", ml: 120, count: 2), change) == .drinks(name: "Coffee", ml: 200, count: 3))
        let walk = OrbiDayEntry.training(LifeTraining(kind: .walk, at: "09:10", minutes: 20, effort: .easy))
        #expect(OrbiTouched.result(.entry(walk), OrbiAct(type: .workout, minutes: 40)) == .entry(.training(LifeTraining(kind: .walk, at: "09:10", minutes: 40, effort: .easy))))
        #expect(OrbiTouched.result(.ticked(names: ["Iron"], already: []), change) == nil)

        var usual = OrbiAct(type: .workout, kind: "walk", minutes: 15)
        usual.asUsual = ["minutes", "at"]
        #expect(usual.isUsual("minutes") && usual.settled(OrbiAct(type: .workout, minutes: 30)).asUsual == ["at"])
        #expect(usual.settled(OrbiAct(type: .workout, minutes: 30)).minutes == 30)
    }

    @Test("A step moved with a finger is read back as the nearest word of the check-in, in both directions of the scale")
    func signalRead() {
        #expect(OrbiSignalRead.index(1) == 0 && OrbiSignalRead.index(10) == 4)
        for step in 1...10 {
            var act = OrbiAct(type: .checkin)
            act.answers.sliders[CheckinSheet.path(.sleep, .morning)] = OrbiSignalRead.index(step)
            let read = OrbiSignalRead.sheet(act, kind: .morning).step(.sleep) ?? 0
            #expect(abs(read - step) <= 2, "step \(step) came back as \(read)")
        }
        #expect(OrbiSignalRead.sheet(OrbiAct(type: .checkin), kind: .morning).step(.sleep) == nil)
    }

    @Test("While they talk a card stands apart from the turns; it is no card of the conversation yet")
    func live() {
        var conversation = OrbiConversation()
        conversation.live = [OrbiCard(ref: "l1", act: OrbiAct(type: .drink), state: .live, result: .drinks(name: "Coffee", ml: 120, count: 1))]
        #expect(conversation.isEmpty && conversation.allCards.isEmpty && conversation.waiting.isEmpty)
    }

    @Test("What they told stays whole, in its order; corrected later it changes where it is and is shown once more at the end")
    func whole() throws {
        var conversation = OrbiConversation()
        let work = talk("Two coffees and a walk", OrbiReply(say: "Noted.", acts: [OrbiAct(type: .drink), OrbiAct(type: .workout, kind: "walk")]), &conversation)
        let coffee = work[0].ref, walk = work[1].ref
        conversation.set(coffee, state: .done, result: .drinks(name: "Coffee", ml: 120, count: 2))
        conversation.set(walk, state: .done, result: .entry(.training(LifeTraining(kind: .walk, at: "09:10", minutes: 20, effort: .easy))))
        #expect(conversation.exchanges[0].cards.map(\.ref) == [coffee, walk] && conversation.exchanges[0].cards.allSatisfy(\.isKept))

        _ = talk("Three coffees, not two", OrbiReply(say: "Three, then.", acts: [OrbiAct(type: .drink, ref: coffee, count: 3), OrbiAct(type: .drink, ref: coffee, at: "09:00")]), &conversation)
        conversation.set(coffee, state: .done, result: .drinks(name: "Coffee", ml: 120, count: 3))
        #expect(conversation.exchanges[1].again.map(\.ref) == [coffee] && conversation.exchanges[1].cards.isEmpty)
        for turn in conversation.exchanges.map({ $0.cards + $0.again }) {
            for card in turn where card.ref == coffee { #expect(card.result == .drinks(name: "Coffee", ml: 120, count: 3)) }
        }
        // Changed with a finger, it is before their eyes already.
        _ = conversation.received(OrbiReply(acts: [OrbiAct(type: .drink, ref: walk)]), byTouch: true)
        #expect(conversation.exchanges[1].again.count == 1)
        // An offer is no card of theirs.
        #expect(!OrbiCard(ref: "x", act: OrbiAct(type: .tips), state: .done, result: .tips([.water])).isKept)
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
