import SwiftUI

/// The exercises in order, one white surface; a tap opens the exercise's page.
struct WorkoutExerciseList: View {
    let blocks: [TrainingBlock]
    let locale: String
    let onOpen: (TrainingBlock) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(blocks.enumerated()), id: \.element.id) { offset, block in
                if offset > 0 { Divider().overlay(FAColor.separator) }
                row(block, number: offset + 1)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 5)
        .workoutSurface()
    }

    private func row(_ block: TrainingBlock, number: Int) -> some View {
        Button { onOpen(block) } label: {
            HStack(spacing: 14) {
                thumbnail(block, number: number)
                VStack(alignment: .leading, spacing: 2) {
                    Text(TrainingLogic.name(block, locale: locale))
                        .font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(FAColor.ink)
                        .multilineTextAlignment(.leading)
                    Text(TrainingLogic.summary(block) + " · " + block.levelValue.title)
                        .font(FATypography.sans(13.5, relativeTo: .callout)).foregroundStyle(FAColor.inkSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(FAColor.inkSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 13)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint(String(localized: "training.row.hint", defaultValue: "Opens the exercise"))
    }

    /// A close crop of the body on the muscles this exercise works; its number when none is known.
    private func thumbnail(_ block: TrainingBlock, number: Int) -> some View {
        let primary = BodyMap.known(block.exercise.primaryMuscles)
        let width: CGFloat = 92
        let height: CGFloat = width / WorkoutBodyFigure.aspect
        let y: CGFloat = 26 - WorkoutBodyFigure.focus(primary) * height
        return ZStack {
            Color(hex: 0x1D3A28)
            if primary.isEmpty {
                Text("\(number)").font(FATypography.sans(15, .bold, relativeTo: .body)).foregroundStyle(Color.white)
            } else {
                Color.clear.overlay(alignment: .top) {
                    WorkoutBodyFigure(side: TrainingLogic.bodySide(for: primary), primary: primary, secondary: [])
                        .frame(width: width, height: height)
                        .offset(y: y)
                }
            }
        }
        .frame(width: 52, height: 52)
        .clipShape(RoundedRectangle(cornerRadius: FACornerRadius.md, style: .continuous))
    }
}
