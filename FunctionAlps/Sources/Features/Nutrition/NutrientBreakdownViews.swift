import SwiftUI

/// What a nutrient card shows: the full catalogue grouped (`MealNutrients`) and the two omega metrics.
struct NutrientBreakdown: Equatable {
    let sections: [MealNutrients.Section]
    let metrics: [MealNutrients.Metric]

    /// One meal, as stored (`micronutrient_totals`, `resolution_meta`).
    static func meal(_ meal: MealLog, catalogue: NutrientCatalogue, sex: MemberProfile.Sex?) -> NutrientBreakdown {
        let prefer = MealNutrientNames.preferTranslated
        let source = MealNutrients.source(meal: meal, knownKeys: MealNutrients.knownKeys(catalogue))
        return NutrientBreakdown(
            sections: MealNutrients.sections(source: source, catalogue: catalogue, sex: sex, preferTranslated: prefer,
                                             translated: MealNutrientNames.translated, fallback: MealNutrientNames.fallback),
            metrics: MealNutrients.metrics(meal: meal, catalogue: catalogue, sex: sex, preferTranslated: prefer,
                                           translated: MealNutrientNames.translated, fallback: MealNutrientNames.fallback)
        )
    }

    /// A day's analysed meals summed. No metrics: a ratio does not add up across meals.
    static func day(_ meals: [MealLog], catalogue: NutrientCatalogue, sex: MemberProfile.Sex?) -> NutrientBreakdown {
        let source = MealNutrients.source(day: meals, knownKeys: MealNutrients.knownKeys(catalogue))
        return NutrientBreakdown(
            sections: MealNutrients.sections(source: source, catalogue: catalogue, sex: sex, preferTranslated: MealNutrientNames.preferTranslated,
                                             translated: MealNutrientNames.translated, fallback: MealNutrientNames.fallback),
            metrics: []
        )
    }

    /// Whether anything at all was measured (a value, traces, or a metric that is not "no data").
    var hasData: Bool {
        sections.contains { $0.measured > 0 } || metrics.contains { $0.state != .noData }
    }
}

extension MealNutrients.Group {
    var title: String {
        switch self {
        case .vitamins: return String(localized: "nutrientGroup.vitamins.name", defaultValue: "Vitamins")
        case .minerals: return String(localized: "nutrientGroup.minerals.name", defaultValue: "Minerals")
        case .aminoAcids: return String(localized: "meal.nutrients.group.aminoAcids", defaultValue: "Amino acids")
        case .fattyAcids: return String(localized: "meal.nutrients.group.fattyAcids", defaultValue: "Fatty acids")
        case .carotenoids: return String(localized: "meal.nutrients.group.carotenoids", defaultValue: "Carotenoids")
        case .other: return String(localized: "meal.nutrients.group.other", defaultValue: "Other")
        }
    }
}

/// Amounts across six orders of magnitude (grams of fat, micrograms of selenium) in the member's locale.
enum NutrientAmount {
    static func number(_ value: Double) -> String {
        if value == 0 { return "0" }
        if value < 0.001 { return "<" + 0.001.formatted(.number.precision(.fractionLength(3))) }
        if value >= 100 { return "\(Int(value.rounded()))" }
        let digits = value >= 1 ? 1 : value >= 0.1 ? 2 : 3
        return value.formatted(.number.precision(.fractionLength(0...digits)))
    }

    static func text(_ value: Double, unit: String) -> String {
        unit.isEmpty || unit == "ratio" ? number(value) : "\(number(value)) \(unit)"
    }
}

