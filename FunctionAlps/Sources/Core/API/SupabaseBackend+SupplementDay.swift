import Foundation

// The CM OS name behind `SupplementDayBackend` (`20261223120000_supplement_engine.sql`), read as the signed-in member.
extension SupabaseBackend {
    private struct DayBody: Encodable, Sendable { let pDay: String? }

    func supplementDay(_ day: String?) async throws -> SupplementDay { try await rest.rpc("member_supplement_day", body: DayBody(pDay: day)) }
}
