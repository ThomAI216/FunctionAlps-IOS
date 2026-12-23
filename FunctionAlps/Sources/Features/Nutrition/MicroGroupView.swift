import SwiftUI

/// One group: its members afloat on the moving colour with the average, then every nutrient in it as a molecule, an element or a long chain.
struct MicroGroupView: View {
    let groupKey: String
    @Environment(AppDependencies.self) private var dependencies
    @State private var model = NutritionScreenModel()

    private var ready: Bool { model.loaded && !(model.errorMessage != nil && model.meals.isEmpty) }

    var body: some View {
        if let key = NutrientCatalog.GroupKey(rawValue: groupKey) {
            page(key)
        } else {
            NutrientFamilyView(pageKey: groupKey)
        }
    }

    private func page(_ key: NutrientCatalog.GroupKey) -> some View {
        let day = MicroDay(meals: model.todayMeals, sex: model.sex)
        return FuelScene(title: key.title, look: key.look, backLabel: MicroWords.hubTitle) {
            hero(key, day: day)
        } sheet: {
            MicroGate(model: model, retry: { Task { await model.load(dependencies) } }) {
                VStack(alignment: .leading, spacing: 28) {
                    ExplainSpot(ExplainFilm(group: key))
                    nutrients(key, readings: day.readings(in: key))
                    others(key)
                    CoachLink(topic: nil)
                    about(NutrientCatalog.group(key))
                }
            }
        }
        .task { await model.load(dependencies) }
        .task { await model.loadNutrients(dependencies) }
    }

    // MARK: Hero

    private func hero(_ key: NutrientCatalog.GroupKey, day: MicroDay) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MoleculeDrift(cast: .group(key))
            if ready { figures(key, day: day) }
        }
        // The figures' room is kept while the meals are read, so the sheet does not jump.
        .frame(maxWidth: .infinity, minHeight: 360, alignment: .topLeading)
    }

    private func figures(_ key: NutrientCatalog.GroupKey, day: MicroDay) -> some View {
        let measured = day.measuredCount(key), count = day.readings(in: key).count, below = day.belowCount(key)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if let average = day.average(key) {
                    MicroNumber(value: "\(average)", unit: MicroWords.of100, size: 76, unitSize: 18)
                    Spacer(minLength: 4)
                    Text(String(localized: "micros.averageSoFar", defaultValue: "average so far today"))
                        .font(FATypography.sans(15, relativeTo: .subheadline)).multilineTextAlignment(.trailing)
                } else {
                    Text(MicroWords.noData).font(.system(size: 48, weight: .light))
                }
            }
            HStack(spacing: 14) {
                Text(String(localized: "micros.measuredOf", defaultValue: "\(measured) of \(count) measured"))
                if below > 0 { Text(String(localized: "micros.belowTarget", defaultValue: "\(below) below target")) }
            }
            .font(FATypography.sans(15, relativeTo: .subheadline))
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Nutrients

    @ViewBuilder private func nutrients(_ key: NutrientCatalog.GroupKey, readings: [MicroReading]) -> some View {
        switch key {
        case .vitamins:
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                ForEach(Array(readings.enumerated()), id: \.element.id) { index, reading in MicroVitaminTile(reading: reading, index: index) }
            }
        case .minerals:
            VStack(alignment: .leading, spacing: 16) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 13, alignment: .top), count: 3), spacing: 20) {
                    ForEach(Array(readings.enumerated()), id: \.element.id) { index, reading in MicroMineralTile(reading: reading, index: index) }
                }
                MicroCaption(String(localized: "micros.minerals.caption", defaultValue: "Each tile fills up as your meals bring the mineral in."))
            }
        case .fattyAcids:
            VStack(spacing: 12) {
                ForEach(Array(readings.enumerated()), id: \.element.id) { index, reading in MicroChainCard(reading: reading, index: index) }
            }
        }
    }

    /// What the food data also holds of the group: copper and sodium, the B vitamins, the single fatty acids.
    @ViewBuilder private func others(_ key: NutrientCatalog.GroupKey) -> some View {
        if let payload = model.dayNutrients.payload, let shelf = NutrientShelf.all(payload).first(where: { $0.family.catalogueGroup == key }) {
            let shown = Set(NutrientCatalog.nutrients(in: key).map(\.key))
            NutrientList(title: String(localized: "nutrients.others", defaultValue: "Also in your food"), family: shelf.family,
                         lines: shelf.lines.filter { !shown.contains(NutrientFamily.nutrientPage($0.key)) })
        }
    }

    private func about(_ group: NutrientCatalog.Group) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MicroParagraph(group.description).padding(.bottom, 10)
            MicroDisclosure(title: String(localized: "micros.why", defaultValue: "Why it matters")) { MicroParagraph(group.whyItMatters) }
            MicroDisclosure(title: String(localized: "micros.topFoods", defaultValue: "Top foods")) { MicroParagraph(group.topFoods) }
        }
    }
}

