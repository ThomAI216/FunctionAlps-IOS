import SwiftUI

/// Today's sums. Nil where no meal today carries the value, so "no data" is never drawn as zero.
struct FoodDayTotals: Equatable, Sendable {
    let kcal: Double?
    let protein: Double?
    let carbs: Double?
    let fat: Double?
    let fibre: Double?

    init(meals: [MealLog]) {
        func sum(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.reduce(0, +) }
        kcal = sum(meals.compactMap(\.totalCalories))
        protein = sum(meals.compactMap(\.totalProteinG))
        carbs = sum(meals.compactMap(\.totalCarbsG))
        fat = sum(meals.compactMap(\.totalFatG))
        fibre = sum(meals.compactMap { $0.totalFiberG ?? $0.micros["fiber_g"] })
    }

    /// How full a line or ring is; empty without a value or a target.
    static func fraction(_ value: Double?, of target: Int?) -> Double {
        guard let value, let target, target > 0 else { return 0 }
        return value / Double(target)
    }
}

/// Today's energy in words, over the day drawn in lines: what was eaten at its hour and what is still to come. The whole card opens the
/// macros, or the targets set-up while body data is missing.
struct FoodTodayCard: View {
    let meals: [MealLog]
    let profile: MemberProfile?
    var extras = FoodDayPicture.Extras()
    let onOpen: () -> Void

    private static let drawing: CGFloat = 200

    private var kcal: Double? { FoodDayTotals(meals: meals).kcal }
    private var target: Int? { profile?.targetCalories }

