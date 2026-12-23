import SwiftUI

// The food pages in Home's language (approved Home, 2026-12-22): one card of moving colour per page, thin lines, soft white
// panes on a cream sheet. Every food screen takes its colours and pieces from here, so they stay one family.

/// The colour of each thing we count, everywhere in the app: carbs blue, fats yellow (owner, 2026-12-22).
enum FuelTint: Sendable, Equatable {
    case kcal, protein, carbs, fat, fibre, micros
    case vitamins, minerals, fattyAcids
    /// The groups the nutrient pages gained on 2026-12-23: amino acids green, carotenoids amber, the rest indigo.
    case aminoAcids, carotenoids, compounds

    /// The colour name the database sends with each nutrient group (`nb_nutrient_groups.tint`). An unknown name reads
    /// as micros, so a group added later still draws.
    init(groupTint: String) {
        switch groupTint {
        case "vitamins": self = .vitamins
        case "minerals": self = .minerals
        case "aminoAcids": self = .aminoAcids
        case "fattyAcids", "omega": self = .fattyAcids
        case "carotenoids": self = .carotenoids
        case "compounds": self = .compounds
        case "carbs": self = .carbs
        case "fat": self = .fat
        case "fibre": self = .fibre
        case "kcal": self = .kcal
        default: self = .micros
        }
    }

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
        case .carbs: (0x1D4FC0, 0x3F8FEA, 0x9CCBFF, 0.65)
        case .fat: (0x856100, 0xF2C516, 0xFFE873, 0.6)
        case .fibre: (0x12806E, 0x4FAE6A, 0xC9CF5E, 0.6)
        // Starts violet: a short line must not read as the blue of carbs.
        case .micros: (0x5438C8, 0x9B5FE0, 0xD07BE8, 0.65)
        case .vitamins: (0x5B2FC4, 0xA06BF0, 0xE0A6F5, 0.6)
        case .minerals: (0x1B6E8C, 0x3FB6B8, 0xA6E3CF, 0.6)
        case .fattyAcids: (0xA8481A, 0xE8893A, 0xF9C596, 0.6)
        case .aminoAcids: (0x0E5A3C, 0x2E9E63, 0x9EE3B8, 0.6)
        case .carotenoids: (0x8A4A06, 0xE2941C, 0xFFD88A, 0.6)
        case .compounds: (0x332C8C, 0x6A4FC4, 0xC1A6F0, 0.6)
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
    /// The line on a moving colour. Protein's own light tone would melt into the orange of the calories.
    var onColour: Color { self == .protein ? Color(hex: 0xFFA6A8) : light }
}

/// One thin line, filled to `fraction`. The colour spans the whole line, so a short fill shows only its first tones.
struct FuelLine: View {
    let fraction: Double
    let tint: FuelTint
    var height: CGFloat = 6
    /// On a moving colour the line is the tint's light tone on a shaded track, so all of them read; on a light pane it keeps its gradient.
    var onDeep = true
    @State private var shown: Double = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(onDeep ? Color.black.opacity(0.26) : Color(hex: 0x1A1A16, opacity: 0.08))
                if fraction > 0 {
                    LinearGradient(stops: onDeep ? [Gradient.Stop(color: tint.onColour, location: 0)] : tint.stops, startPoint: .leading, endPoint: .trailing)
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

/// The light pane under the deep card: Home's white glass; on a page's own ground, the ground's glass.
struct FuelPane: ViewModifier {
    var radius: CGFloat = 26
    var padding: CGFloat = 20
    @Environment(\.livingPage) private var page

    func body(content: Content) -> some View {
        let padded = content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if page == nil {
            padded.modifier(HomeGlass(theme: .day, radius: radius)).contentShape(shape)
        } else {
            padded.groundPane(radius: radius).contentShape(shape)
        }
    }
}

extension View {
    func fuelPane(radius: CGFloat = 26, padding: CGFloat = 20) -> some View { modifier(FuelPane(radius: radius, padding: padding)) }

    /// The ground of every food page: the cream with its floating colours.
    func fuelSheet() -> some View {
        background {
            FloatGround().ignoresSafeArea()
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
