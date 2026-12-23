import SwiftUI

/// "Every micronutrient in it" (owner, 2026-12-23): the minerals as the tiles that fill, the vitamins with their molecule, the fatty acids,
/// each with its share of the day and the food it mostly comes from. A tap opens the nutrient's page, "All" its group.
struct MealNutrientsSection: View {
    let meal: MealLog
    let open: (Route) -> Void
    @Environment(AppDependencies.self) private var dependencies
    @State private var catalogue: NutrientCatalogue?
    @State private var sex: MemberProfile.Sex?

    static let anchor = "meal.nutrients"

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                FuelHeading(String(localized: "meal.nutrients.every", defaultValue: "Every micronutrient in it"))
                Text(String(localized: "meal.nutrients.sub", defaultValue: "What this meal brings of your day, and the food it mostly comes from"))
                    .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let catalogue {
                content(NutrientBreakdown.meal(meal, catalogue: catalogue, sex: sex))
            } else {
                ProgressView().tint(HomeTheme.day.green).frame(maxWidth: .infinity, minHeight: 80)
            }
        }
        .id(Self.anchor)
        // The dictionary and the references never fail the page: unreadable, the amounts stand alone.
        .task {
            guard catalogue == nil else { return }
            sex = (try? await dependencies.members.currentMember())?.profile?.sex
            catalogue = await dependencies.meals.nutrientCatalogue()
        }
    }

    @ViewBuilder private func content(_ breakdown: NutrientBreakdown) -> some View {
        if breakdown.hasData {
            let split = MealNutrientCard.cards(breakdown.sections, page: MealNutrientKeys.page)
            let order: [MealNutrients.Group] = [.minerals, .vitamins, .fattyAcids]
            ForEach(order.compactMap { group in split.cards.first { $0.group == group } }) { card in
                MealNutrientFamily(card: card, metrics: card.group == .fattyAcids ? breakdown.metrics : [], items: meal.items, open: open)
            }
            if !split.others.isEmpty { MealNutrientOthers(sections: split.others) { open(.microNutrient($0)) }.padding(.top, 6) }
        } else {
            Text(MicroWords.noData).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
        }
    }
}

/// The page behind a nutrient, over a page that covers the tabs.
struct MealNutrientLink: Identifiable {
    let route: Route
    var id: Route { route }
}

struct MealNutrientPage: View {
    let link: MealNutrientLink

    var body: some View {
        NavigationStack {
            page(link.route).navigationDestination(for: Route.self) { page($0) }
        }
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func page(_ route: Route) -> some View {
        switch route {
        case .microNutrient(let key): MicroNutrientView(nutrientKey: key)
        case .microGroup(let key): MicroGroupView(groupKey: key)
        case .meal(let id): MealDetailView(mealId: id)
        case .recipe(let id): RecipePageView(recipeId: id)
        default: EmptyView()
        }
    }
}

enum MealNutrientKeys {
    /// The same nutrient under the dictionary's finer keys.
    private static let finer: [String: String] = ["folate_dfe_mcg": "folate", "vitamin_a_re_mcg": "vitamin_a", "vitamin_d3_mcg": "vitamin_d3"]

    static func page(_ field: String) -> String? { MicroKeys.nutrientKey(field: field) ?? finer[field] }

    /// What a chemist writes for those without a drawing.
    static let letters: [String: String] = [
        "copper_mg": "Cu", "manganese_mg": "Mn", "sodium_mg": "Na", "chloride_mg": "Cl", "molybdenum_mcg": "Mo", "fluoride_mcg": "F",
        "chromium_mcg": "Cr", "sulfur_mg": "S", "boron_mcg": "B", "nickel_mcg": "Ni", "cobalt_mcg": "Co",
        "thiamin_mg": "B1", "riboflavin_mg": "B2", "niacin_mg": "B3", "pantothenic_mg": "B5", "b6_mg": "B6", "vitamin_k_mcg": "K1",
        "omega6_g": "ω6", "omega6_total_g": "ω6", "la_g": "ω6",
    ]
}

// MARK: - One family

private struct MealNutrientFamily: View {
    let card: MealNutrientCard
    let metrics: [MealNutrients.Metric]
    let items: [MealItem]
    let open: (Route) -> Void
    @State private var all = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    private var page: NutrientCatalog.GroupKey {
        switch card.group {
        case .minerals: .minerals
        case .fattyAcids: .fattyAcids
        default: .vitamins
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            if !card.lead.isEmpty || !metrics.isEmpty { lead }
            if all { rest }
            if !card.more.isEmpty || !card.missing.isEmpty { toggle }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(card.group.title).font(FATypography.display(21, relativeTo: .title3)).foregroundStyle(HomeTheme.day.ink).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            Button { open(.microGroup(page.rawValue)) } label: {
                HStack(spacing: 4) {
                    Text(String(localized: "meal.nutrients.all", defaultValue: "All \(NutrientCatalog.nutrients(in: page).count)"))
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                }
                .font(FATypography.sans(15, .semibold, relativeTo: .callout)).foregroundStyle(HomeTheme.day.green)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "meal.nutrients.all.a11y", defaultValue: "All of \(card.group.title)"))
        }
    }

