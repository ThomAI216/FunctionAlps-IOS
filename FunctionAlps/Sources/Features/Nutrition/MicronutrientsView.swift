import SwiftUI

/// Today across the 21 nutrients: all of them afloat, the average, the three groups with what is lowest in each, what is worth a look, then every nutrient.
struct MicronutrientsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model = NutritionScreenModel()

    private var ready: Bool { model.loaded && !(model.errorMessage != nil && model.meals.isEmpty) }

    var body: some View {
        let day = MicroDay(meals: model.todayMeals, sex: model.sex)
        FuelScene(title: MicroWords.pageTitle, look: .micros) {
            hero(day)
        } sheet: {
            MicroGate(model: model, retry: { Task { await model.load(dependencies) } }) {
                VStack(alignment: .leading, spacing: 28) {
                    ExplainSpot(.micros)
                    groups(day)
                    MicroWorthALook(readings: day.worthALook)
                    CoachLink(topic: nil)
                    everything
                }
            }
        }
        .task { await model.load(dependencies) }
    }

    // MARK: Hero

    private func hero(_ day: MicroDay) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 14) {
                MoleculeDrift(cast: .everything, zone: 264, titleLines: 2)
                if ready { number(day) }
            }
            // The number's room is kept while the meals are read, so the sheet does not jump.
            .frame(minHeight: 380, alignment: .top)
            if ready, let overall = day.overall {
                FuelInstrument(kind: .dots, value: Double(overall.percent) / 100).frame(height: 48)
                Text(String(localized: "micros.basedOn", defaultValue: "based on \(overall.included) of \(overall.total) nutrients"))
                    .font(FATypography.sans(15, relativeTo: .subheadline))
            }
        }
    }

    private func number(_ day: MicroDay) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let overall = day.overall {
                MicroNumber(value: "\(overall.percent)", unit: MicroWords.of100, size: 88, unitSize: 20)
            } else {
                Text(MicroWords.noData).font(.system(size: 48, weight: .light))
            }
            Spacer(minLength: 4)
            if day.mealCount > 0 {
                Text(MicroWords.afterMeals(day.mealCount)).font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.trailing)
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Sheet

    private func groups(_ day: MicroDay) -> some View {
        VStack(spacing: 12) {
            ForEach(NutrientCatalog.GroupKey.allCases, id: \.self) { MicroGroupCard(group: $0, day: day) }
        }
    }

    /// Every nutrient of the food data, not only the 21 above: amounts, "No data", "Traces".
    @ViewBuilder private var everything: some View {
        if let breakdown = model.dayBreakdown {
            VStack(alignment: .leading, spacing: 10) {
                NutrientBreakdownCard(title: String(localized: "micros.catalogue.title", defaultValue: "All nutrients today"), breakdown: breakdown, collapsible: true)
                if let summary = model.microSummary {
                    MicroCaption(String(localized: "micros.hero.measured", defaultValue: "\(summary.measured) of \(summary.tracked) nutrients measured in today's meals"))
                }
            }
        }
    }
}

/// One group on its moving colour: the average, and a drawing of what is lowest in it today.
private struct MicroGroupCard: View {
    let group: NutrientCatalog.GroupKey
    let day: MicroDay

    private var readings: [MicroReading] { day.readings(in: group) }
    private var lowest: [MicroReading] { MicroDay.lowFirst(readings).filter { $0.percent != nil } }

