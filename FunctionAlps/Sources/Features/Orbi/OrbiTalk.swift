import Foundation
import Observation
import UIKit

/// The conversation by voice: what `OrbiVoiceMode` wants, done with the microphone. On a phone that cannot write live words down, a tap is one talk, as before.
@MainActor
@Observable
final class OrbiTalk {
    let speech: LiveSpeech
    private(set) var mode = OrbiVoiceMode()
    /// This phone records, and the words come at the end.
    private(set) var recorder = false
    /// A turn, and when its first word was heard.
    @ObservationIgnored var onTurn: (String, Date) -> Void = { _, _ in }

    init(_ speech: LiveSpeech) {
        self.speech = speech
        speech.onTurn = { [weak self] words, began in
            guard let self else { return }
            onTurn(words, began)
            mode.turned()
            sync()
        }
        speech.onSilence = { [weak self] in self?.change { $0.silent() } }
        speech.onEnd = { [weak self] end in self?.ended(end) }
    }

    /// He hears, or is about to.
    var listens: Bool { recorder ? speech.listening : mode.listens }

    /// The middle button, or "Tap and talk": from here it goes on by itself.
    func start() {
        if recorder { if !speech.busy { speech.toggle() }; return }
        change { $0.start() }
    }

    /// On him, or on the microphone: pauses, resumes; over something that sounds, one turn.
    func tap() {
        if recorder { speech.toggle(); return }
        change { $0.tap() }
    }

    func hold(_ hold: OrbiVoiceMode.Hold, _ on: Bool) { change { $0.hold(hold, on) } }

    /// Said "pause".
    func pause() { change { if $0.listens { $0.tap() } } }

    /// He closes, the app is left, the keyboard opens. What was said goes on its way.
    func off() {
        mode.off()
        speech.leave()
    }

    /// The same, and what was being said is forgotten.
    func drop() {
        mode.off()
        speech.drop()
    }

    private func change(_ what: (inout OrbiVoiceMode) -> Void) {
        mode.single = UIAccessibility.isVoiceOverRunning
        what(&mode)
        sync()
    }

    private func sync() {
        if recorder { return }
        if mode.listens {
            // Still closing: `ended` comes back here.
            if !speech.busy { speech.toggle() }
        } else if speech.preparing || speech.listening {
            speech.leave()
        }
    }

    private func ended(_ end: LiveSpeech.End) {
        switch end {
        case .asked: sync()
        // Closed for something that begins to sound: it was going to rest.
        case .cut where !mode.listens: sync()
        // A call, or another app: nothing opens again without them.
        case .cut, .refused: mode.off()
        case .recorder:
            recorder = true
            mode.off()
        }
    }

    #if DEBUG
    /// No microphone: `sync` is not asked.
    func showcase(_ words: String) {
        mode.start()
        speech.showcase(words, listening: true)
    }
    #endif
}
