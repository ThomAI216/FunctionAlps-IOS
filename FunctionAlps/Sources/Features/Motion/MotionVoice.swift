import AVFoundation

/// Says what the member cannot read from three metres away, side-on to the phone: where to stand, 3-2-1, each count.
/// The phone's own voice; nothing is recorded.
@MainActor
final class MotionVoice {
    var isOn = true { didSet { if !isOn { synthesizer.stopSpeaking(at: .immediate) } } }

    private let synthesizer = AVSpeechSynthesizer()
    private var running = false
    private var last: (text: String, at: Date)?

    func begin() {
        running = true
        // Playback: the counts are heard with the ring switch off too, and music is lowered, not stopped.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.duckOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    /// Lets the last word finish.
    func end() {
        last = nil
        running = false
        let session = AVAudioSession.sharedInstance()
        Task {
            // Speech starts a moment after it is asked for, then takes a second or two.
            for _ in 0..<8 {
                try? await Task.sleep(for: .seconds(1))
                if !synthesizer.isSpeaking { break }
            }
            guard !running else { return }   // another set began meanwhile
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
        }
    }

    /// `repeatAfter`: the same sentence is not said again sooner than this. `quiet`: nor any sentence this soon after the
    /// last one, for advice that changes from frame to frame.
    func say(_ text: String, repeatAfter: TimeInterval = 0, quiet: TimeInterval = 0) {
        guard isOn, !text.isEmpty else { return }
        if let last, Date().timeIntervalSince(last.at) < quiet { return }
        if let last, last.text == text, Date().timeIntervalSince(last.at) < repeatAfter { return }
        last = (text, Date())
        synthesizer.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        let isFrench = Bundle.main.preferredLocalizations.first?.hasPrefix("fr") == true
        utterance.voice = AVSpeechSynthesisVoice(language: isFrench ? "fr-FR" : "en-GB")
        synthesizer.speak(utterance)
    }
}