    @ViewBuilder private var lead: some View {
        let large = typeSize.isAccessibilitySize
        switch card.group {
        case .minerals:
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 13, alignment: .top), count: large ? 2 : 3), spacing: 18) {
                ForEach(Array(card.lead.enumerated()), id: \.element.id) { index, row in link(row) { MealMineralTile(row: row, source: source(row), index: index) } }
            }
        case .fattyAcids:
            VStack(alignment: .leading, spacing: 16) {
                ForEach(card.lead) { row in link(row) { MealFatLine(row: row, source: source(row)) } }
                ForEach(metrics) { MealMetricLine(metric: $0) }
            }
            .fuelGroundCard(.fattyAcids, padding: 20, radius: 32)
        default:
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: large ? 1 : 2), spacing: 12) {
                ForEach(Array(card.lead.enumerated()), id: \.element.id) { index, row in link(row) { MealVitaminCard(row: row, source: source(row), index: index) } }
            }
        }
    }

    @ViewBuilder private var rest: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(card.more) { row in link(row) { MealNutrientWords(row: row, source: source(row)) } }
            if !card.missing.isEmpty {
                Text(String(localized: "meal.nutrients.missing", defaultValue: "No data for \(card.missing.joined(separator: ", "))"))
                    .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 10)
            }
        }
        .fuelPane(radius: 28, padding: 18)
        .transition(.opacity)
    }

    private var toggle: some View {
        Button { withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { all.toggle() } } label: {
            HStack(spacing: 8) {
                Text(all ? String(localized: "micros.gaps.less", defaultValue: "Show less") : String(localized: "recipes.more", defaultValue: "Show more"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .callout))
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).rotationEffect(.degrees(all ? 180 : 0)).accessibilityHidden(true)
            }
            .foregroundStyle(HomeTheme.day.green)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func source(_ row: MealNutrients.Row) -> String? {
        guard case .value(let amount) = row.state else { return nil }
        return MealNutrientSource.food(row.key, total: amount, items: items)
    }

    @ViewBuilder private func link(_ row: MealNutrients.Row, @ViewBuilder _ label: () -> some View) -> some View {
        if let key = MealNutrientKeys.page(row.key) {
            Button { open(.microNutrient(key)) } label: { label().contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
        } else {
            label().accessibilityElement(children: .combine)
        }
    }
}

/// A mineral as the periodic table draws it, filled to its share of the day; without a reference, its amount in words.
private struct MealMineralTile: View {
    let row: MealNutrients.Row
    let source: String?
    let index: Int

    var body: some View {
        VStack(spacing: 2) {
            MicroElementTile(nutrientKey: MealNutrientKeys.page(row.key) ?? row.key, percent: row.percentOfReference, showsPercent: row.percentOfReference != nil, delay: 0.15 + Double(index) * 0.1)
                .padding(.bottom, 6)
            Text(row.name).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink).lineLimit(1).minimumScaleFactor(0.7)
            // The share is on the tile: under it, the food; without a share, the amount.
            Text(row.percentOfReference == nil ? MealNutrientText.amount(row) : source ?? MealNutrientText.amount(row))
                .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        // The tile's own percent is part of the drawing.
        .accessibilityValue(row.percentOfReference.map { String(localized: "meal.nutrients.ofReference", defaultValue: "\($0)% of daily reference") } ?? "")
    }
}

/// A vitamin: its real structure, floating, its share and the white line.
private struct MealVitaminCard: View {
    let row: MealNutrients.Row
    let source: String?
    let index: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            MealNutrientMark(field: row.key, lineScale: MealNutrientKeys.page(row.key) == "vitamin_b12" ? 0.9 : 1.25)
                .frame(maxWidth: .infinity).frame(height: 90)
                .modifier(MealFloat(seed: Double(index)))
                .padding(.bottom, 4)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(row.name).font(FATypography.sans(15, relativeTo: .subheadline)).lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                Spacer(minLength: 2)
                if let percent = row.percentOfReference {
                    Text("\(percent)%").font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).monospacedDigit().lineLimit(1).fixedSize()
                }
            }
            Text(row.percentOfReference == nil ? MealNutrientText.amount(row) : source ?? MealNutrientText.amount(row)).font(FATypography.sans(13, relativeTo: .footnote))
                .lineLimit(2).multilineTextAlignment(.leading).opacity(0.9)
            if let percent = row.percentOfReference { MicroWhiteBar(fraction: Double(percent) / 100).padding(.top, 6) }
        }
        .padding(16)
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, minHeight: 184, maxHeight: .infinity, alignment: .topLeading)
        .background { FuelGround(.vitamins) }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }
}

