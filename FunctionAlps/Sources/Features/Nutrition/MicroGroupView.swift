import SwiftUI

/// One group: its average, then its nutrients. Minerals also get their periodic-table tiles.
struct MicroGroupView: View {
    let groupKey: String
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = NutritionScreenModel()

    private var group: NutrientCatalog.Group? { NutrientCatalog.GroupKey(rawValue: groupKey).map(NutrientCatalog.group) }

    var body: some View {
        VStack(spacing: 0) {
            FuelHeader(title: group?.name ?? String(localized: "micros.title", defaultValue: "Micronutrients"))
            if let group {
                ScrollView(showsIndicators: false) {
                    content(group)
                        .padding(.horizontal, 20)
                        .padding(.bottom, FASpacing.navBarClearance)
                }
            } else {
                Spacer()
                Text(String(localized: "micros.group.missing", defaultValue: "Group not found"))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                Spacer()
            }
        }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task { await model.load(dependencies) }
    }

    @ViewBuilder private func content(_ group: NutrientCatalog.Group) -> some View {
        if !model.loaded {
            FALoadingState().padding(.top, 60)
        } else if let message = model.errorMessage, model.meals.isEmpty {
            FAErrorState(title: String(localized: "food.error.title", defaultValue: "Couldn't load your meals"), message: message) {
                Task { await model.load(dependencies) }
            }
            .padding(.top, 40)
        } else {
            VStack(spacing: 14) {
                overview(group)
                if group.key == .minerals { elementGrid }
                FuelSectionTitle(String(localized: "micros.nutrients", defaultValue: "Nutrients")).padding(.top, 10)
                rows(group)
                VStack(spacing: 0) {
                    MicroDisclosure(title: String(localized: "micros.why", defaultValue: "Why it matters"), text: group.whyItMatters)
                    Divider()
                    MicroDisclosure(title: String(localized: "micros.topFoods", defaultValue: "Top foods"), text: group.topFoods)
                }
                .fuelPane(padding: 16)
            }
        }
    }

    private func overview(_ group: NutrientCatalog.Group) -> some View {
        let consumed = model.consumedToday
        let available = model.availableNutrientKeys
        let nutrients = NutrientCatalog.nutrients(in: group.key)
        let average: Int? = NutritionMath.groupCoverage(group.key, sex: model.sex, consumed: consumed, available: available)
        let measured = nutrients.filter { available.contains($0.key) }
        let below: Int = measured.filter { n in
            guard let target = n.target(sex: model.sex) else { return false }
            return MicroTarget.isBelow(NutritionMath.coveragePercent(consumed: consumed[n.key] ?? 0, target: target))
        }.count
        return MicroGroupHero(group: group, average: average, measured: measured.count, count: nutrients.count, below: below)
    }

    private var elementGrid: some View {
        let columns = [GridItem(.adaptive(minimum: 76), spacing: 8)]
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(NutrientCatalog.nutrients(in: .minerals)) { nutrient in
                MicroElementCell(nutrient: nutrient, pct: percent(nutrient)) { router.push(.microNutrient(nutrient.key)) }
            }
        }
    }

    /// Nil without a value today or without a reference: shown as words, never as 0.
    private func percent(_ nutrient: NutrientCatalog.Nutrient) -> Int? {
        guard model.availableNutrientKeys.contains(nutrient.key), let target = nutrient.target(sex: model.sex) else { return nil }
        return NutritionMath.coveragePercent(consumed: model.consumedToday[nutrient.key] ?? 0, target: target)
    }

    private func rows(_ group: NutrientCatalog.Group) -> some View {
        let consumed = model.consumedToday
        let statuses = model.todayStatuses
        return ForEach(NutrientCatalog.nutrients(in: group.key)) { n in
            MicroNutrientRow(nutrient: n, consumed: consumed[n.key] ?? 0, target: n.target(sex: model.sex), status: statuses[n.key] ?? .noData) {
                router.push(.microNutrient(n.key))
            }
        }
    }
}

private struct MicroGroupHero: View {
    let group: NutrientCatalog.Group
    /// Nil when nothing in the group has a value today.
    let average: Int?
    let measured: Int
    let count: Int
    let below: Int

