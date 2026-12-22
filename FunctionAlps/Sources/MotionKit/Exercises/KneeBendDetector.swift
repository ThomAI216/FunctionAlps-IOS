import Foundation

/// The two side-on leg exercises, read from one signal: how far the near knee is bent.
/// - Squat: standing → bent → standing.
/// - Sit-to-stand: seated → standing → seated.
/// Counts and measures; it does not judge how the movement was done.
struct KneeBendDetector: MovementDetector {
    enum Movement: String, Sendable {
        case squat
        case sitToStand = "sit_to_stand"
    }

    let movement: Movement
    let region = BodyRegion.sideBody
    let cameraView = CameraViewRequirement.side
    let smoothing = SmoothingProfile.slow
    /// The last rep is finished a moment after it counts, so its return is measured whole.
    let settleTime: TimeInterval = 0.8
    var minimumConfidence = 0.3

    private var counter: TwoPhaseRepCounter
    private(set) var flank: BodyFlank?
    private(set) var angles: SideAngles?

    init(_ movement: Movement) {
        self.movement = movement
        switch movement {
        case .squat:
            // Vision reads a straight leg as 5–15°; a bend of 60° is a clear, still shallow, squat.
            counter = TwoPhaseRepCounter(config: .init(enterActive: 60, exitActive: 30, activeIsHigh: true,
                                                       minimumRepInterval: 0.8, maximumActiveDuration: 20))
        case .sitToStand:
            counter = TwoPhaseRepCounter(config: .init(enterActive: 35, exitActive: 60, activeIsHigh: false,
                                                       minimumRepInterval: 0.8, maximumActiveDuration: 30))
        }
    }

    var exerciseId: String { movement.rawValue }
    var detectorVersion: String { "\(movement.rawValue)_v0.1" }
    var requiredJoints: Set<BodyJoint> { (flank ?? .left).joints }
    var reps: Int { counter.reps }
    /// The signal that rises when the rep is under way: the bend of a squat, the rise from the chair.
    var workIsKneeBend: Bool { movement == .squat }

    var readout: DetectorReadout {
        DetectorReadout(signalName: "knee bend °", value: angles?.kneeBend,
                        enterThreshold: counter.config.enterActive, exitThreshold: counter.config.exitActive,
                        phase: counter.phase == .unknown ? "—" : (counter.phase == .active) == workIsKneeBend ? "bent" : "straight")
    }

    mutating func calibrate(with poses: [NormalizedPose]) {
        flank = BodyFlank.nearest(in: poses)
    }

    mutating func process(_ pose: NormalizedPose) -> MovementUpdate {
        let side = flank ?? BodyFlank.nearest(in: [pose])
        guard let now = SideAngles(pose, flank: side, minimumConfidence: minimumConfidence) else {
            angles = nil
            counter.markUnreliable()
            return .trackingLost
        }
        flank = side
        angles = now
        return counter.process(now.kneeBend, at: pose.timestamp) ? .rep(counter.reps) : .tracking(reps: counter.reps)
    }

    func measure(_ pose: NormalizedPose) -> MotionSample? {
        guard let flank, let angles = SideAngles(pose, flank: flank, minimumConfidence: minimumConfidence) else { return nil }
        return MotionSample(time: pose.timestamp, work: workIsKneeBend ? angles.kneeBend : -angles.kneeBend, angles: angles)
    }

    mutating func reset() {
        counter.reset()
        flank = nil
        angles = nil
    }
}
