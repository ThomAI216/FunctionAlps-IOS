import SwiftUI

/// When do you usually eat? A line for each meal with its time and a way to leave it out, and as many snacks as wanted.
struct RhythmMealsStep: View {
    let model: LifeEditModel
    let progress: String?
    let next: () -> Void
    let back: (() -> Void)?

    private var life: FoodLife { model.draft }

    var body: some View {
        OrbiAskPage(title: String(localized: "rhythm.meals.title", defaultValue: "When do you usually eat?"),
                    subtitle: model.source("meals") ?? String(localized: "rhythm.meals.subtitle", defaultValue: "Your ordinary days. You can change this any day."),
                    progress: progress, onBack: back) {
            VStack(alignment: .leading, spacing: 10) {
                RhythmFromTargets(model: model)
                rows
                if MealTimes.addingSnack(to: life) != life {
                    RhythmAddButton(title: String(localized: "rhythm.meals.addSnack", defaultValue: "Add a snack")) {
                        model.edit { $0 = MealTimes.addingSnack(to: $0) }
                    }
                    .padding(.top, 6)
                }
            }
            weekend
            RhythmNextButton(title: RhythmNextButton.next, action: next)
        }
    }

    private var rows: some View {
        let list = MealTimes.rows(in: life)
        let times: [String] = list.map { MealTimes.time($0, in: life) ?? MealTimes.usual(MealTimes.slot($0)) }
        let names = RhythmWords.meals(zip(list, times).map { (MealTimes.slot($0), $1) })
        return ForEach(Array(list.enumerated()), id: \.element) { place, row in
            if case .meal(let slot) = row, MealTimes.skips(slot, in: life) {
                skipped(slot)
            } else {
                line(row, names[place], times[place])
            }
        }
    }

    private func line(_ row: MealTimes.Row, _ name: String, _ time: String) -> some View {
        RhythmEditRow(title: name, button: leaveOut(row), action: { model.edit { $0 = without(row, $0) } }) {
            FuelStepper(label: name, value: time,
                        canLess: MealTimes.canMove(row, by: -15, in: life), canMore: MealTimes.canMove(row, by: 15, in: life),
                        less: { model.edit { $0 = MealTimes.moving(row, by: -15, in: $0) } },
                        more: { model.edit { $0 = MealTimes.moving(row, by: 15, in: $0) } })
        }
    }

    /// A meal that is left out stays as one quiet line.
    private func skipped(_ slot: LifeMeal.Slot) -> some View {
        HStack(spacing: 12) {
            Text(RhythmWords.without(slot)).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            RhythmTextButton(title: String(localized: "rhythm.meals.putBack", defaultValue: "Put back"), label: putBackLabel(slot)) {
                model.edit { $0 = MealTimes.puttingBack(slot, in: $0) }
            }
        }
        .frame(minHeight: 56)
    }

    private func putBackLabel(_ slot: LifeMeal.Slot) -> String {
        String(localized: "rhythm.meals.putBack", defaultValue: "Put back") + ", " + DayWords.meal(slot)
    }

    /// Nil on the last meal of the day: one always stays.
    private func leaveOut(_ row: MealTimes.Row) -> String? {
        switch row {
        case .meal(let slot): MealTimes.canSkip(slot, in: life) ? RhythmWords.without(slot) : nil
        case .snack: RhythmWords.remove
        }
    }

    private func without(_ row: MealTimes.Row, _ life: FoodLife) -> FoodLife {
        switch row {
        case .meal(let slot): MealTimes.skipping(slot, in: life)
        case .snack(let n): MealTimes.removingSnack(n, in: life)
        }
    }

    private var weekend: some View {
        let later = MealTimes.laterAtWeekend(life)
        return Toggle(isOn: Binding(get: { MealTimes.laterAtWeekend(life) }, set: { on in model.edit { $0 = MealTimes.settingWeekend(later: on, in: $0) } })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "rhythm.meals.weekend", defaultValue: "Later at the weekend")).font(FATypography.sans(17, relativeTo: .body))
                Text(later
                     ? String(localized: "rhythm.meals.weekend.on", defaultValue: "Saturday and Sunday start later")
                     : String(localized: "rhythm.meals.weekend.off", defaultValue: "The same times all week"))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
        }
        .tint(HomeTheme.day.button)
        .frame(minHeight: 56)
    }
}

// MARK: Pieces of the questions

/// Says why the week has another number of meals than the one saved, while that is still so.
struct RhythmFromTargets: View {
    let model: LifeEditModel

    var body: some View {
        if let counts = model.fromTargets, counts == MealCounts.usual(model.draft) {
            LifeNoticeLine(text: String(localized: "rhythm.meals.fromTargets", defaultValue: "As many meals and snacks a day as in your targets."))
        }
    }
}

/// A name with a small text button under it, and what changes it on the right. Under each other when the text is large.
struct RhythmEditRow<Control: View>: View {
    let title: String
    let button: String?
    let action: () -> Void
    @ViewBuilder let control: Control
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let button { RhythmTextButton(title: button, label: spoken(button), action: action) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .frame(minHeight: 56)
    }

    /// "Remove" alone does not say what goes.
    private func spoken(_ button: String) -> String { button == RhythmWords.remove ? button + ", " + title : button }
}

struct RhythmTextButton: View {
    let title: String
    var label: String? = nil
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label ?? title)
    }
}

struct RhythmAddButton: View {
    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
                Text(title).font(FATypography.sans(16, .semibold, relativeTo: .body))
            }
            .foregroundStyle(HomeTheme.day.green)
            .padding(.horizontal, 18)
            .frame(minHeight: 46)
            .background(HomeTheme.day.green.opacity(0.1), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}
