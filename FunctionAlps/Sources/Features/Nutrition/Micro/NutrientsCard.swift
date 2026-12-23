import SwiftUI

// The one big nutrients card (owner, 2026-12-23): under a meal, on the Today page and at the top of the micronutrients page. The score
// and the omegas on the moving colour, then one thin card per family, wholly in its own colour, a hair apart. A tap opens a row
// where it stands and closes the one that was open; each nutrient then has one line, and its line opens its page.
//
// Two measures live here and the card says so: the score is set against the practice's targets, the bars against the official references.

struct NutrientsCard: View {
    enum Top { case score, omegas }

    let payload: NutrientPayload
    var top: Top = .score
    /// Where a tap on the score goes, on a page that is not the micronutrients page itself.
    var scoreOpens: Route? = nil
    let open: (Route) -> Void
    @State private var opened: NutrientFamily?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.pageScroll) private var pageScroll

    var body: some View {
        let shelves = NutrientShelf.all(payload)
        VStack(spacing: 4) {
            head
            ForEach(shelves) { shelf in
                NutrientBand(shelf: shelf, isOpen: opened == shelf.family, toggle: { toggle(shelf.family, in: shelves) }, open: open)
                    .id(Self.anchor(shelf.family))
            }
        }
        #if DEBUG
        .task { if let family = Showcase.nutrientFamily { opened = family } }
        #endif
    }

    static func anchor(_ family: NutrientFamily) -> String { "nutrients.\(family.rawValue)" }

    private func toggle(_ family: NutrientFamily, in shelves: [NutrientShelf]) {
        let order = shelves.map(\.family)
        let closesAbove = opened.flatMap { order.firstIndex(of: $0) }.map { $0 < order.firstIndex(of: family) ?? 0 } ?? false
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) { opened = opened == family ? nil : family }
        // What closed above took its height away: the page goes with the row that was touched.
        guard closesAbove, let pageScroll else { return }
        Task { @MainActor in
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.28)) { pageScroll.scrollTo(Self.anchor(family), anchor: UnitPoint(x: 0.5, y: 0.14)) }
        }
    }

    @ViewBuilder private var head: some View {
        VStack(alignment: .leading, spacing: 14) {
            if top == .score {
                if let scoreOpens {
                    Button { open(scoreOpens) } label: { score(chevron: true).contentShape(Rectangle()) }.buttonStyle(.plain)
                } else {
                    score(chevron: false)
                }
            }
            if let omega = payload.omega { NutrientOmegas(omega: omega) }
            Text(String(localized: "nutrients.score.against", defaultValue: "The score is set against your practice's targets. The bars below use the official reference intakes."))
                .font(FATypography.sans(12.5, relativeTo: .footnote)).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { FuelGround(.micros) }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private func score(chevron: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let score = payload.score {
                    MicroNumber(value: "\(score.percent)", unit: MicroWords.of100, size: 46, unitSize: 14)
                } else {
                    Text(MicroWords.noData).font(.system(size: 30, weight: .light))
                }
                Spacer(minLength: 4)
                if let score = payload.score {
                    Text(String(localized: "nutrients.score.over", defaultValue: "over \(score.included) of \(score.total) nutrients"))
                        .font(FATypography.sans(13, relativeTo: .footnote)).multilineTextAlignment(.trailing)
                }
                if chevron { Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true) }
            }
            if let score = payload.score { MicroWhiteBar(fraction: Double(score.percent) / 100, height: 3) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Omega-3, omega-6, the one against the other, EPA and DHA: four thin numbers.
private struct NutrientOmegas: View {
    let omega: NutrientPayload.Omega
    @Environment(\.dynamicTypeSize) private var typeSize

    private var figures: [(name: String, line: NutrientPayload.Line)] {
        let all: [(String, NutrientPayload.Line?)] = [
            (String(localized: "nutrients.omega3", defaultValue: "Omega-3"), omega.omega3G), (String(localized: "nutrients.omega6", defaultValue: "Omega-6"), omega.omega6G),
            (String(localized: "nutrients.omega.ratio", defaultValue: "Ratio 6:3"), omega.ratio), ("EPA + DHA", omega.epaDhaMg),
        ]
        return all.compactMap { name, line in line.map { (name, $0) } }
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 8) { ForEach(figures, id: \.name) { figure($0) } }
        } else {
            HStack(alignment: .top, spacing: 8) {
                ForEach(figures, id: \.name) { figure($0).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
    }

    private func figure(_ item: (name: String, line: NutrientPayload.Line)) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(NutrientWords.amount(item.line)).font(.system(size: item.line.amount == nil ? 14 : 17, weight: .light)).monospacedDigit()
                .frame(minHeight: 21, alignment: .bottomLeading)
            Text(item.name).font(FATypography.sans(12, relativeTo: .caption))
        }
        .lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(NutrientWords.spoken(item.line))
    }
}

/// One family: closed, a thin row in its colour; open, the same colour with a line for each nutrient.
private struct NutrientBand: View {
    let shelf: NutrientShelf
    let isOpen: Bool
    let toggle: () -> Void
    let open: (Route) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 20, style: .continuous) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: toggle) { row }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                .accessibilityAddTraits(isOpen ? [.isButton, .isSelected] : .isButton)
                .accessibilityHint(isOpen ? String(localized: "meal.nutrients.band.close", defaultValue: "Closes this group") : String(localized: "meal.nutrients.band.open", defaultValue: "Opens every nutrient of this group"))
            if isOpen { NutrientBandLines(shelf: shelf, open: open).transition(.opacity) }
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { NutrientBandColours.wash(shelf.family.tint) }
        // Each family is its own card, a hair apart from the next, with a fine edge (owner, 2026-12-23).
        .clipShape(shape)
        .overlay { shape.strokeBorder(Color.white.opacity(0.14), lineWidth: 1).allowsHitTesting(false) }
    }

    @ViewBuilder private var row: some View {
        let large = typeSize.isAccessibilitySize
        Group {
            if large {
                VStack(alignment: .leading, spacing: 8) { name; measure }
            } else {
                HStack(spacing: 12) { name; Spacer(minLength: 8); measure }
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, large ? 12 : 6)
        .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var name: some View {
        HStack(spacing: 12) {
            NutrientGlyph(nutrientKey: shelf.family.emblem).frame(width: 28, height: 24)
            Text(shelf.name).font(FATypography.sans(16, .medium, relativeTo: .callout)).multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.85)
        }
    }

    /// The bar is the mean share of the official references; where there is none, one tick for each nutrient, bright when it was measured.
    private var measure: some View {
        HStack(spacing: 10) {
            if shelf.measured == 0 {
                Text(MicroWords.noData)
            } else if let share = shelf.share {
                MicroWhiteBar(fraction: Double(share) / 100, height: 2.5).frame(width: 64)
                Text(verbatim: "\(share)%").frame(minWidth: 48, alignment: .trailing)
            } else {
                NutrientTicks(lit: shelf.measured, count: shelf.lines.count).frame(width: 64, height: 9)
                Text(String(localized: "meal.nutrients.band.count", defaultValue: "\(shelf.measured) of \(shelf.lines.count)")).frame(minWidth: 48, alignment: .trailing)
            }
            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).rotationEffect(.degrees(isOpen ? 180 : 0)).accessibilityHidden(true)
        }
        .font(FATypography.sans(13, relativeTo: .footnote)).monospacedDigit().lineLimit(1).fixedSize()
    }

    private var spoken: String {
        if shelf.measured == 0 { return "\(shelf.name), \(MicroWords.noData)" }
        let count = NutrientWords.measured(shelf.measured, of: shelf.lines.count)
        guard let share = shelf.share else { return "\(shelf.name), \(count)" }
        return "\(shelf.name), \(NutrientWords.ofReference(share)), \(count)"
    }
}

