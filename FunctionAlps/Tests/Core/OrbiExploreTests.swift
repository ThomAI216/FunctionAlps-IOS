import Foundation
import Testing
@testable import FunctionAlps

private func read(_ json: String) throws -> OrbiReply { try JSON.decode(OrbiReply.self, from: Data(json.utf8)) }

@Suite("Orbi: curious first, then one thing")
struct OrbiExploreTests {
    private let question = #"{"say":"Avec plaisir.","ask":{"text":"Vous connaissez la NSDR ?","choices":[{"key":"yes","label":"Oui"},{"key":"no","label":"Jamais"},{"key":"pick","label":"Choisissez pour moi"}],"step":1,"of":3},"acts":[],"fixed":null,"referral":false,"looked":[],"topic":"wind_down"}"#
    private let one = #"{"say":"Une voix qui guide, les yeux fermés.","ask":null,"acts":[{"type":"play","kind":"nsdr","id":"wd#0","title":"10-minute NSDR","minutes":10,"start":false}],"topic":"wind_down"}"#

    @Test("Our own film has a French file: a French app takes it with its title; without one the address stays")
    func filmInFrench() {
        var film = ActionCardRow.RawLink(kind: "video", url: "https://x/film.mp4", title: "One day with sugar")
        film.speakFrench(url: " ", title: "Une journée")
        #expect(film.url == "https://x/film.mp4" && film.title == "One day with sugar")
        film.speakFrench(url: "https://x/film-fr.mp4", title: "Une journée avec le sucre")
        #expect(film.url == "https://x/film-fr.mp4" && film.title == "Une journée avec le sucre")
    }

    @Test("A question with its answers, and the plain text of an older server")
    func ask() throws {
        let reply = try read(question)
        #expect(reply.asks?.choices.map(\.key) == ["yes", "no", OrbiAsk.pick] && reply.asks?.step == 1 && reply.asks?.of == 3 && reply.topic == "wind_down")
        let plain = try read(#"{"say":null,"ask":"How hard was it?","acts":[{"type":"workout","kind":"walk"}]}"#)
        #expect(plain.ask == "How hard was it?" && plain.asks?.choices.isEmpty == true && plain.topic == nil && plain.acts.count == 1)
        #expect(try read(#"{"say":"x","ask":null,"acts":[]}"#).asks == nil)
    }

    @Test("The three quick answers of a workout only when the question brings none")
    func effort() throws {
        var talk = OrbiConversation()
        _ = talk.received(OrbiReply(ask: "How hard was it?", acts: [OrbiAct(type: .workout, kind: "strength")]))
        guard case .orbi(_, let old) = talk.items.last else { Issue.record("no words"); return }
        #expect(old.effort)
        _ = talk.received(OrbiReply(asks: OrbiAsk("How hard?", choices: [.init(key: "easy", label: "Easy"), .init(key: "hard", label: "Hard")]), acts: [OrbiAct(type: .workout, kind: "strength")]))
        guard case .orbi(_, let new) = talk.items.last else { Issue.record("no words"); return }
        #expect(!new.effort && new.asks?.choices.count == 2)
    }

    @Test("The exploration: their words, the questions, what was offered; over when the server says so")
    func thread() throws {
        var talk = OrbiConversation()
        talk.explored(try read(question), said: "Une routine pour me détendre")
        #expect(talk.thread == OrbiThread(topic: "wind_down", step: 1, asking: true, said: ["Une routine pour me détendre"], shown: [], key: nil))
        talk.explored(try read(one), said: "Je suis déjà au lit")
        #expect(talk.thread?.asking == false && talk.thread?.step == 1 && talk.thread?.shown == ["wd#0"] && talk.thread?.said.count == 2)
        // A tap on a card is no reply of the server's: the exploration stands.
        _ = talk.received(OrbiReply(acts: [OrbiAct(type: .drink, id: "tea")]))
        #expect(talk.thread != nil)
        talk.explored(OrbiReply(say: "Noted."), said: "Two coffees")
        #expect(talk.thread == nil)
    }

    @Test("What is sent: the thread with the tapped key, what can start here, the day's sentences")
    func request() throws {
        var request = OrbiRequest(text: "Oui", locale: "fr", timeZone: "Europe/Zurich", page: "home", menu: nil, history: [], drinks: [], actions: [], supplements: [], recent: [])
        request.thread = OrbiThread(topic: "stress", step: 1, asking: true, said: ["Je suis stressé"], shown: [], key: "yes")
        request.play = [OrbiPlayItem(id: "wd#0", name: "10-minute NSDR", kind: .nsdr, minutes: 10)]
        request.daySaid = ["Je n'ai pas aimé la respiration."]
        let url = try #require(URL(string: "https://example.test")), body = try #require(HTTPRequest.json(.post, url, body: request).body)
        let sent = try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(sent["acts_version"] as? Int == 6 && (sent["day_said"] as? [String])?.count == 1)
        #expect((sent["thread"] as? [String: Any])?["key"] as? String == "yes" && (sent["play"] as? [[String: Any]])?.first?["kind"] as? String == "nsdr")
    }

    @Test("From the bank: breathing cards, and each film once, a guided rest by its name")
    func list() {
        let film = ActionCardRow.RawLink(kind: "video", url: "https://www.youtube.com/watch?v=KHIbgSN2qAU", title: "10-minute NSDR")
        let bank = [ActionCardRow(id: "box", cardKind: "breath", durationMin: 3, title: "Box breathing"), ActionCardRow(id: "wd", cardKind: "routine", durationMin: 12, title: "Wind down", resources: [film]),
                    ActionCardRow(id: "st", cardKind: "movement", durationMin: 2, title: "Evening stretch", resources: [film, .init(kind: "video", url: "https://example.test/s.mp4", title: "Stretch")])]
        let items = OrbiPlayItem.list(bank, locale: "en")
        #expect(items.map(\.id) == [OrbiPlayItem.pacer, "box", "wd#0", "st#1"] && items.map(\.kind) == [.breath, .breath, .nsdr, .video] && items.map(\.minutes) == [nil, 3, 10, 2])
        #expect(OrbiPlayItem.parts("wd#0") == ("wd", 0) && OrbiPlayItem.parts("box") == ("box", nil))
    }

    @Test("Their sentences of the day, oldest first, never a photo without words")
    func day() {
        let now = Date(), log = OrbiLog(userId: "u", entries: [.init(id: UUID(), at: now.addingTimeInterval(-90_000), said: "yesterday"), .init(id: UUID(), at: now.addingTimeInterval(-3000), said: "a"),
                                                               .init(id: UUID(), at: now.addingTimeInterval(-2000), said: nil, photo: "menu"), .init(id: UUID(), at: now.addingTimeInterval(-1000), said: "b")])
        #expect(log.said(now: now) == ["a", "b"] && log.said(now: now, most: 1) == ["b"])
    }
}
