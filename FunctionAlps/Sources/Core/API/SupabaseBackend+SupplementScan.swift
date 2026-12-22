import Foundation

// The CM OS names behind `SupplementScanBackend`: RPCs of `20261222120000_supplement_scan.sql` and `supplement-identify`.
// Every call runs as the signed-in member and touches their own rows only.
extension SupabaseBackend {
    private struct PutOwnBody: Encodable, Sendable { let pId: String?; let pDraft: OwnSupplementDraft }
    private struct OwnStatusBody: Encodable, Sendable { let pId: String; let pStatus: String }
    private struct OwnLogBody: Encodable, Sendable { let pId: String; let pMoment: String; let pTaken: Bool; let pDay: String? }
    private struct NutrientsBody: Encodable, Sendable { let pFrom: String; let pTo: String }
    private struct Put: Decodable, Sendable { let id: String }
    private struct ScanRefusal: Decodable, Sendable { let error: String? }

    /// Refuses in the same words as the food helpers: consent, "AI off", the day's limit, unreadable.
    func identifySupplement(_ question: SupplementQuestion) async throws -> SupplementFinding {
        let reply = try await functions.invokeAccepting([403, 422, 429], "supplement-identify", body: question)
        switch reply.status {
        case 429: throw FoodLifeError.dailyLimit
        case 422: throw FoodLifeError.unreadable
        case 403:
            switch (try? JSON.decode(ScanRefusal.self, from: reply.body))?.error {
            case "consent_required": throw FoodLifeError.consentRequired
            case "ai_off": throw FoodLifeError.aiOff
            default: throw AppError.fromStatus(403, body: reply.body)
            }
        default: return try JSON.decode(SupplementFinding.self, from: reply.body)
        }
    }

    func ownSupplements() async throws -> [Supplement] { try await rest.rpc("member_own_supplements", body: EmptyBody()) }

    @discardableResult
    func putOwnSupplement(id: String?, draft: OwnSupplementDraft) async throws -> String {
        let put: Put = try await rest.rpc("member_own_supplement_put", body: PutOwnBody(pId: id, pDraft: draft))
        return put.id
    }

    func setOwnSupplementStatus(id: String, status: OwnSupplementStatus) async throws {
        _ = try await rest.rpcRaw("member_own_supplement_status", body: OwnStatusBody(pId: id, pStatus: status.rawValue))
    }

    func logOwnSupplement(id: String, moment: SupplementMoment, taken: Bool, day: String?) async throws {
        _ = try await rest.rpcRaw("member_own_supplement_log", body: OwnLogBody(pId: id, pMoment: moment.rawValue, pTaken: taken, pDay: day))
    }

    func supplementNutrients(from: String, to: String) async throws -> [SupplementNutrients] {
        try await rest.rpc("member_supplement_nutrients", body: NutrientsBody(pFrom: from, pTo: to))
    }
}