/// One fine tick for each nutrient of a family without references.
private struct NutrientTicks: View {
    let lit: Int
    let count: Int

    var body: some View {
        Canvas { context, size in
            let step = size.width / CGFloat(max(1, count))
            for index in 0..<count {
                let tick = CGRect(x: (CGFloat(index) + 0.5) * step - 0.6, y: 0, width: 1.2, height: size.height)
                context.fill(Path(roundedRect: tick, cornerRadius: 0.6), with: .color(.white.opacity(index < lit ? 1 : 0.34)))
            }
        }
        .accessibilityHidden(true)
    }
}

/// What an open family shows: a line for everything the food brought, then in words what was measured at zero and what has no data.
private struct NutrientBandLines: View {
    let shelf: NutrientShelf
    let open: (Route) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shelf.brought) { line in
                Button { open(.microNutrient(NutrientFamily.nutrientPage(line.key))) } label: { NutrientLine(line: line, references: shelf.hasReferences) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(NutrientWords.spoken(line))
                    .accessibilityAddTraits(.isButton)
            }
            VStack(alignment: .leading, spacing: 6) {
                if !shelf.zero.isEmpty { Text(String(localized: "nutrients.zero", defaultValue: "Measured at zero: \(names(shelf.zero))")) }
                if !shelf.unknown.isEmpty { Text(String(localized: "meal.nutrients.missing", defaultValue: "No data for \(names(shelf.unknown))")) }
                if shelf.brought.contains(where: \.isPartial) { Text(String(localized: "nutrients.partial", defaultValue: "Some foods have no value for every nutrient, so a few amounts are partial.")) }
            }
            .font(FATypography.sans(12.5, relativeTo: .footnote)).lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 8)
            Button { open(.microGroup(shelf.family.pageKey)) } label: {
                HStack(spacing: 5) {
                    Text(String(localized: "nutrients.page", defaultValue: "The page: \(shelf.name)"))
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
                }
                .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func names(_ lines: [NutrientPayload.Line]) -> String { lines.map(\.name).joined(separator: ", ") }
}

