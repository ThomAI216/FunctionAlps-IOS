import SwiftUI

/// Today's micronutrients: the overall number, then one large card for each family, which opens the family's page.
struct MicronutrientsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model = NutritionScreenModel()

    private var ready: Bool { model.loaded && !(model.errorMessage != nil && model.meals.isEmpty) }

    var body: some View {
        let day = MicroDay(meals: model.todayMeals, sex: model.sex)
        FuelScene(title: MicroWords.hubTitle, look: .micros) {
            hero(day)
        } sheet: {
            MicroGate(model: model, retry: { Task { await model.load(dependencies) } }) {
                VStack(alignment: .leading, spacing: 28) {
                    families
                    ending(day)
                }
            }
        }
        .task { await model.load(dependencies) }
        .task { await model.loadNutrients(dependencies) }
    }

    // MARK: Hero

    private func hero(_ day: MicroDay) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(String(localized: "micros.intro", defaultValue: "The small amounts in your meals, sorted by family."))
                .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 310, alignment: .leading)
            VStack(alignment: .leading, spacing: 14) {
                if ready {
                    number(day)
                    if let overall = day.overall { line(overall) }
                }
            }
            // The number's room is kept while the meals are read, so the sheet does not jump.
            .frame(maxWidth: .infinity, minHeight: 148, alignment: .topLeading)
            .padding(.top, 18)
        }
    }

    private func number(_ day: MicroDay) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let overall = day.overall {
                MicroNumber(value: "\(overall.percent)", unit: MicroWords.of100, size: 88, unitSize: 18)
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

    private func line(_ overall: MicroCoverage.Overall) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            WaveLine(fraction: Double(overall.percent) / 100)
            Text(String(localized: "micros.basedOn", defaultValue: "based on \(overall.included) of \(overall.total) nutrients"))
                .font(FATypography.sans(14.5, relativeTo: .subheadline))
        }
    }

    // MARK: Families

    @ViewBuilder private var families: some View {
        let shelves = model.dayNutrients.payload.map { NutrientShelf.all($0) } ?? []
        VStack(spacing: 14) {
            if case .failed = model.dayNutrients {
                NutrientsPlace(load: .failed, retry: { await model.loadNutrients(dependencies) }, open: { _ in })
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(FamilyDigest.pageFamilies, id: \.self) { family in
                let shelf = shelves.first { $0.family == family }
                FamilyCard(family: family, name: shelf?.name ?? family.title, digest: shelf.map { FamilyDigest($0.lines) })
            }
        }
        // The cards stand nearer the screen's edges than the sheet's text.
        .padding(.horizontal, -4)
        .padding(.top, -12)
    }

    // MARK: The end of the page

    @ViewBuilder private func ending(_ day: MicroDay) -> some View {
        MicroWorthALook(readings: day.worthALook)
        ExplainSpot(.micros)
        also
        CoachLink(topic: nil)
    }

    /// Carbohydrates, fats and fibre are no micronutrients; their pages stay within reach.
    @ViewBuilder private var also: some View {
        let shelves = model.dayNutrients.payload.map { NutrientShelf.all($0) } ?? []
        let found = shelves.filter { FamilyDigest.alsoFamilies.contains($0.family) }
        if !found.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "nutrients.others", defaultValue: "Also in your food"))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                ForEach(found) { alsoRow($0) }
            }
        }
    }

    private func alsoRow(_ shelf: NutrientShelf) -> some View {
        NavigationLink(value: Route.microGroup(shelf.family.pageKey)) {
            HStack {
                Text(shelf.name).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
