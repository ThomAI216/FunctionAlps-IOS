import SwiftUI

/// How much of one thing there is, against the member's own target when they have one.
struct FuelShare: Equatable, Sendable, Identifiable {
    enum Kind: String, Sendable, CaseIterable { case protein, carbs, fat, fibre, micros }
    let kind: Kind
    /// Grams, or 0 to 100 for the micronutrients; nil = nothing to read it from yet.
    let value: Double?
    var target: Int? = nil

    var id: String { kind.rawValue }

    var fraction: Double { min(1, max(0, FoodDayTotals.fraction(value, of: target))) }

    /// The five of these meals: a whole day, or one meal alone.
    static func all(meals: [MealLog], profile: MemberProfile?) -> [FuelShare] {
        let totals = FoodDayTotals(meals: meals)
        let micros: Int? = MicroCoverage.overall(meals: meals, sex: profile?.sex)
        return [
            FuelShare(kind: .protein, value: totals.protein, target: profile?.targetProteinG),
            FuelShare(kind: .carbs, value: totals.carbs, target: profile?.targetCarbsG),
            FuelShare(kind: .fat, value: totals.fat, target: profile?.targetFatG),
            FuelShare(kind: .fibre, value: totals.fibre, target: NutritionMath.fiberTarget(for: profile)),
            FuelShare(kind: .micros, value: micros.map { Double($0) }, target: 100),
        ]
    }
}

extension FuelShare.Kind {
    var name: String { self == .micros ? String(localized: "food.micros.title", defaultValue: "Micros") : MacroPageStyle.name(rawValue) }
    var route: Route { self == .micros ? .micronutrients : .macro(rawValue) }
    var instrument: FuelInstrument.Kind { self == .micros ? .dots : MacroPageStyle.instrument(rawValue) }

    var ink: FoodDayInk.RGB {
        switch self {
        case .protein: FoodDayInk.protein
        case .carbs: FoodDayInk.carbs
        case .fat: FoodDayInk.fat
        case .fibre: FoodDayInk.fibre
        case .micros: FoodDayInk.micros
        }
    }

    /// Its ink on the ground it stands on: on a meal card it turns white where it would not stand out (`MealInk`).
    func line(on ground: MealGround?) -> SignalRGB {
        let own = SignalRGB(r: ink.r, g: ink.g, b: ink.b)
        return ground.map { MealInk.on(own, $0) } ?? own
    }

    /// The same for small words on a deep ground: a little lighter than the line, so it stays readable.
    func word(on ground: MealGround?) -> Color { Color(line(on: ground).lightened(0.35)) }
}

extension FuelShare {
    /// "Protein, 24 of 95 g".
    var spoken: String {
        guard let value else { return kind.name + ", " + String(localized: "data.none.title", defaultValue: "No data yet") }
        let number = Int(value.rounded())
        if kind == .micros { return "\(kind.name), \(number) " + String(localized: "macros.of100", defaultValue: "of 100") }
        guard let target else { return kind.name + ", " + Format.grams(value) }
        return "\(kind.name), \(number) " + String(localized: "macros.of", defaultValue: "of \(target) \("g")")
    }
}

/// The five small instruments side by side on a deep ground, each in its colour, filling to its share, with its amount under it. The same
/// on Home and under a scanned meal. With `onOpen` each one opens its page.
struct FuelInstrumentRow: View {
    let shares: [FuelShare]
    /// Larger, with the share of the target in a last line: for a card of its own.
    var large = false
    /// The names in the colours of the day's lines, where the row is the drawing's legend too.
    var namesInColour = false
    /// The meal card it stands on, whose colour decides which inks turn white.
    var ground: MealGround? = nil
    var onOpen: ((FuelShare.Kind) -> Void)? = nil

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(shares) { share in
                if let onOpen {
                    Button { onOpen(share.kind) } label: { cell(share) }
                        .buttonStyle(.plain)
                        .accessibilityHint(share.kind == .micros ? "" : String(localized: "food.macros.openHint", defaultValue: "Opens the explanation and your 7-day trend"))
                } else {
                    cell(share)
                }
            }
        }
        .foregroundStyle(Color.white)
        .fuelClock()
    }

    private func cell(_ share: FuelShare) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            FuelInstrument(kind: share.kind.instrument, value: share.fraction, tint: Color(share.kind.line(on: ground)), small: !large, fills: true)
                .frame(height: large ? 44 : 34)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(amount(share)).font(.system(size: large ? 25 : 20, weight: .light)).tracking(-0.5).monospacedDigit()
                    .contentTransition(.numericText())
                if let unit = unit(share) { Text(unit).font(FATypography.sans(large ? 13 : 12, relativeTo: .caption)) }
            }
            .padding(.top, large ? 5 : 0)
            Text(share.kind.name).font(FATypography.sans(large ? 13 : 12.5, relativeTo: .caption))
                .foregroundStyle(namesInColour ? share.kind.word(on: ground) : Color.white)
            if large, let part = part(share) { Text(part).font(FATypography.sans(12, relativeTo: .caption)).monospacedDigit().opacity(0.88) }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(share.spoken)
    }

    private func amount(_ share: FuelShare) -> String { share.value.map { String(Int($0.rounded())) } ?? "–" }

    private func unit(_ share: FuelShare) -> String? {
        guard share.value != nil else { return nil }
        if share.kind == .micros { return large ? nil : "/100" }
        return "g"
    }

    private func part(_ share: FuelShare) -> String? {
        if share.kind == .micros { return String(localized: "macros.of100", defaultValue: "of 100") }
        guard let value = share.value, share.target != nil else { return nil }
        // Past the target it says so: only the drawing stops at full.
        return FoodDayTotals.fraction(value, of: share.target).formatted(.percent.precision(.fractionLength(0)))
    }
}