    var body: some View {
        let tint = FuelTint(group: group.key)
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                if let average {
                    Text("\(average)%").font(FATypography.sans(64, relativeTo: .largeTitle)).lineLimit(1).minimumScaleFactor(0.5)
                    Text(String(localized: "micros.avgCoverage", defaultValue: "average coverage"))
                        .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.7))
                } else {
                    Text(String(localized: "micros.noData", defaultValue: "No data")).font(FATypography.sans(34, relativeTo: .largeTitle))
                }
            }
            .accessibilityElement(children: .combine)
            FuelLine(fraction: Double(average ?? 0) / 100, tint: tint)
            VStack(alignment: .leading, spacing: 6) {
                Text(String(localized: "micros.measuredOf", defaultValue: "\(measured) of \(count) measured"))
                    .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                if below > 0 {
                    HStack(spacing: 6) {
                        Circle().fill(MicroTarget.amber).frame(width: 7, height: 7).accessibilityHidden(true)
                        Text(String(localized: "micros.belowTarget", defaultValue: "\(below) below target")).font(FATypography.sans(13, relativeTo: .caption))
                    }
                }
            }
            Text(group.description).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.75)).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24)
        .fuelDeep(tint)
    }
}

/// A mineral as the periodic table draws it, with today's share of the target.
private struct MicroElementCell: View {
    let nutrient: NutrientCatalog.Nutrient
    let pct: Int?
    let onTap: () -> Void

    var body: some View {
        let element = NutrientCatalog.elements[nutrient.key]
        let value = pct.map { "\($0)%" } ?? String(localized: "micros.noData", defaultValue: "No data")
        Button(action: onTap) {
            VStack(spacing: 2) {
                Text(verbatim: element.map { "\($0.number)" } ?? "")
                    .font(FATypography.sans(10, .medium, relativeTo: .caption2)).opacity(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(element?.symbol ?? "").font(FATypography.display(28, relativeTo: .title))
                Text(nutrient.name).font(FATypography.sans(11, relativeTo: .caption2)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.6)
                Text(value).font(FATypography.sans(13, .semibold, relativeTo: .caption)).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 2)
            }
            .foregroundStyle(Color.white)
            .padding(8)
            .frame(maxWidth: .infinity)
            .background { MicroDeepGround(tint: .minerals, radius: 16) }
            .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(nutrient.name), \(value)")
    }
}

/// One nutrient in a group: its drawing, name, tagline, the line, the amount of the target.
private struct MicroNutrientRow: View {
    let nutrient: NutrientCatalog.Nutrient
    let consumed: Double
    let target: Double?
    let status: MicroPresence.Status
    let onTap: () -> Void

    private var pct: Int? {
        guard status.hasValue, let target else { return nil }
        return NutritionMath.coveragePercent(consumed: consumed, target: target)
    }

    private var amountText: String {
        let word = String(localized: "micros.target", defaultValue: "target")
        guard let target else {
            let none = String(localized: "micros.noReference", defaultValue: "No reference set")
            return status.hasValue ? "\(NutrientFormat.amount(consumed))\(nutrient.unit) · \(none)" : none
        }
        let goal = "\(word) \(NutrientFormat.amount(target))\(nutrient.unit)"
        return status.hasValue ? "\(NutrientFormat.amount(consumed))\(nutrient.unit) · \(goal)" : goal
    }

    var body: some View {
        let tint = FuelTint(group: nutrient.groupKey)
        Button(action: onTap) {
            HStack(alignment: .top, spacing: 14) {
                NutrientTile(nutrientKey: nutrient.key, tint: tint, size: 56)
                VStack(alignment: .leading, spacing: 6) {
                    header
                    Text(nutrient.tagline).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                    FuelLine(fraction: Double(pct ?? 0) / 100, tint: tint, onDeep: false)
                    footer
                }
                .multilineTextAlignment(.leading)
            }
            .fuelPane(padding: 16)
        }
        .buttonStyle(.plain)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(nutrient.name).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            Spacer(minLength: 4)
            if let pct {
                Text("\(pct)%").font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            } else if !status.hasValue {
                Text(String(localized: "micros.noData", defaultValue: "No data")).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
            }
        }
    }

    @ViewBuilder private var footer: some View {
        Text(amountText).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(HomeTheme.day.ink)
        if let pct, MicroTarget.isBelow(pct) {
            MicroBelowMark(text: String(localized: "micros.status.below", defaultValue: "Below target"))
        }
        if let note = MicroPresence.note(status: status, field: MicroCoverage.field(for: nutrient.key)) {
            Text(MicroNoteText.text(note)).font(FATypography.sans(12, .medium, relativeTo: .caption2)).foregroundStyle(HomeTheme.day.muted)
        }
    }
}
