import AVFoundation
import Foundation
import Speech

/// Turns the member's voice into words while they talk, ON THE PHONE: no listener may send the sound anywhere.
/// The stream ends when the last words have arrived, whether `stop()` was called or something else took the microphone.
/// When it fails the microphone may still be open: whoever reads it calls `stop()` in every case.
protocol SpeechListener: Sendable {
    func listen() async throws -> AsyncThrowingStream<Heard, any Error>
    func stop() async
    /// A turn of a conversation is over: what was said is settled, and what comes is a new phrase, on the same microphone.
    func turn() async
    /// The sound of the phrase just said, to be heard again in other languages; its end begins the next one. Nil when none is kept.
    func phrase() async -> SpokenSound?
    /// The same sound written down in one language, here on the phone. Nil when this phone cannot, or not yet.
    func write(_ sound: SpokenSound, in language: HeardLanguage) async -> HeardPhrase?
    /// From here on he listens in this language, on the same microphone.
    func speak(_ language: HeardLanguage) async
}

extension SpeechListener {
    func turn() async {}
    func phrase() async -> SpokenSound? { nil }
    func write(_ sound: SpokenSound, in language: HeardLanguage) async -> HeardPhrase? { nil }
    func speak(_ language: HeardLanguage) async {}
}

enum SpeechListeners {
    /// The best this phone can do for this language ("en" / "fr"), nil when it cannot write the words down by itself.
    static func best(_ language: String) async -> (any SpeechListener)? {
        if #available(iOS 26.0, *), let listener = await AnalyzerListener.make(language) { return listener }
        return await RecognizerListener.make(language)
    }

    /// The phone's own region first ("fr-CH"), then the common ones.
    static func locales(_ language: String, preferred: [String] = Locale.preferredLanguages) -> [Locale] {
        let own = preferred.filter { $0.lowercased().hasPrefix(language) }
        let common = language == "fr" ? ["fr-CH", "fr-FR"] : ["en-GB", "en-US"]
        var seen = Set<String>()
        return (own + common).filter { seen.insert($0).inserted }.map(Locale.init(identifier:))
    }
}

// MARK: Before iOS 26

