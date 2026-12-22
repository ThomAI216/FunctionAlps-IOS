import SwiftUI

/// Protein, carbs and fat: one card of its own colour each, with the limits, steps and context lines the page has always had.
struct TargetsMacroCards: View {
    let model: NutritionTargetsModel

    private var proteinPerKg: Double { model.weightValue > 0 ? (Double(model.displayMacros.proteinG) / model.weightValue * 10).rounded() / 10 : 1.8 }
    private var fatPercent: Int { model.displayGoalCalories > 0 ? Int((Double(model.displayMacros.fatG * 9) / Double(model.displayGoalCalories) * 100).rounded()) : 40 }
    private var fiberProgress: Double { max(0, min(1, model.consumedFiber / Double(max(1, model.fiberTarget)))) }

    private func perKg(_ value: Double) -> String { "\(value.formatted(.number.precision(.fractionLength(1)))) g/kg" }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "targets.macros.title", defaultValue: "Macros"))
            protein
            carbs
            fat
        }
    }

    private var protein: some View {
        TargetsMacroCard(key: "protein", grams: model.displayMacros.proteinG, secondary: perKg(proteinPerKg), context: NutritionMath.proteinContext(gPerKg: proteinPerKg)) {
            LifeSlider(label: MacroPageStyle.name("protein"), value: proteinPerKg, range: 1.0...2.5, step: 0.1, spoken: perKg(proteinPerKg), low: perKg(1), high: perKg(2.5)) { value in
                model.setProteinPerKg((value * 10).rounded() / 10)
            }
        }
    }

    private var carbs: some View {
        let grams: Int = model.displayMacros.carbsG
        return TargetsMacroCard(key: "carbs", grams: grams, secondary: "±5 g", context: NutritionMath.carbsContext(carbsG: grams, goalCalories: model.displayGoalCalories)) {
            VStack(alignment: .leading, spacing: 16) {
                FuelStepper(label: MacroPageStyle.name("carbs"), value: "\(grams) g", onDeep: true, canLess: grams > 0, less: { model.nudgeCarbs(-5) }, more: { model.nudgeCarbs(5) })
                fibre
            }
        }
    }

    private var fibre: some View {
        VStack(spacing: 7) {
            HStack {
                Text(MacroPageStyle.name("fibre"))
                Spacer()
                Text("\(Int(model.consumedFiber.rounded())) / \(model.fiberTarget) g").monospacedDigit()
            }
            .font(FATypography.sans(15, relativeTo: .subheadline))
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.24))
                    if fiberProgress > 0 { Capsule().fill(Color.white).frame(width: max(5, geo.size.width * CGFloat(fiberProgress))) }
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }

    private var fat: some View {
        TargetsMacroCard(key: "fat", grams: model.displayMacros.fatG, secondary: "\(fatPercent)%", context: NutritionMath.fatContext(percent: fatPercent)) {
            LifeSlider(label: MacroPageStyle.name("fat"), value: Double(fatPercent), range: 20...55, step: 1, spoken: "\(fatPercent)%", low: "20%", high: "55%", zone: 35...40) { value in
                model.setFatPercent(value.rounded())
            }
        }
    }
}

/// Name and grams, the control, then the context line.
private struct TargetsMacroCard<Control: View>: View {
    let key: String
    let grams: Int
    let secondary: String
    let context: String
    @ViewBuilder let control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(MacroPageStyle.name(key)).font(FATypography.sans(17, relativeTo: .body)).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(secondary).font(FATypography.sans(15, relativeTo: .subheadline))
            }
            FuelNumber(value: "\(grams)", unit: "g", size: 48)
            control
            Text(context).font(FATypography.sans(15, relativeTo: .subheadline)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fuelGroundCard(MacroPageStyle.look(key))
    }
}
