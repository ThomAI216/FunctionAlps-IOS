import SwiftUI

/// A family's page: its name on its colour, all of its members afloat, what it is and the day's figure; then each nutrient on a row with
/// its own model and its ticked line, lowest first. A row opens the nutrient's own page.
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
        let name = shelf?.name ?? family.title
        return FuelScene(title: name, look: family.look, backLabel: MicroWords.hubTitle) {
            FamilyHero(family: family, shelf: shelf)
        } sheet: {
            content(family, name: name, shelf: shelf)
        }
        .task { await model.loadNutrients(dependencies) }
    }

    @ViewBuilder private func content(_ family: NutrientFamily, name: String, shelf: NutrientShelf?) -> some View {
        switch model.dayNutrients {
        case .loading: FALoadingState().padding(.top, 40)
        case .failed: NutrientsPlace(load: .failed, retry: { await model.loadNutrients(dependencies) }, open: { _ in })
        case .ready(let payload):
            if let shelf {
                FamilyRows(family: family, name: name, digest: FamilyDigest(shelf.lines))
                if family == .fattyAcids, let omega = payload.omega { FamilyOmegas(omega: omega) }
                if !shelf.hasReferences {
                    MicroCaption(String(localized: "nutrients.noReferences", defaultValue: "No official body sets a daily intake for these, so the amounts stand on their own."))
                }
            } else {
                MicroCaption(MicroWords.noData)
            }
            FamilyWhy(family: family)
            ExplainSpot(family.catalogueGroup.map { ExplainFilm(group: $0) })
            CoachLink(topic: nil)
        }
    }
}

/// The top: every member afloat, what the family is, and the day's mean where the family is read against references.
private struct FamilyHero: View {
    let family: NutrientFamily
    let shelf: NutrientShelf?

    /// A family of six needs less room than one of twenty-eight. One without a drawing has none at all.
    private var zone: CGFloat {
        switch NutrientFieldCast.members(family).count {
        case 0: 0
        case ..<9: 236
        default: 316
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if zone > 0 { NutrientFieldTop(cast: .family(family), look: family.look, zone: zone) }
            if let about = FamilyWords.about(family) {
                Text(about).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            // Its room is kept while the day is read, so the sheet does not jump.
            Group {
                if let shelf { figure(shelf) }
            }
            .frame(maxWidth: .infinity, minHeight: 90, alignment: .bottomLeading)
            .padding(.top, 6)
            .accessibilityElement(children: .combine)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func figure(_ shelf: NutrientShelf) -> some View {
        let digest = FamilyDigest(shelf.lines)
        if digest.isEmpty {
            Text(MicroWords.noData).font(.system(size: 40, weight: .light))
        } else if digest.againstReferences, let share = shelf.share {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                MicroNumber(value: "\(share)", unit: MicroWords.of100, size: 76, unitSize: 17)
                Spacer(minLength: 4)
                Text(String(localized: "micros.averageSoFar", defaultValue: "average so far today"))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).multilineTextAlignment(.trailing)
            }
        } else {
            MicroNumber(value: "\(shelf.measured)", unit: String(localized: "nutrients.measuredToday", defaultValue: "of \(shelf.lines.count) measured today"),
                        size: 60, unitSize: 16)
        }
    }
}

/// The nutrients, one row each.
private struct FamilyRows: View {
    let family: NutrientFamily
    let name: String
    let digest: FamilyDigest

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            FuelHeading(String(localized: "micros.yourFamily", defaultValue: "Your \(digest.total) \(name.localizedLowercase)"))
            MicroCaption(subtitle)
            rows(digest.main, from: 0)
            if !digest.others.isEmpty {
                FuelHeading(String(localized: "nutrients.others", defaultValue: "Also in your food")).padding(.top, 22)
                rows(digest.others, from: digest.main.count)
            }
            if (digest.main + digest.others).contains(where: { $0.isPartial && $0.amount != nil }) {
                MicroCaption(String(localized: "nutrients.partial", defaultValue: "Some foods have no value for every nutrient, so a few amounts are partial."))
                    .padding(.top, 10)
            }
        }
    }

    private var subtitle: String {
        digest.againstReferences
            ? String(localized: "micros.rows.reference", defaultValue: "Share of the official daily reference. Lowest first.")
            : String(localized: "micros.rows.amounts", defaultValue: "What today's meals brought.")
    }

    private func rows(_ lines: [NutrientPayload.Line], from start: Int) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                if index > 0 { Rectangle().fill(HomeTheme.day.ink.opacity(0.13)).frame(height: 1) }
                FamilyRow(family: family, line: line, phase: start + index)
            }
        }
    }
}

