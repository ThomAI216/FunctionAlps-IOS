import SwiftUI

/// One vitamin, mineral or fatty acid: its structure or its tile filling up, the week, what brought it, where to find it, what it does.
struct MicroNutrientView: View {
    let nutrientKey: String
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = NutritionScreenModel()
    @State private var recipes: [RecipeSuggestion] = []

    private var ready: Bool { model.loaded && !(model.errorMessage != nil && model.meals.isEmpty) }

    var body: some View {
        if let nutrient = NutrientCatalog.nutrient(nutrientKey) {
            page(nutrient)
        } else {
            FuelScene(title: MicroWords.hubTitle, look: .micros) {
                EmptyView()
            } sheet: {
                MicroCaption(String(localized: "micros.nutrient.missing", defaultValue: "Nutrient not found"))
            }
        }
    }

    private func page(_ nutrient: NutrientCatalog.Nutrient) -> some View {
        let day = MicroDay(meals: model.todayMeals, sex: model.sex)
        return FuelScene(title: nutrient.shortName, look: nutrient.groupKey.look, backLabel: MicroBack.label(path: path, nutrientKey: nutrientKey)) {
            MicroNutrientHero(nutrient: nutrient, reading: ready ? day.reading(nutrient.key) : nil)
        } sheet: {
            MicroGate(model: model, retry: { Task { await model.load(dependencies) } }) {
                sections(nutrient, day: day)
            }
        }
        .task { await model.load(dependencies) }
        .task { await loadRecipes(nutrient) }
    }

    /// Richest first, as the server sorts them. A recipe without a measured amount says nothing about this nutrient.
    private func loadRecipes(_ nutrient: NutrientCatalog.Nutrient) async {
        let query = RecipeQuery(nutrient: MicroCoverage.field(for: nutrient.key), limit: 8)
        guard let found = try? await dependencies.foodLife.recipes(query) else { return }
        recipes = found.filter { ($0.nutrientAmount ?? 0) > 0 }
    }

    private var path: [Route] {
        switch router.tab {
        case .home: router.homePath
        case .trends: router.trendsPath
        case .food: router.foodPath
        case .library: router.libraryPath
        case .profile: router.profilePath
        }
    }

    private func sections(_ nutrient: NutrientCatalog.Nutrient, day: MicroDay) -> some View {
        let target = nutrient.target(sex: model.sex)
        return VStack(alignment: .leading, spacing: 32) {
            MicroWeek(tint: FuelTint(group: nutrient.groupKey), unit: nutrient.shortUnit, target: target,
                      series: model.dailySeries(nutrientKey: nutrient.key, days: 7))
            VStack(alignment: .leading, spacing: 0) {
                MicroBroughtBy(nutrient: nutrient, today: MicroContribution.list(nutrientKey: nutrient.key, meals: model.todayMeals),
                               week: MicroContribution.list(nutrientKey: nutrient.key, meals: lastWeek))
                SupplementNutrientLine(nutrientKey: nutrient.key)
            }
            MicroWhereToFind(nutrient: nutrient, target: target)
            MicroRecipes(nutrient: nutrient, recipes: recipes)
            CoachLink(topic: nutrient.key)
            MicroWhatItDoes(nutrient: nutrient)
            MicroNeighbours(nutrient: nutrient, day: day)
        }
    }

    /// The same seven days as the columns.
    private var lastWeek: [MealLog] {
        let calendar = Calendar.current
        guard let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: Date())) else { return [] }
        return model.meals.filter { $0.loggedAt >= start }
    }
}

/// The drawing first, then today's amount of the target in one line.
private struct MicroNutrientHero: View {
    let nutrient: NutrientCatalog.Nutrient
    /// Nil until the meals are read.
    let reading: MicroReading?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(nutrient.tagline).font(FATypography.sans(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
            art.padding(.top, 22).padding(.bottom, 18)
            if let reading { today(reading) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var art: some View {
        if let element = NutrientCatalog.elements[nutrient.key] {
            MicroElementTile(nutrientKey: nutrient.key, percent: reading?.percent, showsPercent: false)
                .frame(width: 180)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(element.symbol), \(element.number)")
                .frame(maxWidth: .infinity)
        } else {
            MicroMolecule(nutrientKey: nutrient.key, lineScale: lineScale).frame(maxWidth: .infinity).frame(height: 222)
        }
    }

    /// B12 is many times the size of the others, so its lines are thinner.
    private var lineScale: CGFloat { nutrient.key == "vitamin_b12" ? 0.75 : 1 }

    private func today(_ reading: MicroReading) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if let amount = reading.amount {
                    MicroNumber(value: MicroAmount.number(amount), unit: unit(reading.target), size: 80)
                } else {
                    Text(MicroWords.noData).font(.system(size: 48, weight: .light))
                }
                Spacer(minLength: 4)
                if let percent = reading.percent {
                    Text("\(percent)%").font(FATypography.sans(17, relativeTo: .headline)).monospacedDigit()
                }
            }
            if let line = line(reading) {
                Text(line).font(FATypography.sans(15, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(reading))
    }

    /// "of 50 mcg"; the unit alone when no reference is set.
    private func unit(_ target: Double?) -> String {
        target.map { MicroWords.of(MicroAmount.text($0, unit: nutrient.shortUnit)) } ?? nutrient.shortUnit
    }

    /// What the number rests on, or why there is none.
    private func line(_ reading: MicroReading) -> String? {
        var parts: [String] = []
        if reading.amount == nil, let target = reading.target {
            parts.append("\(String(localized: "micros.target", defaultValue: "target")): \(MicroAmount.text(target, unit: nutrient.shortUnit))")
        }
        if reading.target == nil { parts.append(MicroWords.noReference) }
        if let note = MicroPresence.note(status: reading.status, field: MicroCoverage.field(for: nutrient.key)) { parts.append(MicroNoteText.text(note)) }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func spoken(_ reading: MicroReading) -> String {
        [reading.spoken, reading.percent == nil ? nil : reading.amountOfTarget, line(reading)].compactMap { $0 }.joined(separator: ", ")
    }
}

/// The catalogue's words: the first sentence, the rest on demand, then the signs it lists with their caution.
private struct MicroWhatItDoes: View {
    let nutrient: NutrientCatalog.Nutrient

    var body: some View {
        let text = MicroWords.lead(nutrient.description)
        VStack(alignment: .leading, spacing: 10) {
            FuelHeading(String(localized: "micros.does.title", defaultValue: "What it does"))
            MicroParagraph(text.first)
            VStack(alignment: .leading, spacing: 0) {
                if !text.rest.isEmpty {
                    MicroDisclosure(title: String(localized: "careplan.readMore", defaultValue: "Read more")) { MicroParagraph(text.rest) }
                }
                if !nutrient.deficiencySymptoms.isEmpty {
                    MicroDisclosure(title: String(localized: "micros.symptoms", defaultValue: "Low-level deficiency signs")) { signs }
                }
            }
        }
    }

    private var signs: some View {
        VStack(alignment: .leading, spacing: 8) {
            MicroParagraph(nutrient.deficiencySymptoms.map(NutrientCatalog.symptomLabel).joined(separator: ", "))
            MicroCaption(String(localized: "micros.symptoms.note", defaultValue: "These symptoms can have many causes. This is educational · not a diagnosis."))
        }
    }
}
