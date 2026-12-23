import SwiftUI

/// One nutrient outside the catalogue of vitamins, minerals and omegas: leucine, lycopene, caffeine, copper. Its structure, today's amount,
/// the week, what brought it, what it is.
struct NutrientDetailView: View {
    /// The database's own key: "leucine_g".
    let nutrientKey: String
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = NutritionScreenModel()

    private var line: NutrientPayload.Line? { model.dayNutrients.payload?.line(nutrientKey) }
    private var entry: NutrientTextCatalogue.Entry? { model.nutrientText?.entry(nutrientKey) }

    private var family: NutrientFamily? {
        if let entry { return NutrientFamily.of(nutrientKey, group: entry.group) }
        guard let group = model.dayNutrients.payload?.groups.first(where: { $0.nutrients.contains { $0.key == nutrientKey } }) else { return nil }
        return NutrientFamily.of(nutrientKey, group: group.code)
    }

    private var loading: Bool { if case .loading = model.dayNutrients { true } else { !model.loaded } }

    var body: some View {
        FuelScene(title: line?.name ?? entry?.name ?? " ", look: family?.look ?? .micros, backLabel: MicroBack.label(path: router.currentPath, nutrientKey: nutrientKey)) {
            hero
        } sheet: {
            if loading {
                FALoadingState().padding(.top, 40)
            } else if line == nil, entry == nil {
                if case .failed = model.dayNutrients {
                    NutrientsPlace(load: .failed, retry: { await model.loadNutrients(dependencies, words: true) }, open: { _ in })
                } else {
                    MicroCaption(String(localized: "micros.nutrient.missing", defaultValue: "Nutrient not found"))
                }
            } else {
                sections
            }
        }
        .task { await model.load(dependencies) }
        .task { await model.loadNutrients(dependencies, words: true) }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let element = NutrientStructures.elements[nutrientKey] {
                    NutrientGlyph(nutrientKey: nutrientKey).frame(width: 132, height: 132)
                        .accessibilityElement(children: .ignore).accessibilityLabel("\(element.symbol), \(element.number)")
                } else {
                    NutrientGlyphDrawn(nutrientKey: nutrientKey).frame(height: 176)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 14).padding(.bottom, 16)
            if let line { today(line) } else { Color.clear.frame(height: 96) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func today(_ line: NutrientPayload.Line) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if let amount = line.amount {
                    MicroNumber(value: NutrientAmount.number(amount), unit: line.unit == "ratio" ? ": 1" : line.unit, size: 64)
                } else {
                    Text(MicroWords.noData).font(.system(size: 40, weight: .light))
                }
                Spacer(minLength: 4)
                Text(line.amount != nil ? line.percent.map { "\($0)%" } ?? "" : "").font(FATypography.sans(17, relativeTo: .headline)).monospacedDigit()
            }
            if line.amount != nil, let percent = line.percent { MicroWhiteBar(fraction: Double(percent) / 100, height: 3) }
            Text(under(line)).font(FATypography.sans(14, relativeTo: .subheadline)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(NutrientWords.spoken(line)). \(under(line))")
    }

    /// What the number is set against, and why it may be incomplete.
    private func under(_ line: NutrientPayload.Line) -> String {
        var words = [line.reference.map { NutrientWords.reference($0, key: line.key) } ?? String(localized: "nutrient.reference.none", defaultValue: "No official reference intake: the amount stands on its own.")]
        if line.missingFromFoodData { words.append(MicroNoteText.text(.notInFoodData) + ".") }
        if line.isPartial { words.append(MicroNoteText.text(.someFoodsMissing) + ".") }
        return words.joined(separator: " ")
    }

    // MARK: Sheet

    private var sections: some View {
        let unit = line?.unit ?? entry?.unit ?? ""
        let week = model.dailySeries(nutrientKey: nutrientKey, days: 7)
        return VStack(alignment: .leading, spacing: 32) {
            NutrientAbout(entry: entry)
            if week.contains(where: { $0.value != nil }) {
                MicroWeek(tint: family?.tint ?? .micros, unit: unit, target: line?.reference.flatMap { $0.unit == unit ? $0.amount : nil }, isReference: true, series: week)
            }
            MicroBroughtBy(unit: unit, today: MicroContribution.list(nutrientKey: nutrientKey, meals: model.todayMeals), week: MicroContribution.list(nutrientKey: nutrientKey, meals: lastWeek))
            siblings
            CoachLink(topic: nil)
        }
    }

    /// The same seven days as the columns.
    private var lastWeek: [MealLog] {
        let calendar = Calendar.current
        guard let start = calendar.date(byAdding: .day, value: -6, to: calendar.startOfDay(for: Date())) else { return [] }
        return model.meals.filter { $0.loggedAt >= start }
    }

    @ViewBuilder private var siblings: some View {
        if let family, let payload = model.dayNutrients.payload, let shelf = NutrientShelf.all(payload, leaving: []).first(where: { $0.family == family }), shelf.lines.count > 1 {
            VStack(alignment: .leading, spacing: 12) {
                FuelHeading(String(localized: "nutrient.siblings", defaultValue: "In the same family"))
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 18) {
                        ForEach(shelf.lines.filter { $0.key != nutrientKey }) { sibling($0, ink: family.tint.deep) }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.horizontal, -20)
            }
        }
    }

    private func sibling(_ line: NutrientPayload.Line, ink: Color) -> some View {
        NavigationLink(value: Route.microNutrient(NutrientFamily.nutrientPage(line.key))) {
            VStack(spacing: 5) {
                NutrientGlyph(nutrientKey: line.key, color: ink).frame(width: 76, height: 48)
                Text(line.name).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.ink).lineLimit(2)
                Text(NutrientWords.amount(line)).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted).lineLimit(1)
            }
            .multilineTextAlignment(.center)
            .frame(width: 92, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NutrientWords.spoken(line))
        .accessibilityAddTraits(.isButton)
    }
}

/// What it is, in one sentence in the member's language. The practice's own longer text exists in English only, so it shows in English only.
private struct NutrientAbout: View {
    let entry: NutrientTextCatalogue.Entry?

    var body: some View {
        let library = TodayFocus.locale() == "en" ? entry?.library : nil
        let lead = entry?.about ?? library?.summary
        if lead != nil || library != nil {
            VStack(alignment: .leading, spacing: 10) {
                FuelHeading(String(localized: "nutrient.about", defaultValue: "What it is"))
                if let lead { MicroParagraph(lead) }
                VStack(alignment: .leading, spacing: 0) {
                    if let why = library?.why, !why.isEmpty {
                        MicroDisclosure(title: String(localized: "micros.why", defaultValue: "Why it matters")) { MicroParagraph(why) }
                    }
                    if let foods = library?.sources, !foods.isEmpty {
                        MicroDisclosure(title: String(localized: "micros.where.title", defaultValue: "Where to find it")) {
                            VStack(alignment: .leading, spacing: 10) { ForEach(Array(foods.enumerated()), id: \.offset) { _, food in row(food) } }
                        }
                    }
                }
            }
        }
    }

    private func row(_ food: NutrientTextCatalogue.Library.Food) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(food.food.prefix(1).uppercased() + food.food.dropFirst()).multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Text(food.amount ?? "").foregroundStyle(HomeTheme.day.muted).multilineTextAlignment(.trailing)
        }
        .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.ink)
        .accessibilityElement(children: .combine)
    }
}
