import SwiftUI

/// One vitamin, mineral or fatty acid: its molecule or element, today, the week, where it is found.
struct MicroNutrientView: View {
    let nutrientKey: String
    @Environment(AppDependencies.self) private var dependencies
    @State private var model = NutritionScreenModel()

    private var nutrient: NutrientCatalog.Nutrient? { NutrientCatalog.nutrient(nutrientKey) }

    var body: some View {
        VStack(spacing: 0) {
            FuelHeader(title: nutrient?.name ?? String(localized: "micros.title", defaultValue: "Micronutrients"))
            if let nutrient {
                ScrollView(showsIndicators: false) {
                    content(nutrient)
                        .padding(.horizontal, 20)
                        .padding(.bottom, FASpacing.navBarClearance)
                }
            } else {
                Spacer()
                Text(String(localized: "micros.nutrient.missing", defaultValue: "Nutrient not found"))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                Spacer()
            }
        }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task { await model.load(dependencies) }
    }

    @ViewBuilder private func content(_ nutrient: NutrientCatalog.Nutrient) -> some View {
        if !model.loaded {
            FALoadingState().padding(.top, 60)
        } else if let message = model.errorMessage, model.meals.isEmpty {
            FAErrorState(title: String(localized: "food.error.title", defaultValue: "Couldn't load your meals"), message: message) {
                Task { await model.load(dependencies) }
            }
            .padding(.top, 40)
        } else {
            let series = model.dailySeries(nutrientKey: nutrient.key, days: 7)
            let target = nutrient.target(sex: model.sex)
            VStack(spacing: 14) {
                MicroNutrientHero(nutrient: nutrient, consumed: model.consumedToday[nutrient.key] ?? 0, target: target,
                                  status: model.todayStatuses[nutrient.key] ?? .noData)
                MicroWeekPane(tint: FuelTint(group: nutrient.groupKey), unit: nutrient.unit, target: target, series: series)
                CoachLink(topic: nutrient.key)
                sources(nutrient)
                if !nutrient.deficiencySymptoms.isEmpty { symptoms(nutrient) }
                Text(nutrient.description).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink).lineSpacing(5)
                    .fixedSize(horizontal: false, vertical: true)
                    .fuelPane()
            }
        }
    }

    private func sources(_ nutrient: NutrientCatalog.Nutrient) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FuelSectionTitle(String(localized: "micros.sources", defaultValue: "Best food sources")).padding(.bottom, 8)
            ForEach(Array(nutrient.foodSources.enumerated()), id: \.offset) { index, source in
                if index > 0 { Divider() }
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(source.food).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    Spacer(minLength: 8)
                    Text(source.amount).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                }
                .padding(.vertical, 11)
                .accessibilityElement(children: .combine)
            }
        }
        .fuelPane()
    }

    private func symptoms(_ nutrient: NutrientCatalog.Nutrient) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            FuelSectionTitle(String(localized: "micros.symptoms", defaultValue: "Low-level deficiency signs"))
            FlowLayout(spacing: 8) {
                ForEach(nutrient.deficiencySymptoms, id: \.self) { symptom in
                    Text(NutrientCatalog.symptomLabel(symptom)).font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(HomeTheme.day.ink)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(HomeTheme.day.chip, in: Capsule())
                        .overlay { Capsule().strokeBorder(Color(hex: 0x1A1A16, opacity: 0.1), lineWidth: 1) }
                }
            }
            Text(String(localized: "micros.symptoms.note", defaultValue: "These symptoms can have many causes. This is educational · not a diagnosis."))
                .font(FATypography.sans(11.5, relativeTo: .caption2)).foregroundStyle(HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .fuelPane()
    }
}

/// The deep card: the drawing first, then today's amount of the target.
private struct MicroNutrientHero: View {
    let nutrient: NutrientCatalog.Nutrient
    let consumed: Double
    let target: Double?
    let status: MicroPresence.Status

