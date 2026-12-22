import Foundation

/// The supplements a member adds from a photo. A part of `FunctionAlpsBackend` kept in its own file.
/// Defaults: absent from a backend that does not model it. `id` is the bare uuid, without the `own:` of the shared list.
protocol SupplementScanBackend: Sendable {
    /// `supplement-identify`: the text and barcode the phone read, or a typed name → the product and its composition.
    func identifySupplement(_ question: SupplementQuestion) async throws -> SupplementFinding
    /// `member_own_supplements()`: active and paused, in the row shape of `supplements()`.
    func ownSupplements() async throws -> [Supplement]
    /// `member_own_supplement_put(p_id, p_draft)`: adds (`id` nil) or changes; answers the row's id (`own:…`).
    @discardableResult
    func putOwnSupplement(id: String?, draft: OwnSupplementDraft) async throws -> String
    /// `member_own_supplement_status(p_id, p_status)`
    func setOwnSupplementStatus(id: String, status: OwnSupplementStatus) async throws
    /// `member_own_supplement_log(p_id, p_moment, p_taken, p_day)`: today (`day` nil) or yesterday. Idempotent.
    func logOwnSupplement(id: String, moment: SupplementMoment, taken: Bool, day: String?) async throws
    /// `member_supplement_nutrients(p_from, p_to)`: what the ticked supplements brought, at most 31 days.
    func supplementNutrients(from: String, to: String) async throws -> [SupplementNutrients]
}

extension SupplementScanBackend {
    private func absent() -> AppError { .unknown(detail: "supplement scan not supported") }
    func identifySupplement(_ question: SupplementQuestion) async throws -> SupplementFinding { throw absent() }
    func ownSupplements() async throws -> [Supplement] { [] }
    @discardableResult
    func putOwnSupplement(id: String?, draft: OwnSupplementDraft) async throws -> String { throw absent() }
    func setOwnSupplementStatus(id: String, status: OwnSupplementStatus) async throws { throw absent() }
    func logOwnSupplement(id: String, moment: SupplementMoment, taken: Bool, day: String?) async throws { throw absent() }
    func supplementNutrients(from: String, to: String) async throws -> [SupplementNutrients] { [] }
}
