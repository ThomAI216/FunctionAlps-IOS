import AVFoundation
import Foundation
import Speech

/// Apple's on-device transcriber. Its language model is downloaded once by the system; until then this phone uses the older recogniser.
/// iOS lets an app run about two recognitions at once (`SpeechAnalyzer.setModules`): one listens live, the other place is kept for hearing a phrase again in
/// another language, one after the other.
@available(iOS 26.0, *)
final class AnalyzerListener: SpeechListener, @unchecked Sendable {
    /// One language at work.
    private struct Engine {
        let transcriber: SpeechTranscriber
        let analyzer: SpeechAnalyzer
        let input: AsyncStream<AnalyzerInput>
        let sound: AsyncStream<AnalyzerInput>.Continuation

        init(_ transcriber: SpeechTranscriber) {
            self.transcriber = transcriber
            analyzer = SpeechAnalyzer(modules: [transcriber])
            (input, sound) = AsyncStream.makeStream(of: AnalyzerInput.self)
        }
    }

    private let format: AVAudioFormat
    private let lock = NSLock()
    // All of these behind `lock`.
    private var engine: Engine
    /// Which engine is heard: an older one may still say its last words.
    private var round = 0
    private var microphone: MicSource?
    private var words: AsyncThrowingStream<Heard, any Error>.Continuation?
    private var keeper = SoundKeeper()
    private var sureness: [Double] = []
    private var stopped = false

    private init(_ transcriber: SpeechTranscriber, format: AVAudioFormat) {
        self.format = format
        engine = Engine(transcriber)
    }

    static func make(_ language: String) async -> AnalyzerListener? {
        guard let transcriber = await transcriber(language, live: true),
              let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { return nil }
        return AnalyzerListener(transcriber, format: format)
    }

