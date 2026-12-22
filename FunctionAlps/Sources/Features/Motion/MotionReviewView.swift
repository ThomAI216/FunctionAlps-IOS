import CoreTransferable
import SwiftUI

/// What the phone measured in a side-on set: the movement replayed on a figure, the knee's bend over time, and each rep's
/// timing. It states numbers and leaves the judgement to a person.
struct MotionReviewView: View {
    let exercise: MotionExercise
    let track: MotionTrack
    let again: () -> Void
    let done: () -> Void

    @State private var time: TimeInterval = 0
    @State private var isPlaying = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(exercise.title).font(FATypography.display(38, relativeTo: .largeTitle)).accessibilityAddTraits(.isHeader)
                    Text(String(localized: "motion.review.reps", defaultValue: "\(track.reps.count) repetitions measured"))
                        .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.8))
                }
                replay
                if !track.reps.isEmpty {
                    averages
                    table
                }
                Text(String(localized: "motion.review.accuracy", defaultValue: "These are estimates from one camera. Differences under about 10° or a few tenths of a second mean little."))
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.75))
                buttons
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 40)
        }
        .task(id: isPlaying) { await play() }
        .onAppear {
            time = opening
            if reduceMotion { isPlaying = false }
        }
    }

    // MARK: Replay

    private var replay: some View {
        VStack(spacing: 14) {
            if let pose = track.pose(at: time) {
                MotionFigure(pose: pose, flank: track.flank, kneeBend: bend(of: pose), lineWidth: 5)
                    .frame(maxWidth: .infinity).frame(height: 340)
                    .background(RadialGradient(colors: [Color(hex: 0x3F7050), Color(hex: 0x1B3726)], center: .center, startRadius: 0, endRadius: 260))
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .accessibilityElement()
                    .accessibilityLabel(String(localized: "motion.review.replay", defaultValue: "Replay of your movement"))
            }
            HStack(spacing: 14) {
                Button { isPlaying.toggle() } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill").font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(FAColor.forestDark).frame(width: 48, height: 48).background(FAColor.warm, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isPlaying ? String(localized: "motion.review.pause", defaultValue: "Pause") : String(localized: "motion.review.play", defaultValue: "Play"))
                BendCurve(track: track, time: time) { moved in
                    isPlaying = false
                    time = moved
                }
                .frame(height: 84)
            }
        }
    }

    private func bend(of pose: NormalizedPose) -> Double? {
        track.flank.flatMap { SideAngles(pose, flank: $0, minimumConfidence: MotionFigure.minimumConfidence)?.kneeBend }
    }

    /// Just before the first repetition: the replay skips the wait in the ready position.
    private var opening: TimeInterval { max(0, (track.reps.first?.start ?? 0) - 0.5) }

    private func play() async {
        guard isPlaying, track.duration > 0 else { return }
        let frame = 1.0 / 30
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(frame))
            guard !Task.isCancelled else { return }
            time = time + frame > track.duration ? opening : time + frame
        }
    }

    // MARK: Numbers

    private var averages: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: "motion.review.average", defaultValue: "On average")).font(FATypography.display(23, relativeTo: .title2)).accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 22) { averageItems }
                VStack(alignment: .leading, spacing: 14) { averageItems }
            }
        }
    }

    @ViewBuilder
    private var averageItems: some View {
        let phases = exercise.phases
        number(MotionWords.seconds(MotionWords.mean(track.reps.map(\.outSeconds))), phases.out)
        number(MotionWords.seconds(MotionWords.mean(track.reps.map(\.holdSeconds))), phases.hold)
        number(MotionWords.seconds(MotionWords.mean(track.reps.map(\.backSeconds))), phases.back)
        number(MotionWords.degrees(MotionWords.mean(track.reps.map(\.maxKneeBend))), String(localized: "motion.review.knee", defaultValue: "Knee bend"))
    }

    private func number(_ value: String, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(FATypography.display(27, relativeTo: .title)).monospacedDigit()
            Text(name).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.8))
        }
        .fixedSize()
        .accessibilityElement(children: .combine)
    }

    private var table: some View {
        let phases = exercise.phases
        return VStack(alignment: .leading, spacing: 0) {
            Text(String(localized: "motion.review.each", defaultValue: "Each repetition")).font(FATypography.display(23, relativeTo: .title2)).accessibilityAddTraits(.isHeader)
                .padding(.bottom, 10)
            ForEach(track.reps) { rep in
                Button {
                    isPlaying = false
                    time = max(0, rep.start)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(String(localized: "motion.review.rep", defaultValue: "Repetition \(rep.id)")).font(FATypography.sans(15, .semibold, relativeTo: .body))
                            Spacer()
                            Text(String(localized: "motion.review.angles", defaultValue: "Knee \(MotionWords.degrees(rep.maxKneeBend)), trunk \(MotionWords.degrees(rep.maxTrunkLean))"))
                                .font(FATypography.sans(14, relativeTo: .subheadline))
                        }
                        Text(verbatim: "\(phases.out) \(MotionWords.seconds(rep.outSeconds)) · \(phases.hold) \(MotionWords.seconds(rep.holdSeconds)) · \(phases.back) \(MotionWords.seconds(rep.backSeconds))")
                            .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.8))
                    }
                    .monospacedDigit()
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "motion.review.jump", defaultValue: "Shows this repetition in the replay"))
                if rep.id != track.reps.last?.id { Rectangle().fill(Color.white.opacity(0.14)).frame(height: 1) }
            }
        }
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            ShareLink(item: MotionTrackFile(track: track), preview: SharePreview(exercise.title)) {
                Text(String(localized: "motion.review.share", defaultValue: "Share the movement file"))
                    .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(FAColor.forestDark)
                    .frame(maxWidth: .infinity, minHeight: 56).background(FAColor.warm, in: Capsule())
            }
            Text(String(localized: "motion.review.share.what", defaultValue: "Joint positions and timings only, no picture. Nothing leaves this iPhone unless you share it."))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.75))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                plain(String(localized: "motion.again", defaultValue: "Again"), again)
                plain(String(localized: "motion.done", defaultValue: "Done"), done)
            }
        }
    }

    private func plain(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(16, .semibold, relativeTo: .headline))
                .frame(maxWidth: .infinity, minHeight: 50).background(Color.white.opacity(0.14), in: Capsule()).contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The knee's bend over the set, each repetition on a lighter ground; drag along it to move the replay.
