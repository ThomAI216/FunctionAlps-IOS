import Foundation

/// How the microphone hears the member: how loud, for Orbi's globe and the wave, and whether somebody near speaks (`SpeechGate`). Numbers only: no sound is kept
/// here. The microphone writes from its own queue, the page reads at every picture.
final class VoiceMeter: @unchecked Sendable {
    /// The app has one microphone. The recorder has its own.
    static let shared = VoiceMeter()

    private struct Heard {
        var gate = SpeechGate()
        var wave = VoiceWave()
    }

    private let lock = NSLock()
    private var heard = Heard()

    /// 0…1, over the sound of the room.
    var level: Double { lock.withLock { heard.gate.loudness } }
    /// The last moments, the newest at the end.
    var bars: [Double] { lock.withLock { heard.wave.bars } }
    /// A voice is heard now.
    var speaking: Bool { lock.withLock { heard.gate.speaking } }

    /// Written words come a little after their sound; the first ones of a talk later still.
    static let late = 2.5, first = 6.0
    /// Somebody near spoke in the last `seconds`. True while nothing is measured.
    func near(within seconds: Double = VoiceMeter.late) -> Bool { lock.withLock { heard.gate.heard(within: seconds) } }

    /// Seconds of sound since the microphone opened.
    var clock: Double { lock.withLock { heard.gate.clock } }

    func hear(decibels: Double, seconds: Double) {
        lock.withLock {
            heard.gate.hear(decibels: decibels, seconds: seconds)
            heard.wave.add(heard.gate.loudness, seconds: seconds)
        }
    }

    func phase(rest: Double, most: Double) -> SpeechGate.Phase { lock.withLock { heard.gate.phase(rest: rest, most: most) } }

    /// The microphone opens or closes: another room, perhaps.
    func rest() { lock.withLock { heard = Heard() } }
}
