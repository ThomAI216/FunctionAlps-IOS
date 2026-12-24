import AVFoundation

/// The sound of one phrase, in memory only, for as long as it takes to know its language. It never leaves the phone and is written nowhere.
final class SpokenSound: @unchecked Sendable {
    let pieces: [AVAudioPCMBuffer]
    /// How sure the phone was of the words it wrote live.
    let confidence: Double?

    init(_ pieces: [AVAudioPCMBuffer], confidence: Double? = nil) {
        self.pieces = pieces
        self.confidence = confidence
    }
}

/// Keeps the phrase going on; before the first word only the last instants, and never more than half a minute.
struct SoundKeeper {
    private var pieces: [AVAudioPCMBuffer] = []
    private var seconds = 0.0
    private var tooLong = false
    /// Words came of it.
    var speaks = false

    private static let before = 1.5, most = 30.0

    mutating func add(_ piece: AVAudioPCMBuffer) {
        guard !tooLong else { return }
        pieces.append(piece)
        seconds += Self.length(piece)
        if speaks {
            if seconds > Self.most { tooLong = true; pieces = [] }
        } else {
            while seconds > Self.before, let first = pieces.first {
                seconds -= Self.length(first)
                pieces.removeFirst()
            }
        }
    }

    mutating func take(confidence: Double?) -> SpokenSound? {
        defer { self = SoundKeeper() }
        return speaks && !tooLong && !pieces.isEmpty ? SpokenSound(pieces, confidence: confidence) : nil
    }

    private static func length(_ piece: AVAudioPCMBuffer) -> Double { Double(piece.frameLength) / max(1, piece.format.sampleRate) }
}
