import Foundation

/// `member_orbi_consent(p_locale)`: the wording of "Orbi with Claude" and where the member stands on this version. Orbi runs on Claude: without a yes
/// there is no Orbi. The words come from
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

/// The server's probe (`nutrition-coach` `{probe: true}`): `open` = this member has Orbi now; `choice` = it is theirs once they accept.
struct CoachDoor: Decodable, Sendable, Equatable {
    let open: Bool
    var choice: Bool? = nil

    /// The way in shows the page: Orbi is offered and they have not answered this version.
    func offers(_ row: OrbiConsent?) -> Bool { !open && choice == true && OrbiChoice(row) == .ask }
}

enum OrbiChoice: Equatable, Sendable {
    /// No row: not open yet, today's behaviour.
    case notOpen
    /// The page, before anything else.
    case ask
    case accepted
    case notNow

    init(_ row: OrbiConsent?) {
        guard let row else { self = .notOpen; return }
        self = !row.decided ? .ask : row.accepted ? .accepted : .notNow
    }
}