/// One nutrient: its own model, its name and share, the ticked line where there is a reference, the amount against it.
private struct FamilyRow: View {
    let family: NutrientFamily
    let line: NutrientPayload.Line
    let phase: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    private var share: Int? { line.amount == nil ? nil : line.percent }

    var body: some View {
        NavigationLink(value: Route.microNutrient(NutrientFamily.nutrientPage(line.key))) {
            // Very large words take the whole width, with the model above them.
            let row = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
            row {
                NutrientModelView(nutrientKey: line.key, ink: .family(family)).frame(width: 64, height: 56)
                words
            }
            .foregroundStyle(HomeTheme.day.ink)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NutrientWords.spoken(line))
        .accessibilityAddTraits(.isButton)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(line.name).font(FATypography.sans(17, relativeTo: .headline)).multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if let share {
                    Text(verbatim: "\(share)%").font(.system(size: 24, weight: .light)).monospacedDigit().lineLimit(1).fixedSize()
                }
            }
            if line.reference != nil { TickLine(fraction: Double(share ?? 0) / 100, colors: colors, phase: phase) }
            Text(amounts).font(FATypography.sans(13.5, relativeTo: .footnote)).monospacedDigit().foregroundStyle(HomeTheme.day.muted)
        }
    }

    private var colors: [Color] { Array(NutrientBandColours.stops(family.tint).map(\.color).suffix(2)) }

    /// "2.1 µg of 15 µg"; the amount alone without a reference.
    private var amounts: String {
        guard let amount = line.amount else { return MicroWords.noData }
        let said = NutrientAmount.text(amount, unit: line.unit)
        guard let reference = line.reference else { return said }
        let target = NutrientAmount.text(reference.amount, unit: reference.unit)
        return String(localized: "micros.amountOf", defaultValue: "\(said) of \(target)")
    }
}

/// Omega-3, omega-6, their ratio, EPA and DHA on the family's colour; a tap opens the omega-3 page.
private struct FamilyOmegas: View {
    let omega: NutrientPayload.Omega

    var body: some View {
        NavigationLink(value: Route.microNutrient("omega3")) {
            NutrientOmegas(omega: omega)
                .foregroundStyle(Color.white)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { FuelGround(.fattyAcids) }
                .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
                .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// "Why it matters", for the families the catalogue has words for: the first sentence, the rest and the top foods on demand.
private struct FamilyWhy: View {
    let family: NutrientFamily

    var body: some View {
        if let key = family.catalogueGroup {
            let group = NutrientCatalog.group(key)
            let words = MicroWords.lead(group.whyItMatters)
            VStack(alignment: .leading, spacing: 8) {
                FuelHeading(String(localized: "micros.why", defaultValue: "Why it matters"))
                MicroParagraph(words.first)
                MicroDisclosure(title: String(localized: "micros.learnMore", defaultValue: "Learn more")) {
                    VStack(alignment: .leading, spacing: 14) {
                        if !words.rest.isEmpty { MicroParagraph(words.rest) }
                        Text(String(localized: "micros.topFoods", defaultValue: "Top foods")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                        MicroParagraph(group.topFoods)
                    }
                }
            }
        }
    }
}
