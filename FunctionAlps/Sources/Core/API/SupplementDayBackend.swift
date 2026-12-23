import Foundation

/// When each supplement is taken today and how long it acts. A part of `FunctionAlpsBackend` kept in its own file.
/// Default: absent from a backend that does not model it.
protocol SupplementDayBackend: Sendable {
    /// `member_supplement_day(p_day)`: prescribed and own; `day` nil = today on the server.
    func supplementDay(_ day: String?) async throws -> SupplementDay
}

extension SupplementDayBackend {
    func supplementDay(_ day: String?) async throws -> SupplementDay { throw AppError.unknown(detail: "supplement day not supported") }
}
