import SwiftUI

/// The flame beside every action (owner, 2026-10-06): filled with the number of days in a row once there is one,
/// drawn empty before — never a "lost" streak. The number says it, not the colour (rule 10).
struct StreakFlame: View {
    let streak: Int

    var body: some View {
        let lit = streak >= HabitEngine.streakBadgeMin
        HStack(spacing: 3) {
            Image(systemName: lit ? "flame.fill" : "flame").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            if lit { Text("\(streak)").font(FATypography.label).monospacedDigit() }
        }
        .foregroundStyle(lit ? FAColor.streak : FAColor.inkMuted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lit
            ? String(localized: "plan.a11y.streak", defaultValue: "\(streak)-day streak")
            : String(localized: "plan.a11y.noStreak", defaultValue: "No streak yet"))
    }
}
