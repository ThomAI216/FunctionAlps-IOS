import SwiftUI

/// One number of today on its own colour, with its white drawing filled as far as the target.
struct CoachMacroCard: View {
    let macro: CoachMacro
    @Environment(AppRouter.self) private var router

    private var kind: FuelInstrument.Kind {
        switch macro.key {
        case "protein": return .beads
        case "carbs": return .grain
        case "fat": return .oil
        case "fibre": return .strands
        default: return .dots
        }
    }

    var body: some View {
        CoachColourCard(look: FuelGround(tint: FuelTint(macroKey: macro.key)).look) {
            router.push(CoachCardWords.macroRoute(macro.key))
        } content: {
            VStack(alignment: .leading, spacing: 10) {
                // Without a target there is nothing to fill towards, so no drawing that would read as a shortfall.
                if let fraction = macro.fraction { FuelInstrument(kind: kind, value: fraction).frame(height: 44) }
                number
            }
        }
        .accessibilityLabel(CoachCardWords.macroName(macro.key) + ": " + CoachCardWords.macroLine(macro))
    }

    @ViewBuilder
    private var number: some View {
        if let amount = macro.amount {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                FuelNumber(value: CoachCardWords.number(amount), unit: CoachCardWords.macroUnitLine(macro), size: 32)
                Spacer(minLength: 0)
                Text(CoachCardWords.macroName(macro.key)).font(FATypography.sans(14, relativeTo: .footnote)).lineLimit(1)
            }
        } else {
            Text(CoachCardWords.noData).font(FATypography.sans(16, relativeTo: .body))
        }
    }
}

/// All of today's numbers: energy large, the rest as thin lines.
struct CoachTodayCard: View {
    let card: CoachToday
    @Environment(AppRouter.self) private var router

    private var energy: CoachMacro? { card.macros.first { $0.key == "kcal" } }
    private var others: [CoachMacro] { card.macros.filter { $0.key != "kcal" } }

    var body: some View {
        CoachColourCard(look: .kcal) {
            router.push(.macros)
        } content: {
            VStack(alignment: .leading, spacing: 14) {
                CoachCardTitle(text: String(localized: "coach.card.today", defaultValue: "Your day so far"))
                if let energy, let amount = energy.amount {
                    FuelNumber(value: CoachCardWords.number(amount), unit: CoachCardWords.macroUnitLine(energy), size: 44)
                }
                ForEach(others, id: \.key) { macro in row(macro) }
            }
        }
    }

    private func row(_ macro: CoachMacro) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            CoachCardLine(name: CoachCardWords.macroName(macro.key), detail: CoachCardWords.macroLine(macro))
            if let fraction = macro.fraction { FuelLine(fraction: fraction, tint: FuelTint(macroKey: macro.key), height: 4) }
        }
    }
}

/// One nutrient: its element or molecule in a ring that fills, and foods that bring it.
struct CoachNutrientCard: View {
    let card: CoachNutrient
    @Environment(AppRouter.self) private var router
    @Environment(AppDependencies.self) private var dependencies
    /// Nil until read, and when unknown: the catalogue then uses its usual target.
    @State private var sex: MemberProfile.Sex? = nil

    var body: some View {
        if let nutrient = NutrientCatalog.nutrient(card.key) {
            CoachColourCard(look: FuelGround(tint: FuelTint(group: nutrient.groupKey)).look) {
                router.push(.microNutrient(card.key))
            } content: {
                content(nutrient)
            }
            .task { sex = (try? await dependencies.members.currentMember())?.profile?.sex }
        }
    }

    private func content(_ nutrient: NutrientCatalog.Nutrient) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            CoachCardTitle(text: nutrient.name)
            HStack(spacing: 16) {
                ring(nutrient)
                amounts(nutrient)
            }
            foods(nutrient)
        }
    }

    private func ring(_ nutrient: NutrientCatalog.Nutrient) -> some View {
        let target: Double = nutrient.target(sex: sex) ?? 0
        return ZStack {
            // No amount or no target: only the drawing, not an empty ring that would read as none.
            if let amount = card.amount, target > 0 { FuelInstrument(kind: .ticks, value: amount / target) }
            MoleculeView(nutrientKey: nutrient.key).frame(width: 46, height: 46)
        }
        .frame(width: 100, height: 100)
        .accessibilityHidden(true)
    }

    private func amounts(_ nutrient: NutrientCatalog.Nutrient) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let amount = card.amount {
                FuelNumber(value: NutrientFormat.amount(amount), unit: unitLine(nutrient), size: 32)
            } else {
                Text(CoachCardWords.noData).font(FATypography.sans(18, relativeTo: .body))
            }
            Text(CoachCardWords.nutrientCoverage(card)).font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.85)
            if let week = CoachCardWords.nutrientWeek(card, unit: nutrient.unit) {
                Text(week).font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.85)
            }
            if let supplements = CoachCardWords.nutrientSupplements(card, unit: nutrient.unit) {
                Text(supplements).font(FATypography.sans(13, relativeTo: .footnote)).padding(.top, 4)
            }
        }
        .multilineTextAlignment(.leading)
    }

    private func unitLine(_ nutrient: NutrientCatalog.Nutrient) -> String {
        guard let target = nutrient.target(sex: sex) else { return nutrient.unit }
        let text = NutrientFormat.amount(target)
        return String(localized: "coach.card.of", defaultValue: "of \(text) \(nutrient.unit)")
    }

    private func foods(_ nutrient: NutrientCatalog.Nutrient) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "coach.card.nutrient.foods", defaultValue: "Where to find it"))
                .font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.85)
            ForEach(Array(nutrient.foodSources.prefix(3).enumerated()), id: \.offset) { _, source in
                CoachCardLine(name: source.food, detail: source.amount)
            }
        }
    }
}