/// A fatty acid on the family's card. The line stands only where there is a reference to fill it to.
private struct MealFatLine: View {
    let row: MealNutrients.Row
    let source: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                MealNutrientMark(field: row.key, lineScale: 1.5).frame(width: 60, height: 34).modifier(MealFloat(seed: Double(row.key.count % 5)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.name).font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    if let source { Text(source).font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.9) }
                }
                Spacer(minLength: 6)
                Text(MealNutrientText.amount(row)).font(FATypography.sans(15, relativeTo: .callout)).monospacedDigit()
            }
            if let percent = row.percentOfReference {
                MicroWhiteBar(fraction: Double(percent) / 100)
                Text(String(localized: "meal.nutrients.ofReference", defaultValue: "\(percent)% of daily reference")).font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.9)
            }
        }
        .frame(minHeight: 44)
    }
}

/// Omega-6 to omega-3, EPA and DHA together: only as sure as the server says they are.
private struct MealMetricLine: View {
    let metric: MealNutrients.Metric

    private var value: String {
        switch metric.state {
        case .noData: MicroWords.noData
        case .partial: String(localized: "meal.nutrients.partial", defaultValue: "Partial")
        case .value(let amount): metric.unit == "ratio" ? "\(NutrientAmount.number(amount)) : 1" : NutrientAmount.text(amount, unit: metric.unit)
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(metric.name).font(FATypography.sans(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            Text(value).font(FATypography.sans(15, relativeTo: .callout)).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

enum MealNutrientText {
    static func amount(_ row: MealNutrients.Row) -> String {
        switch row.state {
        case .value(let amount): NutrientAmount.text(amount, unit: row.unit)
        case .traces: String(localized: "meal.nutrients.traces", defaultValue: "Traces")
        case .noData: MicroWords.noData
        }
    }

    /// "12% of daily reference", "Partial", the food: whatever is known, in one quiet line.
    static func detail(_ row: MealNutrients.Row, source: String?) -> String {
        var parts: [String] = []
        if let percent = row.percentOfReference { parts.append(String(localized: "meal.nutrients.ofReference", defaultValue: "\(percent)% of daily reference")) }
        if row.partial { parts.append(String(localized: "meal.nutrients.partial", defaultValue: "Partial")) }
        if let source { parts.append(source) }
        return parts.joined(separator: " · ")
    }
}

/// One nutrient in words, for the longer lists.
private struct MealNutrientWords: View {
    let row: MealNutrients.Row
    var source: String? = nil

    var body: some View {
        let detail = MealNutrientText.detail(row, source: source)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.name).font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.leading)
                if !detail.isEmpty { Text(detail).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted).multilineTextAlignment(.leading) }
            }
            Spacer(minLength: 6)
            Text(MealNutrientText.amount(row)).font(FATypography.sans(15, relativeTo: .callout)).monospacedDigit()
        }
        .foregroundStyle(HomeTheme.day.ink)
        .padding(.vertical, 6)
        .frame(minHeight: 44)
    }
}

// MARK: - The rest, quiet

private struct MealNutrientOthers: View {
    let sections: [MealNutrients.Section]
    let open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(sections) { section in
                if section != sections.first { Rectangle().fill(HomeTheme.day.ink.opacity(0.1)).frame(height: 0.7) }
                if section.measured > 0 {
                    FuelDisclosure(title: section.group.title, subtitle: String(localized: "micros.measuredOf", defaultValue: "\(section.measured) of \(section.rows.count) measured")) {
                        ForEach(section.rows.filter { $0.state != .noData }) { line($0) }
                    }
                } else {
                    HStack {
                        Text(section.group.title).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        Spacer(minLength: 8)
                        Text(MicroWords.noData).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
                    }
                    .frame(minHeight: 52)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .fuelPane(radius: 28, padding: 18)
    }

    @ViewBuilder private func line(_ row: MealNutrients.Row) -> some View {
        if let key = MealNutrientKeys.page(row.key) {
            Button { open(key) } label: { MealNutrientWords(row: row).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityElement(children: .combine)
        } else {
            MealNutrientWords(row: row).accessibilityElement(children: .combine)
        }
    }
}
