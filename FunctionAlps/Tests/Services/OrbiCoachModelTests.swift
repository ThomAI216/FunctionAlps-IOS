import Foundation
import Testing
@testable import FunctionAlps

/// He opens with one question, takes an answer or a no, and is quiet after words that needed a person.
@Suite("Orbi the coach: the conversation")
@MainActor
struct OrbiCoachModelTests {
    private func make() async -> (model: OrbiModel, transport: MockTransport, shelf: OrbiCoachStore) {
        let transport = MockTransport(Array(repeating: { @Sendable request in
            let json = { (s: String) in HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: Data(s.utf8)) }
            guard request.url.lastPathComponent == "orbi" else { return json("[]") }
            let body = String(data: request.body ?? Data(), encoding: .utf8) ?? ""
            if body.contains(#""mode":"coach""#) {
                return json(#"{"mode":"coach","coach":{"topic":"coach_goal","text":"What would you like to change?","choices":[{"key":"sleep","label":"Sleep better"},{"key":"skip","label":"Not now"}],"step":1,"of":3},"later":null}"#)
            }
            return json(#"{"say":"Good.","ask":{"text":"And then?","choices":[{"key":"me","label":"Time"}],"step":2,"of":3},"topic":"coach_goal.sleep","acts":[],"fixed":null,"referral":false}"#)
        }, count: 200))
        let app = AppDependencies(environment: Fixtures.environment, transport: transport, sessionStore: InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture)))
        await app.auth.restore()
        let shelf = OrbiCoachStore(url: FileManager.default.temporaryDirectory.appending(path: "coach-\(UUID().uuidString)/coach.json"))
        return (OrbiModel(dependencies: app, router: nil, coachShelf: shelf), transport, shelf)
    }

    private func sent(_ transport: MockTransport) -> [String] {
        transport.requests.filter { $0.url.lastPathComponent == "orbi" }.map { String(data: $0.body ?? Data(), encoding: .utf8) ?? "" }
    }
    private func user(_ model: OrbiModel) -> String { model.dependencies.auth.currentUserId ?? "" }

    @Test("Asked once; a tap answers it and the next question comes")
    func answers() async {
        let (model, transport, shelf) = await make()
        await model.opensAsCoach()
        await model.opensAsCoach()
        #expect(model.coach?.topic == "coach_goal" && model.conversation.isEmpty && sent(transport).count == 1)
        await model.answerCoach(.init(key: "sleep", label: "Sleep better"))
        #expect(model.coach == nil && model.conversation.thread?.topic == "coach_goal.sleep" && model.conversation.thread?.step == 2)
        #expect(sent(transport).last?.contains(#""key":"sleep""#) == true)
        #expect(shelf.read(userId: user(model)).entries.map(\.answer) == [.yes])
    }

    @Test("Not now: no call, nothing in the conversation, kept for the day")
    func leaves() async {
        let (model, transport, shelf) = await make()
        await model.opensAsCoach()
        await model.answerCoach(.init(key: OrbiAsk.skip, label: "Not now"))
        #expect(model.coach == nil && model.conversation.isEmpty && sent(transport).count == 1)
        #expect(shelf.read(userId: user(model)).entries.map(\.answer) == [.notNow])
    }

    @Test("Their own words answer it too")
    func words() async {
        let (model, transport, _) = await make()
        await model.opensAsCoach()
        await model.say("I would like quieter evenings")
        #expect(sent(transport).last?.contains(#""topic":"coach_goal""#) == true)
        #expect(model.conversation.exchanges.first?.said == nil || model.conversation.history.first?.role == "orbi")
    }

    @Test("Words that need a person: nothing leaves the phone, and he asks nothing for a week")
    func rests() async {
        let (model, transport, shelf) = await make()
        await model.opensAsCoach()
        await model.say("I want to kill myself")
        for _ in 0..<200 where sent(transport).count < 2 { try? await Task.sleep(for: .milliseconds(10)) }
        // The server learns that he rests, and not a word of why.
        #expect(sent(transport).count == 2 && sent(transport).last?.contains(#""rest":true"#) == true && sent(transport).last?.contains("kill") == false && model.coach == nil)
        #expect(!shelf.read(userId: user(model)).maySpeak(Date()))
        let next = OrbiModel(dependencies: model.dependencies, router: nil, coachShelf: shelf)
        await next.opensAsCoach()
        #expect(next.coach == nil && sent(transport).count == 2)
    }

    @Test("Switched off: the server is not even asked")
    func off() async {
        let (model, transport, shelf) = await make()
        shelf.write(OrbiCoachDiary(userId: user(model), style: .off))
        await model.opensAsCoach()
        #expect(model.coach == nil && sent(transport).isEmpty)
    }
}
