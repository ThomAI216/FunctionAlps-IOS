import AVFoundation

/// The microphone, piece by piece. First through the phone's voice processing (`VoiceUnit`: the room is taken out); where that cannot open, or gives no sound, or
/// while something of ours plays (its sound would be turned down and changed), a capture session as before. Deliberately NOT an `AVAudioEngine` tap: a tap on an
/// input whose format is not valid yet raises an Objective-C exception Swift cannot catch (the crash of build 22). Here everything that can go wrong is thrown.
final class MicSource: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    enum Failure: Error { case noMicrophone, didNotStart }

    private let session = AVCaptureSession()
    /// The session, `voice` and `watchers` are only touched here, and the sound arrives here.
    private let queue = DispatchQueue(label: "ch.functionalps.microphone")
    private let onSound: @Sendable (AVAudioPCMBuffer) -> Void
    private let onCut: @Sendable () -> Void
    private var voice: VoiceUnit?
    private var watchers: [any NSObjectProtocol] = []

    /// How long the voice processing may take to its first sound.
    private static let firstSound = 1.2

    /// `onCut`: a phone call, or another app, took the microphone.
    init(onSound: @escaping @Sendable (AVAudioPCMBuffer) -> Void, onCut: @escaping @Sendable () -> Void) {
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
        VoiceMeter.shared.rest()
        if !SharedSound.isShared {
            do { try openVoice(); return } catch {
                Log.data.error("microphone.voice: \(String(describing: error), privacy: .public)")
                closeVoice()
            }
        }
        try openSession()
    }

    // MARK: With voice processing

    private func openVoice() throws {
        try SharedSound.openMicrophone(cleaned: true)
        try startVoice()
        let cut = onCut, center = NotificationCenter.default
        watchers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { note in
            let kind = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if kind == AVAudioSession.InterruptionType.began.rawValue { cut() }
        })
        watchers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { _ in cut() })
        watchers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { [weak self] note in
            let why = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            let changes: [AVAudioSession.RouteChangeReason] = [.newDeviceAvailable, .oldDeviceUnavailable]
            guard changes.contains(where: { $0.rawValue == why }) else { return }
            self?.anotherMicrophone()
        })
    }

    private func startVoice() throws {
        let first = DispatchSemaphore(value: 0)
        let unit = try VoiceUnit { [weak self] piece in
            first.signal()
            self?.pass(Piece(sound: piece))
        }
        voice = unit
        try unit.start()
        // Open and silent is not open: the sound comes at once, or the other way is taken.
        guard first.wait(timeout: .now() + Self.firstSound) == .success else { throw Failure.didNotStart }
    }

    /// Earphones came or went.
    private func anotherMicrophone() {
        queue.async {
            guard self.voice != nil else { return }
            self.voice?.stop()
            do { try self.startVoice() } catch {
                Log.data.error("microphone.route: \(String(describing: error), privacy: .public)")
                self.onCut()
            }
        }
    }

    /// Handed from the sound's own thread to the queue, once.
    private struct Piece: @unchecked Sendable { let sound: AVAudioPCMBuffer }

    private func pass(_ piece: Piece) {
        queue.async {
            guard self.voice != nil else { return }
            VoiceMeter.shared.hear(decibels: Self.decibels(piece.sound), seconds: Self.seconds(piece.sound))
            self.onSound(piece.sound)
        }
    }

    private func closeVoice() {
        for watcher in watchers { NotificationCenter.default.removeObserver(watcher) }
        watchers = []
        voice?.stop()
        voice = nil
    }

    // MARK: Without

    private func openSession() throws {
        try SharedSound.openMicrophone()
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
        closeVoice()
        if session.isRunning { session.stopRunning() }
        VoiceMeter.shared.rest()
        for input in session.inputs { session.removeInput(input) }
        for output in session.outputs { session.removeOutput(output) }
        SharedSound.closeMicrophone()
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let sound = SoundConverter.pcm(sampleBuffer) else { return }
        if let channel = connection.audioChannels.first { VoiceMeter.shared.hear(decibels: Double(channel.averagePowerLevel), seconds: Self.seconds(sound)) }
        onSound(sound)
    }

    // MARK: How loud

    static func seconds(_ sound: AVAudioPCMBuffer) -> Double { Double(sound.frameLength) / max(1, sound.format.sampleRate) }

    /// The mean power of one piece, 0 the loudest.
    private static func decibels(_ sound: AVAudioPCMBuffer) -> Double {
        guard let samples = sound.floatChannelData?[0], sound.frameLength > 0 else { return -100 }
        var sum: Float = 0
        for place in 0..<Int(sound.frameLength) { sum += samples[place] * samples[place] }
        return 10 * log10(max(1e-10, Double(sum) / Double(sound.frameLength)))
    }
}

/// The microphone's sound in the format the phone's transcriber asks for. Used from the microphone's queue only.
final class SoundConverter: @unchecked Sendable {
    private let wanted: AVAudioFormat
    private var converter: AVAudioConverter?

    init(to wanted: AVAudioFormat) { self.wanted = wanted }

    func convert(_ sound: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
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

    static func pcm(_ sample: CMSampleBuffer) -> AVAudioPCMBuffer? {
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
