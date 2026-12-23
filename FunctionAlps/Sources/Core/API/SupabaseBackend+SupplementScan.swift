import Foundation

// The CM OS names behind `SupplementScanBackend`: RPCs of `20261222120000_supplement_scan.sql` and `supplement-identify`.
// Every call runs as the signed-in member and touches their own rows only.
extension SupabaseBackend {
    private struct PutOwnBody: Encodable, Sendable { let pId: String?; let pDraft: OwnSupplementDraft }
    private struct OwnStatusBody: Encodable, Sendable { let pId: String; let pStatus: String }
    private struct OwnLogBody: Encodable, Sendable { let pId: String; let pMoment: String; let pTaken: Bool; let pDay: String? }
    private struct IdBody: Encodable, Sendable { let pId: String }
    private struct NutrientsBody: Encodable, Sendable { let pFrom: String; let pTo: String }
    private struct Put: Decodable, Sendable { let id: String }
    private struct ScanRefusal: Decodable, Sendable { let error: String? }

    /// Refuses in the same words as the food helpers: consent, "AI off", the day's limit, unreadable.
    func identifySupplement(_ question: SupplementQuestion) async throws -> SupplementFinding {
        let reply = try await functions.invokeAccepting([403, 422, 429], "supplement-identify", body: question)
        try refuse(reply.status, reply.body)
        return try JSON.decode(SupplementFinding.self, from: reply.body)
    }

    /// The four refusals of these functions, in the app's own errors.
    private func refuse(_ status: Int, _ body: Data) throws {
        switch status {
        case 503: throw SupplementSearchError.off
        case 429: throw FoodLifeError.dailyLimit
        case 422: throw FoodLifeError.unreadable
        case 403:
            switch (try? JSON.decode(ScanRefusal.self, from: body))?.error {
            case "consent_required": throw FoodLifeError.consentRequired
            case "ai_off": throw FoodLifeError.aiOff
            default: throw AppError.fromStatus(403, body: body)
            }
        default: break
        }
    }

    func researchSupplement(_ question: SupplementResearchQuestion) async throws -> SupplementLookup {
        let reply = try await functions.invokeAccepting([403, 422, 429, 503], "supplement-research", body: question)
        try refuse(reply.status, reply.body)
        return try JSON.decode(SupplementLookup.self, from: reply.body)
    }

    func supplementLookup(id: String) async throws -> SupplementLookup { try await rest.rpc("member_supplement_lookup", body: IdBody(pId: id)) }

    func supplementTips(id: String) async throws -> [SupplementTip] {
        let tips: [SupplementTip] = try await rest.rpc("member_supplement_tips", body: IdBody(pId: id))
        return tips.filter { !$0.text.isEmpty || $0.emptyStomach }
    }

    func productImageURL(path: String) async throws -> URL {
        try await storage.signedURL(bucket: "product-images", path: path, expiresIn: 3600)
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
