import Foundation

/// Which drawing a topic of the Library gets (one per topic, `FineArt`). Pure, so it is tested.
enum LibraryTopicArt: Equatable, Sendable {
    case sleep, breath, molecule, move, mind, sun, voice

    /// The drawing of a pillar key or name (`sommeil`, `sleep`, `breathing`, `nutrition`…); the voice lines for the rest.
    static func art(for topic: String?) -> LibraryTopicArt {
        switch LibraryLogic.topicKey(topic) {
        case "sommeil": .sleep
        case "breath", "breathing", "respiration": .breath
        case "nutrition", "food": .molecule
        case "mouvement": .move
        case "stress", "mind": .mind
        case "energie", "light": .sun
        default: .voice
        }
    }

    var kind: FineArt.Kind {
        switch self {
        case .sleep: .sleep
        case .breath: .breath
        case .molecule: .molecule
        case .move: .move
        case .mind: .mind
        case .sun: .sun
        case .voice: .voice
        }
    }
}
