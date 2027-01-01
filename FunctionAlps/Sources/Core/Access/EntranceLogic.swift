import Foundation

/// What the server said of a code (`app_code_check`, `member_redeem_code`). The phone never decides.
struct AccessCodeAnswer: Decodable, Sendable, Equatable {
    enum Refusal: String, Sendable { case unknown, full, wait, noMember = "no_member" }
    let ok: Bool
    var reason: String?
    var group: String?

    /// Why it was refused; a reason this build does not know reads as an unknown code.
    var refusal: Refusal? { ok ? nil : reason.flatMap(Refusal.init(rawValue:)) ?? .unknown }
}

/// May this member come in (`member_app_entry`)?
struct AppEntry: Decodable, Sendable, Equatable {
    let state: String
    var group: String?
    var needsCode: Bool { state == "code" }
}

enum EntranceLogic {
    /// As it is sent: capitals, without spaces around or inside. The server does the same again.
    static func clean(_ code: String) -> String { String(code.uppercased().filter { !$0.isWhitespace }.prefix(24)) }
    static func looksWhole(_ code: String) -> Bool { clean(code).count >= 4 }

    /// The server could not be asked. Somebody who was in before stays in; somebody new waits for the answer.
    static func staysIn(knownHere: Bool, onboarded: Bool) -> Bool { knownHere || onboarded }

    static func words(_ refusal: AccessCodeAnswer.Refusal) -> String {
        switch refusal {
        case .unknown, .noMember:
            String(localized: "entrance.code.unknown", defaultValue: "I don't know this code. Check with the person who gave it to you.")
        case .full: String(localized: "entrance.code.full", defaultValue: "All the places of this code are taken. Write to the person who gave it to you.")
        case .wait: String(localized: "entrance.code.wait", defaultValue: "That was a lot of tries. Come back in an hour.")
        }
    }
}

/// What this phone remembers of the entrance: a good code not used yet, and who already came in here.
struct EntranceMemory: Sendable {
    private static let codeKey = "fa.entrance.code", knownKey = "fa.entrance.known"
    private nonisolated(unsafe) let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var code: String? { defaults.string(forKey: Self.codeKey) }
    func keep(code: String?) { defaults.set(code, forKey: Self.codeKey) }

    func knows(_ userId: String) -> Bool { (defaults.stringArray(forKey: Self.knownKey) ?? []).contains(userId) }
    var knowsSomebody: Bool { !(defaults.stringArray(forKey: Self.knownKey) ?? []).isEmpty }
    func remember(_ userId: String) {
        let known = defaults.stringArray(forKey: Self.knownKey) ?? []
        if !known.contains(userId) { defaults.set(Array((known + [userId]).suffix(5)), forKey: Self.knownKey) }
    }
}