/// One nutrient on one line: its own structure or element, its name, its amount, and a thin white line where an official reference exists.
struct NutrientLine: View {
    let line: NutrientPayload.Line
    /// Whether the family has references at all: the lines then keep the same column free, so the amounts stand under each other.
    let references: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let large = typeSize.isAccessibilitySize
        HStack(spacing: 12) {
            if !large { NutrientGlyph(nutrientKey: line.key).frame(width: 30, height: 24) }
            if large {
                VStack(alignment: .leading, spacing: 2) { name; figures }
                Spacer(minLength: 0)
            } else {
                name
                Spacer(minLength: 6)
                figures
            }
        }
        .padding(.vertical, 4)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }

    private var name: some View {
        Text(line.name).font(FATypography.sans(14, relativeTo: .subheadline)).multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(0.85)
    }

    private var figures: some View {
        HStack(spacing: 12) {
            Text(NutrientWords.amount(line)).font(FATypography.sans(14, relativeTo: .subheadline)).monospacedDigit().lineLimit(1).fixedSize()
            if references {
                VStack(alignment: .trailing, spacing: 4) {
                    if line.amount != nil, let percent = line.percent {
                        Text(verbatim: "\(percent)%").font(FATypography.sans(12, relativeTo: .caption)).monospacedDigit().lineLimit(1)
                        MicroWhiteBar(fraction: Double(percent) / 100, height: 2)
                    }
                }
                .frame(width: 46, alignment: .trailing)
            }
        }
    }
}

/// The colours of the rows, each dark enough for white words along its whole run.
enum NutrientBandColours {
    static func wash(_ tint: FuelTint) -> LinearGradient { LinearGradient(stops: stops(tint), startPoint: .leading, endPoint: .trailing) }

    static func stops(_ tint: FuelTint) -> [Gradient.Stop] {
        let hexes: (UInt32, UInt32, UInt32) = switch tint {
        case .vitamins: (0x3F1A92, 0x5F31AE, 0x8549BC)
        case .minerals: (0x0A3C4E, 0x125A6C, 0x1D767C)
        case .fattyAcids: (0x6A2A0C, 0x863C10, 0xA24F12)
        case .aminoAcids: (0x06382C, 0x0C573C, 0x1C764A)
        case .carotenoids: (0x6A3A05, 0x844E0A, 0x9C6210)
        case .compounds: (0x201350, 0x3C2478, 0x6C3488)
        case .carbs: (0x15348C, 0x1A4AA6, 0x1E66BC)
        case .fat: (0x6E4E00, 0x7A5800, 0x7F5E04)
        case .fibre: (0x12504A, 0x1A5E48, 0x2A6C42)
        case .kcal: (0x0E6A50, 0x4E6A34, 0x7C5215)
        case .micros, .protein: (0x1C2F8C, 0x3E318F, 0x6D3FA9)
        }
        return [.init(color: Color(hex: hexes.0), location: 0), .init(color: Color(hex: hexes.1), location: 0.55), .init(color: Color(hex: hexes.2), location: 1)]
    }
}

// MARK: - Its place on a page

/// The card with what stands in its place while it is read, or when it cannot be.
struct NutrientsPlace: View {
    let load: NutrientLoad
    var top: NutrientsCard.Top = .score
    var scoreOpens: Route? = nil
    let retry: () async -> Void
    let open: (Route) -> Void

    var body: some View {
        switch load {
        case .ready(let payload): NutrientsCard(payload: payload, top: top, scoreOpens: scoreOpens, open: open)
        case .loading: ProgressView().tint(HomeTheme.day.green).frame(maxWidth: .infinity, minHeight: 120)
        case .failed:
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "nutrients.failed", defaultValue: "The nutrients couldn't be read just now.")).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
                Button { Task { await retry() } } label: {
                    Text(String(localized: "action.tryAgain", defaultValue: "Try again")).font(FATypography.sans(15, .semibold, relativeTo: .callout)).foregroundStyle(HomeTheme.day.green)
                        .frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct PageScrollKey: EnvironmentKey {
    static var defaultValue: ScrollViewProxy? { nil }
}

extension EnvironmentValues {
    /// The page's own scroll, for a part of it that opens and closes.
    var pageScroll: ScrollViewProxy? {
        get { self[PageScrollKey.self] }
        set { self[PageScrollKey.self] = newValue }
    }
}