/// `SFSpeechRecognizer`, only where the phone itself understands the language: `requiresOnDeviceRecognition` keeps the sound from Apple's servers.
/// It ends a phrase by itself after a silence, so a new round starts on the same microphone until the member is done.
final class RecognizerListener: SpeechListener, @unchecked Sendable {
    private let lock = NSLock()
    /// What a phrase is kept in, for the other languages.
    private static var kept: AVAudioFormat? { AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16_000, channels: 1, interleaved: false) }
    private var converter: SoundConverter?
    // All of these behind `lock`.
    private var recognizer: SFSpeechRecognizer
    private var keeper = SoundKeeper()
    private var microphone: MicSource?
    private var words: AsyncThrowingStream<Heard, any Error>.Continuation?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var round = 0
    private var began = Date()
    private var failures = 0
    private var last = ""
    private var stopped = false
    /// The last instants of sound: a new round starts with them, so that a word begun at the change is not lost.
    private var recent: [CMSampleBuffer] = []
    private static let overlap = 0.6

    private init(_ recognizer: SFSpeechRecognizer) {
        self.recognizer = recognizer
        converter = Self.kept.map(SoundConverter.init(to:))
    }

    static func make(_ language: String) async -> RecognizerListener? {
        guard let found = recognizer(language), await allowed() else { return nil }
        return RecognizerListener(found)
    }

    /// Only the languages the phone itself understands.
    private static func recognizer(_ language: String) -> SFSpeechRecognizer? {
        SpeechListeners.locales(language).lazy.compactMap { SFSpeechRecognizer(locale: $0) }.first { $0.supportsOnDeviceRecognition && $0.isAvailable }
    }

    private static func allowed() async -> Bool {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: return true
        case .notDetermined:
            return await withCheckedContinuation { answer in
                SFSpeechRecognizer.requestAuthorization { answer.resume(returning: $0 == .authorized) }
            }
        default: return false
        }
    }

    func listen() async throws -> AsyncThrowingStream<Heard, any Error> {
        let (stream, words) = AsyncThrowingStream.makeStream(of: Heard.self, throwing: (any Error).self)
        let microphone = MicSource(onSound: { [weak self] sample in self?.append(sample) }, onCut: { [weak self] in Task { await self?.stop() } })
        lock.withLock { self.microphone = microphone; self.words = words }
        begin()
        do { try await microphone.start() } catch {
            lock.withLock { stopped = true; round += 1; task?.cancel() }
            words.finish()
            throw error
        }
        return stream
    }

    func stop() async {
        guard lock.withLock({ defer { stopped = true }; return !stopped }) else { return }
        let (microphone, request, words) = lock.withLock { (self.microphone, self.request, self.words) }
        await microphone?.stop()
        request?.endAudio()
        Task {
            // The last words normally arrive at once.
            try? await Task.sleep(for: .seconds(2))
            words?.finish()
            self.lock.withLock { self.task?.cancel() }
        }
    }

    private func append(_ sample: CMSampleBuffer) {
        // The microphone's queue only: one piece after the other.
        let piece = converter?.convert(sample)
        lock.withLock { () -> SFSpeechAudioBufferRecognitionRequest? in
            if let piece { keeper.add(piece) }
            recent.append(sample)
            let now = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            recent.removeAll { now - CMSampleBufferGetPresentationTimeStamp($0).seconds > Self.overlap }
            return request
        }?.appendAudioSampleBuffer(sample)
    }

    /// A round lasts a minute or so at most: each turn begins a new one. What the old one still says was handed over already.
    func turn() async {
        let (old, task, words) = lock.withLock { () -> (SFSpeechAudioBufferRecognitionRequest?, SFSpeechRecognitionTask?, AsyncThrowingStream<Heard, any Error>.Continuation?) in
            guard !stopped else { return (nil, nil, nil) }
            round += 1
            return (request, self.task, self.words)
        }
        guard let words else { return }
        words.yield(.turn)
        begin(withRecent: true)
        old?.endAudio()
        task?.cancel()
    }

    /// This recogniser says how sure it is only at the end: the first language hears it again too.
    func phrase() async -> SpokenSound? { lock.withLock { keeper.take(confidence: nil) } }

    func write(_ sound: SpokenSound, in language: HeardLanguage) async -> HeardPhrase? {
        guard let recognizer = Self.recognizer(language.rawValue) else { return nil }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.addsPunctuation = true
        for piece in sound.pieces { request.append(piece) }
        request.endAudio()
        let once = FirstAnswer()
        return await withCheckedContinuation { answer in
            let task = recognizer.recognitionTask(with: request) { result, error in
                if let result, result.isFinal {
                    let segments = result.bestTranscription.segments
                    let sure: Double? = segments.isEmpty ? nil : segments.map { Double($0.confidence) }.reduce(0, +) / Double(segments.count)
                    let phrase = HeardPhrase(language: language, words: result.bestTranscription.formattedString, confidence: sure)
                    if once.take() { answer.resume(returning: phrase) }
                } else if error != nil, once.take() {
                    answer.resume(returning: nil)
                }
            }
            // The task is held by the lock's keeper: handed to another task directly, the compiler sees a race.
            once.hold(task)
            Task {
                try? await Task.sleep(for: .seconds(4))
                if once.take() { once.cancel(); answer.resume(returning: nil) }
            }
        }
    }

    func speak(_ language: HeardLanguage) async {
        guard let next = Self.recognizer(language.rawValue) else { return }
        lock.withLock { recognizer = next }
        await turn()
    }

    private func begin(withRecent: Bool = false) {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = true
        request.taskHint = .dictation
        let round = lock.withLock {
            if withRecent { for sample in recent { request.appendAudioSampleBuffer(sample) } }
            self.request = request
            self.round += 1
            began = Date()
            last = ""
            return self.round
        }
        let task = lock.withLock { recognizer }.recognitionTask(with: request) { [weak self] result, error in
            self?.take(round, text: result?.bestTranscription.formattedString, final: result?.isFinal == true, error: error)
        }
        lock.withLock { self.task = task }
    }

    private func take(_ round: Int, text: String?, final: Bool, error: (any Error)?) {
        enum Next { case wait, again, end, fail(any Error) }
        let (words, startsOver, next): (AsyncThrowingStream<Heard, any Error>.Continuation?, Bool, Next) = lock.withLock {
            guard round == self.round else { return (nil, false, .wait) }
            let startsOver = text.map { SpokenText.startsOver(last, $0) } ?? false
            if let text, !text.isEmpty { last = text; failures = 0; keeper.speaks = true }
            guard final || error != nil else { return (self.words, startsOver, .wait) }
            if stopped { return (self.words, startsOver, .end) }
            // Dictation switched off in Settings fails at once, every time.
            if let error, Date().timeIntervalSince(began) < 0.5 {
                failures += 1
                if failures >= 3 { return (self.words, startsOver, .fail(error)) }
            }
            return (self.words, startsOver, .again)
        }
        guard let words else { return }
        if startsOver { words.yield(.turn) }
        if let text, !text.isEmpty { words.yield(.tentative(text)) }
        switch next {
        case .wait: break
        case .again: words.yield(.turn); begin()
        case .end: words.yield(.turn); words.finish()
        case .fail(let error): words.finish(throwing: error)
        }
    }
}

/// One of two answers, whichever comes first.
private final class FirstAnswer: @unchecked Sendable {
    private let lock = NSLock()
    private var taken = false
    private var task: SFSpeechRecognitionTask?
    func take() -> Bool { lock.withLock { defer { taken = true }; return !taken } }
    func hold(_ task: SFSpeechRecognitionTask) { lock.withLock { self.task = task } }
    func cancel() { lock.withLock { task }?.cancel() }
}