    var body: some View {
        NavigationLink(value: Route.microGroup(group.rawValue)) {
            ZStack(alignment: .topTrailing) {
                art
                words
            }
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, minHeight: 196, alignment: .topLeading)
            .background { FuelGround(group.look) }
            .clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 36, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isButton)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(group.title).font(FATypography.sans(17, relativeTo: .headline)).multilineTextAlignment(.leading)
            Spacer(minLength: 24)
            if let average = day.average(group) {
                MicroNumber(value: "\(average)", unit: MicroWords.of100, size: 52, unitSize: 16)
            } else {
                Text(MicroWords.noData).font(.system(size: 34, weight: .light))
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(followed)
                Spacer(minLength: 4)
                if let first = lowest.first, let percent = first.percent {
                    Text(verbatim: "\(first.nutrient.shortName) \(percent)%").multilineTextAlignment(.trailing)
                }
            }
            .font(FATypography.sans(15, relativeTo: .subheadline))
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
    }

    /// The lowest first; the group's own drawing while nothing is measured.
    @ViewBuilder private var art: some View {
        switch group {
        case .vitamins:
            MicroMolecule(nutrientKey: lowest.first?.nutrient.key ?? "vitamin_a").frame(width: 184, height: 118).padding(.top, 26).padding(.trailing, 14)
        case .minerals:
            tiles.padding(.top, 16).padding(.trailing, 18)
        case .fattyAcids:
            MicroMolecule(nutrientKey: lowest.first?.nutrient.key ?? "epa").frame(width: 190, height: 108).padding(.top, 30).padding(.trailing, 14)
        }
    }

    private var tiles: some View {
        let shown: [MicroReading] = Array(MicroDay.lowFirst(readings).prefix(4))
        return VStack(spacing: 7) {
            tileRow(Array(shown.prefix(2)))
            tileRow(Array(shown.dropFirst(2)))
        }
    }

    private func tileRow(_ row: [MicroReading]) -> some View {
        HStack(spacing: 8) {
            ForEach(row) { MicroElementTile(nutrientKey: $0.nutrient.key, percent: $0.percent).frame(width: 56) }
        }
    }

    private var followed: String {
        let count = readings.count, measured = day.measuredCount(group)
        if measured == count || measured == 0 { return String(localized: "micros.followed", defaultValue: "\(count) followed") }
        return String(localized: "micros.measuredOf", defaultValue: "\(measured) of \(count) measured")
    }

    private var spoken: String {
        guard let average = day.average(group) else { return "\(group.title), \(MicroWords.noData)" }
        var parts: [String] = [group.title, "\(average) \(MicroWords.of100)", followed]
        let below = day.belowCount(group)
        if below > 0 { parts.append(String(localized: "micros.belowTarget", defaultValue: "\(below) below target")) }
        if let first = lowest.first { parts.append(first.spoken) }
        return parts.joined(separator: ", ")
    }
}

/// What is under 70 % of its target so far, lowest first: three rows, the others on demand.
private struct MicroWorthALook: View {
    let readings: [MicroReading]
    @State private var showsAll = false

    var body: some View {
        if !readings.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                FuelHeading(String(localized: "micros.gaps.title", defaultValue: "Worth a look today"))
                ForEach(showsAll ? readings : Array(readings.prefix(3))) { row($0) }
                if readings.count > 3 { moreButton(hidden: readings.count - 3) }
                MicroCaption(String(localized: "micros.gaps.note", defaultValue: "◆ These gaps are summarized in your weekly report, so you and your practitioner can track them over time."))
            }
        }
    }

    private func row(_ reading: MicroReading) -> some View {
        NavigationLink(value: Route.microNutrient(reading.nutrient.key)) {
            HStack(spacing: 14) {
                MicroMark(reading: reading).frame(width: 72, height: 60)
                VStack(alignment: .leading, spacing: 2) {
                    Text(reading.nutrient.shortName).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(soFar(reading)).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private func soFar(_ reading: MicroReading) -> String {
        let percent = reading.percent ?? 0
        return String(localized: "micros.soFar", defaultValue: "\(percent)% so far, \(reading.amountOfTarget ?? "")")
    }

    private func moreButton(hidden: Int) -> some View {
        let label = showsAll
            ? String(localized: "micros.gaps.less", defaultValue: "Show less")
            : String(localized: "micros.more", defaultValue: "+\(hidden) more")
        return Button {
            withAnimation(.easeInOut(duration: 0.25)) { showsAll.toggle() }
        } label: {
            HStack(spacing: 6) {
                Text(label).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                Image(systemName: showsAll ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(HomeTheme.day.green)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
