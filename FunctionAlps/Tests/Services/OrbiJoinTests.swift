import Foundation
import Testing
@testable import FunctionAlps

/// Words said while he still thinks belong to the same turn: one answer, and what comes of it once.
@Suite("Orbi by voice: joined words, done once")
@MainActor
struct OrbiJoinTests {
    private final class Line: @unchecked Sendable {
        private let lock = NSLock()
        private var down = false
        var isDown: Bool { get { lock.withLock { down } } set { lock.withLock { down = newValue } } }
    }

    private func make() async -> (model: OrbiModel, transport: MockTransport, line: Line) {
        let line = Line()
        let transport = MockTransport(Array(repeating: { @Sendable request in
            guard request.url.lastPathComponent == "orbi" else { return HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: Data("[]".utf8)) }
            if line.isDown { return HTTPResponse(status: 503, headers: ["Content-Type": "application/json"], body: Data("{}".utf8)) }
            let reply = #"{"say": "Here it is.", "ask": null, "acts": [{"type": "message", "words": "Hello"}], "fixed": null, "referral": false, "looked": []}"#
            return HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: Data(reply.utf8))
        }, count: 200))
        let app = AppDependencies(environment: Fixtures.environment, transport: transport, sessionStore: InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture)))
        await app.auth.restore()
        let model = OrbiModel(dependencies: app, router: nil)
        await model.prepare()
        return (model, transport, line)
    }

    private func wait(_ until: () -> Bool) async {
        for _ in 0..<500 where !until() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test("The first question is dropped: one answer, one card")
    func once() async {
        let (model, transport, _) = await make()
        transport.delayNanoseconds = 200_000_000
        let first = Task { await model.say("Write to my team") }
        await wait { model.waiting }
        #expect(model.joins)
        await model.add("that I am away")
        await first.value
        try? await Task.sleep(for: .milliseconds(300))
        #expect(!model.waiting && !model.joins && model.problem == nil)
        #expect(model.conversation.allCards.count == 1 && model.conversation.exchanges.map(\.said) == ["Write to my team that I am away"])
    }

    @Test("Without a network the words stay, nothing is sent again by itself, and what is said next goes with them")
    func offline() async {
        let (model, transport, line) = await make()
        line.isDown = true
        await model.say("Write to my team")
        #expect(model.problem != nil && !model.waiting && model.joins)
        try? await Task.sleep(for: .milliseconds(200))
        #expect(transport.requests.filter { $0.url.lastPathComponent == "orbi" }.count == 1)
        line.isDown = false
        #expect(!model.heard("that I am away", began: Date()))
        await wait { !model.conversation.allCards.isEmpty }
        #expect(model.problem == nil && model.conversation.exchanges.map(\.said) == ["Write to my team that I am away"])
    }
}
