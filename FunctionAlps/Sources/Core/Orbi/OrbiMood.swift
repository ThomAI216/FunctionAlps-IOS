import Foundation

/// What the conversation is doing, and the globe it asks for (owner, 2026-12-23): he listens = the dots connect; he thinks a little
/// longer = the cube; the answer is there, or nothing is going on = the wave.
enum OrbiMood: Equatable, Sendable {
    case idle, listening
    /// The words are said (or sent), the answer is on its way.
    case waiting

    /// Seconds an answer may take before he visibly thinks.
    static let patience: Double = 1.2
    /// Between "the words are written down" and "they are sent" nothing goes on for an instant: the globe does not move for that.
    static let grace: Double = 0.15

    /// A mode to show, `after` seconds into the mood.
    struct Step: Equatable, Sendable {
        let after: Double
        let mode: OrbiGlobeMode
    }

    init(listening: Bool, waiting: Bool) {
        self = listening ? .listening : (waiting ? .waiting : .idle)
    }

    /// What the globe does from the moment this mood begins, given what it shows then.
    func steps(from shown: OrbiGlobeMode) -> [Step] {
        switch self {
        case .listening: [Step(after: 0, mode: .connecting)]
        case .waiting:
            shown == .solving ? [] : [Step(after: 0, mode: .connecting), Step(after: Self.patience, mode: .solving)]
        case .idle: shown == .wave ? [] : [Step(after: Self.grace, mode: .wave)]
        }
    }
}
