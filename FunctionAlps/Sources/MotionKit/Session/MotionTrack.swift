import Foundation

/// A finished set as the joints that were followed, never as a picture: enough to replay the movement on a figure and
/// to measure it again when a rule changes. It lives in memory until the member shares it on purpose. Joint positions
/// are still personal data: whoever stores them treats them as health data.
struct MotionTrack: Equatable, Sendable {
    let exerciseId: String
    let detectorVersion: String
    let trackingMode: String
    let imageAspect: Double
    let flank: BodyFlank?
    /// Every pose from GO to the end, unsmoothed, on a clock that starts at 0.
    let poses: [NormalizedPose]
    let samples: [MotionSample]
    let reps: [RepMeasure]

    var duration: TimeInterval { poses.last?.timestamp ?? 0 }

    /// The pose showing at `time`.
    func pose(at time: TimeInterval) -> NormalizedPose? {
        guard !poses.isEmpty else { return nil }
        var low = 0, high = poses.count - 1
        while low < high {
            let middle = (low + high + 1) / 2
            if poses[middle].timestamp <= time { low = middle } else { high = middle - 1 }
        }
        return poses[low]
    }

    /// The exported file (`schema` fa_motion_track_v1). A frame is [seconds, x, y, confidence, x, y, confidence…] in the
    /// order of `joints`; a joint that was not found has confidence 0.
    struct File: Codable, Equatable, Sendable {
        var schema = "fa_motion_track_v1"
        let exercise: String
        let detector: String
        let engine: String
        let imageAspect: Double
        let nearSide: String?
        let joints: [String]
        let frames: [[Double]]
        let reps: [RepMeasure]

        enum CodingKeys: String, CodingKey {
            case schema, exercise, detector, engine, joints, frames, reps
            case imageAspect = "image_aspect", nearSide = "near_side"
        }
    }

    var file: File {
        func short(_ v: Double) -> Double { (v * 10_000).rounded() / 10_000 }
        let joints = BodyJoint.allCases
        return File(exercise: exerciseId, detector: detectorVersion, engine: trackingMode, imageAspect: short(imageAspect),
                    nearSide: flank?.rawValue, joints: joints.map(\.rawValue),
                    frames: poses.map { pose in
                        [short(pose.timestamp)] + joints.flatMap { joint -> [Double] in
                            guard let p = pose[joint] else { return [0, 0, 0] }
                            return [short(p.x), short(p.y), short(p.confidence)]
                        }
                    },
                    reps: reps)
    }

    func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(file)
    }
}
