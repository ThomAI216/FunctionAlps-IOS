import Foundation
import Testing
@testable import FunctionAlps

private func reply(_ json: String) throws -> OrbiReply { try JSON.decode(OrbiReply.self, from: Data(json.utf8)) }

@Suite("Orbi: the reply")
struct OrbiDecodingTests {
    @Test("An act of an unknown type is skipped, never a failed reply")
    func unknown() throws {
        let read = try reply(#"{"say":"Noted.","ask":null,"acts":[{"type":"levitate","x":1},{"type":"meal","words":"soup"},{"words":"no type"}],"fixed":null}"#)
        #expect(read.acts.map(\.type) == [.meal])
        #expect(read.say == "Noted." && read.ask == nil && !read.referral)
    }

    @Test("Missing and misshaped fields read as not said; snake_case is converted")
    func fields() throws {
        let read = try reply(#"{"acts":[{"type":"workout","minutes":"a while"},{"type":"recipes","query":"lentils","max_minutes":30,"prep":true}],"referral":true}"#)
        #expect(read.acts[0].minutes == nil && read.acts[0].kind == nil && read.acts[0].ids.isEmpty)
        #expect(read.acts[1].maxMinutes == 30 && read.acts[1].prep == true)
        #expect(read.referral)
    }

    @Test("A check-in's answers come with their paths untouched")
    func checkin() throws {
        let read = try reply(#"{"acts":[{"type":"checkin","day":"today","sliders":[{"path":"energy.body","index":1}],"pills":[{"path":"sleep.wake_count","keys":["2"]}]}]}"#)
        #expect(read.acts[0].answers.sliders == ["energy.body": 1])
        #expect(read.acts[0].answers.pills == ["sleep.wake_count": ["2"]])
    }

    @Test("Every new act of the contract is known")
    func kinds() throws {
        let types = ["show_workouts", "show_exercises", "show_articles", "suggest_actions", "recipes", "tips", "photo", "discomfort"]
        let acts = types.map { #"{"type":"\#($0)"}"# }.joined(separator: ",")
        #expect(try reply("{\"acts\":[\(acts)]}").acts.count == types.count)
    }

    @Test("The tips the server may send all have words here")
    func tips() {
        let server = ["water", "water_between_drinks", "eat_before_going_out", "walk_after_meal", "walk_next_day", "protein_breakfast", "vegetables_next_day",
                      "light_dinner", "early_night", "daylight", "easy_day", "breathe", "break_from_sitting", "last_coffee_earlier"]
        #expect(OrbiTip.allCases.map(\.rawValue) == server)
    }
}

@Suite("Orbi: the conversation")
struct OrbiConversationTests {
    @Test("Several things said are several cards, in their order")
    func several() {
        var talk = OrbiConversation()
        talk.said("two coffees, magnesium, a bad night")
        let work = talk.received(OrbiReply(say: "Noted.", acts: [OrbiAct(type: .drink, id: "coffee", count: 2), OrbiAct(type: .supplement, ids: ["m"]),
                                                                 OrbiAct(type: .checkin)]))
        #expect(work.map(\.ref) == ["c1", "c2", "c3"])
        #expect(talk.allCards.map(\.act.type) == [.drink, .supplement, .checkin])
        #expect(talk.recent.map(\.ref) == ["c1", "c2", "c3"])
    }

    @Test("A known ref completes its card where it stands")
    func ref() {
        var talk = OrbiConversation()
        talk.said("a workout")
        _ = talk.received(OrbiReply(ask: "How hard was it?", acts: [OrbiAct(type: .workout, kind: "strength")]))
        talk.said("it was hard")
        let work = talk.received(OrbiReply(acts: [OrbiAct(type: .workout, ref: "c1", effort: "hard")]))
        #expect(work == [OrbiWork(ref: "c1", isUpdate: true, change: OrbiAct(type: .workout, ref: "c1", effort: "hard"))])
        #expect(talk.allCards.count == 1)
        #expect(talk.card("c1")?.act.kind == "strength" && talk.card("c1")?.act.effort == "hard")
    }

    @Test("A ref to another type, or to a card taken back, does nothing")
    func wrongRef() {
        var talk = OrbiConversation()
        _ = talk.received(OrbiReply(acts: [OrbiAct(type: .drink, id: "tea")]))
        let otherType = talk.received(OrbiReply(acts: [OrbiAct(type: .meal, ref: "c1")]))
        #expect(otherType.isEmpty)
        talk.set("c1", state: .undone)
        let takenBack = talk.received(OrbiReply(acts: [OrbiAct(type: .drink, ref: "c1", ml: 300)]))
        #expect(takenBack.isEmpty)
        #expect(talk.recent.isEmpty)
    }

    @Test("Earlier cards fold once the member speaks again, and the current words are not history")
    func turns() {
        var talk = OrbiConversation()
        talk.said("a tea")
        _ = talk.received(OrbiReply(say: "Noted.", acts: [OrbiAct(type: .drink, id: "tea")]))
        #expect(talk.earlierCards.isEmpty)
        talk.said("and a soup")
        #expect(talk.earlierCards == ["c1"])
        #expect(talk.history.map(\.text) == ["a tea", "Noted."])
    }

    @Test("Words a barrier stopped are never sent again")
    func stopped() {
        var talk = OrbiConversation()
        talk.said("something", stopped: true)
        talk.said("a tea")
        #expect(talk.history.isEmpty)
    }

    @Test("The phone stops what needs a person, not an ordinary ache")
    @MainActor
    func barriers() {
        #expect(OrbiModel.stops("My neck hurts a bit and my stomach is bloated") == nil)
        #expect(OrbiModel.stops("J'ai un peu mal à la nuque") == nil)
        #expect(OrbiModel.stops("I have a chest pain") == .emergency)
    }
}

@Suite("Orbi: into today")
struct OrbiDayEntryTests {
    private let day = LifeDay.standard(weekday: 2)

    @Test("No time and no length: thirty minutes ending now, five for a moment")
    func defaults() {
        let now = 18 * 60
        #expect(OrbiDayEntry.make(OrbiAct(type: .workout, kind: "strength"), nowMinute: now) == .training(LifeTraining(kind: .strength, at: "17:30", minutes: 30, effort: .medium)))
        #expect(OrbiDayEntry.make(OrbiAct(type: .moment, at: "07:05", kind: "breath"), nowMinute: now) == .moment(LifeMoment(kind: .breath, at: "07:05", minutes: 5)))
    }

    @Test("Mobility is yoga, a snack is a movement break")
    func kinds() {
        #expect(OrbiDayEntry.make(OrbiAct(type: .workout, at: "08:00", kind: "mobility"), nowMinute: 600) == .training(LifeTraining(kind: .yoga, at: "08:00", minutes: 30, effort: .easy)))
        #expect(OrbiDayEntry.make(OrbiAct(type: .workout, at: "08:00", kind: "snack"), nowMinute: 600) == .moment(LifeMoment(kind: .move, at: "08:00", minutes: 5)))
        #expect(OrbiDayEntry.make(OrbiAct(type: .workout, kind: "climbing"), nowMinute: 600) == nil)
    }

    @Test("Added once, completed, and taken out again")
    func change() throws {
        let entry = try #require(OrbiDayEntry.make(OrbiAct(type: .workout, at: "17:00", kind: "endurance", minutes: 45), nowMinute: 1200))
        let added = try #require(entry.added(to: day))
        #expect(added.training.count == 1)
        #expect(entry.added(to: added) == added)
        let harder = entry.updated(with: OrbiAct(type: .workout, effort: "hard"))
        #expect(harder.effort == .hard && harder.at == "17:00" && harder.minutes == 45)
        #expect(entry.removed(from: added) == day)
    }

    @Test("A full day takes no more")
    func full() {
        var busy = day
        busy.training = (0..<LifeDayEdit.maxTraining).map { LifeTraining(kind: .walk, at: "0\($0 + 6):00", minutes: 30, effort: .easy) }
        #expect(OrbiDayEntry.make(OrbiAct(type: .workout, at: "18:00", kind: "strength"), nowMinute: 1200)?.added(to: busy) == nil)
    }
}

@Suite("Orbi: the ache form")
struct OrbiAcheTests {
    private func form(_ since: OrbiAche.Since? = .fewDays, _ start: OrbiAche.Start? = .wokeWithIt, _ signs: [OrbiAche.Sign] = [.nothing],
                      area: OrbiAche.Area = .neck) -> OrbiAche {
        var form = OrbiAche(area: area)
        form.since = since
        form.start = start
        for sign in signs { form.toggle(sign) }
        return form
    }

    @Test("It can be sent once every question has an answer")
    func complete() {
        #expect(form().complete)
        #expect(!form(nil).complete)
        #expect(!form(.today, nil).complete)
        #expect(!form(.today, .gradual, []).complete)
    }

    @Test("None of these stands alone")
    func alone() {
        #expect(form(.today, .gradual, [.fever, .nothing]).signs == [.nothing])
        #expect(form(.today, .gradual, [.nothing, .fever]).signs == [.fever])
    }

    @Test("The message starts with Orbi and the area, and carries the answers")
    func message() {
        let lines = form(.fewDays, .wokeWithIt, [.tingling, .fever]).message.components(separatedBy: "\n")
        #expect(lines.count == 4)
        #expect(lines[0] == "Orbi · " + OrbiAche.Area.neck.title)
        #expect(lines[3].hasSuffix(OrbiAche.Sign.tingling.title + ", " + OrbiAche.Sign.fever.title))
    }

    @Test("The mobility block is the same whatever is answered")
    func same() {
        let published = [
            TrainingExercise(id: "a", name: "Neck turns", pattern: "mobility", primaryMuscles: ["neck"]),
            TrainingExercise(id: "b", name: "Shrugs", pattern: "pull", primaryMuscles: ["traps"]),
            TrainingExercise(id: "c", name: "Ankle circles", pattern: "mobility", primaryMuscles: ["calves"]),
        ]
        let expected = OrbiMobility(area: .neck, published: published)
        #expect(expected.exercises.map(\.id) == ["a"])
        for since in OrbiAche.Since.allCases.map(Optional.some) + [nil] {
            for start in OrbiAche.Start.allCases.map(Optional.some) + [nil] {
                for sign in OrbiAche.Sign.allCases.map(Optional.some) + [nil] {
                    var answered = OrbiAche(area: .neck)
                    answered.since = since
                    answered.start = start
                    if let sign { answered.toggle(sign) }
                    #expect(OrbiMobility(area: answered.area, published: published) == expected)
                }
            }
        }
        #expect(OrbiMobility(area: .other, published: published).exercises.isEmpty)
    }

    @Test("The answers never go back to the server")
    func private_() {
        var talk = OrbiConversation()
        talk.said("my neck hurts")
        _ = talk.received(OrbiReply(say: "Noted.", acts: [OrbiAct(type: .discomfort, area: "neck")]))
        talk.set("c1", state: .done, result: .ache(form()))
        talk.said("a tea")
        #expect(talk.recent.isEmpty)
        #expect(talk.history.map(\.text) == ["my neck hurts", "Noted."])
        #expect(talk.coachHistory("what did I eat?").map(\.text) == ["what did I eat?"])
    }
}

@Suite("Orbi with Claude: the choice")
struct OrbiChoiceTests {
    private func row(version: String = "1", accepted: Bool, decided: Bool) -> OrbiConsent {
        OrbiConsent(consentKey: OrbiConsent.key, version: version, locale: "en", title: "t", summary: nil, bodyMd: "b", contentHash: nil,
                    accepted: accepted, decided: decided)
    }

    @Test("No row, undecided, yes, no, a new version")
    func choice() {
        #expect(OrbiChoice(nil) == .notOpen)
        #expect(OrbiChoice(row(accepted: false, decided: false)) == .ask)
        #expect(OrbiChoice(row(accepted: true, decided: true)) == .accepted)
        #expect(OrbiChoice(row(accepted: false, decided: true)) == .notNow)
        // A new version is undecided again, whatever was said to the last one.
        #expect(OrbiChoice(row(version: "2", accepted: false, decided: false)) == .ask)
    }

    @Test("The way in shows the page only when Orbi is offered and not answered")
    func door() {
        let undecided = row(accepted: false, decided: false)
        #expect(CoachDoor(open: false, choice: true).offers(undecided))
        #expect(!CoachDoor(open: false, choice: true).offers(row(accepted: false, decided: true)))
        #expect(!CoachDoor(open: false, choice: true).offers(nil))
        #expect(!CoachDoor(open: false).offers(undecided))
        #expect(!CoachDoor(open: true, choice: true).offers(undecided))
    }

    @Test("The server's row is read")
    func decoding() throws {
        let json = #"[{"consent_key":"orbi_claude","version":"1","locale":"fr","title":"T","summary":"S","body_md":"B","content_hash":"h","accepted":false,"decided":true}]"#
        let rows = try JSON.decode([OrbiConsent].self, from: Data(json.utf8))
        #expect(rows.first?.bodyMd == "B" && OrbiChoice(rows.first) == .notNow)
    }
}
