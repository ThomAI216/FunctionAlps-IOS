import Foundation

/// The barrier between the member's words and the reading of a check-in (owner's rule): an emergency, distress, an eating disorder, pregnancy,
/// a medicine or a lab result gets its fixed, already written answer BEFORE any model is called. The lists are the coach's (`CoachGuard`).
enum SpokenGuard {
    struct Result: Equatable, Sendable {
        /// What may be read.
        let words: String
        let reason: CoachGuard.Reason?
        /// The check-in stops here: a person is needed, not a slider.
        var stops: Bool { reason.map(SpokenGuard.stopping.contains) ?? false }
    }

    private static let stopping: [CoachGuard.Reason] = [.emergency, .selfHarm, .eatingDisorder]
    /// The sentence that says it is left out; "I slept badly" beside it still fills its card.
    private static let leftOut: [CoachGuard.Reason] = [.pregnancy, .medication, .labs]

    static func screen(_ words: String) -> Result {
        let all = CoachGuard.reasons(words)
        if let reason = stopping.first(where: all.contains) { return Result(words: "", reason: reason) }
        guard let reason = leftOut.first(where: all.contains) else { return Result(words: words, reason: nil) }
        let kept = sentences(words).filter { CoachGuard.reasons($0).isDisjoint(with: leftOut) }.joined(separator: " ")
        // Said across two sentences: nothing is sent.
        let safe = CoachGuard.reasons(kept).isDisjoint(with: leftOut) && kept.count < words.count
        return Result(words: safe ? kept : "", reason: reason)
    }

    private static func sentences(_ words: String) -> [String] {
        var out: [String] = [], current = ""
        for character in words {
            current.append(character)
            if ".!?…;\n".contains(character) { out.append(current); current = "" }
        }
        out.append(current)
        return out.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}