    var body: some View {
        FoodDayReader(meals: meals, extras: extras) { picture in
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 0) {
                    energy.padding(.horizontal, 20)
                    FoodDayDrawing(picture: picture)
                        .frame(height: Self.drawing)
                        .overlay { FoodDayHours(picture: picture, height: Self.drawing) }
                    FoodDayLegend(picture).padding(.leading, 20).padding(.trailing, 12).padding(.top, 26)
                }
                .padding(.top, 18).padding(.bottom, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .foregroundStyle(Color.white)
                .background { FuelGround(.foodDay) }
                .modifier(DeepCardRim())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenEnergy)
            .accessibilityValue(FoodDayWords.spoken(picture))
            .accessibilityAddTraits(.isButton)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var energy: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                number
                Spacer(minLength: 6)
                rest.fixedSize()
            }
            VStack(alignment: .leading, spacing: 2) {
                number
                rest
            }
        }
    }

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(kcal.map { Int($0.rounded()).formatted() } ?? "–").font(.system(size: 52, weight: .light)).tracking(-2).monospacedDigit()
                .contentTransition(.numericText())
            Text(goal).font(FATypography.sans(16, relativeTo: .body))
        }
        .lineLimit(1)
        .fixedSize()
    }

    private var goal: String {
        guard let target else { return String(localized: "recipe.kcal", defaultValue: "kcal") }
        return String(localized: "food.today.ofKcal", defaultValue: "of \(target.formatted()) kcal")
    }

    /// What is left of the day's energy; without body data, where to give it.
    private var rest: some View {
        Text(restText).font(FATypography.sans(15, relativeTo: .subheadline)).multilineTextAlignment(.leading)
    }

    private var restText: String {
        guard profile?.hasBodyData == true else { return String(localized: "rhythm.setTargets", defaultValue: "Set my targets") }
        guard let target, let kcal else { return "" }
        let left: Int = target - Int(kcal.rounded())
        if left >= 0 { return String(localized: "food.today.left", defaultValue: "\(left.formatted()) left") }
        return String(localized: "food.today.over", defaultValue: "\((-left).formatted()) above target")
    }

    private var spokenEnergy: String {
        let eaten: String = kcal.map { Int($0.rounded()).formatted() + " " } ?? ""
        let calories = MacroPageStyle.name("kcal")
        guard kcal != nil else { return calories + ", " + String(localized: "data.none.title", defaultValue: "No data yet") }
        return [calories, eaten + goal, restText].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// Protein, carbs, fats and fibre, each on its own moving colour with its drawing filled to today's share. A tap opens its page.
struct FoodMacroTiles: View {
    let meals: [MealLog]
    let profile: MemberProfile?
    let onOpen: (String) -> Void

    private var shares: [FuelShare] { FuelShare.all(meals: meals, profile: profile).filter { $0.kind != .micros } }

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
            ForEach(shares) { share in
                Button { onOpen(share.kind.rawValue) } label: { tile(share) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(share.spoken)
                    .accessibilityHint(String(localized: "food.macros.openHint", defaultValue: "Opens the explanation and your 7-day trend"))
                    .accessibilityAddTraits(.isButton)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func tile(_ share: FuelShare) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(share.kind.name).font(FATypography.sans(16, relativeTo: .body))
            FuelInstrument(kind: share.kind.instrument, value: share.fraction, fills: true).frame(height: 62).padding(.horizontal, -4).padding(.top, 12)
            Spacer(minLength: 14)
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(share.value.map { String(Int($0.rounded())) } ?? "–").font(.system(size: 40, weight: .light)).tracking(-1.2).monospacedDigit()
                    .contentTransition(.numericText())
                Text(share.target.map { String(localized: "macros.of", defaultValue: "of \($0) \("g")") } ?? "g").font(FATypography.sans(15, relativeTo: .subheadline))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 14)
        .frame(maxWidth: .infinity, minHeight: 184, alignment: .topLeading)
        .foregroundStyle(Color.white)
        .background { FuelGround(MacroPageStyle.look(share.kind.rawValue)) }
        .modifier(DeepCardRim(radius: 32))
    }
}

/// Vegetables, fat quality and carb quality of today's scored meals.
struct FoodQualityPane: View {
    let scores: MealScores?
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(spacing: 16) {
                ForEach(MealScoreKind.allCases) { row($0) }
            }
            .fuelPane()
        }
        .buttonStyle(.plain)
    }

    private func tint(_ kind: MealScoreKind) -> FuelTint {
        switch kind {
        case .digestion: .fibre
        case .inflammation: .fat
        case .glycemic: .carbs
        }
    }

    private func row(_ kind: MealScoreKind) -> some View {
        let value: Int? = scores.map { kind.value(in: $0) }
        let fraction: Double = Double(value ?? 0) / 100
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Circle().fill(tint(kind).main).frame(width: 8, height: 8).accessibilityHidden(true)
                Text(kind.title).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                Spacer(minLength: 4)
                if let value {
                    Text("\(value)").font(FATypography.sans(17, .semibold, relativeTo: .body)).monospacedDigit().foregroundStyle(HomeTheme.day.ink)
                } else {
                    Text(String(localized: "data.none.title", defaultValue: "No data yet"))
                        .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            FuelLine(fraction: fraction, tint: tint(kind), height: 4, onDeep: false)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Micronutrient coverage over 14 days, with today's figure and what it rests on.
struct FoodMicrosPane: View {
    /// 14 days oldest first, nil where no meal carries micros.
    let trend: [Int?]
    let today: MicroCoverage.Overall?
    @State private var fill: Double = 0

    private var spoken: String {
        if let percent = today?.percent {
            return String(localized: "food.micros.a11y", defaultValue: "Micronutrient coverage over 14 days, today \(percent) percent")
        }
        return String(localized: "food.micros.a11y.none", defaultValue: "Micronutrient coverage over 14 days, no data today")
    }

    var body: some View {
        NavigationLink(value: Route.micronutrients) {
            VStack(alignment: .leading, spacing: 0) {
                Text(MicroWords.hubTitle).font(FATypography.sans(16, .medium, relativeTo: .headline))
                Spacer(minLength: 14)
                figures
                Text(MicroWords.pageTitle).font(FATypography.sans(15, relativeTo: .subheadline)).multilineTextAlignment(.leading).padding(.top, 6)
            }
            .padding(20)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, minHeight: 166, alignment: .topLeading)
            .background {
                FuelGround(.micros).overlay(alignment: .topTrailing) {
                    MicroMolecule(nutrientKey: "vitamin_c").frame(width: 230, height: 170).opacity(0.5).offset(x: 34, y: -14)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityValue(basedOn ?? "")
        .accessibilityAddTraits(.isButton)
    }

    private var basedOn: String? {
        guard let today else { return nil }
        return String(localized: "micros.basedOn", defaultValue: "based on \(today.included) of \(today.total) nutrients")
    }

    private var figures: some View {
        HStack(alignment: .bottom, spacing: 12) {
            if let percent = today?.percent {
                MicroNumber(value: "\(percent)", unit: MicroWords.of100, size: 46, unitSize: 15)
            } else {
                Text(MicroWords.noData).font(.system(size: 30, weight: .light))
            }
            Spacer(minLength: 4)
            // Fourteen days of nothing are not worth fourteen marks.
            if trend.contains(where: { $0 != nil }) { bars }
        }
    }

    private var bars: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(Array(trend.enumerated()), id: \.offset) { _, value in bar(value) }
        }
        .frame(height: 40, alignment: .bottom)
        .mountFill($fill)
    }

    @ViewBuilder
    private func bar(_ value: Int?) -> some View {
        if let value {
            let share: CGFloat = CGFloat(min(100, max(0, value))) / 100
            Capsule().fill(Color.white).frame(width: 4, height: max(4, share * 40 * CGFloat(fill)))
        } else {
            Circle().fill(Color.white.opacity(0.4)).frame(width: 4, height: 4)
        }
    }
}