private struct BendCurve: View {
    let track: MotionTrack
    let time: TimeInterval
    let move: (TimeInterval) -> Void

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, size in
                let length = max(track.duration, 0.1), top = max(track.samples.map(\.angles.kneeBend).max() ?? 90, 60)
                func x(_ t: TimeInterval) -> CGFloat { CGFloat(t / length) * size.width }
                for rep in track.reps {
                    let band = CGRect(x: x(rep.start), y: 0, width: max(1, x(rep.end) - x(rep.start)), height: size.height)
                    context.fill(Path(roundedRect: band, cornerRadius: 6), with: .color(.white.opacity(0.1)))
                }
                var path = Path(), previous: TimeInterval?
                for sample in track.samples {
                    // Bent = low on the curve, as the body goes down.
                    let point = CGPoint(x: x(sample.time), y: 4 + CGFloat(sample.angles.kneeBend / top) * (size.height - 8))
                    // A gap in the tracking stays a gap.
                    if let previous, sample.time - previous < 0.3 { path.addLine(to: point) } else { path.move(to: point) }
                    previous = sample.time
                }
                context.stroke(path, with: .color(MotionFigure.lit), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                context.fill(Path(CGRect(x: x(time) - 1, y: 0, width: 2, height: size.height)), with: .color(.white))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                move(min(max(drag.location.x / max(proxy.size.width, 1), 0), 1) * track.duration)
            })
        }
        .accessibilityElement()
        .accessibilityLabel(String(localized: "motion.review.curve", defaultValue: "Knee bend over the set"))
        .accessibilityValue(MotionWords.seconds(time))
        .accessibilityAdjustableAction { direction in
            move(min(max(time + (direction == .increment ? 1 : -1), 0), track.duration))
        }
    }
}

/// The movement as a file, made only when the member shares it.
struct MotionTrackFile: Transferable {
    let track: MotionTrack

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try $0.track.json() }
            .suggestedFileName { "movement-\($0.track.exerciseId).json" }
    }
}
