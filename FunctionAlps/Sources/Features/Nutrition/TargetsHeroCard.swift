import SwiftUI

/// The daily calories as the page's number, and their split as one bar that moves while the member edits.
struct TargetsHero: View {
    let model: NutritionTargetsModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let macros = model.displayMacros
        let split = MacroPageMath.split(protein: macros.proteinG, carbs: macros.carbsG, fat: macros.fatG)
        return VStack(alignment: .leading, spacing: 18) {
            FuelNumber(value: "\(model.displayGoalCalories)", unit: String(localized: "targets.kcalDay", defaultValue: "kcal/day"), size: 80)
            SplitBar(protein: split.protein, carbs: split.carbs, fat: split.fat)
            HStack(alignment: .top, spacing: 8) {
                column("protein", grams: macros.proteinG, percent: split.protein)
                column("carbs", grams: macros.carbsG, percent: split.carbs)
                column("fat", grams: macros.fatG, percent: split.fat)
                // Fibre stands apart: it is no share of the energy split.
                Rectangle().fill(Color.white.opacity(0.4)).frame(width: 1, height: 46).accessibilityHidden(true)
                column("fibre", grams: model.fiberTarget, percent: nil)
            }
        }
        .padding(.top, 6)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: macros)
    }

    private func column(_ key: String, grams: Int, percent: Int?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(MacroPageStyle.name(key)).font(FATypography.sans(15, relativeTo: .subheadline))
            Text("\(grams) g").font(.system(size: 24, weight: .light)).monospacedDigit().contentTransition(.numericText())
            if let percent { Text("\(percent)%").font(FATypography.sans(14, relativeTo: .subheadline)).monospacedDigit() }
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The three colours on a white rail, so each one reads on the page's green and orange.
private struct SplitBar: View {
    let protein: Int
    let carbs: Int
    let fat: Int

    var body: some View {
        GeometryReader { geo in
            let room: CGFloat = max(0, geo.size.width - 8)
            HStack(spacing: 4) {
                segment(.protein, width: room * CGFloat(protein) / 100)
                segment(.carbs, width: room * CGFloat(carbs) / 100)
                segment(.fat, width: room * CGFloat(fat) / 100)
            }
        }
        .frame(height: 12)
        .padding(4)
        .background(Color.white, in: Capsule())
        .accessibilityHidden(true)
    }

    private func segment(_ tint: FuelTint, width: CGFloat) -> some View {
        Capsule().fill(LinearGradient(stops: tint.stops, startPoint: .leading, endPoint: .trailing))
            .frame(width: max(0, width))
    }
}
