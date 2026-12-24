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
}

extension SpeechListener {
    func turn() async {}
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

// MARK: iOS 26 and later

/// Apple's on-device transcriber. Its language model is downloaded once by the system; until then this phone uses the older recogniser.
@available(iOS 26.0, *)
final class AnalyzerListener: SpeechListener, @unchecked Sendable {
    private let transcriber: SpeechTranscriber
    private let analyzer: SpeechAnalyzer
    private let format: AVAudioFormat
    private let lock = NSLock()
    private var microphone: MicSource?
    private var sound: AsyncStream<AnalyzerInput>.Continuation?
    private var words: AsyncThrowingStream<Heard, any Error>.Continuation?
    private var stopped = false

    private init(transcriber: SpeechTranscriber, format: AVAudioFormat) {
        self.transcriber = transcriber
        self.format = format
        analyzer = SpeechAnalyzer(modules: [transcriber])
    }

    static func make(_ language: String) async -> AnalyzerListener? {
        guard SpeechTranscriber.isAvailable else { return nil }
        for wanted in SpeechListeners.locales(language) {
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: wanted) else { continue }
            let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
            switch await AssetInventory.status(forModules: [transcriber]) {
            case .installed:
                _ = try? await AssetInventory.reserve(locale: locale)
                guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { return nil }
                return AnalyzerListener(transcriber: transcriber, format: format)
            case .supported:
                // Ready for the next talk; this one does not wait for it.
                Task.detached(priority: .utility) {
                    do { try await AssetInventory.assetInstallationRequest(supporting: [transcriber])?.downloadAndInstall() } catch {
                        Log.data.error("speech.model: \(String(describing: error), privacy: .public)")
                    }
                }
                return nil
            default: return nil
            }
        }
        return nil
    }

    func listen() async throws -> AsyncThrowingStream<Heard, any Error> {
        let (stream, words) = AsyncThrowingStream.makeStream(of: Heard.self, throwing: (any Error).self)
        let (input, sound) = AsyncStream.makeStream(of: AnalyzerInput.self)
        let converter = SoundConverter(to: format)
        let microphone = MicSource(onSound: { sample in
            if let buffer = converter.convert(sample) { sound.yield(AnalyzerInput(buffer: buffer)) }
        }, onCut: { [weak self] in Task { await self?.stop() } })
        lock.withLock { self.microphone = microphone; self.sound = sound; self.words = words }
        let transcriber = self.transcriber
        Task {
            do {
                for try await result in transcriber.results {
                    let text = String(result.text.characters)
                    words.yield(result.isFinal ? .settled(text) : .tentative(text))
                }
                words.finish()
            } catch { words.finish(throwing: error) }
        }
        do {
            try await analyzer.start(inputSequence: input)
            try await microphone.start()
        } catch {
            sound.finish()
            await analyzer.cancelAndFinishNow()
            words.finish()
            throw error
        }
        return stream
    }

    /// The phrase's last form comes, then the next one begins.
    func turn() async {
        guard !lock.withLock({ stopped }) else { return }
        do { try await analyzer.finalize(through: nil) } catch { Log.data.error("speech.turn: \(String(describing: error), privacy: .public)") }
    }

    func stop() async {
        guard lock.withLock({ defer { stopped = true }; return !stopped }) else { return }
        let (microphone, sound, words) = lock.withLock { (self.microphone, self.sound, self.words) }
        await microphone?.stop()
        sound?.finish()
        let analyzer = self.analyzer
        let late = Task {
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            words?.finish()
            await analyzer.cancelAndFinishNow()
        }
        do { try await analyzer.finalizeAndFinishThroughEndOfInput() } catch { words?.finish(throwing: error) }
        late.cancel()
    }
}

// MARK: Before iOS 26

/// `SFSpeechRecognizer`, only where the phone itself understands the language: `requiresOnDeviceRecognition` keeps the sound from Apple's servers.
/// It ends a phrase by itself after a silence, so a new round starts on the same microphone until the member is done.
final class RecognizerListener: SpeechListener, @unchecked Sendable {
    private let recognizer: SFSpeechRecognizer
    private let lock = NSLock()
    // All of these behind `lock`.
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

    private init(_ recognizer: SFSpeechRecognizer) { self.recognizer = recognizer }

    static func make(_ language: String) async -> RecognizerListener? {
        let found = SpeechListeners.locales(language).lazy.compactMap { SFSpeechRecognizer(locale: $0) }.first { $0.supportsOnDeviceRecognition && $0.isAvailable }
        guard let found, await allowed() else { return nil }
        return RecognizerListener(found)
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
        lock.withLock { () -> SFSpeechAudioBufferRecognitionRequest? in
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
        let task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            self?.take(round, text: result?.bestTranscription.formattedString, final: result?.isFinal == true, error: error)
        }
        lock.withLock { self.task = task }
    }

    private func take(_ round: Int, text: String?, final: Bool, error: (any Error)?) {
        enum Next { case wait, again, end, fail(any Error) }
        let (words, startsOver, next): (AsyncThrowingStream<Heard, any Error>.Continuation?, Bool, Next) = lock.withLock {
            guard round == self.round else { return (nil, false, .wait) }
            let startsOver = text.map { SpokenText.startsOver(last, $0) } ?? false
            if let text, !text.isEmpty { last = text; failures = 0 }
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
