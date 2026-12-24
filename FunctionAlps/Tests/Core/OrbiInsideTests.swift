import Foundation
import Testing
@testable import FunctionAlps

/// Where the one globe stands (docs/orbi.md, "The page"): at the upper edge, as large as the two buttons allow, and beside whatever is open.
@Suite("Orbi's page: where he stands")
struct OrbiStandTests {
    /// iPhone SE, mini, 16, 16 Pro Max: width, height inside the safe area (above the field), clock, screen.
    static let rooms = [
        OrbiRoom(width: 375, height: 560, top: 20, screen: 667), OrbiRoom(width: 375, height: 640, top: 50, screen: 812),
        OrbiRoom(width: 393, height: 680, top: 59, screen: 852), OrbiRoom(width: 440, height: 780, top: 62, screen: 956),
    ]

    /// From the edge of the sphere to the middle of a button, on the screen.
    private func air(_ spot: OrbiStand.Spot, _ room: OrbiRoom) -> Double {
        let across = room.width / 2 - OrbiStand.side - OrbiStand.button / 2, down = spot.y - (OrbiStand.under + OrbiStand.button / 2)
        return (across * across + down * down).squareRoot() - spot.reach - OrbiStand.button / 2
    }

    @Test("He begins at the upper edge of the screen and never goes under a button", arguments: rooms)
    func atTheTop(_ room: OrbiRoom) {
        for stand in [OrbiStand.full, .words, .cards] {
            let spot = stand.spot(in: room)
            #expect(abs(spot.y - spot.reach + room.top + OrbiStand.beyond) < 0.01, "\(stand)")
            #expect(air(spot, room) >= OrbiStand.air - 0.01, "\(stand) \(air(spot, room))")
            #expect(spot.x == room.width / 2)
        }
    }

    @Test("Larger than he was, and the words begin higher")
    func larger() {
        let room = Self.rooms[2]
        // He was 311 at the opening, 160 at most in a turn; the greeting began 379 points under the clock.
        #expect(OrbiStand.full.spot(in: room).size > 330 && OrbiStand.full.below(in: room) < 280)
        #expect(OrbiStand.cards.spot(in: room).size > 160 && OrbiStand.cards.below(in: room) < 160)
        #expect(OrbiStand.words.spot(in: room).size > OrbiStand.cards.spot(in: room).size)
    }

    @Test("The words are never under him, wherever he stands", arguments: rooms)
    func below(_ room: OrbiRoom) {
        for stand in [OrbiStand.full, .words, .cards, .small] {
            let spot = stand.spot(in: room)
            #expect(stand.below(in: room) >= spot.y + spot.reach, "\(stand)")
        }
        // The strokes of a check-in go round him, inside the page.
        let ring = OrbiStand.ring.spot(in: room), outer = ring.size / 1.24
        #expect(outer * 2 <= room.width && OrbiStand.ring.below(in: room) > ring.y + outer)
    }

    @Test("Beside something open: whole, in the lower right corner", arguments: rooms)
    func aside(_ room: OrbiRoom) {
        let spot = OrbiStand.aside.spot(in: room)
        #expect(spot.x + spot.size / 2 <= room.width && spot.y + spot.size / 2 <= room.height && spot.x > room.width * 0.7 && spot.size >= 60)
    }

    @Test("Very large type: the words come first")
    func largeType() {
        var room = Self.rooms[2]
        room.largeType = true
        #expect(OrbiStand.full.spot(in: room).size <= 190 && OrbiStand.cards.spot(in: room).size <= 120)
    }

    @Test("He stays large while nothing competes with him")
    func turns() {
        func stand(cards: Int = 0, waiting: Bool = false, words: Int = 0, photo: Bool = false, ring: Bool = false) -> OrbiStand {
            OrbiStand.standing(cards: cards, waiting: waiting, words: words, photo: photo, ring: ring, fixed: false)
        }
        #expect(stand(waiting: true) == .full && stand(words: 60) == .words && stand(cards: 1, words: 60) == .cards)
        #expect(stand(words: 300) == .cards && stand(cards: 1, ring: true) == .ring && stand(waiting: true, photo: true) == .cards)
    }

    @Test("Reading further he makes room, and does not flicker between the two")
    func away() {
        #expect(OrbiStand.away(by: 0) == false && OrbiStand.away(by: -120) == true && OrbiStand.away(by: 90) == true && OrbiStand.away(by: -30) == nil)
    }
}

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
