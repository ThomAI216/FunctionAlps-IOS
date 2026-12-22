import SwiftUI

/// A pane's title, as every pane of the targets page opens.
struct TargetsPaneTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A round minus or plus.
struct TargetsStepButton: View {
    let symbol: String
    let label: String
    var color: Color = HomeTheme.day.ink
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 14, weight: .bold)).foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(Color(hex: 0x1A1A16, opacity: 0.05), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct TargetsGoalPane: View {
    let model: NutritionTargetsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TargetsPaneTitle(String(localized: "targets.goal", defaultValue: "Your goal"))
            row(.build, title: String(localized: "goal.build", defaultValue: "Build"))
            PaneDivider()
            row(.maintain, title: String(localized: "goal.maintain", defaultValue: "Maintain"))
            PaneDivider()
            row(.cut, title: String(localized: "goal.cut", defaultValue: "Cut"))
        }
        .fuelPane()
    }

    private func row(_ goal: NutritionMath.Goal, title: String) -> some View {
        let chosen = model.goal == goal
        return Button { model.setGoal(goal) } label: {
            HStack {
                Text(title).font(FATypography.sans(16, chosen ? .semibold : .regular, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                Spacer()
                Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20)).foregroundStyle(chosen ? HomeTheme.day.green : HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(chosen ? [.isSelected] : [])
    }
}

/// Energy estimate, the goal's adjustment and the resulting daily calories.
struct TargetsCaloriePane: View {
    let model: NutritionTargetsModel
    @State private var offsetOpen = false

    private var extreme: Bool { model.activeOffset < -500 || model.activeOffset > 500 }

    private func offsetText(_ o: Int) -> String { o == 0 ? "±0 kcal" : "\(o > 0 ? "+" : "")\(o) kcal" }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TargetsPaneTitle(String(localized: "macros.calories", defaultValue: "Calories"))
            figure(String(localized: "targets.tdee", defaultValue: "TDEE"), value: "\(model.displayTdee) kcal")
            if model.goal != .maintain {
                PaneDivider()
                adjustment
            }
            PaneDivider()
            figure(String(localized: "targets.calorieTarget", defaultValue: "Calorie target"), value: "\(model.displayGoalCalories) kcal")
            if let warning = NutritionMath.offsetWarning(offset: model.activeOffset, goal: model.goal, bodyFatPercent: model.bodyFatForGoal) {
                note(warning)
            }
        }
        .fuelPane()
        .sheet(isPresented: $offsetOpen) {
            WheelPickerSheet(title: String(localized: "targets.offset.title", defaultValue: "Calorie Adjustment"), value: Double(model.activeOffset), range: -800...600, step: 50, format: { v in "\(v >= 0 ? "+" : "")\(Int(v)) kcal" }, onConfirm: { v in
                model.customOffset = Int(v); model.touch()
            })
        }
    }

    private func figure(_ label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2)
            Spacer(minLength: 8)
            Text(value).font(FATypography.sans(17, .semibold, relativeTo: .body)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private var adjustment: some View {
        Button { offsetOpen = true } label: {
            HStack(spacing: 8) {
                Text(String(localized: "targets.adjustment", defaultValue: "Adjustment")).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2)
                Spacer(minLength: 8)
                if extreme {
                    Circle().fill(FAColor.warning).frame(width: 8, height: 8).accessibilityHidden(true)
                }
                Text(offsetText(model.activeOffset)).font(FATypography.sans(17, .semibold, relativeTo: .body)).monospacedDigit().foregroundStyle(HomeTheme.day.green)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func note(_ warning: NutritionMath.OffsetWarning) -> some View {
        let dot: Color = warning.tone == .caution ? FAColor.warning : HomeTheme.day.green
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(dot).frame(width: 7, height: 7).accessibilityHidden(true)
            Text(MacroPageMath.plainWarning(warning.message))
                .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 8)
    }
}

/// How many meals and snacks, and how the macros split across them.
struct TargetsMealsPane: View {
    let model: NutritionTargetsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TargetsPaneTitle(String(localized: "targets.mealsAndSnacks", defaultValue: "Meals and snacks"))
            stepper(label: String(localized: "targets.mealsLabel", defaultValue: "Meals"), value: model.mealsCount, min: 1, max: 6) { model.mealsPerDay = $0; model.touch() }
            PaneDivider()
            stepper(label: String(localized: "targets.snacksLabel", defaultValue: "Snacks"), value: model.snacksCount, min: 0, max: 4) { model.snacksPerDay = $0; model.touch() }
            PaneDivider()
            FuelDisclosure(title: String(localized: "targets.repartition", defaultValue: "Daily repartition"),
                           subtitle: String(localized: "targets.repartition.sub", defaultValue: "How macros split across your day")) {
                slots
            }
        }
        .fuelPane()
    }

    private func stepper(label: String, value: Int, min: Int, max: Int, onChange: @escaping (Int) -> Void) -> some View {
        HStack(spacing: 12) {
            Text(label).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2)
            Spacer(minLength: 8)
            TargetsStepButton(symbol: "minus", label: "\(String(localized: "action.decrease", defaultValue: "Decrease")), \(label)") {
                if value > min { onChange(value - 1) }
            }
            Text("\(value)").font(FATypography.sans(20, .semibold, relativeTo: .title3)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                .frame(minWidth: 28)
                .accessibilityLabel("\(value), \(label)")
            TargetsStepButton(symbol: "plus", label: "\(String(localized: "action.increase", defaultValue: "Increase")), \(label)") {
                if value < max { onChange(value + 1) }
            }
        }
        .padding(.vertical, 4)
    }

    private var slots: some View {
        let plan = NutritionMath.repartitionPlan(meals: model.mealsCount, snacks: model.snacksCount, targets: model.displayMacros)
        return VStack(spacing: 0) {
            ForEach(plan) { slot in
                PaneDivider()
                FuelDisclosure(title: slot.title, subtitle: grams(slot)) {
                    Text(slot.guidance).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2).lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.leading, 12)
    }

    private func grams(_ slot: NutritionMath.RepartitionSlot) -> String {
        let protein = "\(MacroPageStyle.name("protein")) \(slot.protein) g"
        let carbs = "\(MacroPageStyle.name("carbs")) \(slot.carbs) g"
        let fat = "\(MacroPageStyle.name("fat")) \(slot.fat) g"
        return [protein, carbs, fat].joined(separator: " · ")
    }
}
