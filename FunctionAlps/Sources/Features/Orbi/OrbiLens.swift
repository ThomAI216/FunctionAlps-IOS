@preconcurrency import AVFoundation
import Foundation

/// The camera inside Orbi: what it sees, on the page, and one photo when the member taps. Nothing is recorded and nothing is written to the phone.
///
/// Thread-safety, as in `MotionCamera`: `session` and `output` are touched on `queue` only, the waiting photo under `lock`. Hence `@unchecked Sendable`.
final class OrbiLens: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()
    private let output = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "ch.functionalps.orbi.camera")
    private let lock = NSLock()
    private var waiting: CheckedContinuation<Data?, Never>?

    /// False = no camera here (the simulator), or it could not be opened.
    func start() async -> Bool {
        await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
            queue.async { [self] in
                let ready = configure()
                if ready, !session.isRunning { session.startRunning() }
                done.resume(returning: ready)
            }
        }
    }

    func stop() {
        give(nil)
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }

    /// One photo. Nil when it could not be taken, or one is being taken already.
    func shoot() async -> Data? {
        await withCheckedContinuation { (done: CheckedContinuation<Data?, Never>) in
            let taken = lock.withLock { () -> Bool in
                guard waiting == nil else { return false }
                waiting = done
                return true
            }
            guard taken else { done.resume(returning: nil); return }
            queue.async { [self] in
                guard session.isRunning, output.connection(with: .video) != nil else { give(nil); return }
                output.capturePhoto(with: AVCapturePhotoSettings(), delegate: self)
            }
        }
    }

    private func give(_ data: Data?) {
        let done = lock.withLock { () -> CheckedContinuation<Data?, Never>? in
            defer { waiting = nil }
            return waiting
        }
        done?.resume(returning: data)
    }

    private func configure() -> Bool {
        if !session.inputs.isEmpty { return true }
        guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: device) else { return false }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
        guard session.canAddInput(input), session.canAddOutput(output) else { return false }
        session.addInput(input)
        session.addOutput(output)
        if let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(90) { connection.videoRotationAngle = 90 }
        return true
    }
}

extension OrbiLens: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?) {
        give(error == nil ? photo.fileDataRepresentation() : nil)
    }
}
