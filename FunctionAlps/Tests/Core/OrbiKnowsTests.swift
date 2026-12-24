import Foundation
import Testing
@testable import FunctionAlps

/// The newer acts as they come over the wire, the recap, and what goes with the next words (docs/orbi.md, `acts_version` 4).
@Suite("Orbi: a workout told, what he knows, the recap")
struct OrbiKnowsTests {
    private func reply(_ json: String) throws -> OrbiReply { try JSON.decode(OrbiReply.self, from: Data(json.utf8)) }

    private static let workout = #"""
    {"say":"Well done.","ask":null,"language":"en","acts":[{"type":"workout_log","title":"Strength","kind":"strength","date":"2026-12-24","missing":["reps"],"exercises":[
      {"name":"Bench press","exercise_id":"e1","sets":3,"reps":8,"weight_kg":62.5,"last":{"on":"2026-12-17","sets":3,"reps":8,"weight_kg":60}},
      {"name":"Row","seconds":1200,"distance_m":4000},{"name":"Curl","sets":2,"side":"each","detail":[{"reps":10,"weight_kg":10},{"reps":8,"weight_kg":12.5}]}]}]}
    """#

    @Test("A workout comes with its exercises, and what was not said stays empty")
    func workout() throws {
        let act = try #require(try reply(Self.workout).acts.first)
        guard case .workoutLog(var log) = act.payload else { Issue.record("no workout"); return }
        #expect(act.type == .workoutLog && log.minutes == nil && log.missing == ["reps"])
        #expect(log.exercises[0].weightKg == 62.5 && log.exercises[0].exerciseId == "e1" && log.exercises[0].last?.weightKg == 60)
        #expect(log.exercises[1].distanceM == 4000 && log.exercises[2].detail?[1].weightKg == 12.5)
        #expect(log.line.hasPrefix("Bench press 3 × 8 × 62.5 kg; Row"))
        log.recount()
        #expect(log.missing.isEmpty)
        log.exercises.append(.init(name: "Squat", last: .init(on: "2026-12-17", weightKg: 80)))
        log.recount()
        #expect(log.missing == ["sets", "reps", "weight"])
        #expect(log.entry.type == .workout && log.entry.kind == "strength")
    }

    @Test("What he knows: read, forgotten, corrected; everything only as a question")
    func memory() throws {
        let read = try reply(#"{"acts":[{"type":"memory","do":"read","parts":[{"scope":"general","from":"1970-01-01","facts":["Mood: good 3"],"notes":[{"id":"n-1","kind":"goal","text":"Run","on":"2026-12-24"}]}]}]}"#)
        guard case .memory(.read(let parts)) = read.acts.first?.payload else { Issue.record("no parts"); return }
        #expect(parts.first?.scope == .general && parts.first?.notes.first?.id == "n-1")
        func recall(_ body: String) throws -> OrbiPayload? { try reply(#"{"acts":[{"type":"memory",\#(body)}]}"#).acts.first?.payload }
        #expect(try recall(#""do":"forget","items":[{"id":"n-1","text":"Run"}]"#) == .memory(.forget([.init(id: "n-1", text: "Run")])))
        #expect(try recall(#""do":"forget","all":true"#) == .memory(.forgetAll))
        #expect(try recall(#""do":"correct","id":"n-1","text":"Walk","was":"Run""#) == .memory(.correct(id: "n-1", text: "Walk", was: "Run")))
        // Of a shape this build does not know: no act, never a failed reply.
        #expect(try reply(#"{"say":"Hm","acts":[{"type":"memory","do":"sell"}]}"#).acts.isEmpty)
    }

    @Test("One exercise over time: the curve is the oldest first, in the figure every time has")
    func history() throws {
        let act = try #require(try reply(#"{"acts":[{"type":"exercise_history","name":"Squat","count":2,"times":[{"on":"2026-12-17","sets":5,"reps":5,"weight_kg":80},{"on":"2026-12-10","sets":5,"reps":5,"weight_kg":77.5}],"best":{"on":"2026-12-17","weight_kg":80}}]}"#).acts.first)
        guard case .history(let history) = act.payload else { Issue.record("no history"); return }
        #expect(history.curve == [77.5, 80] && history.best?.weightKg == 80 && history.times[0].line == "5 × 5 × 80 kg")
        #expect(OrbiExerciseHistory(count: 1, times: [.init(on: "2026-12-10", reps: 5)]).curve.isEmpty)
        #expect(OrbiExerciseHistory(count: 2, times: [.init(on: "2026-12-10", reps: 8), .init(on: "2026-12-09", reps: 6, weightKg: 20)]).curve == [6, 8])
    }

    private func told(_ kinds: OrbiAct.Kind...) -> (OrbiConversation, [String]) {
        var talk = OrbiConversation()
        talk.said("My morning")
        let refs = talk.received(OrbiReply(acts: kinds.map { OrbiAct(type: $0, words: "x") })).map(\.ref)
        for ref in refs { talk.set(ref, state: .done, result: .pantry(added: ["x"], gone: [])) }
        return (talk, refs)
    }

    @Test("The recap: three things or more, whole, once for each stretch; nothing that was taken back")
    func recap() {
        var (talk, refs) = told(.pantry, .pantry)
        #expect(talk.toRecap.count == 2)
        let more = talk.received(OrbiReply(acts: [OrbiAct(type: .pantry)])).map(\.ref)
        talk.set(more[0], state: .done, result: .pantry(added: ["y"], gone: []))
        #expect(talk.toRecap == refs + more)
        let ref = talk.recap("What I wrote down", talk.toRecap)
        #expect(talk.card(ref)?.result == .recap(title: "What I wrote down", refs: refs + more) && talk.toRecap.isEmpty && talk.recapped == refs + more)
        talk.set(refs[0], state: .undone)
        #expect(talk.recapped(talk.recapped).map(\.ref) == [refs[1]] + more)
        // Never among what the model can complete.
        #expect(!talk.recent.contains { $0.ref == ref })
        talk.said("And one more")
        #expect(talk.toRecap.isEmpty)
    }

    @Test("The last workout told goes with the next words, as its card stands")
    func draft() throws {
        var talk = OrbiConversation()
        talk.said("Bench press")
        let ref = talk.received(try reply(Self.workout))[0].ref
        #expect(talk.workout == nil)
        guard case .workoutLog(var log) = talk.card(ref)?.act.payload else { Issue.record("no workout"); return }
        log.exercises[0].weightKg = 70
        talk.set(ref, state: .asks, result: .workoutLog(log))
        #expect(talk.workout?.ref == ref && talk.workout?.draft.exercises[0].weightKg == 70 && talk.waiting.count == 1)
        #expect(talk.recent.last?.about.hasPrefix("proposed, waits for a yes: Bench press") == true)
        let sent = String(decoding: try JSONEncoder().encode(talk.workout), as: UTF8.self)
        #expect(sent.contains("exercises"))
        talk.set(ref, state: .declined)
        #expect(talk.workout == nil)
    }

    @Test("Asked once a day, and 'never mind' ends it")
    func asked() throws {
        let reply = OrbiReply(asks: OrbiAsk("What was different?", choices: [.init(key: "screen", label: "A screen"), .init(key: OrbiAsk.skip, label: "Never mind")], step: 1, of: 2), topic: "slept_badly")
        var talk = OrbiConversation()
        talk.said("Slept badly")
        talk.explored(reply, said: "Slept badly")
        #expect(talk.thread?.topic == "slept_badly" && talk.thread?.asking == true)
        talk.leaveQuestion()
        #expect(talk.thread == nil)
        var log = OrbiLog(userId: "u"), entry = OrbiLog.Entry(id: UUID(), at: Date(), said: "Slept badly")
        log.add(entry, now: Date())
        log.ask("slept_badly", for: entry.id)
        #expect(log.asked(now: Date()) == ["slept_badly"] && log.asked(now: Date().addingTimeInterval(25 * 3600)).isEmpty)
        // A day kept by the build before reads as before.
        entry.asked = nil
        let old = try JSONEncoder().encode(OrbiLog(userId: "u", entries: [entry]))
        #expect(!String(decoding: old, as: UTF8.self).contains("asked"))
        #expect(try JSONDecoder().decode(OrbiLog.self, from: old).entries.count == 1)
    }

    @Test("The four languages, by their small words, and the fixed answer in the one that was spoken")
    func languages() {
        #expect(SpokenLanguage.of("Ich habe schlecht geschlafen") == .german && SpokenLanguage.of("Ho dormito male") == .italian)
        #expect(SpokenLanguage.of("J'ai mal dormi") == .french && SpokenLanguage.of("I slept badly") == .english && SpokenLanguage.of("Espresso") == nil)
        #expect(CoachCopy.reply(for: .emergency, to: "Ich habe Schmerzen in der Brust").answer.contains("Rufen Sie jetzt die 144"))
        #expect(CoachCopy.reply(for: .selfHarm, to: "Voglio morire").answer.contains("143 (Telefono Amico)"))
        #expect(CoachGuard.reasons("Non riesco a respirare").contains(.emergency) && CoachGuard.reasons("Ich will nicht mehr leben").contains(.selfHarm))
        #expect(CoachGuard.reasons("Ich habe Eier und Brot gegessen").isEmpty)
    }
}
