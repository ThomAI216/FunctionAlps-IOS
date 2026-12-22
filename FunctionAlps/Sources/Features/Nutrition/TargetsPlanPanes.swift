import SwiftUI

struct TargetsGoalPane: View {
    let model: NutritionTargetsModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "targets.goal", defaultValue: "Your goal"))
            FuelFlow {
                chip(.maintain, title: String(localized: "goal.maintain", defaultValue: "Maintain"))
                chip(.build, title: String(localized: "goal.build", defaultValue: "Build"))
                chip(.cut, title: String(localized: "goal.cut", defaultValue: "Cut"))
            }
        }
    }

    private func chip(_ goal: NutritionMath.Goal, title: String) -> some View {
        FuelChip(title: title, on: model.goal == goal) { model.setGoal(goal) }
    }
}

/// Energy estimate, the adjustment in steps of 50 on the page itself, and the resulting daily calories.
struct TargetsCaloriePane: View {
    let model: NutritionTargetsModel

    private func offsetText(_ o: Int) -> String { o == 0 ? "±0 kcal" : "\(o > 0 ? "+" : "")\(o) kcal" }

    /// Read by the direction of the number, not of the goal: a cut brought up to +50 is no deficit.
    private var warning: NutritionMath.OffsetWarning? {
        let offset: Int = model.activeOffset
        guard offset != 0 else { return nil }
        return NutritionMath.offsetWarning(offset: offset, goal: offset < 0 ? .cut : .build, bodyFatPercent: model.bodyFatForGoal)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FuelHeading(String(localized: "macros.calories", defaultValue: "Calories"))
            figure(String(localized: "targets.tdee", defaultValue: "TDEE"), value: "\(model.displayTdee) kcal")
            PaneDivider()
            adjustment
            PaneDivider()
            figure(String(localized: "targets.calorieTarget", defaultValue: "Calorie target"), value: "\(model.displayGoalCalories) kcal")
            if let warning { note(warning) }
        }
    }

    private func figure(_ label: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            Spacer(minLength: 8)
            Text(value).font(FATypography.sans(17, .semibold, relativeTo: .body)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                .contentTransition(.numericText())
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    private var adjustment: some View {
        let title = String(localized: "targets.adjustment", defaultValue: "Adjustment")
        let offset: Int = model.activeOffset
        let range = NutritionMath.offsetRange
        return LifeSettingRow(title: title) {
            FuelStepper(label: title, value: offsetText(offset), canLess: offset > range.lowerBound, canMore: offset < range.upperBound,
                        less: { model.nudgeOffset(up: false) }, more: { model.nudgeOffset(up: true) })
        }
        .padding(.vertical, 4)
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
            FuelHeading(String(localized: "targets.mealsAndSnacks", defaultValue: "Meals and snacks"))
            stepper(label: String(localized: "targets.mealsLabel", defaultValue: "Meals"), value: model.mealsCount, min: 1, max: MealCounts.maxMeals) { model.mealsPerDay = $0; model.touch() }
            PaneDivider()
            stepper(label: String(localized: "targets.snacksLabel", defaultValue: "Snacks"), value: model.snacksCount, min: 0, max: MealCounts.maxSnacks) { model.snacksPerDay = $0; model.touch() }
            PaneDivider()
            FuelDisclosure(title: String(localized: "targets.repartition", defaultValue: "Daily repartition"),
                           subtitle: String(localized: "targets.repartition.sub", defaultValue: "How macros split across your day")) {
                slots
            }
        }
    }

    private func stepper(label: String, value: Int, min: Int, max: Int, onChange: @escaping (Int) -> Void) -> some View {
        LifeSettingRow(title: label) {
            FuelStepper(label: label, value: "\(value)", canLess: value > min, canMore: value < max, less: { onChange(value - 1) }, more: { onChange(value + 1) })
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
