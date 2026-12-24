import Foundation
import Testing
@testable import FunctionAlps

/// "I tried to change something on the card: it doesn't work" (owner, build 97).
@Suite("Orbi's cards changed with a finger")
@MainActor
struct OrbiTouchTests {
    private func make() async -> OrbiModel {
        let transport = MockTransport(Array(repeating: { @Sendable _ in HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: Data("[]".utf8)) }, count: 200))
        let app = AppDependencies(environment: Fixtures.environment, transport: transport, sessionStore: InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture)))
        await app.auth.restore()
        return OrbiModel(dependencies: app, router: nil)
    }

    /// A card as it stands once it was written.
    private func card(_ model: OrbiModel, _ act: OrbiAct, _ result: OrbiResult) -> String {
        let ref = model.conversation.received(OrbiReply(acts: [act])).first?.ref ?? ""
        model.conversation.set(ref, state: .done, result: result)
        return ref
    }

    private func count(_ model: OrbiModel, _ ref: String) -> Int? {
        guard case .drinks(_, _, let count) = model.conversation.card(ref)?.result else { return nil }
        return count
    }

    /// As the plus on the card does it: one more than what the card shows.
    private func more(_ model: OrbiModel, _ ref: String) { let now = count(model, ref) ?? 0; model.amend(ref) { $0.count = now + 1 } }

    @Test("Three quick taps are three more, seen at once, before any server has answered")
    func quick() async {
        let model = await make()
        let ref = card(model, OrbiAct(type: .drink), .drinks(name: "Coffee", ml: 120, count: 1))
        for _ in 0..<3 { more(model, ref) }
        #expect(count(model, ref) == 4)
        #expect(model.memory[ref]?.touched?.count == 4)
    }

    @Test("A tap while the change before it is being written is kept, and what comes back does not undo it")
    func whileWritten() async {
        let model = await make()
        let ref = card(model, OrbiAct(type: .drink), .drinks(name: "Coffee", ml: 120, count: 1))
        model.conversation.set(ref, state: .working)
        more(model, ref)
        #expect(count(model, ref) == 2)
        #expect(model.newest(ref, .drinks(name: "Coffee", ml: 120, count: 1)) == .drinks(name: "Coffee", ml: 120, count: 2))
    }

    @Test("A card that was taken back does not change")
    func undone() async {
        let model = await make()
        let ref = card(model, OrbiAct(type: .drink), .drinks(name: "Coffee", ml: 120, count: 1))
        model.conversation.set(ref, state: .undone)
        more(model, ref)
        #expect(count(model, ref) == 1 && model.memory[ref]?.touched == nil)
    }

    @Test("Words come after a finger: they change a check-in's answer too")
    func wordsWin() async {
        let model = await make()
        guard let page = await model.checkin(yesterday: false) else { return }
        page.set(.sleep, 3)
        let path = CheckinSheet.path(.sleep, page.kind)
        _ = page.orbiFill(NoteExtraction.Proposal(sliders: [path: 4]))
        #expect(page.step(.sleep) == 10)
    }
}
