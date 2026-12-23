import Foundation

extension SupabaseBackend {
    private struct OrbiRefusal: Decodable, Sendable { let error: String? }

    /// Orbi refuses in the same words as the other helpers: consent, "AI off", words it cannot read, not open.
    func orbi(_ request: OrbiRequest) async throws -> OrbiReply {
        let reply = try await functions.invokeAccepting([403, 422, 503], "orbi", body: request)
        if reply.status == 422 { throw OrbiError.unreadable }
        if reply.status == 503 { throw OrbiError.unavailable }
        if reply.status == 403 {
            switch (try? JSON.decode(OrbiRefusal.self, from: reply.body))?.error {
            case "consent_required": throw OrbiError.consentRequired
            case "ai_off": throw OrbiError.aiOff
            default: throw AppError.fromStatus(403, body: reply.body)
            }
        }
        return try JSON.decode(OrbiReply.self, from: reply.body)
    }
}