/// A tappable card on a group's colour: opens the nutrient and says it in one sentence.
private struct MicroTileLink: ViewModifier {
    let reading: MicroReading
    let radius: CGFloat

    func body(content: Content) -> some View {
        NavigationLink(value: Route.microNutrient(reading.nutrient.key)) {
            content.contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(reading.spoken)
        .accessibilityAddTraits(.isButton)
    }
}

/// A vitamin: its real structure, its name and share, the white line.
private struct MicroVitaminTile: View {
    let reading: MicroReading
    let index: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            MicroMolecule(nutrientKey: reading.nutrient.key, lineScale: reading.nutrient.key == "vitamin_b12" ? 0.9 : 1.25, delay: 0.15 + Double(index) * 0.12)
                .frame(maxWidth: .infinity).frame(height: 92)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(reading.nutrient.name).font(FATypography.sans(15, relativeTo: .subheadline)).lineLimit(2).minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 2)
                if let percent = reading.percent {
                    Text("\(percent)%").font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).monospacedDigit().lineLimit(1).fixedSize()
                }
            }
            if let word = reading.emptyWord {
                Text(word).font(FATypography.sans(12, relativeTo: .caption)).multilineTextAlignment(.leading)
            } else {
                MicroWhiteBar(fraction: reading.fraction).padding(.vertical, 4)
            }
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 14)
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, minHeight: 184, maxHeight: .infinity, alignment: .topLeading)
        .background { FuelGround(.vitamins) }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .modifier(MicroTileLink(reading: reading, radius: 30))
    }
}

/// A mineral: its place in the periodic table, filling up.
private struct MicroMineralTile: View {
    let reading: MicroReading
    let index: Int

    var body: some View {
        VStack(spacing: 8) {
            MicroElementTile(nutrientKey: reading.nutrient.key, percent: reading.percent, delay: 0.15 + Double(index) * 0.1)
            Text(reading.nutrient.name).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .modifier(MicroTileLink(reading: reading, radius: 24))
    }
}

/// A fatty acid or choline: its long chain across the card, the amount of the target in words.
private struct MicroChainCard: View {
    let reading: MicroReading
    let index: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MicroMolecule(nutrientKey: reading.nutrient.key, lineScale: 1.1, delay: 0.15 + Double(index) * 0.15)
                .frame(maxWidth: .infinity).frame(height: 84)
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(reading.nutrient.shortName).font(FATypography.sans(17, relativeTo: .headline)).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                Text(reading.amountOfTarget ?? reading.emptyWord ?? MicroWords.noData)
                    .font(FATypography.sans(15, relativeTo: .subheadline)).multilineTextAlignment(.trailing)
            }
            if reading.percent != nil { MicroWhiteBar(fraction: reading.fraction) }
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 20)
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, minHeight: 176, alignment: .topLeading)
        .background { FuelGround(.fattyAcids) }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        .modifier(MicroTileLink(reading: reading, radius: 30))
    }
}
