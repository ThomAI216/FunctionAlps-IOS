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
    @State private var revealedItems = 0
    @State private var revealedNumbers = 0

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, item in
                if i >= revealedItems {
                    VStack(alignment: .leading, spacing: 7) {
                        ShimmerBar(height: 13, radius: 7).frame(maxWidth: 200)
                        ShimmerBar(height: 11, radius: 6).frame(maxWidth: 280)
                    }
                    .padding(.vertical, 12)
                } else {
                    MealItemRow(item: item, numbers: numbersReady && i < revealedNumbers, protocolFlag: protocolFlags?.first { $0.item == item.name }, onWhy: onWhy)
                }
                Divider().overlay(FAColor.separator)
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

/// One ingredient: name · grams, its flags, then the per-item macro line (or a shimmer).
struct MealItemRow: View {
    let item: MealItem
    var numbers = true
    var protocolFlag: ProtocolLens.Flag? = nil
    var onWhy: (ProtocolLens.Flag) -> Void = { _ in }

    var body: some View {
        let flags = FoodFlag.flags(of: item)
        let shown = flags.prefix(4)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(item.name.prefix(1).uppercased() + String(item.name.dropFirst()) + (item.estimatedGrams.map { " · \(Int($0.rounded()))g" } ?? ""))
                    .font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                Spacer(minLength: 6)
                HStack(spacing: 6) {
                    ForEach(Array(shown)) { FoodFlagIcon(flag: $0) }
                    if flags.count > shown.count {
                        Text("+\(flags.count - shown.count)").font(FATypography.sans(9.5, .bold, relativeTo: .caption2)).foregroundStyle(FAColor.inkSecondary)
                    }
                }
            }
            if item.fromHabit == true {
                // The server filled or adjusted this item from the member's own habits — said out loud; removing it works as for any item.
                let label = String(localized: "meal.item.fromHabit", defaultValue: "From your habits")
                HStack(spacing: 4) {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
                    Text(label)
                }
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(label)
            }
            if let protocolFlag { ProtocolMarker(flag: protocolFlag, onWhy: onWhy) }
            if item.needsReview {
                // The resolver could not identify this food and answered with zeros — said out loud, never counted silently.
                Text(String(localized: "meal.item.notCounted", defaultValue: "Not in our food database · not counted"))
                    .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(FuelTint.fat.deep)
            } else if numbers, let kcal = item.kcal {
                Self.numbersLine(item, kcal: kcal)
                    .font(FATypography.sans(14, relativeTo: .footnote))
            } else {
                // A zero here would read as a FACT, so the space where the numbers go shimmers instead.
                ShimmerBar(height: 10, radius: 5).frame(maxWidth: 210).padding(.top, 2)
            }
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    /// One step at a time: as a single sum, newer compilers give up on it.
    private static func numbersLine(_ item: MealItem, kcal: Double) -> Text {
        let energy: Text = Text("\(Int(kcal.rounded())) kcal").foregroundColor(FAColor.forestSoft).bold()
        let dot: Text = Text("  ·  ").foregroundColor(FAColor.inkSecondary)
        let gap: Text = Text("  ").foregroundColor(FAColor.inkSecondary)
        let protein: Text = Text("P \(Int((item.proteinG ?? 0).rounded()))").foregroundColor(FAColor.protein).bold()
        let carbs: Text = Text("C \(Int((item.carbsG ?? 0).rounded()))").foregroundColor(FAColor.carbs).bold()
        let fat: Text = Text("F \(Int((item.fatG ?? 0).rounded()))").foregroundColor(FuelTint.fat.deep).bold()
        let start: Text = energy + dot + protein
        let line: Text = start + gap + carbs
        return line + gap + fat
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
