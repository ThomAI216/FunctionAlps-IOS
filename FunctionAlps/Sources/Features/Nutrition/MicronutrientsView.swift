import SwiftUI

/// Today's coverage across the 21 tracked nutrients, the three groups, what is below target, then every nutrient.
struct MicronutrientsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = NutritionScreenModel()
    @State private var showAllGaps = false

    var body: some View {
        VStack(spacing: 0) {
            FuelHeader(title: String(localized: "micros.title", defaultValue: "Micronutrients"))
            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    content
                        .padding(.horizontal, 20)
                        .padding(.bottom, FASpacing.navBarClearance)
                }
                #if DEBUG
                .task { await Showcase.scroll(proxy, to: "showcase.microsBottom", on: .microsBottom, anchor: .bottom) }
                #endif
            }
        }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task { await model.load(dependencies) }
    }

    @ViewBuilder private var content: some View {
        if !model.loaded {
            FALoadingState().padding(.top, 60)
        } else if let message = model.errorMessage, model.meals.isEmpty {
            FAErrorState(title: String(localized: "food.error.title", defaultValue: "Couldn't load your meals"), message: message) {
                Task { await model.load(dependencies) }
            }
            .padding(.top, 40)
        } else {
            VStack(spacing: 14) {
                hero
                ForEach(NutrientCatalog.groups) { group in
                    groupPane(group)
                }
                gapsSection
                // Every nutrient of the food catalogue, not only the 21 above: amounts, "No data", "Traces".
                if let day = model.dayBreakdown {
                    NutrientBreakdownCard(title: String(localized: "micros.catalogue.title", defaultValue: "All nutrients today"), breakdown: day, collapsible: true)
                }
                Color.clear.frame(height: 1).id("showcase.microsBottom")
            }
        }
    }

    // MARK: Deep card

    private var hero: some View {
        let overall = MicroCoverage.overallDetail(meals: model.todayMeals, sex: model.sex)
        return VStack(spacing: 14) {
            ring(overall)
            VStack(spacing: 8) {
                Text(bandLabel(overall)).font(FATypography.sans(26, .semibold, relativeTo: .title2)).accessibilityAddTraits(.isHeader)
                Text(String(localized: "micros.hero.body", defaultValue: "Today's micronutrient coverage across the nutrients measured in your meals"))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.75))
                measuredLines(overall)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24)
        .padding(.vertical, 28)
        .background {
            MoleculeView(nutrientKey: "vitamin_b12")
                .frame(width: 420, height: 300)
                .rotationEffect(.degrees(-18))
                .opacity(0.1)
                .allowsHitTesting(false)
        }
        .fuelDeep(.micros)
    }

    private func ring(_ overall: MicroCoverage.Overall?) -> some View {
        let fraction: Double = Double(overall?.percent ?? 0) / 100
        return FuelRing(fraction: fraction, tint: .micros, size: 176) {
            if let overall {
                VStack(spacing: 0) {
                    Text("\(overall.percent)%").font(FATypography.sans(46, relativeTo: .largeTitle)).lineLimit(1).minimumScaleFactor(0.5)
                    Text(String(localized: "micros.coverage", defaultValue: "coverage")).font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.7))
                }
            } else {
                Text(String(localized: "micros.noData", defaultValue: "No data")).font(FATypography.sans(18, .medium, relativeTo: .body))
                    .multilineTextAlignment(.center).minimumScaleFactor(0.6)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func measuredLines(_ overall: MicroCoverage.Overall?) -> some View {
        if let overall {
            Text(String(localized: "micros.basedOn", defaultValue: "based on \(overall.included) of \(overall.total) nutrients"))
                .font(FATypography.sans(13, .semibold, relativeTo: .caption))
        }
        if let summary = model.microSummary {
            Text(String(localized: "micros.hero.measured", defaultValue: "\(summary.measured) of \(summary.tracked) nutrients measured in today's meals"))
                .font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.75))
        }
    }

    private func bandLabel(_ overall: MicroCoverage.Overall?) -> String {
        guard let score = overall?.percent else { return String(localized: "micros.noData", defaultValue: "No data") }
        if score >= 75 { return String(localized: "micros.band.onTrack", defaultValue: "On Track") }
        if score >= 50 { return String(localized: "micros.band.attention", defaultValue: "Needs Attention") }
        return String(localized: "micros.band.critical", defaultValue: "Critical Gaps")
    }

    // MARK: Groups

    private func groupPane(_ group: NutrientCatalog.Group) -> some View {
        let consumed = model.consumedToday
        let available = model.availableNutrientKeys
        let nutrients = NutrientCatalog.nutrients(in: group.key)
        let measured: Int = nutrients.filter { available.contains($0.key) }.count
        let coverage: Int? = NutritionMath.groupCoverage(group.key, sex: model.sex, consumed: consumed, available: available)
        let below = belowCount(nutrients, consumed: consumed, available: available)
        return MicroGroupPane(group: group, coverage: coverage, measured: measured, count: nutrients.count, below: below) {
            router.push(.microGroup(group.key.rawValue))
        }
    }

    private func belowCount(_ nutrients: [NutrientCatalog.Nutrient], consumed: [String: Double], available: Set<String>) -> Int {
        nutrients.filter { n in
            guard available.contains(n.key), let target = n.target(sex: model.sex) else { return false }
            return MicroTarget.isBelow(NutritionMath.coveragePercent(consumed: consumed[n.key] ?? 0, target: target))
        }.count
    }

    // MARK: Worth a look

    @ViewBuilder private var gapsSection: some View {
        let consumed = model.consumedToday
        let gaps = NutritionMath.gaps(threshold: 0.7, sex: model.sex, limit: 99, consumed: consumed, available: model.availableNutrientKeys).map(\.nutrient)
        if !gaps.isEmpty {
            let shown = showAllGaps ? gaps : Array(gaps.prefix(3))
            VStack(spacing: 12) {
                FuelSectionTitle(String(localized: "micros.gaps.title", defaultValue: "Worth a look today"))
                VStack(spacing: 0) {
                    ForEach(shown) { nutrient in
                        gapRow(nutrient, consumed: consumed[nutrient.key] ?? 0)
                    }
                    if gaps.count > 3 { moreButton(hidden: gaps.count - 3) }
                }
                .fuelPane(padding: 14)
                Text(String(localized: "micros.gaps.note", defaultValue: "◆ These gaps are summarized in your weekly report, so you and your practitioner can track them over time."))
                    .font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted).lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.top, 10)
        }
    }

    @ViewBuilder private func gapRow(_ nutrient: NutrientCatalog.Nutrient, consumed: Double) -> some View {
        if let target = nutrient.target(sex: model.sex) {
            let pct = NutritionMath.coveragePercent(consumed: consumed, target: target)
            let word = String(localized: "micros.target", defaultValue: "target")
            let amount = "\(NutrientFormat.amount(consumed))\(nutrient.unit) · \(word) \(NutrientFormat.amount(target))\(nutrient.unit)"
            Button { router.push(.microNutrient(nutrient.key)) } label: {
                HStack(spacing: 12) {
                    NutrientTile(nutrientKey: nutrient.key, tint: FuelTint(group: nutrient.groupKey), size: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(nutrient.name).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                        Text(amount).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                    }
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 6)
                    MicroBelowMark(text: "\(pct)%")
                }
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func moreButton(hidden: Int) -> some View {
        let label = showAllGaps
            ? String(localized: "micros.gaps.less", defaultValue: "Show less")
            : String(localized: "micros.more", defaultValue: "+\(hidden) more")
        return Button {
            withAnimation(.easeInOut(duration: 0.25)) { showAllGaps.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(label).font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                Image(systemName: showAllGaps ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(HomeTheme.day.green)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// One group: a representative drawing, the coverage line, how many are measured and below target.
private struct MicroGroupPane: View {
    let group: NutrientCatalog.Group
    /// Nil when nothing in the group has a value today.
    let coverage: Int?
    let measured: Int
    let count: Int
    let below: Int
    let onTap: () -> Void

    private var drawingKey: String {
        switch group.key {
        case .vitamins: "vitamin_c"
        case .minerals: "magnesium"
        case .fattyAcids: "dha"
        }
    }

    var body: some View {
        let tint = FuelTint(group: group.key)
        Button(action: onTap) {
            HStack(spacing: 14) {
                NutrientTile(nutrientKey: drawingKey, tint: tint, size: 64)
                VStack(alignment: .leading, spacing: 7) {
                    header
                    FuelLine(fraction: Double(coverage ?? 0) / 100, tint: tint, onDeep: false)
                    Text(String(localized: "micros.measuredOf", defaultValue: "\(measured) of \(count) measured"))
                        .font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                    if below > 0 {
                        MicroBelowMark(text: String(localized: "micros.belowTarget", defaultValue: "\(below) below target"))
                    }
                }
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
            .fuelPane(padding: 16)
        }
        .buttonStyle(.plain)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(group.name).font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            if let coverage {
                Text("\(coverage)%").font(FATypography.sans(17, .medium, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
            } else {
                Text(String(localized: "micros.noData", defaultValue: "No data")).font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
            }
        }
    }
}
