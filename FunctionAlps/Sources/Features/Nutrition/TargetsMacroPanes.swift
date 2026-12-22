import SwiftUI

/// Protein, carbs and fat: one pane each, with the limits, steps and context lines the page has always had.
struct TargetsMacroPanes: View {
    let model: NutritionTargetsModel

    private var proteinPerKg: Double { model.weightValue > 0 ? (Double(model.displayMacros.proteinG) / model.weightValue * 10).rounded() / 10 : 1.8 }
    private var fatPercent: Int { model.displayGoalCalories > 0 ? Int((Double(model.displayMacros.fatG * 9) / Double(model.displayGoalCalories) * 100).rounded()) : 40 }
    private var fiberProgress: Double { max(0, min(1, model.consumedFiber / Double(max(1, model.fiberTarget)))) }

    var body: some View {
        VStack(spacing: 14) {
            protein
            carbs
            fat
        }
    }

    private var protein: some View {
        let perKg = "\(proteinPerKg.formatted(.number.precision(.fractionLength(1)))) g/kg"
        return MacroControlPane(title: MacroPageStyle.name("protein"), grams: model.displayMacros.proteinG, secondary: perKg,
                                context: NutritionMath.proteinContext(gPerKg: proteinPerKg)) {
            SteppedSlider(name: MacroPageStyle.name("protein"), value: proteinPerKg, range: 1.0...2.5, step: 0.1, tint: .protein,
                          format: { "\($0.formatted(.number.precision(.fractionLength(1)))) g/kg" }) { model.setProteinPerKg($0) }
        }
    }

    private var carbs: some View {
        MacroControlPane(title: MacroPageStyle.name("carbs"), grams: model.displayMacros.carbsG, secondary: "±5 g",
                         context: NutritionMath.carbsContext(carbsG: model.displayMacros.carbsG, goalCalories: model.displayGoalCalories)) {
            VStack(spacing: 14) {
                HStack(spacing: 24) {
                    TargetsStepButton(symbol: "minus", label: "\(String(localized: "action.decrease", defaultValue: "Decrease")), \(MacroPageStyle.name("carbs"))", color: FuelTint.carbs.deep) { model.nudgeCarbs(-5) }
                    Text("\(model.displayMacros.carbsG) g").font(FATypography.sans(20, .semibold, relativeTo: .title3)).monospacedDigit()
                        .foregroundStyle(HomeTheme.day.ink).frame(minWidth: 72)
                    TargetsStepButton(symbol: "plus", label: "\(String(localized: "action.increase", defaultValue: "Increase")), \(MacroPageStyle.name("carbs"))", color: FuelTint.carbs.deep) { model.nudgeCarbs(5) }
                }
                .frame(maxWidth: .infinity)
                fibre
            }
        }
    }

    private var fibre: some View {
        VStack(spacing: 7) {
            HStack {
                Text(String(localized: "ob.nutrition.i2", defaultValue: "Fibre")).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                Spacer()
                Text("\(Int(model.consumedFiber.rounded())) / \(model.fiberTarget) g").font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                    .monospacedDigit().foregroundStyle(HomeTheme.day.ink)
            }
            FuelLine(fraction: fiberProgress, tint: .fibre, onDeep: false)
        }
        .accessibilityElement(children: .combine)
    }

    private var fat: some View {
        MacroControlPane(title: MacroPageStyle.name("fat"), grams: model.displayMacros.fatG, secondary: "\(fatPercent)%",
                         context: NutritionMath.fatContext(percent: fatPercent)) {
            SteppedSlider(name: MacroPageStyle.name("fat"), value: Double(fatPercent), range: 20...55, step: 1, tint: .fat, optimal: 35...40,
                          format: { "\(Int($0.rounded()))%" }) { model.setFatPercent($0) }
        }
    }
}

/// Title and grams, the control, then the context line.
private struct MacroControlPane<Control: View>: View {
    let title: String
    let grams: Int
    let secondary: String
    let context: String
    @ViewBuilder let control: Control

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TargetsPaneTitle(title)
                Spacer(minLength: 8)
                Text("\(grams) g").font(FATypography.sans(30, relativeTo: .title)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                Text(secondary).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
            control
            Text(context).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fuelPane()
    }
}

/// A thin tinted track with an optional optimal band, a knob, and minus / plus steps.
private struct SteppedSlider: View {
    let name: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    let tint: FuelTint
    var optimal: ClosedRange<Double>? = nil
    let format: (Double) -> String
    let onChange: (Double) -> Void

    private func position(_ v: Double) -> CGFloat {
        let share: Double = (v - range.lowerBound) / (range.upperBound - range.lowerBound)
        return CGFloat(max(0, min(1, share)))
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 12) {
                TargetsStepButton(symbol: "minus", label: "\(String(localized: "action.decrease", defaultValue: "Decrease")), \(name)", color: tint.deep) { nudge(-1) }
                track
                TargetsStepButton(symbol: "plus", label: "\(String(localized: "action.increase", defaultValue: "Increase")), \(name)", color: tint.deep) { nudge(1) }
            }
            HStack {
                Text(format(range.lowerBound))
                Spacer()
                Text(format(range.upperBound))
            }
            .font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
            .padding(.horizontal, 56)
            .accessibilityHidden(true)
        }
    }

    private var track: some View {
        GeometryReader { geo in
            let width: CGFloat = geo.size.width
            let at: CGFloat = width * position(value)
            ZStack(alignment: .leading) {
                Capsule().fill(MacroPageStyle.hairline).frame(height: 6)
                if let optimal {
                    band(optimal, width: width)
                }
                LinearGradient(stops: tint.stops, startPoint: .leading, endPoint: .trailing)
                    .mask(alignment: .leading) { Capsule().frame(width: max(6, at)) }
                    .frame(height: 6)
                Circle().fill(Color.white).frame(width: 24, height: 24)
                    .overlay { Circle().strokeBorder(tint.deep, lineWidth: 2) }
                    .shadow(color: .black.opacity(0.14), radius: 3, y: 1)
                    .offset(x: max(0, min(width - 24, at - 12)))
            }
            .frame(width: width, height: 44)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                guard width > 0 else { return }
                set(share: Double(gesture.location.x / width))
            })
        }
        .frame(height: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: nudge(1)
            case .decrement: nudge(-1)
            @unknown default: break
            }
        }
    }

    private func band(_ optimal: ClosedRange<Double>, width: CGFloat) -> some View {
        let start: CGFloat = position(optimal.lowerBound)
        let size: CGFloat = position(optimal.upperBound) - start
        return Capsule().fill(tint.main.opacity(0.3)).frame(width: width * size, height: 12).offset(x: width * start)
    }

    private func set(share: Double) {
        let p: Double = max(0, min(1, share))
        let raw: Double = range.lowerBound + p * (range.upperBound - range.lowerBound)
        let snapped: Double = (raw / step).rounded() * step
        let clamped: Double = max(range.lowerBound, min(range.upperBound, snapped))
        if abs(clamped - value) >= step / 2 { onChange(clamped) }
    }

    private func nudge(_ dir: Double) {
        let next = ((value + dir * step) * 100).rounded() / 100
        if range.contains(next) { onChange(next) }
    }
}
