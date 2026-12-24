import Foundation
import Testing
@testable import FunctionAlps

/// Cards while they talk (docs/orbi.md, "While they talk, and when they have finished"): created once, changed in place, written only at the end.
@Suite("Orbi: cards while they talk")
struct OrbiLiveTests {
    private func reply(_ json: String) throws -> OrbiReply { try JSON.decode(OrbiReply.self, from: Data(json.utf8)) }
    private func preview(_ act: OrbiAct) -> OrbiResult { act.type == .drink ? .drinks(name: act.id ?? "", ml: act.ml ?? 0, count: act.count ?? 1) : .nothing }

    private func morning() throws -> OrbiConversation {
        var talk = OrbiConversation()
        talk.heard(try reply(#"""
        {"mode":"live","part":1,"gone":[],"acts":[{"type":"checkin","about":"sleep","day":"today","sliders":[{"path":"sleep.refreshed","index":3,"score":7}],"pills":[{"path":"sleep.wind_down","keys":["reading"]}],"ticks":["woke at 3"]},
          {"type":"drink","id":"espresso","ml":40,"count":2,"as_usual":["id","ml"]},{"type":"note","words":"shower"}]}
        """#), preview: preview)
        return talk
    }

    @Test("A card is made once and changed where it stands; a mistake goes; nothing of it is in the conversation yet")
    func live() throws {
        var talk = try morning()
        #expect(talk.live.map(\.ref) == ["c1", "c2", "c3"] && talk.live.allSatisfy { $0.state == .live } && talk.isEmpty)
        #expect(talk.live[0].act.score == 7 && talk.live[0].act.about == "sleep" && talk.live[0].act.ticks == ["woke at 3"] && talk.live[1].act.asUsual == ["id", "ml"])
        talk.heard(try reply(#"{"acts":[{"type":"drink","ref":"c2","id":"espresso","ml":40,"count":1},{"type":"workout","kind":"walk","minutes":15},{"type":"note","ref":"c9","words":"x"}],"gone":["c3"]}"#), preview: preview)
        #expect(talk.live.map(\.ref) == ["c1", "c2", "c4"] && talk.live[1].result == .drinks(name: "espresso", ml: 40, count: 1))
    }

    @Test("Changed with a finger it goes back so; taken away it does not come back")
    func touched() throws {
        var talk = try morning()
        talk.change(live: "c2", preview: preview) { $0.count = 3 }
        talk.drop(live: "c3")
        #expect(talk.live.map(\.ref) == ["c1", "c2"] && talk.live[1].result == .drinks(name: "espresso", ml: 40, count: 3))
        let sent = talk.cardsSoFar
        #expect(sent.map(\.ref) == ["c1", "c2", "c3"] && sent.map(\.touched) == [false, true, true])
        // In the shape it came in: lists, and the figure beside its answer.
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let wire = try #require(try JSONSerialization.jsonObject(with: encoder.encode(sent)) as? [[String: Any]]), act = try #require(wire[0]["act"] as? [String: Any])
        let slider = try #require((act["sliders"] as? [[String: Any]])?.first)
        #expect(slider["path"] as? String == "sleep.refreshed" && slider["score"] as? Int == 7 && (act["pills"] as? [[String: Any]])?.count == 1 && act["about"] as? String == "sleep")
        #expect((wire[1]["act"] as? [String: Any])?["as_usual"] as? [String] == ["id", "ml"] && (wire[1]["act"] as? [String: Any])?["sliders"] == nil)
        // Something else done meanwhile, a tap on an earlier card, writes nothing of them.
        #expect(talk.received(OrbiReply(acts: [OrbiAct(type: .note, words: "x")])).count == 1 && talk.live.count == 2)
        let work = talk.received(try reply(#"{"mode":"end","say":"Good."}"#))
        #expect(work.map(\.ref) == ["c1", "c2"] && talk.live.isEmpty && talk.dropped.isEmpty)
    }

    @Test("Changed with a finger while a question is on its way: the answer, which does not know, leaves it; the next one may change it")
    func fresh() throws {
        var talk = try morning()
        talk.asksLive()
        talk.change(live: "c2", preview: preview) { $0.count = 3 }
        let late = try reply(#"{"mode":"end","acts":[{"type":"drink","ref":"c2","id":"espresso","ml":40,"count":1}],"gone":["c2"]}"#)
        talk.heard(late, preview: preview)
        #expect(talk.live[1].act.count == 3 && talk.cardsSoFar[1].touched)
        var over = talk
        _ = over.received(late)
        #expect(over.card("c2")?.act.count == 3)
        talk.asksLive()
        talk.heard(try reply(#"{"acts":[{"type":"drink","ref":"c2","id":"espresso","ml":40,"count":1}]}"#), preview: preview)
        #expect(talk.live[1].act.count == 1)
    }

    @Test("The end: the same cards with their refs become the turn's, as he corrected them last; the question stands on its card")
    func end() throws {
        var talk = try morning()
        talk.said("I slept badly, one coffee, a shower and my walk")
        let work = talk.received(try reply(#"""
        {"mode":"end","say":"Take it easy.","gone":["c3"],"ask":{"text":"What was different?","choices":[{"key":"a","label":"A"},{"key":"skip","label":"Never mind"}],"step":1,"of":2,"for_ref":"c1"},"topic":"slept_badly",
         "acts":[{"type":"drink","ref":"c2","id":"espresso","ml":40,"count":1},{"type":"workout","kind":"walk","minutes":15}]}
        """#))
        #expect(work.map(\.ref) == ["c1", "c2", "c4"] && work.allSatisfy { !$0.isUpdate } && work[1].change.count == 1)
        let turn = try #require(talk.exchanges.last)
        #expect(turn.cards.map(\.ref) == ["c1", "c2", "c4"] && turn.cards.allSatisfy { $0.state == .working } && turn.words?.asks?.forRef == "c1")
        // A question for a card this reply makes gets its ref here.
        var other = OrbiConversation()
        other.said("Bench press")
        _ = other.received(try reply(#"{"ask":{"text":"How many?","for_act":1},"acts":[{"type":"note","words":"x"},{"type":"workout","kind":"strength"}]}"#))
        #expect(other.exchanges.last?.words?.asks?.forRef == "c2")
    }

    @Test("A breath is worth a question when something is new, or taken back; one at a time, twenty-five at most")
    func breaths() {
        var telling = OrbiTelling()
        telling.hears("I slept")
        #expect(telling.next() == nil)
        telling.hears("I slept quite badly")
        #expect(telling.next() == "I slept quite badly" && telling.part == 1)
        telling.hears("I slept quite badly and then I had two coffees")
        #expect(telling.next() == nil, "one is on its way")
        telling.answered()
        #expect(telling.next() != nil && telling.next() == nil)
        telling.answered()
        #expect(telling.next() == nil, "nothing new")
        telling.hears("I slept quite badly and then I had two coffees no one")
        #expect(telling.next() != nil, "taken back")
        telling.answered(enough: true)
        telling.hears("I slept quite badly and then I had two coffees no one and I went for a long walk")
        #expect(telling.next() == nil && telling.closed)
        let talk = telling.talk
        telling.end()
        #expect(telling.part == 0 && !telling.closed && telling.talk != talk)
        for n in 0..<40 { telling.hears(telling.now + " one\(n) two\(n) three\(n) four\(n)"); if telling.next() != nil { telling.answered() } }
        #expect(telling.part == OrbiTelling.most)
    }

    @Test("The hours of a night: over midnight and after it, corrected one by one, moved by quarters, back as they came")
    func night() throws {
        var talk = OrbiConversation()
        talk.heard(try reply(#"{"mode":"live","acts":[{"type":"checkin","about":"sleep","day":"today","sliders":[],"pills":[],"night":{"bed":"05:00","wake":"09:30"}}]}"#), preview: preview)
        let night = try #require(talk.live[0].act.night)
        #expect(night == OrbiNight(bed: "05:00", wake: "09:30") && night.length == 270 && OrbiNight(bed: "23:30", wake: "07:00").length == 450)
        #expect(night.merging(OrbiNight(wake: "10:00")) == OrbiNight(bed: "05:00", wake: "10:00") && OrbiNight(bed: "05:00").length == nil)
        // A length they said stands until an hour is moved.
        let said = OrbiNight(bed: "23:00", wake: "07:00", minutes: 360)
        #expect(said.length == 360 && said.moved(wake: "07:15").length == 495 && said.merging(OrbiNight(bed: "22:00")).minutes == nil)
        #expect(OrbiNight.step("09:30", 15) == "09:45" && OrbiNight.step("23:50", 15) == "00:00" && OrbiNight.step("00:00", -15) == "23:45" && OrbiNight.step("06:20", -15) == "06:15" && OrbiNight.step("06:20", 15) == "06:30")
        #expect(OrbiNight(wake: "09:30").start(bed: true) == "01:30" && OrbiNight(bed: "05:00").start(bed: false) == "13:00")
        // Into the check-in: what they did not tell keeps what stood there.
        let kept = SleepSpecials(bedTime: "23:10", wakeTime: "06:40", durationMin: 450, latency: "lt_15")
        #expect(night.into(kept) == SleepSpecials(bedTime: "05:00", wakeTime: "09:30", durationMin: 270, latency: "lt_15"))
        #expect(OrbiNight(wake: "07:10").into(kept).durationMin == 480 && OrbiNight(bed: "23:00").into(SleepSpecials()).durationMin == nil)
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let wire = try #require(try JSONSerialization.jsonObject(with: encoder.encode(talk.cardsSoFar)) as? [[String: Any]])
        #expect(((wire[0]["act"] as? [String: Any])?["night"] as? [String: Any])?["bed"] as? String == "05:00")
    }

    @Test("Words whose hours are in the check-in are not read again for the circle; a day kept before reads as before")
    func told() throws {
        var log = OrbiLog(userId: "u")
        let entry = OrbiLog.Entry(id: UUID(), at: Date(), said: "I slept from 5 to 9:30")
        log.add(entry, now: Date())
        let before = String(decoding: try JSONEncoder().encode(log), as: UTF8.self)
        #expect(log.entries[0].night == nil && !before.contains("night"))
        log.keepsNight(true, for: entry.id)
        #expect(try JSONDecoder().decode(OrbiLog.self, from: JSONEncoder().encode(log)).entries[0].night == true)
    }

    @Test("What he looks at is said, and goes back as it came")
    func looking() throws {
        let reply = try reply(#"{"looking":{"text":"Looking at your last 30 days.","look":[{"round":1,"read":"compare","a":{"of":"signal","name":"rested"},"b":{"of":"drink","name":"coffee"},"from":"2026-11-24","to":"2026-12-24"}]},"language":"en"}"#)
        let looking = try #require(reply.looking)
        #expect(reply.acts.isEmpty && looking.look[0].a == .init(of: "signal", name: "rested"))
        let sent = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(looking.look)) as? [[String: Any]])
        #expect(sent[0]["round"] as? Int == 1 && (sent[0]["b"] as? [String: Any])?["name"] as? String == "coffee" && sent[0]["words"] == nil)
    }
}
