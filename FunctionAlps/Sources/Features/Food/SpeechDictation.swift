import AVFoundation
import Foundation
import Observation

/// "Describe by voice", the Expo `useWhisperMic` state machine: idle → recording → transcribing → idle.
/// Tap: the phone records a short AAC clip; tap again: the clip goes to `transcribe-audio` (the
/// sovereign Whisper) and the words land in the describe field like a typed meal. No language is sent,
/// so Whisper detects it — a member may speak French today and English tomorrow.
///
/// Plain `AVAudioRecorder`, deliberately NOT an `AVAudioEngine` tap: a tap installed on an input node
/// whose format is not yet valid raises an Objective-C exception Swift cannot catch, which is a hard
/// quit — the crash the owner saw on build 22.
@MainActor
@Observable
final class SpeechDictation: NSObject {
    private(set) var listening = false
    private(set) var transcribing = false
    private(set) var error: String?
    /// The finished transcript, delivered once per recording.
    var onFinal: ((String) -> Void)?

    private let transcribe: @Sendable (Data, String) async throws -> String
    /// What the words are for: a meal (the describe field) or a questionnaire answer — only the error lines differ.
    enum Purpose: Sendable { case meal, answer }
    private let purpose: Purpose
    private var recorder: AVAudioRecorder?
    private var fileURL: URL?
    /// Recording stops itself after this long — a forgotten mic must not run for an hour.
    static let maxSeconds: TimeInterval = 90
    /// "Tell us about your day" (owner, 2026-12-18: "the person can say way more"): five minutes, ~1.2 MB of AAC.
    static let storySeconds: TimeInterval = 300
    private let recordLimit: TimeInterval
    /// Bumped by `cancel()`, so a start still waiting (on the permission prompt, say) does not begin recording.
    private var startToken = 0

    init(purpose: Purpose = .meal, maxSeconds: TimeInterval = SpeechDictation.maxSeconds, transcribe: @escaping @Sendable (Data, String) async throws -> String) {
        self.purpose = purpose
        self.recordLimit = maxSeconds
        self.transcribe = transcribe
    }

    static var isAvailable: Bool { true }

    /// What the recording hears, against the sound of the room. Numbers only.
    @ObservationIgnored private let meter = VoiceMeter()
    @ObservationIgnored private var sensed: Date?

    /// How loud the voice is now, 0…1, for Orbi's globe, and its last moments, for the wave.
    var level: Double { sense() ? meter.level : 0 }
    var bars: [Double] { sense() ? meter.bars : [] }
    /// Seconds listened to so far.
    var heardFor: Double { meter.clock }

    func phase(rest: Double, most: Double) -> SpeechGate.Phase { sense() ? meter.phase(rest: rest, most: most) : .waiting }

    /// Asked by whoever shows it or waits for its end; the time since the last look counts.
    private func sense() -> Bool {
        guard listening, let recorder else { return false }
        let now = Date(), passed: Double = sensed.map { now.timeIntervalSince($0) } ?? 0.02
        guard passed >= 0.02 else { return true }
        sensed = now
        recorder.updateMeters()
        meter.hear(decibels: Double(recorder.averagePower(forChannel: 0)), seconds: min(0.25, passed))
        return true
    }

    func toggle() {
        if transcribing { return }
        if listening { Task { await stopAndTranscribe() } } else { Task { await start() } }
    }

    /// The member closed the page: the recording is dropped, never sent. Words already being written down still land.
    func cancel() {
        startToken += 1
        guard listening else { return }
        listening = false
        recorder?.delegate = nil
        recorder?.stop()
        SharedSound.closeMicrophone()
        cleanUp()
    }

    private func start() async {
        error = nil
        let token = startToken
        let granted = await AVAudioApplication.requestRecordPermission()
        guard token == startToken, !listening else { return }
        guard granted else {
            error = purpose == .meal
                ? String(localized: "food.voice.micDenied", defaultValue: "The microphone isn't allowed. You can enable it in Settings, or type your meal below.")
                : String(localized: "track.voice.micDenied", defaultValue: "The microphone isn't allowed. You can enable it in Settings, or type your answer.")
            return
        }
        do {
            try SharedSound.openMicrophone()
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("meal-\(UUID().uuidString).m4a")
            // AAC mono at 16 kHz: what Whisper wants, and ~200 KB per minute in the JSON body.
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 16_000,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 32_000,
                AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
            ]
            let rec = try AVAudioRecorder(url: url, settings: settings)
            rec.delegate = self
            rec.isMeteringEnabled = true
            guard rec.record(forDuration: recordLimit) else { throw CocoaError(.fileWriteUnknown) }
            recorder = rec
            meter.rest()
            sensed = nil
            fileURL = url
            listening = true
        } catch {
            Log.data.error("voice.start: \(String(describing: error), privacy: .public)")
            self.error = purpose == .meal
                ? String(localized: "food.voice.failed", defaultValue: "Couldn't start listening · type your meal below.")
                : String(localized: "track.voice.failed", defaultValue: "Couldn't start listening · type your answer instead.")
            cleanUp()
        }
    }

    private func stopAndTranscribe() async {
        guard listening, let rec = recorder, let url = fileURL else { return }
        rec.stop()
        listening = false
        SharedSound.closeMicrophone()
        defer { cleanUp() }
        guard let data = try? Data(contentsOf: url), data.count > 2_000 else {
            error = String(localized: "food.voice.empty", defaultValue: "No speech detected · try again.")
            return
        }
        transcribing = true
        defer { transcribing = false }
        do {
            let words = try await transcribe(data, "audio/mp4")
            if words.isEmpty {
                error = String(localized: "food.voice.empty", defaultValue: "No speech detected · try again.")
            } else {
                onFinal?(words)
            }
        } catch {
            Log.data.error("voice.transcribe: \(String(describing: error), privacy: .public)")
            self.error = purpose == .meal
                ? String(localized: "food.voice.transcribeFailed", defaultValue: "We couldn't write that down · try again or type your meal below.")
                : String(localized: "track.voice.transcribeFailed", defaultValue: "We couldn't write that down · try again or type your answer.")
        }
    }

    private func cleanUp() {
        recorder = nil
        if let fileURL { try? FileManager.default.removeItem(at: fileURL) }
        fileURL = nil
    }
}

extension SpeechDictation: AVAudioRecorderDelegate {
    /// The 90-second cap or an interruption ended the clip: treat it as the member's tap.
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            guard self.listening else { return }
            await self.stopAndTranscribe()
        }
    }
}
