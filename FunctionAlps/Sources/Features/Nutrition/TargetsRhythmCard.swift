import SwiftUI

/// "Eating and training" on the targets page: what the rhythm makes of today, beside the saved targets it starts from.
/// The saved targets are never changed here; the card opens the rhythm.
struct TargetsRhythmCard: View {
    /// Changes when the targets were saved: today is read again.
    let saved: Bool
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var days: [FoodDay] = []
    @State private var amountsMove = false
    @State private var reason: String?

    private struct Reading: Equatable { let version: Int; let saved: Bool }

    private var today: FoodDay? { days.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            FuelHeading(String(localized: "targets.rhythm", defaultValue: "Eating and training"))
            card
            if amountsMove, let day = today, let target = day.target, let base = day.base, RhythmWeekMath.differs(day) {
                table(target, base)
            }
        }
        .task(id: Reading(version: dependencies.foodLife.version, saved: saved)) { await load() }
    }

    /// Without an answer the card stays the way in to the rhythm.
    private func load() async {
        guard let read = try? await dependencies.foodLife.loadDays(count: 7) else { return }
        days = read
        amountsMove = dependencies.foodLife.amountsMove
        reason = dependencies.foodLife.reason
    }

    private var card: some View {
        Button { router.push(.foodLife(.rhythm)) } label: {
            VStack(alignment: .leading, spacing: 14) {
                if let today { RhythmDayCurve(day: today).frame(height: 96) }
                HStack(alignment: .bottom, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(FATypography.sans(17, relativeTo: .body))
                        Text(detail).font(FATypography.sans(15, relativeTo: .subheadline))
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.right").font(.system(size: 15, weight: .semibold)).accessibilityHidden(true)
                }
            }
            .fuelGroundCard(.green)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var title: String {
        guard amountsMove, let day = today, let target = day.target else {
            return String(localized: "targets.rhythm.ask", defaultValue: "When do you eat, and when do you train?")
        }
        return day.training.isEmpty
            ? String(localized: "targets.rhythm.quiet", defaultValue: "Today is a quiet day: \(target.carbsG) g carbs")
            : String(localized: "targets.rhythm.training", defaultValue: "Today is a training day: \(target.carbsG) g carbs")
    }

    private var detail: String {
        guard today != nil else { return String(localized: "targets.rhythm.ask.sub", defaultValue: "A few questions, then your meals follow") }
        guard amountsMove else { return FoodDayCopy.still(reason) }
        if RhythmWeekMath.addsUp(days) == true { return String(localized: "rhythm.weekSame", defaultValue: "Your week stays the same") }
        return String(localized: "rhythm.week.more", defaultValue: "More on training days")
    }

    // MARK: Today beside the saved targets

    private func table(_ today: FoodAmounts, _ saved: FoodAmounts) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 20, verticalSpacing: 12) {
            GridRow {
                Color.clear.frame(width: 1, height: 1).gridColumnAlignment(.leading).accessibilityHidden(true)
                Text(String(localized: "targets.rhythm.saved", defaultValue: "My targets"))
                Text(String(localized: "day.today", defaultValue: "Today"))
            }
            .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            row("kcal", saved.kcal, today.kcal)
            row("protein", saved.proteinG, today.proteinG)
            row("carbs", saved.carbsG, today.carbsG)
            row("fat", saved.fatG, today.fatG)
        }
        .foregroundStyle(HomeTheme.day.ink)
    }

    private func row(_ key: String, _ saved: Int, _ today: Int) -> some View {
        let unit = MacroPageStyle.unit(key)
        return GridRow {
            Text(MacroPageStyle.name(key)).font(FATypography.sans(17, relativeTo: .body)).frame(maxWidth: .infinity, alignment: .leading)
            Text("\(saved) \(unit)").font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
            Text("\(today) \(unit)").font(FATypography.sans(16, today == saved ? .regular : .semibold, relativeTo: .body))
        }
        .monospacedDigit()
    }
}
