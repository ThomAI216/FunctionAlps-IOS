import Foundation
import Testing
@testable import FunctionAlps

/// What the phone keeps of the coach's questions, and when he keeps quiet (docs/orbi-coach.md).
@Suite("Orbi the coach: his questions on this phone")
struct OrbiCoachTests {
    private let now = Date(timeIntervalSince1970: 1_798_200_000)   // 2026-12-25, 12:00 UTC
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }

    @Test("A question shown again the same day is one; an answer or a no is kept with it")
    func keeps() {
        var diary = OrbiCoachDiary(userId: "u")
        diary.shown("coach_goal", on: "2026-12-25", now: now, calendar: utc)
        diary.shown("coach_goal", on: "2026-12-25", now: now, calendar: utc)
        #expect(diary.entries == [.init(topic: "coach_goal", on: "2026-12-25", answer: .seen)])
        diary.answered("coach_goal", .notNow)
        #expect(diary.sent == OrbiCoachSent(asked: [.init(topic: "coach_goal", on: "2026-12-25", answer: "not_now")], style: "usual"))
        diary.answered("coach_week", .yes)
        #expect(diary.entries.count == 1)
    }

    @Test("Old ones leave, forty at most")
    func prunes() {
        var diary = OrbiCoachDiary(userId: "u", entries: [.init(topic: "coach_week", on: "2026-09-01", answer: .yes)])
        for i in 0..<50 { diary.shown("coach_follow.h\(i)", on: "2026-12-2\(i % 5)", now: now, calendar: utc) }
        #expect(diary.entries.count == OrbiCoachDiary.most && !diary.entries.contains { $0.topic == "coach_week" })
    }

    @Test("Off, or resting after words that needed a person: he does not speak, and reminds of nothing")
    func silent() {
        var diary = OrbiCoachDiary(userId: "u", reminds: true, next: "2026-12-27")
        #expect(diary.maySpeak(now) && diary.reminder(after: now, calendar: utc) == "2026-12-27")
        diary.rests(from: now)
        #expect(!diary.maySpeak(now) && !diary.maySpeak(now.addingTimeInterval(6 * 86_400)) && diary.maySpeak(now.addingTimeInterval(7 * 86_400)))
        #expect(diary.reminder(after: now, calendar: utc) == nil && diary.next == nil)
        diary = OrbiCoachDiary(userId: "u", style: .off, reminds: true, next: "2026-12-27")
        #expect(!diary.maySpeak(now) && diary.reminder(after: now, calendar: utc) == nil)
        diary.style = .quiet
        #expect(diary.maySpeak(now) && diary.reminder(after: now, calendar: utc) == nil && diary.sent.style == "quiet")
    }

    @Test("No reminder unless they allowed it, and never for today")
    func reminds() {
        #expect(OrbiCoachDiary(userId: "u", next: "2026-12-27").reminder(after: now, calendar: utc) == nil)
        #expect(OrbiCoachDiary(userId: "u", reminds: true, next: "2026-12-25").reminder(after: now, calendar: utc) == nil)
    }

    @Test("The reminder says nothing of what it is about, once, in the evening, and opens Orbi")
    func notification() {
        var state = NotificationPlanner.State(now: now)
        #expect(!NotificationPlanner.plan(prefs: NotificationPrefs(), state: state, calendar: utc).contains { $0.kind == .orbiCoach })
        state.coachDay = "2026-12-27"
        let mine = NotificationPlanner.plan(prefs: NotificationPrefs(), state: state, calendar: utc).filter { $0.kind == .orbiCoach }
        #expect(mine.count == 1 && mine.first?.route == "functionalps://orbi" && mine.first.map { utc.component(.hour, from: $0.fireAt) } == 18)
        #expect(mine.first?.extra.isEmpty == true)
    }

    @Test("Another person's file is erased, never read")
    func store() throws {
        let store = OrbiCoachStore(url: FileManager.default.temporaryDirectory.appending(path: "coach-\(UUID().uuidString)/coach.json"))
        store.write(OrbiCoachDiary(userId: "a", style: .quiet))
        #expect(store.read(userId: "a").style == .quiet)
        #expect(store.read(userId: "b") == OrbiCoachDiary(userId: "b"))
        #expect(!FileManager.default.fileExists(atPath: store.url.path))
        store.write(OrbiCoachDiary(userId: ""))
        #expect(!FileManager.default.fileExists(atPath: store.url.path))
    }

    @Test("His question is his turn, and what they say next answers it")
    func opens() {
        var talk = OrbiConversation()
        talk.opens(with: OrbiCoachAsk(topic: "coach_goal", text: "What would you most like to change?", choices: [.init(key: "sleep", label: "Sleep better")], step: 1, of: 3))
        #expect(talk.thread == OrbiThread(topic: "coach_goal", step: 1, asking: true, said: [], shown: [], key: nil))
        #expect(talk.history == [OrbiTurn(role: "orbi", text: "What would you most like to change?")])
        // A new topic begins its own thread, with the words that led to it.
        let ask = OrbiAsk("And what would be different?", choices: [], step: 2, of: 3)
        talk.explored(OrbiReply(asks: ask, topic: "coach_goal.sleep"), said: "Sleep better")
        #expect(talk.thread?.said == ["Sleep better"] && talk.thread?.step == 2)
        talk.explored(OrbiReply(asks: ask, topic: "coach_goal.sleep"), said: "More patience")
        #expect(talk.thread?.said == ["Sleep better", "More patience"])
    }

    @Test("The server's answer is read; one without a question, or an older one, is silence")
    func decodes() throws {
        let json = #"{"mode":"coach","coach":{"topic":"coach_week","text":"Looking back?","choices":[{"key":"skip","label":"Not now"}],"step":1,"of":2},"later":"2026-12-27","say":null,"acts":[],"fixed":null}"#
        let reply = try JSON.decode(OrbiReply.self, from: Data(json.utf8))
        #expect(reply.coach?.topic == "coach_week" && reply.coach?.asks.of == 2 && reply.later == "2026-12-27")
        #expect(try JSON.decode(OrbiReply.self, from: Data(#"{"say":"Hello","acts":[]}"#.utf8)).coach == nil)
    }
}
