import SwiftUI

/// A family the catalogue never had: the amino acids, the carotenoids, the other compounds, the sugars. Its structures afloat, how many the
/// day measured, then each nutrient with its own drawing and its amount.
struct NutrientFamilyView: View {
    let pageKey: String
    @Environment(AppDependencies.self) private var dependencies
    @State private var model = NutritionScreenModel()

    var body: some View {
        if let family = NutrientFamily(pageKey: pageKey) {
            page(family)
        } else {
            FuelScene(title: MicroWords.hubTitle, look: .micros) {
                EmptyView()
            } sheet: {
                MicroCaption(String(localized: "micros.group.missing", defaultValue: "Group not found"))
            }
        }
    }

    private func page(_ family: NutrientFamily) -> some View {
        let shelf = model.dayNutrients.payload.flatMap { payload in NutrientShelf.all(payload, leaving: []).first { $0.family == family } }
        return FuelScene(title: shelf?.name ?? family.title, look: family.look, backLabel: MicroWords.hubTitle) {
            hero(family, shelf: shelf)
        } sheet: {
            switch model.dayNutrients {
            case .loading: FALoadingState().padding(.top, 40)
            case .failed: NutrientsPlace(load: .failed, retry: { await model.loadNutrients(dependencies) }, open: { _ in })
            case .ready:
                if let shelf {
                    nutrients(shelf)
                    if !shelf.lines.contains(where: { $0.reference != nil }) {
                        MicroCaption(String(localized: "nutrients.noReferences", defaultValue: "No official body sets a daily intake for these, so the amounts stand on their own."))
                    }
                    CoachLink(topic: nil)
                } else {
                    MicroCaption(MicroWords.noData)
                }
            }
        }
        .task { await model.loadNutrients(dependencies) }
    }

    private func hero(_ family: NutrientFamily, shelf: NutrientShelf?) -> some View {
        let cast = MoleculeDriftCast.family(family)
        return VStack(alignment: .leading, spacing: 10) {
            if !cast.items.isEmpty { MoleculeDrift(cast: cast, zone: 196) }
            // Its room is kept while the day is read, so the sheet does not jump.
            Group {
                if let shelf {
                    if shelf.measured > 0 {
                        MicroNumber(value: "\(shelf.measured)", unit: String(localized: "nutrients.measuredToday", defaultValue: "of \(shelf.lines.count) measured today"), size: 60, unitSize: 16)
                    } else {
                        Text(MicroWords.noData).font(.system(size: 40, weight: .light))
                    }
                }
            }
            .frame(minHeight: 72, alignment: .bottomLeading)
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func nutrients(_ shelf: NutrientShelf) -> some View {
        let lines = shelf.brought + shelf.zero + shelf.unknown
        switch shelf.family {
        case .fibre, .energy, .omegas, .vitamins, .minerals, .fattyAcids:
            NutrientList(title: nil, family: shelf.family, lines: lines)
        case .carotenoids, .fats:
            VStack(spacing: 10) { ForEach(lines) { NutrientTile(line: $0, family: shelf.family, long: true) } }
        case .aminoAcids, .compounds, .carbs:
            NutrientTileGrid(lines: lines, family: shelf.family)
        }
    }
}

private struct NutrientTileGrid: View {
    let lines: [NutrientPayload.Line]
    let family: NutrientFamily
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 0), spacing: 10, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : 2), spacing: 10) {
            ForEach(lines) { NutrientTile(line: $0, family: family, long: false) }
        }
    }
}

/// A nutrient on its family's colour: its structure drawing itself in, its name, its amount; the white line where there is a reference.
private struct NutrientTile: View {
    let line: NutrientPayload.Line
    let family: NutrientFamily
    /// Across the page, for the long chains.
    let long: Bool

    var body: some View {
        NavigationLink(value: Route.microNutrient(NutrientFamily.nutrientPage(line.key))) {
            VStack(alignment: .leading, spacing: 8) {
                NutrientGlyphDrawn(nutrientKey: line.key).frame(maxWidth: .infinity).frame(height: long ? 58 : 72)
                    .opacity(line.amount == nil ? 0.7 : 1)
                Spacer(minLength: 0)
                if long {
                    HStack(alignment: .firstTextBaseline, spacing: 8) { name; Spacer(minLength: 4); amount }
                } else {
                    VStack(alignment: .leading, spacing: 1) { name; amount }
                }
                if line.amount != nil, let percent = line.percent { MicroWhiteBar(fraction: Double(percent) / 100, height: 2.5) }
            }
            .padding(14)
            .foregroundStyle(Color.white)
            .frame(maxWidth: .infinity, minHeight: long ? 108 : 146, maxHeight: .infinity, alignment: .topLeading)
            .background { LinearGradient(stops: NutrientBandColours.stops(family.tint), startPoint: .topLeading, endPoint: .bottomTrailing) }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NutrientWords.spoken(line))
        .accessibilityAddTraits(.isButton)
    }

    private var name: some View { Text(line.name).font(FATypography.sans(15, relativeTo: .subheadline)).multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.8) }
    private var amount: some View { Text(NutrientWords.amount(line)).font(FATypography.sans(13, relativeTo: .footnote)).monospacedDigit().lineLimit(1) }
}

/// Nutrients one under the other on one colour, each opening its page; what has no data says so.
struct NutrientList: View {
    let title: String?
    let family: NutrientFamily
    let lines: [NutrientPayload.Line]

    var body: some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if let title { FuelHeading(title) }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(lines) { line in
                        NavigationLink(value: Route.microNutrient(NutrientFamily.nutrientPage(line.key))) {
                            NutrientLine(line: line, references: lines.contains { $0.percent != nil })
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(NutrientWords.spoken(line))
                        .accessibilityAddTraits(.isButton)
                    }
                }
                .foregroundStyle(Color.white)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { LinearGradient(stops: NutrientBandColours.stops(family.tint), startPoint: .topLeading, endPoint: .bottomTrailing) }
                .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            }
        }
    }
}
