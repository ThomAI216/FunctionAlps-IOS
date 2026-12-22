import Foundation

/// The side of the body nearer the camera when the member stands side-on.
enum BodyFlank: String, Codable, Sendable {
    case left, right

    var shoulder: BodyJoint { self == .left ? .leftShoulder : .rightShoulder }
    var hip: BodyJoint { self == .left ? .leftHip : .rightHip }
    var knee: BodyJoint { self == .left ? .leftKnee : .rightKnee }
    var ankle: BodyJoint { self == .left ? .leftAnkle : .rightAnkle }
    var joints: Set<BodyJoint> { [shoulder, hip, knee, ankle] }

    /// The flank the engine sees best: the near one, since the far leg hides behind it.
    static func nearest(in poses: [NormalizedPose]) -> BodyFlank {
        func sum(_ flank: BodyFlank) -> Double {
            poses.reduce(0) { $0 + PoseMetrics.meanConfidence($1, joints: flank.joints) }
        }
        return sum(.right) > sum(.left) ? .right : .left
    }
}

/// The body's angles seen from the side, in degrees of the image plane. True angles only while the member is
/// side-on to the phone; nothing here says anything about the shape of the back or about rotation.
struct SideAngles: Equatable, Sendable {
    /// 0 = straight leg, about 90 = sitting on a chair.
    let kneeBend: Double
    /// 0 = trunk and thigh in one line.
    let hipBend: Double
    /// 0 = trunk upright, 90 = horizontal, whichever way it leans.
    let trunkLean: Double

    init(kneeBend: Double, hipBend: Double, trunkLean: Double) {
        self.kneeBend = kneeBend
        self.hipBend = hipBend
        self.trunkLean = trunkLean
    }

    /// Nil when one of the four joints fails the confidence gate: an angle is never guessed.
    init?(_ pose: NormalizedPose, flank: BodyFlank, minimumConfidence: Double) {
        guard let shoulder = pose.reliable(flank.shoulder, minimumConfidence: minimumConfidence),
              let hip = pose.reliable(flank.hip, minimumConfidence: minimumConfidence),
              let knee = pose.reliable(flank.knee, minimumConfidence: minimumConfidence),
              let ankle = pose.reliable(flank.ankle, minimumConfidence: minimumConfidence),
              let kneeBend = Self.bend(hip, knee, ankle, aspect: pose.imageAspect),
              let hipBend = Self.bend(shoulder, hip, knee, aspect: pose.imageAspect) else { return nil }
        self.kneeBend = kneeBend
        self.hipBend = hipBend
        let dx = (shoulder.x - hip.x) * pose.imageAspect, up = hip.y - shoulder.y
        trunkLean = atan2(abs(dx), up) * 180 / .pi
    }

    /// How far the joint at `b` is bent away from a straight line a–b–c (0…180).
    static func bend(_ a: PosePoint, _ b: PosePoint, _ c: PosePoint, aspect: Double) -> Double? {
        let ux = (a.x - b.x) * aspect, uy = a.y - b.y
        let vx = (c.x - b.x) * aspect, vy = c.y - b.y
        let lengths = (ux * ux + uy * uy).squareRoot() * (vx * vx + vy * vy).squareRoot()
        guard lengths > 1e-6 else { return nil }
        let cosine = min(1, max(-1, (ux * vx + uy * vy) / lengths))
        return 180 - acos(cosine) * 180 / .pi
    }
}
