import SwiftUI

/// The movement test: pick an exercise, film it, see what the phone measured. Reached only from Settings by a long press
/// on the version line, while the numbers are being checked against real people.
struct MotionLabView: View {
    @Environment(AppRouter.self) private var router

    var body: some View {
        #if DEBUG
        if Showcase.screen == .movementReview {
            MotionReviewView(exercise: .squat(), track: ShowcaseMotion.track, again: {}, done: {}).background(WorkoutHero.ground).toolbar(.hidden, for: .navigationBar)
        } else { page }
        #else
        page
        #endif
    }

    private var page: some View {
        VStack(spacing: 0) {
            CenteredHeader(title: String(localized: "motion.lab.title", defaultValue: "Movement test"))
            ScrollView {
                VStack(alignment: .leading, spacing: 34) {
                    VStack(spacing: 10) {
                        ForEach(MotionExercise.all, id: \.kind) { row($0) }
                    }
                    WorkoutSection(title: String(localized: "motion.lab.setup", defaultValue: "Set up the phone")) {
                        VStack(alignment: .leading, spacing: 14) {
                            step("iphone", String(localized: "motion.lab.setup.phone", defaultValue: "Stand it upright at about hip height, leaning on something that does not move."))
                            step("arrow.left.and.right", String(localized: "motion.lab.setup.distance", defaultValue: "Step back about 3 metres, until your head and feet are both in the picture."))
                            step("figure.stand", String(localized: "motion.lab.setup.side", defaultValue: "For the squat and the chair, stand with your side to the phone."))
                            step("speaker.wave.2", String(localized: "motion.lab.setup.sound", defaultValue: "Turn the sound up. The phone tells you where to stand, and counts out loud."))
                        }
                    }
                    Label(String(localized: "motion.privacy", defaultValue: "Processed on your iPhone. No image or video is saved or sent."), systemImage: "lock")
                        .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(FAColor.inkSecondary)
                }
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 40)
            }
        }
        .background(FAColor.warm.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func row(_ exercise: MotionExercise) -> some View {
        Button { router.profilePath.append(.motionTest(exercise.kind)) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(exercise.title).font(FATypography.display(21, relativeTo: .title3)).foregroundStyle(FAColor.ink)
                    Text(exercise.how).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(FAColor.inkSecondary)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(FAColor.inkSecondary).accessibilityHidden(true)
            }
            .padding(18)
            .workoutSurface()
        }
        .buttonStyle(.plain)
    }

    private func step(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 16, weight: .medium)).foregroundStyle(FAColor.forest).frame(width: 24).accessibilityHidden(true)
            Text(text).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(FAColor.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
}
