import AVFoundation

/// The microphone, piece by piece. A capture session and deliberately NOT an `AVAudioEngine` tap: a tap on an input whose format is not
/// valid yet raises an Objective-C exception Swift cannot catch (the crash of build 22). Here everything that can go wrong is thrown.
final class MicSource: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum Failure: Error { case noMicrophone, didNotStart }

    private let session = AVCaptureSession()
    /// The session and `watchers` are only touched here, and the sound arrives here.
    private let queue = DispatchQueue(label: "ch.functionalps.microphone")
    private let onSound: @Sendable (CMSampleBuffer) -> Void
    private let onCut: @Sendable () -> Void
    private var watchers: [any NSObjectProtocol] = []

    /// `onCut`: a phone call, or another app, took the microphone.
    init(onSound: @escaping @Sendable (CMSampleBuffer) -> Void, onCut: @escaping @Sendable () -> Void) {
        self.onSound = onSound
        self.onCut = onCut
    }

    func start() async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, any Error>) in
            queue.async {
                do { try self.open(); done.resume() } catch {
                    self.close()
                    done.resume(throwing: error)
                }
            }
        }
    }

    func stop() async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            queue.async { self.close(); done.resume() }
        }
    }

    private func open() throws {
        let audio = AVAudioSession.sharedInstance()
        try audio.setCategory(.record, mode: .default)
        try audio.setActive(true, options: .notifyOthersOnDeactivation)
        guard let microphone = AVCaptureDevice.default(for: .audio) else { throw Failure.noMicrophone }
        let input = try AVCaptureDeviceInput(device: microphone)
        let output = AVCaptureAudioDataOutput()
        session.beginConfiguration()
        session.automaticallyConfiguresApplicationAudioSession = false
        guard session.canAddInput(input), session.canAddOutput(output) else { session.commitConfiguration(); throw Failure.noMicrophone }
        session.addInput(input)
        session.addOutput(output)
        output.setSampleBufferDelegate(self, queue: queue)
        session.commitConfiguration()
        let cut = onCut
        for name in [AVCaptureSession.wasInterruptedNotification, AVCaptureSession.runtimeErrorNotification] {
            watchers.append(NotificationCenter.default.addObserver(forName: name, object: session, queue: nil) { _ in cut() })
        }
        session.startRunning()
        guard session.isRunning else { throw Failure.didNotStart }
    }

    private func close() {
        for watcher in watchers { NotificationCenter.default.removeObserver(watcher) }
        watchers = []
        if session.isRunning { session.stopRunning() }
        VoiceMeter.shared.rest()
        for input in session.inputs { session.removeInput(input) }
        for output in session.outputs { session.removeOutput(output) }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if let channel = connection.audioChannels.first { VoiceMeter.shared.hear(decibels: Double(channel.averagePowerLevel)) }
        onSound(sampleBuffer)
    }
}

/// The microphone's sound in the format the phone's transcriber asks for. Used from the microphone's queue only.
final class SoundConverter: @unchecked Sendable {
    private let wanted: AVAudioFormat
    private var converter: AVAudioConverter?

    init(to wanted: AVAudioFormat) { self.wanted = wanted }

    func convert(_ sample: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let sound = Self.pcm(sample) else { return nil }
        if sound.format == wanted { return sound }
        if converter?.inputFormat != sound.format {
            converter = AVAudioConverter(from: sound.format, to: wanted)
            converter?.primeMethod = .none
        }
        guard let converter else { return nil }
        let frames = (Double(sound.frameLength) * wanted.sampleRate / sound.format.sampleRate).rounded(.up) + 16
        guard let out = AVAudioPCMBuffer(pcmFormat: wanted, frameCapacity: AVAudioFrameCount(frames)) else { return nil }
        let once = Once(sound)
        var problem: NSError?
        let status = converter.convert(to: out, error: &problem) { _, state in
            guard let next = once.take() else { state.pointee = .noDataNow; return nil }
            state.pointee = .haveData
            return next
        }
        return status == .error || out.frameLength == 0 ? nil : out
    }

    private static func pcm(_ sample: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let description = CMSampleBufferGetFormatDescription(sample) else { return nil }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        let frames = CMSampleBufferGetNumSamples(sample)
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)) else { return nil }
        buffer.frameLength = AVAudioFrameCount(frames)
        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(frames), into: buffer.mutableAudioBufferList)
        return status == noErr ? buffer : nil
    }

    /// Hands its piece of sound over once.
    private final class Once: @unchecked Sendable {
        private var buffer: AVAudioPCMBuffer?
        init(_ buffer: AVAudioPCMBuffer) { self.buffer = buffer }
        func take() -> AVAudioPCMBuffer? { defer { buffer = nil }; return buffer }
    }
}
