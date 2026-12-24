import AVFoundation
import Foundation
import Observation

/// Orbi's ear for the check-in: the words arrive while the member talks, written down by the phone itself.
/// On a phone that cannot, `SpeechDictation` records as before and the words arrive once, at the end.
/// It listens only after a tap, and stops by itself after a long silence, after five minutes, and when the app is left.
@MainActor
@Observable
final class LiveSpeech {
    private(set) var text = SpokenText()
    /// Between the tap and the microphone: a permission question, or the listener getting ready.
    private(set) var preparing = false
    /// The words show while the member talks.
    private(set) var live = false
    private var finishing = false
    private var problem: String?

    /// The words are new again after a tap.
    var onStart: () -> Void = {}
    /// At every new word, with everything said so far.
    var onWords: (String) -> Void = { _ in }
    /// The member took a breath.
    var onPause: (String) -> Void = { _ in }
    /// The talk is over. Empty when nothing was heard.
    var onFinal: (String) -> Void = { _ in }

    /// How long the talk rests before it counts as a pause, and before the microphone closes by itself.
    static let breath: Duration = .milliseconds(1100)
    static let silence: Duration = .seconds(30)

    private let recorder: SpeechDictation
    private let askMicrophone: @Sendable () async -> Bool
    private let findListener: @Sendable () async -> (any SpeechListener)?
    private let breath: Duration
    private let silence: Duration
    private var listener: (any SpeechListener)?
    private var resting: Task<Void, Never>?
    private var limit: Task<Void, Never>?
    /// Bumped by `cancel()`, so a start still waiting does not open the microphone.
    private var token = 0
    /// What is still being heard goes nowhere (`drop`).
    private var dropped = false

    init(recorder: SpeechDictation, breath: Duration = LiveSpeech.breath, silence: Duration = LiveSpeech.silence,
         askMicrophone: @escaping @Sendable () async -> Bool = { await AVAudioApplication.requestRecordPermission() },
         findListener: @escaping @Sendable () async -> (any SpeechListener)? = { await SpeechListeners.best(ConsentLogic.locale()) }) {
        self.recorder = recorder
        self.breath = breath
        self.silence = silence
        self.askMicrophone = askMicrophone
        self.findListener = findListener
        recorder.onFinal = { [weak self] words in
            guard let self else { return }
            text.take(.settled(words))
            onWords(text.all)
            onFinal(text.all)
        }
    }

    var listening: Bool { live || recorder.listening }
    /// The microphone is closed and the last words are on their way.
    var transcribing: Bool { finishing || recorder.transcribing }
    var error: String? { problem ?? recorder.error }
    /// How loud the voice is now, 0…1, for Orbi's globe.
    var level: Double { live ? VoiceMeter.shared.level : recorder.level }

    func toggle() {
        if preparing || transcribing { return }
        if listening { stop() } else { Task { await start() } }
    }

    /// Ends the talk; what was said is kept.
    func stop() {
        if recorder.listening { recorder.toggle(); return }
        guard live, let listener else { return }
        live = false
        finishing = true
        rest(false)
        Task { await listener.stop() }
    }

    /// The page is left: a microphone still opening never does, and an open one ends the talk.
    func leave() {
        token += 1
        preparing = false
        stop()
    }

    /// "Erase": the microphone closes, and nothing of this talk is written down or sent.
    func drop() {
        token += 1
        preparing = false
        problem = nil
        text = SpokenText()
        if recorder.listening { recorder.cancel(); return }
        guard live, let listener else { return }
        dropped = true
        live = false
        finishing = true
        rest(false)
        Task { await listener.stop() }
    }

    private func start() async {
        problem = nil
        preparing = true
        let mine = token
        guard await askMicrophone() else {
            guard mine == token else { return }
            preparing = false
            problem = String(localized: "track.voice.micDenied", defaultValue: "The microphone isn't allowed. You can enable it in Settings, or type your answer.")
            return
        }
        let found = await findListener()
        guard mine == token else { return }
        text = SpokenText()
        onStart()
        guard let found else { preparing = false; record(); return }
        do {
            let words = try await found.listen()
            guard mine == token else { await found.stop(); return }
            preparing = false
            listener = found
            live = true
            rest(true)
            limit = Task { [weak self] in
                try? await Task.sleep(for: .seconds(SpeechDictation.storySeconds))
                if !Task.isCancelled { self?.stop() }
            }
            Task { await follow(words) }
        } catch {
            Log.data.error("speech.start: \(String(describing: error), privacy: .public)")
            guard mine == token else { return }
            preparing = false
            record()
        }
    }

    private func record() { if !recorder.listening { recorder.toggle() } }

    private func follow(_ words: AsyncThrowingStream<Heard, any Error>) async {
        var failed = false
        do {
            for try await heard in words where !dropped {
                let before = text.all
                text.take(heard)
                guard text.all != before else { continue }
                onWords(text.all)
                if live { rest(true) }
            }
        } catch {
            Log.data.error("speech.listen: \(String(describing: error), privacy: .public)")
            failed = true
        }
        let cutShort = live
        rest(false)
        limit?.cancel()
        // Whatever ended the words, the microphone is closed before Orbi stops showing that he listens, and before a recording opens it again.
        await listener?.stop()
        live = false
        finishing = false
        listener = nil
        if dropped { dropped = false; text = SpokenText(); return }
        // The phone could not after all, and nothing was lost yet: the recording takes over.
        if failed, cutShort, text.all.isEmpty { record(); return }
        if text.all.isEmpty { problem = String(localized: "food.voice.empty", defaultValue: "No speech detected · try again.") }
        onFinal(text.all)
    }

    /// Counts from the latest word: first a pause, then the end.
    private func rest(_ on: Bool) {
        resting?.cancel()
        guard on else { resting = nil; return }
        let breath = self.breath, silence = self.silence
        resting = Task { [weak self] in
            try? await Task.sleep(for: breath)
            guard !Task.isCancelled, let self else { return }
            if !text.all.isEmpty { onPause(text.all) }
            try? await Task.sleep(for: silence)
            guard !Task.isCancelled else { return }
            stop()
        }
    }

    #if DEBUG
    /// The screenshots' talk; no microphone.
    func showcase(_ words: String, listening: Bool) {
        text = SpokenText()
        text.take(.tentative(words))
        live = listening
    }
    #endif
}
