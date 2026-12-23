import SwiftUI

// The pieces of a read meal: its foods with their flags, the legend, and the three scores.

/// The read-mode ingredient list with its PROGRESSIVE REVEAL: rows unveil one after another
/// (60 ms apart) because a list that pops in all at once reads as a page load, while one that
/// resolves in sequence reads as work being finished. Numbers arrive separately from names.
struct MealItemRows: View {
    let items: [MealItem]
    let numbersReady: Bool
    /// The Protocol Lens (coached mode only): nil = the layer is invisible.
    var protocolFlags: [ProtocolLens.Flag]? = nil
    var onWhy: (ProtocolLens.Flag) -> Void = { _ in }
    var onEdit: (() -> Void)? = nil
    @State private var revealedItems = 0
    @State private var revealedNumbers = 0

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                if i >= revealedItems {
                    VStack(alignment: .leading, spacing: 7) {
                        ShimmerBar(height: 13, radius: 7).frame(maxWidth: 170)
                        ShimmerBar(height: 11, radius: 6).frame(maxWidth: 230)
                    }
                    .padding(.leading, 54)
                    .frame(minHeight: 68)
                } else {
                    MealItemRow(item: item, numbers: numbersReady && i < revealedNumbers, protocolFlag: protocolFlags?.first { $0.item == item.name }, onWhy: onWhy, onEdit: onEdit)
                }
            }
        }
        .task(id: items.count) {
            revealedItems = 0
            while revealedItems < items.count, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(.easeOut(duration: 0.25)) { revealedItems += 1 }
            }
        }
        .task(id: numbersReady) {
            revealedNumbers = 0
            guard numbersReady else { return }
            while revealedNumbers < items.count, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(60))
                withAnimation(.easeOut(duration: 0.25)) { revealedNumbers += 1 }
            }
        }
    }
}

/// One food of the meal: its pictogram, its name, protein, carbs and fats, then its energy and amount. The whole row opens the edit.
struct MealItemRow: View {
    let item: MealItem
    var numbers = true
    var protocolFlag: ProtocolLens.Flag? = nil
    var onWhy: (ProtocolLens.Flag) -> Void = { _ in }
    var onEdit: (() -> Void)? = nil

    private var priced: Bool { numbers && item.kcal != nil && !item.needsReview }
    /// The household amount the member picked says more than grams.
    private var amount: String? {
        item.portionLabel.map { String(localized: String.LocalizationValue($0)) } ?? item.estimatedGrams.map { "\(Int($0.rounded())) g" }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            MealFoodMark(item: item)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.name.prefix(1).uppercased() + String(item.name.dropFirst())).font(FATypography.sans(16.5, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if priced, let kcal = item.kcal { energy(kcal) }
                }
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    detail
                    Spacer(minLength: 4)
                    if let amount { Text(amount).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted).lineLimit(2).multilineTextAlignment(.trailing) }
                }
                if item.fromHabit == true { habit }
                if let protocolFlag { ProtocolMarker(flag: protocolFlag, onWhy: onWhy) }
            }
        }
        .padding(.vertical, 10)
        .frame(minHeight: 68)
        .contentShape(Rectangle())
        .onTapGesture { onEdit?() }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(onEdit == nil ? [] : .isButton)
        .accessibilityAction { onEdit?() }
    }

    private func energy(_ kcal: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(verbatim: "\(Int(kcal.rounded()))").font(FATypography.sans(16.5, relativeTo: .body)).monospacedDigit()
            Text(String(localized: "recipe.kcal", defaultValue: "kcal")).font(FATypography.sans(13, relativeTo: .footnote))
        }
        .foregroundStyle(HomeTheme.day.ink)
        .lineLimit(1).fixedSize()
    }

    @ViewBuilder private var detail: some View {
        if item.needsReview {
            // The resolver could not identify this food and answered with zeros — said out loud, never counted silently.
            Text(String(localized: "meal.item.notCounted", defaultValue: "Not in our food database · not counted"))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(FuelTint.fat.deep)
        } else if priced {
            FlowLayout(spacing: 9) {
                macro(String(localized: "macros.protein", defaultValue: "Protein"), item.proteinG, .protein)
                macro(String(localized: "macros.carbs", defaultValue: "Carbs"), item.carbsG, .carbs)
                macro(String(localized: "macros.fats", defaultValue: "Fats"), item.fatG, .fat)
            }
        } else {
            // A zero here would read as a FACT, so the space where the numbers go shimmers instead.
            ShimmerBar(height: 10, radius: 5).frame(maxWidth: 170).padding(.vertical, 4)
        }
    }

    @ViewBuilder private func macro(_ name: String, _ grams: Double?, _ tint: FuelTint) -> some View {
        if let grams {
            HStack(spacing: 5) {
                Circle().fill(tint.main).frame(width: 7, height: 7).accessibilityHidden(true)
                Text("\(name) \(Int(grams.rounded()))").font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted).monospacedDigit()
            }
        }
    }

    /// The server filled or adjusted this item from the member's own habits — said out loud; removing it works as for any item.
    private var habit: some View {
        let label = String(localized: "meal.item.fromHabit", defaultValue: "From your habits")
        return HStack(spacing: 4) {
            Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
            Text(label)
        }
        .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

/// Only the flags present in this meal.
struct FlagLegend: View {
    let flags: [FoodFlag]

    var body: some View {
        if !flags.isEmpty {
            FlowLayout(spacing: 10) {
                ForEach(flags) { f in
                    HStack(spacing: 4) {
                        FoodFlagIcon(flag: f, size: 12)
                        Text(f.label).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                    }
                }
            }
            .padding(.top, 10)
        }
    }
}

/// The three food scores — Plants & Fibre leads, because it is the one members can act on most directly.
enum MealScoreKind: CaseIterable, Identifiable, Sendable {
    case digestion, inflammation, glycemic
    var id: Self { self }

    var title: String {
        switch self {
        case .digestion: String(localized: "score.digestion.title", defaultValue: "Plants & Fibre")
        case .inflammation: String(localized: "score.inflammation.title", defaultValue: "Fat Quality")
        case .glycemic: String(localized: "score.glycemic.title", defaultValue: "Carb Quality")
        }
    }
    var short: String {
        switch self {
        case .digestion: String(localized: "score.digestion.short", defaultValue: "Plants")
        case .inflammation: String(localized: "score.inflammation.short", defaultValue: "Fat")
        case .glycemic: String(localized: "score.glycemic.short", defaultValue: "Carbs")
        }
    }
    var color: Color {
        switch self {
        case .digestion: FAColor.scoreDigestion
        case .inflammation: FAColor.scoreInflammation
        case .glycemic: FAColor.scoreGlycemic
        }
    }
    func value(in scores: MealScores) -> Int {
        switch self {
        case .digestion: scores.digestion
        case .inflammation: scores.inflammation
        case .glycemic: scores.glycemic
        }
    }
    /// Every line describes the FOOD, never the person (the Expo `legacyVerdict`, 72 / 55).
    func verdict(_ v: Int) -> String {
        switch self {
        case .digestion: MealVerdict.digestion(v)
        case .inflammation: MealVerdict.inflammation(v)
        case .glycemic: MealVerdict.glycemic(v)
        }
    }
}