    private var pct: Int? {
        guard status.hasValue, let target else { return nil }
        return NutritionMath.coveragePercent(consumed: consumed, target: target)
    }

    var body: some View {
        let tint = FuelTint(group: nutrient.groupKey)
        VStack(alignment: .leading, spacing: 16) {
            art
            VStack(alignment: .leading, spacing: 3) {
                Text(nutrient.name).font(FATypography.sans(28, .semibold, relativeTo: .title)).accessibilityAddTraits(.isHeader)
                Text(nutrient.tagline).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.7))
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24)
            today(tint)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 24)
        .padding(.bottom, 24)
        .fuelDeep(tint)
    }

    @ViewBuilder private var art: some View {
        if let element = NutrientCatalog.elements[nutrient.key] {
            MicroElementHero(name: nutrient.name, symbol: element.symbol, number: element.number)
                .frame(maxWidth: .infinity)
        } else {
            MicroMoleculeHero(nutrient: nutrient)
        }
    }

    private func today(_ tint: FuelTint) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "micros.today", defaultValue: "Today")).font(FATypography.sans(13, .medium, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.7))
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if status.hasValue {
                    Text("\(NutrientFormat.amount(consumed))\(nutrient.unit)").font(FATypography.sans(40, relativeTo: .largeTitle)).lineLimit(1).minimumScaleFactor(0.5)
                } else {
                    Text(String(localized: "micros.noData", defaultValue: "No data")).font(FATypography.sans(30, relativeTo: .title))
                }
                Spacer(minLength: 4)
                if let pct {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("\(pct)%").font(FATypography.sans(24, .medium, relativeTo: .title2))
                        Text(String(localized: "micros.ofTarget", defaultValue: "of target")).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.7))
                    }
                }
            }
            FuelLine(fraction: Double(pct ?? 0) / 100, tint: tint)
            Text(targetText).font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.75))
            if let note = MicroPresence.note(status: status, field: MicroCoverage.field(for: nutrient.key)) {
                Text(MicroNoteText.text(note)).font(FATypography.sans(12.5, .medium, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.75))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var targetText: String {
        guard let target else { return String(localized: "micros.noReference", defaultValue: "No reference set") }
        return "\(String(localized: "micros.target", defaultValue: "target")): \(NutrientFormat.amount(target))\(nutrient.unit)"
    }
}

/// The structure in white line art, drawing itself in once.
private struct MicroMoleculeHero: View {
    let nutrient: NutrientCatalog.Nutrient
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drawn: CGFloat = 0

    /// B12 is many times the size of the others: more room, thinner lines.
    private var isLarge: Bool { nutrient.key == "vitamin_b12" }

    private var lineScale: CGFloat {
        if isLarge { return 0.65 }
        return nutrient.groupKey == .fattyAcids ? 0.6 : 0.85
    }

    var body: some View {
        MoleculeView(nutrientKey: nutrient.key, lineScale: lineScale, drawn: reduceMotion ? 1 : drawn)
            .frame(maxWidth: .infinity)
            .frame(height: isLarge ? 220 : 160)
            .padding(.horizontal, isLarge ? 8 : 24)
            .task {
                guard drawn == 0 else { return }
                try? await Task.sleep(for: .milliseconds(250))
                withAnimation(.easeInOut(duration: 1.6)) { drawn = 1 }
            }
    }
}

/// A mineral's large element tile: atomic number, symbol, name.
private struct MicroElementHero: View {
    let name: String
    let symbol: String
    let number: Int

    var body: some View {
        VStack(spacing: 0) {
            Text(verbatim: "\(number)").font(.system(size: 17, weight: .semibold)).opacity(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(symbol).font(.custom("DMSerifDisplay-Regular", fixedSize: 84))
            Text(name).font(.system(size: 14, weight: .medium)).opacity(0.75).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(14)
        .frame(width: 164, height: 164)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.white.opacity(0.28), lineWidth: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name), \(symbol), \(number)")
    }
}

/// The last 7 days as bars. A day without a value stays empty: it is never drawn as zero.
private struct MicroWeekPane: View {
    let tint: FuelTint
    let unit: String
    let target: Double?
    let series: [(day: Date, value: Double?)]
    private var barHeight: CGFloat { 96 }

