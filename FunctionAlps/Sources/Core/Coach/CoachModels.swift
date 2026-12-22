import Foundation

/// One turn as the coach's server reads it.
struct CoachMessage: Encodable, Sendable, Equatable {
    enum Role: String, Encodable, Sendable { case user, assistant }
    let role: Role
    let text: String
}

struct CoachRequest: Encodable, Sendable, Equatable {
    let messages: [CoachMessage]
    let topic: String?
    let locale: String
    /// So that "today" on the server is the member's today.
    let timeZone: String
}

struct CoachReply: Decodable, Sendable, Equatable {
    enum Kind: String, Decodable, Sendable { case answer, referral, emergency }
    let answer: String
    let suggestions: [String]
    let kind: Kind
}

/// The refusals the server names; anything else is an ordinary `AppError`.
enum CoachError: Error, Equatable, Sendable {
    case consentRequired
    case aiOff
    case dailyLimit
}

/// One bubble of the conversation. Held in memory only, for as long as the page is open.
struct CoachTurn: Identifiable, Sendable, Equatable {
    var id = UUID()
    let role: CoachMessage.Role
    let text: String
    var kind: CoachReply.Kind = .answer
    /// A question a barrier stopped: neither it nor its answer is ever sent again.
    var stopped = false
}

enum CoachLogic {
    static let maxMessages = 8
    static let maxCharacters = 600

    /// What goes to the server: the last turns, without anything a barrier stopped.
    static func history(_ turns: [CoachTurn]) -> [CoachMessage] {
        turns.filter { !$0.stopped && $0.kind == .answer }
            .suffix(maxMessages)
            .map { CoachMessage(role: $0.role, text: String($0.text.prefix(maxCharacters))) }
    }
}
