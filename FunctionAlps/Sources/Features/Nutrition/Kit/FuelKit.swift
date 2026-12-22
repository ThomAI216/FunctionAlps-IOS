import SwiftUI

// The food pages in Home's language (approved Home, 2026-12-22): one deep card per page, thin gradient lines, soft white
// panes on a cream sheet. Every food screen takes its colours and pieces from here, so they stay one family.

/// The colour of each thing we count. The five first are the lines of Home's food card.
enum FuelTint: Sendable, Equatable {
    case kcal, protein, carbs, fat, fibre, micros
    case vitamins, minerals, fattyAcids

    /// The macro pages' keys: `kcal` · `protein` · `carbs` · `fat`.
    init(macroKey: String) {
        switch macroKey {
        case "protein": self = .protein
        case "carbs": self = .carbs
        case "fat": self = .fat
        case "fiber", "fibre": self = .fibre
        default: self = .kcal
        }
    }

    init(group: NutrientCatalog.GroupKey) {
        switch group {
        case .vitamins: self = .vitamins
        case .minerals: self = .minerals
        case .fattyAcids: self = .fattyAcids
        }
    }

    private var hexes: (UInt32, UInt32, UInt32, Double) {
        switch self {
        case .kcal: (0x1F7A4D, 0x7CC36A, 0xDDE58A, 0.6)
        case .protein: (0x9A2F78, 0xF4604A, 0xFF8A5C, 0.6)
        case .carbs: (0xDE5A12, 0xF9B62A, 0xFFD25A, 0.65)
        case .fat: (0x2B4FB8, 0x2FA0C4, 0x5CCBD0, 0.65)
        case .fibre: (0x12806E, 0x4FAE6A, 0xC9CF5E, 0.6)
        case .micros: (0x2C55CC, 0x9B5FE0, 0xD07BE8, 0.65)
        case .vitamins: (0x5B2FC4, 0xA06BF0, 0xE0A6F5, 0.6)
        case .minerals: (0x1B6E8C, 0x3FB6B8, 0xA6E3CF, 0.6)
        case .fattyAcids: (0xB4600F, 0xE9A62E, 0xFBE08A, 0.6)
        }
    }

    var stops: [Gradient.Stop] {
        let h = hexes
        return [.init(color: Color(hex: h.0), location: 0), .init(color: Color(hex: h.1), location: CGFloat(h.3)), .init(color: Color(hex: h.2), location: 1)]
    }

    /// The first tone: readable as text or a mark on the light panes.
    var deep: Color { Color(hex: hexes.0) }
    var main: Color { Color(hex: hexes.1) }
    /// The last tone: readable on the deep cards.
    var light: Color { Color(hex: hexes.2) }
}

/// One thin line, filled to `fraction`. The colour spans the whole line, so a short fill shows only its first tones.
struct FuelLine: View {
    let fraction: Double
    let tint: FuelTint
    var height: CGFloat = 6
    /// On a deep card the track is white glass, on a light pane a grey hairline.
    var onDeep = true
    @State private var shown: Double = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(onDeep ? Color.white.opacity(0.16) : Color(hex: 0x1A1A16, opacity: 0.08))
                if fraction > 0 {
                    LinearGradient(stops: tint.stops, startPoint: .leading, endPoint: .trailing)
                        .mask(alignment: .leading) { Capsule().frame(width: max(height, geo.size.width * CGFloat(min(1, fraction) * shown))) }
                }
            }
        }
        .frame(height: height)
        .mountFill($shown)
        .accessibilityHidden(true)
    }
}

/// The large ring of a page's main number.
struct FuelRing<Center: View>: View {
    let fraction: Double
    let tint: FuelTint
    var size: CGFloat = 148
    var lineWidth: CGFloat = 10
    var onDeep = true
    @ViewBuilder let center: Center
    @State private var shown: Double = 0

    var body: some View {
        let end = min(1, max(0, fraction)) * shown
        ZStack {
            Circle().stroke(onDeep ? Color.white.opacity(0.14) : Color(hex: 0x1A1A16, opacity: 0.08), lineWidth: lineWidth)
            if fraction > 0 {
                Circle().trim(from: 0, to: CGFloat(end))
                    .stroke(AngularGradient(stops: tint.stops, center: .center), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            center.padding(lineWidth + 6)
        }
        .padding(lineWidth / 2)
        .frame(width: size, height: size)
        .mountFill($shown, duration: 1.1)
    }
}

/// The deep card of a food page: Home's warm black, lit in the page's own colour.
struct FuelDeepCard: ViewModifier {
    let tint: FuelTint
    var radius: CGFloat = 36

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .foregroundStyle(Color.white)
            .background {
                ZStack {
                    LinearGradient(colors: [Color(hex: 0x1A1815), Color(hex: 0x2A2721)], startPoint: UnitPoint(x: 0, y: 0.2), endPoint: UnitPoint(x: 1, y: 0.8))
                    RadialGradient(colors: [tint.deep.opacity(0.75), tint.deep.opacity(0)], center: UnitPoint(x: 0.95, y: 0.05), startRadius: 0, endRadius: 300)
                    RadialGradient(colors: [tint.main.opacity(0.32), tint.main.opacity(0)], center: UnitPoint(x: 0.1, y: 1), startRadius: 0, endRadius: 260)
                }
                .allowsHitTesting(false)
            }
            .clipShape(shape)
            .contentShape(shape)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.34), Color.white.opacity(0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}

/// The light pane under the deep card: Home's white glass.
struct FuelPane: ViewModifier {
    var radius: CGFloat = 26
    var padding: CGFloat = 20

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(HomeGlass(theme: .day, radius: radius))
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension View {
    func fuelDeep(_ tint: FuelTint, radius: CGFloat = 36) -> some View { modifier(FuelDeepCard(tint: tint, radius: radius)) }
    func fuelPane(radius: CGFloat = 26, padding: CGFloat = 20) -> some View { modifier(FuelPane(radius: radius, padding: padding)) }

    /// The ground of every food page: the cream-to-sage sheet Home stands on.
    func fuelSheet() -> some View {
        background {
            LinearGradient(colors: [HomeTheme.day.sheetTop, HomeTheme.day.sheetBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
        }
    }
}

/// A pushed food page's top: back, the title, one optional action.
struct FuelHeader: View {
    let title: String
    var trailingSymbol: String? = nil
    var trailingLabel: String = ""
    var onTrailing: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: 8) {
            circle("chevron.left", label: String(localized: "action.back", defaultValue: "Go back")) { dismiss() }
            Text(title).font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink)
                .lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
            if let trailingSymbol, let onTrailing {
                circle(trailingSymbol, label: trailingLabel, action: onTrailing)
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func circle(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold)).foregroundStyle(HomeTheme.day.ink)
                .frame(width: 44, height: 44)
                .background(HomeTheme.day.chip, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// A section's title on the sheet: sentence case, never capitals.
struct FuelSectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(FATypography.sans(20, .semibold, relativeTo: .title3)).tracking(-0.2).foregroundStyle(HomeTheme.day.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}
