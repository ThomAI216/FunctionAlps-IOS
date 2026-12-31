import AVFoundation
import os

/// The phone's sound, when something plays while the microphone may open (Orbi's page): they share it instead of one silencing the other. When nothing plays
/// the microphone takes it for itself, as it always did.
enum SharedSound {
    private static let playing = OSAllocatedUnfairLock(initialState: false)

    static var isShared: Bool { playing.withLock { $0 } }

    /// Said by the player: from its first sound until it is closed.
    static func share(_ on: Bool) { playing.withLock { $0 = on } }

    /// `cleaned`: through the phone's voice processing (`VoiceUnit`), which works on a session that records and plays, though nothing plays.
    static func openMicrophone(cleaned: Bool = false) throws {
        let session = AVAudioSession.sharedInstance()
        if isShared {
            try session.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothA2DP])
        } else if cleaned {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        } else {
            try session.setCategory(.record, mode: .default)
        }
        // He may listen through a whole workout: its taps in the hand go on.
        try? session.setAllowHapticsAndSystemSoundsDuringRecording(true)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
    }

    /// Deactivating would stop what plays: it gets the sound back instead.
    static func closeMicrophone() {
        let session = AVAudioSession.sharedInstance()
        if isShared {
            try? session.setCategory(.playback, mode: .moviePlayback)
            return
        }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}
