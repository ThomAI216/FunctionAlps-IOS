import SwiftUI

/// Under a workout: the meals the food day puts around it, and the way to that day. Draws nothing without them.
struct WorkoutFoodLine: View {
    let around: WorkoutFood.Around?
    /// White on the finished workout's picture, green on the cream page.
    var onDeep = false
    let open: () -> Void

    var body: some View {
        if let around, !around.isEmpty {
            Button(action: open) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(WorkoutFood.line(around)).font(FATypography.sans(16, relativeTo: .body)).monospacedDigit()
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
                }
                .foregroundStyle(onDeep ? Color.white : HomeTheme.day.green)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "workout.food.hint", defaultValue: "Opens your food for that day"))
        }
    }
}
