import SwiftUI

/// The words of the families: what heads the family's own page, and how its figure is counted.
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

/// One family of the day on its own colour, several of its members afloat behind the words, the whole card opening its page.
struct FamilyCard: View {
    let family: NutrientFamily
    let name: String
    /// Nil while the day is read, or when it could not be.
    let digest: FamilyDigest?
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The room the words take, so that what floats under them is faint. Nil until they have been set.
    @State private var words: CGSize?

    private static let margin: CGFloat = 20
    private static let head: CGFloat = 14
    private static let arrow: CGFloat = 44
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 26, style: .continuous) }

    var body: some View {
        NavigationLink(value: Route.microGroup(family.pageKey)) {
            texts
                .padding(.leading, Self.margin).padding(.trailing, Self.arrow + 26).padding(.vertical, Self.head)
                .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
                .overlay(alignment: .trailing) { arrow }
                .foregroundStyle(Color.white)
                .background { field }
                .background { FuelGround(family.look) }
                .clipShape(shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var arrow: some View {
        Image(systemName: "arrow.right").font(.system(size: 17, weight: .regular))
            .frame(width: Self.arrow, height: Self.arrow)
            .background(Color.white.opacity(0.18), in: Circle())
            .padding(.trailing, 14)
            .accessibilityHidden(true)
    }

    private var texts: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(FATypography.display(27, relativeTo: .title2)).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            // Its line is kept while the day is read, so the card does not grow.
            Text(figure).font(FATypography.sans(15, relativeTo: .subheadline)).monospacedDigit().multilineTextAlignment(.leading)
        }
        .onGeometryChange(for: CGSize.self) { proxy in
            CGSize(width: proxy.size.width.rounded(.up), height: proxy.size.height.rounded(.up))
        } action: { size in
            words = size
        }
    }

    private var figure: String {
        guard let digest else { return " " }
        return digest.isEmpty ? MicroWords.noData : "\(digest.count) " + FamilyWords.countOf(digest)
    }

    @ViewBuilder private var field: some View {
        if let words {
            NutrientFieldView(cast: .card(family), look: family.look, words: { arrowPlace($0) }, faint: { wordsPlace($0, words) }, strength: 0.62, interval: 1.0 / 15.0)
        }
    }

    private func arrowPlace(_ size: CGSize) -> [CGRect] {
        [CGRect(x: size.width - Self.arrow - 18, y: (size.height - Self.arrow) / 2 - 3, width: Self.arrow + 18, height: Self.arrow + 6)]
    }

    /// With very large words, everything behind them is faint.
    private func wordsPlace(_ size: CGSize, _ words: CGSize) -> [CGRect] {
        if typeSize.isAccessibilitySize { return [CGRect(origin: .zero, size: size)] }
        return [CGRect(x: 0, y: Self.head - 4, width: Self.margin + words.width + 6, height: words.height + 8)]
    }
}
