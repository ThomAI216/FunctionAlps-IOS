import SwiftUI

/// The meal planned for this moment, right under "Scan your lunch": its name, what it brings of the day, and one tap to say it was eaten
/// (the toast that follows takes it back). Its name opens the recipe.
struct PlannedNowCard: View {
    let meal: PlannedMeal
    /// Read after the plan: until then the name stands alone.
    let nutrition: RecipeNutrition?
    let profile: MemberProfile?
    let busy: Bool
    let onOpen: () -> Void
    let onEat: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    /// One person's portions of the recipe against the member's own targets; a value the recipe does not have is left out.
    nonisolated static func shares(_ nutrition: RecipeNutrition?, portions: Double?, profile: MemberProfile?) -> [FuelShare] {
        guard let nutrition else { return [] }
        let times: Double = portions ?? 1
        let all = [
            FuelShare(kind: .protein, value: nutrition.proteinG.map { $0 * times }, target: profile?.targetProteinG),
            FuelShare(kind: .carbs, value: nutrition.carbsG.map { $0 * times }, target: profile?.targetCarbsG),
            FuelShare(kind: .fat, value: nutrition.fatG.map { $0 * times }, target: profile?.targetFatG),
            FuelShare(kind: .fibre, value: nutrition.fiberG.map { $0 * times }, target: NutritionMath.fiberTarget(for: profile)),
        ]
        return all.filter { $0.value != nil }
    }

    var body: some View {
        let shares = Self.shares(nutrition, portions: meal.portions, profile: profile)
        VStack(alignment: .leading, spacing: 10) {
            head
            Button(action: onOpen) {
                Text(meal.recipe.title).font(FATypography.display(22, relativeTo: .title3))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "plan.openRecipe.hint", defaultValue: "Opens the recipe"))
            if !shares.isEmpty { bars(shares).padding(.top, 4) }
        }
        .fuelGroundCard(.green, padding: 18, radius: 30)
        .animation(.easeOut(duration: 0.3), value: shares)
    }

    private var head: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Text(FromYourPlanStrip.caption(meal)).font(FATypography.sans(14, relativeTo: .subheadline))
                .frame(maxWidth: .infinity, alignment: .leading)
            PlanEatPill(meal: meal, canEat: true, busy: busy, onEat: onEat, onUndo: {})
                .fixedSize()
        }
    }

    private func bars(_ shares: [FuelShare]) -> some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return layout { ForEach(shares) { bar($0) } }
    }

    private func bar(_ share: FuelShare) -> some View {
        let grams = Int((share.value ?? 0).rounded())
        let part: Double? = share.target == nil ? nil : FoodDayTotals.fraction(share.value, of: share.target)
        return VStack(alignment: .leading, spacing: 3) {
            // Without a target there is nothing to fill.
            if let part { FuelLine(fraction: part, tint: FuelTint(macroKey: share.kind.rawValue), height: 4).padding(.bottom, 4) }
            FuelNumber(value: "\(grams)", unit: "g", size: 21)
            Text(share.kind.name).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(share.kind.word(on: nil))
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(share, grams: grams, part: part))
    }

    private func spoken(_ share: FuelShare, grams: Int, part: Double?) -> String {
        let amount = "\(share.kind.name), \(grams) g"
        guard let part else { return amount }
        return amount + ", " + String(localized: "meal.share.day", defaultValue: "\(Int((part * 100).rounded()))% of your day")
    }
}
