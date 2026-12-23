import SwiftUI

/// The meal's energy, then what it brought of the day in the five small instruments of the Home food card. Before the numbers are known
/// the card says what is happening: a zero would read as a fact.
struct MealNumbersCard: View {
    let meal: MealLog?
    let ready: Bool
    @Environment(AppDependencies.self) private var dependencies
    @State private var profile: MemberProfile?

    private var energyShare: String? {
        MealShare.share(meal?.totalCalories, profile?.targetCalories).map {
            String(localized: "meal.share.day", defaultValue: "\(Int(($0 * 100).rounded()))% of your day")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            if ready, let meal {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    FuelNumber(value: "\(Int((meal.totalCalories ?? 0).rounded()))", unit: String(localized: "recipe.kcal", defaultValue: "kcal"), size: 58)
                    Spacer(minLength: 8)
                    if let energyShare { Text(energyShare).font(FATypography.sans(15, relativeTo: .callout)).multilineTextAlignment(.trailing) }
                }
                MealShareRow(shares: MealShare.of(meal, profile: profile))
            } else {
                HStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text(meal?.items.isEmpty == false
                        ? String(localized: "meal.working.pricing", defaultValue: "Looking up the nutrition…")
                        : String(localized: "meal.working.reading", defaultValue: "Reading your plate…"))
                        .font(FATypography.sans(17, relativeTo: .body))
                }
                .frame(minHeight: 60)
            }
        }
        .fuelGroundCard(.foodDay, padding: 20, radius: 36)
        .animation(.easeInOut(duration: 0.5), value: ready)
        // Without the targets the amounts stand alone.
        .task { profile = (try? await dependencies.members.currentMember())?.profile }
    }
}

/// The slot for the five small instruments: it only takes the values and their shares. They are the kit's own (`FuelInstrument`) in their
/// colours; the Home food card's row takes this place when the two branches meet.
struct MealShareRow: View {
    let shares: [MealShare]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 18)) : AnyLayout(HStackLayout(alignment: .top, spacing: 11))
        layout { ForEach(shares) { MealShareColumn(share: $0) } }.fuelClock()
    }
}

private struct MealShareColumn: View {
    let share: MealShare
    @State private var shown: Double = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var name: String {
        switch share.part {
        case .protein: String(localized: "macros.protein", defaultValue: "Protein")
        case .carbs: String(localized: "macros.carbs", defaultValue: "Carbs")
        case .fats: String(localized: "macros.fats", defaultValue: "Fats")
        case .fibre: String(localized: "ob.nutrition.i2", defaultValue: "Fibre")
        case .micros: String(localized: "meal.share.micros", defaultValue: "Micros")
        }
    }

    private var look: (kind: FuelInstrument.Kind, tint: FuelTint) {
        switch share.part {
        case .protein: (.beads, .protein)
        case .carbs: (.grain, .carbs)
        case .fats: (.oil, .fat)
        case .fibre: (.strands, .fibre)
        case .micros: (.dots, .micros)
        }
    }

    /// "28%", "of 100", or nothing without a target.
    private var measure: String? {
        guard share.value != nil else { return nil }
        if share.part == .micros { return String(localized: "meal.share.of100", defaultValue: "of 100") }
        return share.share.map { "\(Int(($0 * 100).rounded()))%" }
    }

    private var spoken: String {
        guard let value = share.value else { return "\(name): \(MicroWords.noData)" }
        if share.part == .micros { return "\(name): \(value) \(measure ?? "")" }
        guard let part = share.share else { return "\(name): \(value) g" }
        return "\(name): \(value) g, " + String(localized: "meal.share.day", defaultValue: "\(Int((part * 100).rounded()))% of your day")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Without a target it stands lit and whole: a picture, not a measure.
            MealShareInstrument(kind: look.kind, tint: look.tint, value: (share.share ?? 1), shown: shown)
                .frame(height: 44)
                .opacity(share.value == nil ? 0.35 : 1)
                .padding(.bottom, 6)
            if let value = share.value {
                FuelNumber(value: "\(value)", unit: share.part == .micros ? nil : "g", size: 25)
            } else {
                Text(MicroWords.noData).font(FATypography.sans(13, relativeTo: .footnote)).lineLimit(2).minimumScaleFactor(0.7)
            }
            Text(name).font(FATypography.sans(13, relativeTo: .footnote)).lineLimit(1).minimumScaleFactor(0.6)
            if let measure { Text(measure).font(FATypography.sans(12, relativeTo: .caption)).lineLimit(1).minimumScaleFactor(0.7).opacity(0.86) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task {
            guard shown == 0 else { return }
            if reduceMotion { shown = 1; return }
            try? await Task.sleep(for: .milliseconds(250))
            withAnimation(.easeOut(duration: 1.5)) { shown = 1 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }
}

/// A canvas cannot be animated from outside: this carries the filling from frame to frame.
private struct MealShareInstrument: View, Animatable {
    let kind: FuelInstrument.Kind
    let tint: FuelTint
    let value: Double
    var shown: Double

    nonisolated var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    var body: some View { FuelInstrument(kind: kind, value: value * shown).colorMultiply(tint.onColour) }
}