    var body: some View {
        let values: [Double] = series.compactMap(\.value)
        let ceiling = MicroTrend.ceiling(values, target: target)
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                FuelSectionTitle(String(localized: "micros.weekTrend", defaultValue: "7-day trend"))
                trendWord(MicroTrend.direction(values))
                if let target {
                    Text("\(String(localized: "micros.target", defaultValue: "target")) \(NutrientFormat.amount(target))\(unit)")
                        .font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            bars(ceiling: ceiling, isEmpty: values.isEmpty)
            labels
        }
        .fuelPane()
    }

    @ViewBuilder private func trendWord(_ direction: MicroTrend.Direction?) -> some View {
        if let direction {
            HStack(spacing: 5) {
                Image(systemName: symbol(direction)).font(.system(size: 11, weight: .bold)).accessibilityHidden(true)
                Text(word(direction)).font(FATypography.sans(13, .medium, relativeTo: .caption))
            }
            .foregroundStyle(HomeTheme.day.ink)
        }
    }

    private func symbol(_ direction: MicroTrend.Direction) -> String {
        switch direction {
        case .up: "arrow.up.right"
        case .down: "arrow.down.right"
        case .stable: "minus"
        }
    }

    private func word(_ direction: MicroTrend.Direction) -> String {
        switch direction {
        case .up: String(localized: "micros.trend.up", defaultValue: "Improving this week")
        case .down: String(localized: "micros.trend.down", defaultValue: "Trending down")
        case .stable: String(localized: "micros.trend.stable", defaultValue: "Stable this week")
        }
    }

    private func bars(ceiling: Double, isEmpty: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(series.enumerated()), id: \.offset) { _, point in
                bar(point.value, ceiling: ceiling).frame(maxWidth: .infinity)
            }
        }
        .frame(height: barHeight, alignment: .bottom)
        .overlay(alignment: .top) { targetLine(ceiling: ceiling) }
        .overlay {
            if isEmpty {
                Text(String(localized: "micros.noData", defaultValue: "No data")).font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder private func bar(_ value: Double?, ceiling: Double) -> some View {
        if let value {
            let height: CGFloat = max(3, barHeight * CGFloat(value / ceiling))
            Capsule()
                .fill(LinearGradient(stops: tint.stops, startPoint: .bottom, endPoint: .top))
                .frame(width: 10, height: height)
        } else {
            Color.clear.frame(width: 10, height: 1)
        }
    }

    @ViewBuilder private func targetLine(ceiling: Double) -> some View {
        if let target {
            let offset: CGFloat = barHeight * CGFloat(1 - target / ceiling)
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0.5))
                path.addLine(to: CGPoint(x: 1000, y: 0.5))
            }
            .stroke(Color(hex: 0x1A1A16, opacity: 0.25), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
            .frame(height: 1)
            .clipped()
            .offset(y: offset)
            .allowsHitTesting(false)
        }
    }

    private var labels: some View {
        HStack(spacing: 0) {
            ForEach(Array(series.enumerated()), id: \.offset) { _, point in
                let day = point.day.formatted(.dateTime.weekday(.abbreviated))
                let value = point.value.map(NutrientFormat.amount)
                let spoken: String = value.map { $0 + unit } ?? String(localized: "micros.noData", defaultValue: "No data")
                VStack(spacing: 2) {
                    Text(day).font(FATypography.sans(11, relativeTo: .caption2)).foregroundStyle(HomeTheme.day.muted)
                    Text(value ?? "–").font(FATypography.sans(11.5, .semibold, relativeTo: .caption2)).foregroundStyle(HomeTheme.day.ink)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(day), \(spoken)")
            }
        }
    }
}
