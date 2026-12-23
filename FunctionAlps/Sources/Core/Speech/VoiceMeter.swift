import Foundation

/// How loud the microphone hears the member, for Orbi's globe. A number only: no sound is kept here. The microphone writes it from its
/// own queue, the globe reads it at every picture.
final class VoiceMeter: @unchecked Sendable {
    /// The app has one microphone.
    static let shared = VoiceMeter()

    private let lock = NSLock()
    private var heard: Double = 0

    var level: Double { lock.withLock { heard } }

    func hear(decibels: Double) {
        let level = Self.level(decibels: decibels)
        lock.withLock { heard = level }
    }

    func rest() { lock.withLock { heard = 0 } }

    /// The phone's average power (dB, 0 the loudest) → 0…1: a quiet room is 0, a voice close by near 1.
    static func level(decibels: Double) -> Double {
        guard decibels.isFinite else { return 0 }
        return min(1, max(0, (decibels + 50) / 35))
    }
}
