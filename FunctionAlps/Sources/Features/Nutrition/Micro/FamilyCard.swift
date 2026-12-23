import SwiftUI

/// The words of the families: one plain line each for the card, and what heads the family's own page.
enum FamilyWords {
    static func line(_ family: NutrientFamily) -> String? {
        switch family {
        case .vitamins: String(localized: "micros.family.vitamins.line", defaultValue: "Essential for growth, energy and immune function.")
        case .minerals: String(localized: "micros.family.minerals.line", defaultValue: "For bones, nerves, fluid balance and carrying oxygen.")
        case .fattyAcids: String(localized: "micros.family.fattyAcids.line", defaultValue: "Some fats the body does not make: they come from meals.")
        case .aminoAcids: String(localized: "micros.family.aminoAcids.line", defaultValue: "The building blocks of proteins, yours included.")
        case .carotenoids: String(localized: "micros.family.carotenoids.line", defaultValue: "Yellow, orange and red pigments of plants.")
        case .compounds: String(localized: "micros.family.compounds.line", defaultValue: "Choline, caffeine, polyols and starch.")
        default: nil
        }
    }

    /// The top of the family's page: the approved group text where the catalogue has one, else the card's line.
    static func about(_ family: NutrientFamily) -> String? {
        if family == .vitamins {
            return String(localized: "micros.family.vitamins.about",
                          defaultValue: "Compounds essential for growth, energy and immune function. Most of them come from food.")
        }
        if let key = family.catalogueGroup { return NutrientCatalog.group(key).description }
        return line(family)
    }

    static func countOf(_ digest: FamilyDigest) -> String {
        let total = digest.total
        return digest.againstReferences
            ? String(localized: "micros.card.onTarget", defaultValue: "of \(total) on target")
            : String(localized: "micros.card.measured", defaultValue: "of \(total) measured")
    }
}

/// One family of the day on its own colour, the whole card opening its page.
struct FamilyCard: View {
    let family: NutrientFamily
    let name: String
    /// Nil while the day is read, or when it could not be.
    let digest: FamilyDigest?

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 30, style: .continuous) }

    var body: some View {
        NavigationLink(value: Route.microGroup(family.pageKey)) {
            content
                .padding(.horizontal, 22).padding(.top, 22).padding(.bottom, 20)
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, minHeight: 268, alignment: .topLeading)
                .background(alignment: .topTrailing) { art }
                .background { FuelGround(family.look) }
                .clipShape(shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var art: some View {
        FamilyArt(family: family).frame(width: 172, height: 100).padding(14)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 6) {
            Color.clear.frame(height: 90)
            Text(name).font(FATypography.display(32, relativeTo: .title)).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            if let line = FamilyWords.line(family) {
                Text(line).font(FATypography.sans(15.5, relativeTo: .subheadline)).lineSpacing(3).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 300, alignment: .leading)
            }
            Spacer(minLength: 10)
            foot
        }
    }

    private var foot: some View {
        HStack(alignment: .bottom, spacing: 8) {
            figure
            Spacer(minLength: 8)
            Image(systemName: "arrow.right").font(.system(size: 17, weight: .regular))
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(0.18), in: Circle())
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var figure: some View {
        if let digest {
            if digest.isEmpty {
                Text(MicroWords.noData).font(.system(size: 24, weight: .light))
            } else {
                MicroNumber(value: "\(digest.count)", unit: FamilyWords.countOf(digest), size: 40, unitSize: 15)
            }
        }
    }
}
