import Foundation

/// `member_orbi_consent(p_locale)`: the wording of "Orbi with Claude" and where the member stands on this version. The words come from
/// the server only.
struct OrbiConsent: Decodable, Sendable, Equatable {
    static let key = "orbi_claude"

    let consentKey: String
    let version: String
    let locale: String
    let title: String
    let summary: String?
    let bodyMd: String
    let contentHash: String?
    let accepted: Bool
    /// They said yes or no to THIS version.
    let decided: Bool
}

enum OrbiChoice: Equatable, Sendable {
    /// No row: not open yet, today's behaviour.
    case notOpen
    /// The page, before anything else.
    case ask
    case claude
    case switzerland

    init(_ row: OrbiConsent?) {
        guard let row else { self = .notOpen; return }
        self = !row.decided ? .ask : row.accepted ? .claude : .switzerland
    }
}
