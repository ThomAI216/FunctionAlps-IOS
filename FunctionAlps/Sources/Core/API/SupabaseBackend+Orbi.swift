import Foundation

extension SupabaseBackend {
    private struct OrbiRefusal: Decodable, Sendable { let error: String? }

    /// Orbi refuses in the same words as the other helpers: consent, "AI off", words it cannot read, not open.
    func orbi(_ request: OrbiRequest) async throws -> OrbiReply {
        let reply = try await functions.invokeAccepting([403, 422, 429, 503], "orbi", body: request)
        if reply.status == 422 { throw OrbiError.unreadable }
        if reply.status == 429 { throw CoachError.dailyLimit }
        if reply.status == 503 { throw OrbiError.unavailable }
        if reply.status == 403 {
            switch (try? JSON.decode(OrbiRefusal.self, from: reply.body))?.error {
            case "consent_required": throw OrbiError.consentRequired
            case "ai_off": throw OrbiError.aiOff
            case "choice_required": throw OrbiError.choiceRequired
            default: throw AppError.fromStatus(403, body: reply.body)
            }
        }
        return try JSON.decode(OrbiReply.self, from: reply.body)
    }

    private struct OrbiConsentBody: Encodable, Sendable { let pLocale: String }

    func orbiConsent(locale: String) async throws -> OrbiConsent? {
        let rows: [OrbiConsent] = try await rest.rpc("member_orbi_consent", body: OrbiConsentBody(pLocale: locale))
        return rows.first
    }

    private static let exerciseColumns = "id,name,name_fr,pattern,equipment,primary_muscles,secondary_muscles,how_md,how_md_fr,safety_md,safety_md_fr,video_url,youtube_url,thumb_url"

    /// Row level security gives a member the published ones of their own clinic.
    func exerciseLibrary() async throws -> [TrainingExercise] {
        try await rest.select("exercises", query: [PG.select(Self.exerciseColumns), PG.eq("status", "published"), PG.order("name"), PG.limit(400)])
    }
}
