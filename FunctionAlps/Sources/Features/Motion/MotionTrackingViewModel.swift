@preconcurrency import AVFoundation
import Foundation
import Observation
import QuartzCore
import UIKit

/// One camera-counted exercise: camera permission, the camera itself, and the `MotionSession` that turns
/// its pose frames into repetitions. Nothing is uploaded or stored: the session ends with a
/// `MotionSessionResult` in memory (saving it to `movement_sessions` is the next slice).
@MainActor
@Observable
final class MotionTrackingViewModel {
    enum CameraState: Equatable {
        case idle, starting, running
        /// Camera permission denied or restricted.
        case unauthorized
        /// No camera (the simulator).
        case unavailable
        case failed
    }

    let exercise: MotionExercise
    private(set) var camera: CameraState = .idle
    private(set) var state: MotionSessionState = .positioning(.findingYou)
    private(set) var reps = 0
    /// The smoothed pose of the last frame (the development skeleton).
    private(set) var pose: NormalizedPose?
    private(set) var readout: DetectorReadout?
    private(set) var result: MotionSessionResult?
    /// The joints and measures of a finished side-on set. In memory only.
    private(set) var track: MotionTrack?
    private(set) var flank: BodyFlank?
    var speaks = true { didSet { voice.isOn = speaks } }
    private(set) var framesPerSecond = 0.0
    private(set) var usesFrontCamera = true

    @ObservationIgnored private let voice = MotionVoice()
    @ObservationIgnored private let sensor: MotionCamera
    @ObservationIgnored private var session: MotionSession
    @ObservationIgnored private var reader: Task<Void, Never>?
    @ObservationIgnored private var frameTimes: [TimeInterval] = []
    /// False once the screen has left (or the app went to the background): a start still awaiting the
    /// permission prompt or the camera must not leave the camera running behind it.
    @ObservationIgnored private var wanted = false

    init(exercise: MotionExercise) {
        self.exercise = exercise
        let sensor = MotionCamera()
        self.sensor = sensor
        session = exercise.makeSession(trackingMode: sensor.engine)
    }

    var captureSession: AVCaptureSession { sensor.session }
    var region: BodyRegion { session.detector.region }

    func start() async {
        guard result == nil, camera != .starting, camera != .running else { return }
        wanted = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                camera = .unauthorized
                return
            }
        default:
            camera = .unauthorized
            return
        }

        camera = .starting
        do {
            try await sensor.start(position: usesFrontCamera ? .front : .back)
        } catch MotionCamera.Failure.unavailable {
            camera = .unavailable
            return
        } catch {
            Log.app.error("motion camera failed to start: \(String(describing: error), privacy: .public)")
            camera = .failed
            return
        }
        guard wanted else {
            sensor.stop()
            return
        }
        camera = .running
        UIApplication.shared.isIdleTimerDisabled = true
        voice.begin()
        reader?.cancel()
        let frames = sensor.makeFrameStream()
        reader = Task { [weak self] in
            for await frame in frames {
                guard let self else { return }
                self.handle(frame)
            }
        }
    }

    /// Leaves the screen: camera off, nothing kept.
    func stop() {
        wanted = false
        reader?.cancel()
        reader = nil
        sensor.stop()
        voice.end()
        UIApplication.shared.isIdleTimerDisabled = false
        if camera == .running || camera == .starting { camera = .idle }
    }

    /// The member stops before the target: the result keeps what was verified.
    func finish() {
        guard result == nil else { return }
        session.finish(at: CACurrentMediaTime())
        state = session.state
        complete()
    }

    /// A fresh session (after a result, or after switching camera).
    func restart() async {
        session = exercise.makeSession(trackingMode: sensor.engine)
        result = nil
        track = nil
        flank = nil
        reps = 0
        pose = nil
        readout = nil
        state = session.state
        await start()
    }

    func switchCamera() async {
        usesFrontCamera.toggle()
        if camera == .running { camera = .idle }
        await restart()
    }

    private func handle(_ frame: PoseFrame) {
        guard wanted, result == nil else { return }
        let before = session.reps, was = state
        state = session.process(frame)
        flank = session.detector.flank
        pose = session.smoothedPose
        readout = session.detector.readout
        reps = session.reps
        measureRate(frame.timestamp)
        if reps > before {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            UIAccessibility.post(notification: .announcement, argument: Self.countLabel(reps, of: exercise.prescribedReps))
        }
        speak(countedOne: reps > before, changed: state != was)
        if session.isFinished { complete() }
    }

    private func speak(countedOne: Bool, changed: Bool) {
        if countedOne { return voice.say("\(reps)") }
        // Advice is offered on every frame (the voice spaces it out); the rest only when it is new.
        if case .positioning(let hint) = state { return voice.say(Self.hint(hint), repeatAfter: 7, quiet: 2.5) }
        guard changed else { return }
        switch state {
        case .holdingStill: voice.say(String(localized: "motion.voice.still", defaultValue: "Stay still"), repeatAfter: 4)
        case .countdown(let n): voice.say("\(n)")
        case .active(_, true): voice.say(String(localized: "motion.go", defaultValue: "GO"), repeatAfter: 2)
        case .trackingLost: voice.say(String(localized: "motion.trackingLost", defaultValue: "Tracking paused – step back into view"), repeatAfter: 6)
        case .positioning, .active, .completed: break
        }
    }

    private func complete() {
        result = session.result(date: Self.wallClock)
        track = session.track()
        voice.say(String(localized: "motion.voice.finished", defaultValue: "Finished"))
        voice.end()
        // The brief's rule: the camera closes the moment the exercise is done.
        sensor.stop()
        UIApplication.shared.isIdleTimerDisabled = false
        camera = .idle
        if result?.completed == true { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    }

    private func measureRate(_ time: TimeInterval) {
        frameTimes.append(time)
        frameTimes.removeAll { time - $0 > 1 }
        framesPerSecond = Double(frameTimes.count)
    }

    /// Frame timestamps are host-clock seconds (`CACurrentMediaTime`); this maps one to wall-clock time.
    nonisolated private static func wallClock(_ time: TimeInterval) -> Date {
        Date(timeIntervalSinceNow: time - CACurrentMediaTime())
    }

    nonisolated static func hint(_ hint: PositioningHint) -> String {
        switch hint {
        case .findingYou: String(localized: "motion.hint.findingYou", defaultValue: "Finding you… place your phone upright and step back.")
        case .showUpperBody: String(localized: "motion.hint.showUpperBody", defaultValue: "Keep your arms and hands in the frame")
        case .showFullBody: String(localized: "motion.hint.showFullBody", defaultValue: "Keep your feet in the frame")
        case .turnSideways: String(localized: "motion.hint.turnSideways", defaultValue: "Turn your side to the phone")
        case .moveBack: String(localized: "motion.hint.moveBack", defaultValue: "Move further back")
        case .moveCloser: String(localized: "motion.hint.moveCloser", defaultValue: "Move slightly closer")
        case .good: String(localized: "motion.hint.good", defaultValue: "Great – stay there")
        }
    }

    nonisolated static func countLabel(_ reps: Int, of target: Int) -> String {
        String(localized: "motion.count.a11y", defaultValue: "\(reps) of \(target) repetitions")
    }
}
