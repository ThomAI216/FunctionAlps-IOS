import SwiftUI

/// The daily calories as the page's number, and their split as one bar that moves while the member edits.
struct TargetsHeroCard: View {
    let model: NutritionTargetsModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let macros = model.displayMacros
        let split = MacroPageMath.split(protein: macros.proteinG, carbs: macros.carbsG, fat: macros.fatG)
        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "targets.calorieTarget", defaultValue: "Calorie target"))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.8))
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(model.displayGoalCalories)").font(FATypography.sans(56, relativeTo: .largeTitle)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text(String(localized: "targets.kcalDay", defaultValue: "kcal/day"))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.72))
                }
                .lineLimit(1).minimumScaleFactor(0.5)
            }
            SplitBar(protein: split.protein, carbs: split.carbs, fat: split.fat)
            HStack(alignment: .top, spacing: 8) {
                column("protein", grams: macros.proteinG, percent: split.protein)
                column("carbs", grams: macros.carbsG, percent: split.carbs)
                column("fat", grams: macros.fatG, percent: split.fat)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fuelDeep(.kcal)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: macros)
    }

    private func column(_ key: String, grams: Int, percent: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(FuelTint(macroKey: key).main).frame(width: 7, height: 7).accessibilityHidden(true)
                Text(MacroPageStyle.name(key)).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.8))
            }
            Text("\(grams) g").font(FATypography.sans(22, relativeTo: .title2)).monospacedDigit()
            Text("\(percent)%").font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(Color.white.opacity(0.72))
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct SplitBar: View {
    let protein: Int
    let carbs: Int
    let fat: Int

    var body: some View {
        GeometryReader { geo in
            let room: CGFloat = max(0, geo.size.width - 6)
            HStack(spacing: 3) {
                segment(.protein, width: room * CGFloat(protein) / 100)
                segment(.carbs, width: room * CGFloat(carbs) / 100)
                segment(.fat, width: room * CGFloat(fat) / 100)
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private func segment(_ tint: FuelTint, width: CGFloat) -> some View {
        Capsule().fill(LinearGradient(stops: tint.stops, startPoint: .leading, endPoint: .trailing))
            .frame(width: max(0, width))
    }
}
