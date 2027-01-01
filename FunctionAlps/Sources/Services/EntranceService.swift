import Foundation

/// The door of the private beta. The server holds the codes and decides; the phone only carries a good code from the entrance to the account.
struct EntranceService: Sendable {
    let client: EntranceClient
    let backend: any FunctionAlpsBackend
    var memory = EntranceMemory()

    /// Before there is an account. A good code waits here until somebody has signed in.
    func check(_ typed: String) async throws -> AccessCodeAnswer {
        let code = EntranceLogic.clean(typed)
        let answer = try await client.check(code)
        if answer.ok { memory.keep(code: code) }
        return answer
    }

    enum Passage: Equatable, Sendable { case open, needsCode(AccessCodeAnswer.Refusal?), unreachable }

    /// Once the member is known: a code that waits is used first, then the server says whether they may come in.
    func pass(userId: String, onboarded: Bool) async -> Passage {
        do {
            var refused: AccessCodeAnswer.Refusal?
            if let code = memory.code {
                refused = try await backend.redeemAccessCode(code).refusal
                memory.keep(code: nil)
            }
            if try await backend.appEntry().needsCode { return .needsCode(refused) }
            memory.remember(userId)
            return .open
        } catch {
            Log.auth.error("entrance: \(String(describing: error), privacy: .public)")
            return EntranceLogic.staysIn(knownHere: memory.knows(userId), onboarded: onboarded) ? .open : .unreachable
        }
    }

    func redeem(_ typed: String) async throws -> AccessCodeAnswer { try await backend.redeemAccessCode(EntranceLogic.clean(typed)) }
}
