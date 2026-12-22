import SwiftUI

/// The followed joints as a figure: over the camera image while filming, on its own in the replay. The side being
/// measured is drawn in the workouts' orange, with the knee's bend beside it.
struct MotionFigure: View {
    let pose: NormalizedPose
    var mirrored = false
    /// The measured side of a side-on exercise.
    var flank: BodyFlank?
    /// Degrees of knee bend to write beside the knee.
    var kneeBend: Double?
    var lineWidth: CGFloat = 4

    static let minimumConfidence = 0.3
    static let lit = Color(hex: 0xF88A48)

    private static let bones: [(BodyJoint, BodyJoint)] = [
        (.leftShoulder, .rightShoulder), (.leftShoulder, .leftElbow), (.leftElbow, .leftWrist),
        (.rightShoulder, .rightElbow), (.rightElbow, .rightWrist), (.leftShoulder, .leftHip), (.rightShoulder, .rightHip),
        (.leftHip, .rightHip), (.leftHip, .leftKnee), (.leftKnee, .leftAnkle), (.rightHip, .rightKnee), (.rightKnee, .rightAnkle),
    ]

    var body: some View {
        Canvas { context, size in
            let frame = Self.imageRect(in: size, aspect: pose.imageAspect)
            func place(_ joint: BodyJoint) -> CGPoint? {
                guard let p = pose.reliable(joint, minimumConfidence: Self.minimumConfidence) else { return nil }
                return CGPoint(x: frame.minX + (mirrored ? 1 - p.x : p.x) * frame.width, y: frame.minY + p.y * frame.height)
            }
            func line(_ joints: [BodyJoint]) -> Path {
                var path = Path()
                path.addLines(joints.compactMap(place))
                return path
            }
            let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
            var plain = Path()
            for (a, b) in Self.bones where place(a) != nil && place(b) != nil { plain.addPath(line([a, b])) }
            if let neck = place(.neck), let centre = place(.leftEar) ?? place(.rightEar) ?? place(.nose) {
                // The head: a circle reaching down to just above the neck.
                let radius = hypot(centre.x - neck.x, centre.y - neck.y) * 0.62
                plain.addEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
            }
            context.stroke(plain, with: .color(.white.opacity(flank == nil ? 0.9 : 0.5)), style: style)

            guard let flank else { return }
            let joints = [flank.shoulder, flank.hip, flank.knee, flank.ankle]
            // An unseen joint would join two that are not neighbours.
            guard joints.allSatisfy({ place($0) != nil }) else { return }
            context.stroke(line(joints), with: .color(Self.lit), style: StrokeStyle(lineWidth: lineWidth * 1.6, lineCap: .round, lineJoin: .round))
            for joint in joints {
                guard let c = place(joint) else { continue }
                let r = lineWidth * 1.5
                context.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(.white))
            }
            if let kneeBend, let knee = place(flank.knee), let hip = place(flank.hip) {
                // On the open side of the knee, away from the thigh.
                let ahead: CGFloat = knee.x >= hip.x ? 1 : -1
                let text = Text(verbatim: MotionWords.degrees(kneeBend)).font(FATypography.sans(20, .semibold, relativeTo: .title3)).foregroundStyle(Color.white)
                context.draw(text, at: CGPoint(x: knee.x + ahead * 14, y: knee.y), anchor: ahead > 0 ? .leading : .trailing)
            }
        }
    }

    /// Where a frame of `aspect` (w/h) sits inside `size` when letterboxed.
    static func imageRect(in size: CGSize, aspect: Double) -> CGRect {
        guard size.width > 0, size.height > 0, aspect > 0 else { return CGRect(origin: .zero, size: size) }
        if size.width / size.height > aspect {
            let w = size.height * aspect
            return CGRect(x: (size.width - w) / 2, y: 0, width: w, height: size.height)
        }
        let h = size.width / aspect
        return CGRect(x: 0, y: (size.height - h) / 2, width: size.width, height: h)
    }
}

/// How the movement screens write their numbers.
enum MotionWords {
    /// To the nearest five: a phone camera does not know the degree.
    static func degrees(_ value: Double) -> String { "\(Int((value / 5).rounded()) * 5)°" }

    static func seconds(_ value: Double) -> String {
        String(localized: "motion.seconds", defaultValue: "\(value.formatted(.number.precision(.fractionLength(1)))) s")
    }

    static func mean(_ values: [Double]) -> Double { values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count) }
}