    /// Ready to work, or nil: then its model is on its way for the next time.
    private static func transcriber(_ language: String, live: Bool) async -> SpeechTranscriber? {
        guard SpeechTranscriber.isAvailable else { return nil }
        for wanted in SpeechListeners.locales(language) {
            guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: wanted) else { continue }
            let transcriber = SpeechTranscriber(locale: locale, transcriptionOptions: [], reportingOptions: live ? [.volatileResults, .fastResults] : [], attributeOptions: [.transcriptionConfidence])
            switch await AssetInventory.status(forModules: [transcriber]) {
            case .installed:
                await reserve(locale)
                return transcriber
            case .supported:
                await reserve(locale)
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

    /// An app may hold a few languages only: the oldest leaves when there is no more room.
    private static func reserve(_ locale: Locale) async {
        let held = await AssetInventory.reservedLocales
        if held.contains(where: { $0.identifier(.bcp47) == locale.identifier(.bcp47) }) { return }
        if held.count >= AssetInventory.maximumReservedLocales, let first = held.first { _ = await AssetInventory.release(reservedLocale: first) }
        _ = try? await AssetInventory.reserve(locale: locale)
    }

    func listen() async throws -> AsyncThrowingStream<Heard, any Error> {
        let (stream, words) = AsyncThrowingStream.makeStream(of: Heard.self, throwing: (any Error).self)
        let converter = SoundConverter(to: format)
        let microphone = MicSource(onSound: { [weak self] sample in
            if let buffer = converter.convert(sample) { self?.hear(buffer) }
        }, onCut: { [weak self] in Task { await self?.stop() } })
        let engine = lock.withLock { () -> Engine in
            self.microphone = microphone
            self.words = words
            return self.engine
        }
        follow(engine, round: 0, words)
        do {
            try await engine.analyzer.start(inputSequence: engine.input)
            try await microphone.start()
        } catch {
            engine.sound.finish()
            await engine.analyzer.cancelAndFinishNow()
            words.finish()
            throw error
        }
        return stream
    }

    private func hear(_ buffer: AVAudioPCMBuffer) {
        lock.withLock { () -> AsyncStream<AnalyzerInput>.Continuation in
            keeper.add(buffer)
            return engine.sound
        }.yield(AnalyzerInput(buffer: buffer))
    }

    private func follow(_ engine: Engine, round: Int, _ words: AsyncThrowingStream<Heard, any Error>.Continuation) {
        Task { [weak self] in
            do {
                for try await result in engine.transcriber.results {
                    guard let self else { return }
                    let text = String(result.text.characters)
                    let isNow = self.lock.withLock { () -> Bool in
                        guard round == self.round else { return false }
                        if !text.isEmpty { self.keeper.speaks = true }
                        if result.isFinal, let sure = Self.confidence(result.text) { self.sureness.append(sure) }
                        return true
                    }
                    if isNow { words.yield(result.isFinal ? .settled(text) : .tentative(text)) }
                }
                if self?.lock.withLock({ round == self?.round }) == true { words.finish() }
            } catch {
                if self?.lock.withLock({ round == self?.round }) == true { words.finish(throwing: error) }
            }
        }
    }

    /// The mean of what the phone says of each piece of the text.
    private static func confidence(_ text: AttributedString) -> Double? {
        let all: [Double] = text.runs.compactMap { run in run[AttributeScopes.SpeechAttributes.ConfidenceAttribute.self].map { Double($0) } }
        return all.isEmpty ? nil : all.reduce(0, +) / Double(all.count)
    }

    /// The phrase's last form comes, then the next one begins.
    func turn() async {
        let analyzer = lock.withLock { stopped ? nil : engine.analyzer }
        do { try await analyzer?.finalize(through: nil) } catch { Log.data.error("speech.turn: \(String(describing: error), privacy: .public)") }
    }

    func phrase() async -> SpokenSound? {
        await turn()
        // Its last results are published; they are read a moment later.
        try? await Task.sleep(for: .milliseconds(60))
        return lock.withLock {
            defer { sureness = [] }
            return keeper.take(confidence: sureness.isEmpty ? nil : sureness.reduce(0, +) / Double(sureness.count))
        }
    }

    func write(_ sound: SpokenSound, in language: HeardLanguage) async -> HeardPhrase? {
        guard let transcriber = await Self.transcriber(language.rawValue, live: false) else { return nil }
        let second = Engine(transcriber)
        let reading = Task { () async throws -> (String, [Double]) in
            var text = "", sure: [Double] = []
            for try await result in transcriber.results where result.isFinal {
                text += String(result.text.characters)
                if let one = Self.confidence(result.text) { sure.append(one) }
            }
            return (text, sure)
        }
        for piece in sound.pieces { second.sound.yield(AnalyzerInput(buffer: piece)) }
        second.sound.finish()
        do {
            try await second.analyzer.start(inputSequence: second.input)
            try await second.analyzer.finalizeAndFinishThroughEndOfInput()
            let (text, sure) = try await reading.value
            return HeardPhrase(language: language, words: text.trimmingCharacters(in: .whitespacesAndNewlines), confidence: sure.isEmpty ? nil : sure.reduce(0, +) / Double(sure.count))
        } catch {
            // Too many at once, or the sound does not suit it: what was heard live stands.
            Log.data.error("speech.again: \(String(describing: error), privacy: .public)")
            reading.cancel()
            await second.analyzer.cancelAndFinishNow()
            return nil
        }
    }

    func speak(_ language: HeardLanguage) async {
        guard let transcriber = await Self.transcriber(language.rawValue, live: true) else { return }
        let next = Engine(transcriber)
        do { try await next.analyzer.start(inputSequence: next.input) } catch {
            Log.data.error("speech.speak: \(String(describing: error), privacy: .public)")
            next.sound.finish()
            await next.analyzer.cancelAndFinishNow()
            return
        }
        // From one sound to the next: nothing said meanwhile is lost, and nothing comes twice.
        let (old, words, round) = lock.withLock { () -> (Engine?, AsyncThrowingStream<Heard, any Error>.Continuation?, Int) in
            guard !stopped else { return (nil, nil, 0) }
            let old = engine
            engine = next
            self.round += 1
            return (old, self.words, self.round)
        }
        guard let old, let words else {
            next.sound.finish()
            await next.analyzer.cancelAndFinishNow()
            return
        }
        words.yield(.turn)
        follow(next, round: round, words)
        old.sound.finish()
        await old.analyzer.cancelAndFinishNow()
    }

    func stop() async {
        guard lock.withLock({ defer { stopped = true }; return !stopped }) else { return }
        let (microphone, engine, words) = lock.withLock { (self.microphone, self.engine, self.words) }
        await microphone?.stop()
        engine.sound.finish()
        let analyzer = engine.analyzer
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