/// The nutrient card: the metrics, then one collapsible line per group ("N of M measured"); a nutrient without a
/// value reads "No data", never 0. Status is always a word, never a colour alone.
struct NutrientBreakdownCard: View {
    let title: String
    let breakdown: NutrientBreakdown
    /// Folded to its title until tapped (the micronutrient hub, where it comes last).
    var collapsible = false
    @State private var expanded = false
    @State private var open: Set<MealNutrients.Group> = []

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            if !collapsible || expanded { details }
        }
        .fuelPane(padding: 18)
    }

    @ViewBuilder private var header: some View {
        let label = Text(title).font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
        if collapsible {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack {
                    label
                    Spacer(minLength: 8)
                    chevron(expanded)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(expanded ? .isSelected : [])
        } else {
            label.accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder private var details: some View {
        if !breakdown.hasData {
            Text(String(localized: "micros.noData", defaultValue: "No data"))
                .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
        } else {
            if !breakdown.metrics.isEmpty {
                VStack(spacing: 8) {
                    ForEach(breakdown.metrics) { MetricLine(metric: $0) }
                }
                Divider()
            }
            ForEach(breakdown.sections) { section in
                groupBlock(section)
            }
        }
    }

    private func chevron(_ isOpen: Bool) -> some View {
        Image(systemName: isOpen ? "chevron.up" : "chevron.down")
            .font(.system(size: 12, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
            .accessibilityHidden(true)
    }

    private func groupBlock(_ section: MealNutrients.Section) -> some View {
        let isOpen = open.contains(section.group)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    if isOpen { open.remove(section.group) } else { open.insert(section.group) }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(section.group.title).font(FATypography.sans(15, .medium, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    Spacer(minLength: 4)
                    Text(String(localized: "micros.measuredOf", defaultValue: "\(section.measured) of \(section.rows.count) measured"))
                        .font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                    chevron(isOpen)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOpen ? .isSelected : [])
            if isOpen {
                ForEach(section.rows) { NutrientValueLink(row: $0) }
            }
        }
    }
}

/// A row whose nutrient has a page opens it; the others stay plain lines.
private struct NutrientValueLink: View {
    let row: MealNutrients.Row

    var body: some View {
        if let key = MicroKeys.nutrientKey(field: row.key) {
            NavigationLink(value: Route.microNutrient(key)) {
                HStack(spacing: 8) {
                    NutrientValueLine(row: row)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        } else {
            NutrientValueLine(row: row)
        }
    }
}

private struct NutrientValueLine: View {
    let row: MealNutrients.Row

    private var valueText: String {
        switch row.state {
        case .noData: return String(localized: "micros.noData", defaultValue: "No data")
        case .traces: return String(localized: "meal.nutrients.traces", defaultValue: "Traces")
        case .value(let v): return NutrientAmount.text(v, unit: row.unit)
        }
    }

    private var detail: String? {
        var parts: [String] = []
        if let pct = row.percentOfReference { parts.append(String(localized: "meal.nutrients.ofReference", defaultValue: "\(pct)% of daily reference")) }
        if row.partial { parts.append(String(localized: "meal.nutrients.partial", defaultValue: "Partial")) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(row.name).font(FATypography.sans(12.5, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 1) {
                Text(valueText).font(FATypography.sans(12.5, .semibold, relativeTo: .footnote))
                    .foregroundStyle(row.state == .noData ? HomeTheme.day.muted : HomeTheme.day.ink)
                if let detail {
                    Text(detail).font(FATypography.sans(10.5, relativeTo: .caption2)).foregroundStyle(HomeTheme.day.muted)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct MetricLine: View {
    let metric: MealNutrients.Metric

    private var valueText: String {
        switch metric.state {
        case .noData: return String(localized: "micros.noData", defaultValue: "No data")
        case .partial: return String(localized: "meal.nutrients.partial", defaultValue: "Partial")
        case .value(let v): return metric.unit == "ratio" ? "\(NutrientAmount.number(v)) : 1" : NutrientAmount.text(v, unit: metric.unit)
        }
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(metric.name).font(FATypography.sans(13, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 1) {
                Text(valueText).font(FATypography.sans(13, .semibold, relativeTo: .subheadline))
                    .foregroundStyle(metric.state == .noData ? HomeTheme.day.muted : HomeTheme.day.ink)
                if let pct = metric.percentOfReference {
                    Text(String(localized: "meal.nutrients.ofReference", defaultValue: "\(pct)% of daily reference"))
                        .font(FATypography.sans(10.5, relativeTo: .caption2)).foregroundStyle(HomeTheme.day.muted)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
