import SwiftUI

// The page of the approved food mockups (2026-12-22): a colour that moves slowly behind the title and the page's one drawing,
// then the cream sheet sliding over it. Every page of "Food that fits your life" and the number pages stand on it.

/// The moving colour. `FuelGround` fills whatever holds it; it rests with Reduce Motion, off screen and in the background.
struct FuelGround: View {
    enum Look: Sendable, Equatable { case protein, carbs, fat, fibre, kcal, micros, vitamins, minerals, fattyAcids, green, night, energy, sun, targets, foodDay, drinks, supplements, fatsFilm, digest, walk, focus, sport, indigo, violet, aminoAcids, carotenoids, compounds, mealMorning, mealNoon, mealSnack, mealEvening }
    let look: Look
    @State private var drift = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ look: Look) { self.look = look }

    init(tint: FuelTint) {
        switch tint {
        case .kcal: look = .kcal
        case .protein: look = .protein
        case .carbs: look = .carbs
        case .fat: look = .fat
        case .fibre: look = .fibre
        case .micros: look = .micros
        case .vitamins: look = .vitamins
        case .minerals: look = .minerals
        case .fattyAcids: look = .fattyAcids
        case .aminoAcids: look = .aminoAcids
        case .carotenoids: look = .carotenoids
        case .compounds: look = .compounds
        }
    }

    private struct Glow { let color: UInt32; let alpha: Double; let x: Double; let y: Double; let w: Double; let h: Double }

    /// Carbs are blue and fats yellow; energy is green melting into orange (owner, 2026-12-22). White text stands on all of them, so the
    /// yellow is a deep gold and the bright glows stay away from where words sit.
    /// Not private: the nutrient card paints each group's band with its own ground, so the card and the group's page are
    /// the same colour. Every one of them is dark enough for white words (checked, 2026-12-23).
    var base: [Gradient.Stop] {
        func stops(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32, _ p: CGFloat, _ q: CGFloat) -> [Gradient.Stop] {
            [.init(color: Color(hex: a), location: 0), .init(color: Color(hex: b), location: p), .init(color: Color(hex: c), location: q), .init(color: Color(hex: d), location: 1)]
        }
        switch look {
        case .protein: return stops(0x571450, 0x93286A, 0xC9434F, 0xDB6248, 0.36, 0.74)
        case .carbs: return stops(0x15348C, 0x1C52B4, 0x1E6AC4, 0x2276C2, 0.4, 0.76)
        case .fat: return stops(0x7C5600, 0x8E6700, 0x966D00, 0x8A6A04, 0.4, 0.76)
        case .fibre: return stops(0x0E4A45, 0x176651, 0x2F8052, 0x5B8A3C, 0.4, 0.74)
        case .kcal: return stops(0x0E6A50, 0x27804A, 0x99641A, 0xC2520E, 0.36, 0.7)
        case .micros: return stops(0x1C2F8C, 0x46379F, 0x7A47BC, 0x9A5AC6, 0.4, 0.76)
        case .vitamins: return stops(0x381787, 0x5B2BB0, 0x8648C8, 0xA45FCF, 0.4, 0.76)
        case .minerals: return stops(0x0E3F58, 0x15627A, 0x1F8088, 0x3A8F82, 0.42, 0.78)
        case .fattyAcids: return stops(0x6A2A0C, 0x8C3F10, 0xA65318, 0x984A12, 0.42, 0.78)
        // The three groups the food pages gained on 2026-12-23: amino acids deep jade, carotenoids saffron, the other
        // compounds indigo into plum. Each one holds white text at better than 4.5:1 along its whole run.
        case .aminoAcids: return stops(0x06382A, 0x0C5338, 0x156B42, 0x24804C, 0.4, 0.76)
        case .carotenoids: return stops(0x5E3204, 0x7C4508, 0x95560C, 0xA46412, 0.42, 0.78)
        case .compounds: return stops(0x251866, 0x362489, 0x4C339C, 0x5F3F9E, 0.4, 0.76)
        case .green: return stops(0x173F3A, 0x1B4939, 0x1F5138, 0x37714A, 0.3, 0.55)
        case .night: return stops(0x16133F, 0x2A2266, 0x47358C, 0x5C4AA0, 0.4, 0.76)
        // The Library's energy: almost yellow at the top, where the drawing is; deeper where the words stand.
        case .sun: return stops(0xB88400, 0xAE7B00, 0x9A6B00, 0x855B00, 0.36, 0.72)
        case .energy: return stops(0x1C2434, 0x4A3440, 0x9C4A24, 0xC4622A, 0.36, 0.8)
        // My targets has its own petrol, so it never reads as Today (owner, 2026-12-23).
        case .targets: return stops(0x0A4358, 0x126277, 0x20798A, 0x2F8A8C, 0.42, 0.76)
        // The food day: deep green for the coloured lines to stand on, the orange of the calories only at its foot.
        case .foodDay: return stops(0x0C4F48, 0x12604A, 0x2C6A3E, 0x8A5A1E, 0.4, 0.72)
        // Deep enough for the small coloured words of the drinks page (2026-12-25).
        case .drinks: return stops(0x094F69, 0x0A5C72, 0x0B6575, 0x0C6A76, 0.4, 0.76)
        // Sapphire to cyan: blue beside the food page's green, and neither carbs' royal blue nor the minerals' teal.
        case .supplements: return stops(0x0A3459, 0x0C5784, 0x0D719A, 0x117CA2, 0.42, 0.8)
        // The two films about fats fill the screen, where the deep gold of the page reads brown: saffron, melting into orange under the words.
        case .fatsFilm: return stops(0xA24E00, 0xB67A00, 0xB25A00, 0xB84A00, 0.36, 0.66)
        // The moments of the day (owner, 2026-12-23): after a meal, a walk, work, sport, a quiet moment, the night.
        // The day as one long gradient (owner, 2026-12-23): green into orange while it digests, orange into blue on the walk, then blue.
        case .digest: return stops(0x0E5238, 0x2F6B2E, 0x9A6410, 0xBC5010, 0.38, 0.74)
        case .walk: return stops(0xB04410, 0x9A3A34, 0x4A3A78, 0x1C4E96, 0.34, 0.68)
        case .focus: return stops(0x102A6E, 0x1A429E, 0x2458B8, 0x2E68BE, 0.4, 0.76)
        case .sport: return stops(0x6E2A08, 0x97400A, 0xB45410, 0xB26410, 0.4, 0.76)
        case .indigo: return stops(0x1B1660, 0x2C2689, 0x4038A2, 0x3C52A6, 0.4, 0.76)
        case .violet: return stops(0x2A1C76, 0x4B2A98, 0x723AA8, 0x96489C, 0.4, 0.76)
        // A meal card, by the hour it was eaten (owner, 2026-12-23). The second colour is the one its inks are measured against (`MealGround`).
        case .mealMorning: return stops(0x4E2C02, 0x6C4202, 0x6C4202, 0x7A5006, 0.56, 0.6)
        case .mealNoon: return stops(0x0E3B2C, 0x1F5A3C, 0x1F5A3C, 0x2F6B43, 0.56, 0.6)
        case .mealSnack: return stops(0x083E46, 0x0F5A62, 0x0F5A62, 0x1D6B6E, 0.56, 0.6)
        case .mealEvening: return stops(0x1A1C52, 0x2B2C78, 0x2B2C78, 0x48438F, 0.56, 0.6)
        }
    }

    private var glows: [Glow] {
        switch look {
        case .protein: [Glow(color: 0xFF9660, alpha: 0.6, x: 0.88, y: 0.9, w: 0.92, h: 1.04), Glow(color: 0x963CBE, alpha: 0.55, x: 0.14, y: 0.1, w: 0.92, h: 0.88)]
        case .carbs: [Glow(color: 0x6CC4FF, alpha: 0.36, x: 0.9, y: 0.48, w: 1, h: 0.66), Glow(color: 0x4A4FE6, alpha: 0.42, x: 0.1, y: 0.1, w: 0.92, h: 0.88)]
        case .fat: [Glow(color: 0xFFD62E, alpha: 0.26, x: 1, y: 0.47, w: 0.9, h: 0.62), Glow(color: 0x6A5200, alpha: 0.5, x: 0.1, y: 0.92, w: 1, h: 1)]
        case .fibre: [Glow(color: 0xCECE58, alpha: 0.5, x: 0.88, y: 0.92, w: 0.96, h: 0.92), Glow(color: 0x289696, alpha: 0.5, x: 0.12, y: 0.12, w: 0.96, h: 0.92)]
        case .kcal: [Glow(color: 0xFF9E36, alpha: 0.42, x: 1, y: 0.56, w: 0.84, h: 0.7), Glow(color: 0x2FB48A, alpha: 0.32, x: 0.06, y: 0.14, w: 0.9, h: 0.72), Glow(color: 0xA8C043, alpha: 0.16, x: 0.34, y: 0.46, w: 0.96, h: 0.6)]
        case .micros: [Glow(color: 0xE28CF0, alpha: 0.5, x: 0.88, y: 0.9, w: 0.96, h: 0.96), Glow(color: 0x3C78F0, alpha: 0.6, x: 0.1, y: 0.1, w: 0.92, h: 0.88)]
        case .vitamins: [Glow(color: 0xF0A0F0, alpha: 0.5, x: 0.88, y: 0.9, w: 0.96, h: 0.96), Glow(color: 0x5C4CF0, alpha: 0.55, x: 0.1, y: 0.1, w: 0.92, h: 0.88)]
        case .minerals: [Glow(color: 0x96E2C4, alpha: 0.45, x: 0.88, y: 0.9, w: 0.96, h: 0.96), Glow(color: 0x2C78BE, alpha: 0.5, x: 0.1, y: 0.1, w: 0.92, h: 0.88)]
        case .fattyAcids: [Glow(color: 0xF0A05A, alpha: 0.34, x: 0.86, y: 0.86, w: 0.96, h: 0.96), Glow(color: 0xBE3414, alpha: 0.45, x: 0.1, y: 0.1, w: 0.92, h: 0.88)]
        case .aminoAcids: [Glow(color: 0x7CD4A0, alpha: 0.34, x: 0.88, y: 0.9, w: 0.96, h: 0.96), Glow(color: 0x16806C, alpha: 0.42, x: 0.1, y: 0.1, w: 0.92, h: 0.88)]
        case .carotenoids: [Glow(color: 0xFFB43C, alpha: 0.3, x: 0.88, y: 0.9, w: 0.96, h: 0.96), Glow(color: 0xA8440A, alpha: 0.4, x: 0.1, y: 0.1, w: 0.92, h: 0.88)]
        case .compounds: [Glow(color: 0xB48CF0, alpha: 0.34, x: 0.88, y: 0.9, w: 0.96, h: 0.96), Glow(color: 0x2E2AAE, alpha: 0.45, x: 0.1, y: 0.1, w: 0.92, h: 0.88)]
        case .green: [Glow(color: 0x96C478, alpha: 0.55, x: 0.88, y: 0.96, w: 0.92, h: 1.2), Glow(color: 0x3C8C8C, alpha: 0.45, x: 0.14, y: 0.08, w: 1, h: 1.2)]
        case .night: [Glow(color: 0x9C7BE8, alpha: 0.5, x: 0.88, y: 0.92, w: 0.96, h: 0.96), Glow(color: 0x3A4CC0, alpha: 0.5, x: 0.1, y: 0.08, w: 0.92, h: 0.88)]
        case .sun: [Glow(color: 0xFFDC32, alpha: 0.85, x: 0.98, y: 0.3, w: 1.05, h: 0.82), Glow(color: 0xF08A1C, alpha: 0.35, x: 0.06, y: 0.96, w: 0.9, h: 0.6)]
        case .energy: [Glow(color: 0xF4742C, alpha: 0.6, x: 0.9, y: 0.92, w: 0.96, h: 1.1), Glow(color: 0x6078AA, alpha: 0.5, x: 0.3, y: 0, w: 1, h: 1)]
        case .targets: [Glow(color: 0xFFC48C, alpha: 0.36, x: 1, y: 0.96, w: 0.9, h: 0.7), Glow(color: 0x2C8CCB, alpha: 0.42, x: 0.08, y: 0.1, w: 0.92, h: 0.88)]
        case .foodDay: [Glow(color: 0xFF8A2E, alpha: 0.4, x: 0.96, y: 1, w: 0.9, h: 0.55), Glow(color: 0x2FB4A0, alpha: 0.34, x: 0.08, y: 0.1, w: 0.9, h: 0.72)]
        case .drinks: [Glow(color: 0x3FB4B4, alpha: 0.2, x: 0.92, y: 0.46, w: 0.96, h: 0.6), Glow(color: 0x157FA0, alpha: 0.3, x: 0.1, y: 0.06, w: 0.92, h: 0.5)]
        case .supplements: [Glow(color: 0x5FE0F0, alpha: 0.2, x: 0.9, y: 0.9, w: 0.96, h: 0.96), Glow(color: 0x1F7CCB, alpha: 0.42, x: 0.1, y: 0.08, w: 0.92, h: 0.88)]
        case .fatsFilm: [Glow(color: 0xFFD02A, alpha: 0.17, x: 0.94, y: 0.33, w: 0.86, h: 0.46), Glow(color: 0xF0401C, alpha: 0.2, x: 0.04, y: 1, w: 0.9, h: 0.44)]
        case .digest: [Glow(color: 0xFF9030, alpha: 0.5, x: 0.92, y: 0.9, w: 0.96, h: 0.96), Glow(color: 0x2FAA6A, alpha: 0.42, x: 0.08, y: 0.1, w: 0.92, h: 0.88)]
        case .walk: [Glow(color: 0x3C8CE6, alpha: 0.5, x: 0.9, y: 0.92, w: 0.96, h: 0.92), Glow(color: 0xFF7A2A, alpha: 0.5, x: 0.1, y: 0.06, w: 0.96, h: 0.84)]
        case .focus: [Glow(color: 0x62B4FF, alpha: 0.34, x: 0.9, y: 0.7, w: 1, h: 0.8), Glow(color: 0x3B3FD0, alpha: 0.42, x: 0.1, y: 0.1, w: 0.92, h: 0.88)]
        case .sport: [Glow(color: 0xFF9A30, alpha: 0.46, x: 0.94, y: 0.88, w: 0.96, h: 0.96), Glow(color: 0x8A1E0A, alpha: 0.45, x: 0.08, y: 0.08, w: 0.92, h: 0.88)]
        case .indigo: [Glow(color: 0x5AD0E0, alpha: 0.28, x: 0.9, y: 0.92, w: 0.96, h: 0.96), Glow(color: 0x7A4CD8, alpha: 0.42, x: 0.1, y: 0.1, w: 0.92, h: 0.88)]
        case .violet: [Glow(color: 0xD878C8, alpha: 0.45, x: 0.88, y: 0.92, w: 0.96, h: 0.96), Glow(color: 0x2E3CB0, alpha: 0.5, x: 0.1, y: 0.08, w: 0.92, h: 0.88)]
        case .mealMorning: [Glow(color: 0xCE9420, alpha: 0.4, x: 0.88, y: 0.08, w: 1, h: 0.92), Glow(color: 0x82380A, alpha: 0.5, x: 0.08, y: 0.96, w: 1.04, h: 0.96)]
        case .mealNoon: [Glow(color: 0x3C9678, alpha: 0.45, x: 0.88, y: 0.08, w: 1, h: 0.92), Glow(color: 0x78A04A, alpha: 0.35, x: 0.08, y: 0.96, w: 1.04, h: 0.96)]
        case .mealSnack: [Glow(color: 0x3CAAB4, alpha: 0.4, x: 0.88, y: 0.08, w: 1, h: 0.92), Glow(color: 0x285A96, alpha: 0.45, x: 0.08, y: 0.96, w: 1.04, h: 0.96)]
        case .mealEvening: [Glow(color: 0x5A64D2, alpha: 0.5, x: 0.88, y: 0.08, w: 1, h: 0.92), Glow(color: 0x8C4696, alpha: 0.4, x: 0.08, y: 0.96, w: 1.04, h: 0.96)]
        }
    }

    /// Straight down on a page; a meal card is lit from its far corner.
    private var ends: (from: UnitPoint, to: UnitPoint) {
        switch look {
        case .mealMorning, .mealNoon, .mealSnack, .mealEvening: (UnitPoint(x: 0.24, y: -0.2), UnitPoint(x: 0.76, y: 1.2))
        default: (UnitPoint(x: 0.45, y: 0), UnitPoint(x: 0.55, y: 1))
        }
    }

    var body: some View {
        LinearGradient(stops: base, startPoint: ends.from, endPoint: ends.to)
            .overlay {
                GeometryReader { geo in
                    ForEach(Array(glows.enumerated()), id: \.offset) { index, glow in
                        spot(glow, index: index, size: geo.size)
                    }
                }
            }
            .clipped()
            // Clipped glows still take touches: they must never cover what stands on them.
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 15).repeatForever(autoreverses: true)) { drift = true }
            }
    }

    private func spot(_ glow: Glow, index: Int, size: CGSize) -> some View {
        let way: CGFloat = index == 0 ? 1 : -1
        let move: CGFloat = drift ? 0.05 : -0.04
        return EllipticalGradient(colors: [Color(hex: glow.color, opacity: glow.alpha), Color(hex: glow.color, opacity: 0)], center: .center)
            .frame(width: size.width * CGFloat(glow.w), height: size.height * CGFloat(glow.h))
            .scaleEffect(drift ? 1.08 : 1)
            .position(x: size.width * (CGFloat(glow.x) + move * way), y: size.height * (CGFloat(glow.y) + move * way))
    }
}

/// A pushed food page: the moving colour with back, the serif title and `hero` (white on the colour), then `sheet` on cream.
/// It scrolls as one page and leaves room for the tab bar. `backLabel` names the page behind.
struct FuelScene<Hero: View, Sheet: View>: View {
    let title: String
    let look: FuelGround.Look
    var backLabel: String? = nil
    /// Room kept at the bottom, for a page with its own fixed bar.
    var bottom: CGFloat = FASpacing.navBarClearance
    /// The hero writes the title itself, where the page's drawing stands above it.
    var titleInHero = false
    /// The kitchen's picture behind the top, in place of `look`.
    var kitchen = false
    @ViewBuilder let hero: Hero
    @ViewBuilder let sheet: Sheet
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    top
                    VStack(alignment: .leading, spacing: 28) {
                        sheet
                        Color.clear.frame(height: 1).id(FuelSceneAnchor.bottom)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 28)
                    .padding(.bottom, bottom)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background { FloatGround().clipShape(UnevenRoundedRectangle(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous)) }
                    .reportsUnderClock()
                    .padding(.top, -36)
                }
                .steadyWidth()
                .environment(\.pageScroll, proxy)
            }
            .scrollDismissesKeyboard(.interactively)
            .ignoresSafeArea(edges: .top)
            #if DEBUG
            .task { await Showcase.scrollScene(proxy) }
            #endif
        }
        .clockVeil()
        // The sheet's cream goes on under a short page.
        .background(HomeTheme.day.sheetTop.ignoresSafeArea())
        .foregroundStyle(HomeTheme.day.ink)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var top: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { dismiss() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left").font(.system(size: 16, weight: .semibold))
                    if let backLabel { Text(backLabel).font(FATypography.sans(16, .medium, relativeTo: .body)).lineLimit(1) }
                }
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "action.back", defaultValue: "Go back"))
            if !titleInHero {
                Text(title).font(FATypography.display(36, relativeTo: .largeTitle))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
            }
            hero
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20)
        .padding(.top, 56)
        .padding(.bottom, 60)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { Group { if kitchen { KitchenGround() } else { FuelGround(look) } }.stretchesOnPull() }
    }
}

enum FuelSceneAnchor { static let bottom = "fuel-scene-bottom" }

/// A section's heading on the sheet, in the serif of the mockups.
struct FuelHeading: View {
    let text: String
    @Environment(\.groundInk) private var ground
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(FATypography.display(ground.onDark ? 27 : 25, relativeTo: .title2)).foregroundStyle(ground.ink)
            .groundShade()
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, ground.inset)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A big thin number with its unit.
struct FuelNumber: View {
    let value: String
    var unit: String? = nil
    var size: CGFloat = 56

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value).font(.system(size: size, weight: .light)).tracking(-1.5).monospacedDigit().contentTransition(.numericText())
            if let unit { Text(unit).font(FATypography.sans(max(13, size * 0.3), relativeTo: .body)) }
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .accessibilityElement(children: .combine)
    }
}

/// The one main action of a page.
struct FuelButton: View {
    let title: String
    var busy = false
    /// White on a colour ground, green on the sheet.
    var onDeep = false
    let action: () -> Void
    @Environment(\.groundInk) private var ground

    private var white: Bool { onDeep || ground.onDark }

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title).font(FATypography.sans(17, .semibold, relativeTo: .headline)).opacity(busy ? 0 : 1).multilineTextAlignment(.center)
                if busy { ProgressView().tint(white ? HomeTheme.day.ink : Color.white) }
            }
            .foregroundStyle(white ? HomeTheme.day.ink : Color.white)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(white ? Color.white : HomeTheme.day.button, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(busy)
    }
}

/// A choice pill: filled when chosen, and said so to VoiceOver.
struct FuelChip: View {
    let title: String
    var on = false
    var onDeep = false
    /// A short word in a fixed row: it never breaks, so the row can tell that it needs another line.
    var oneLine = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(15, on ? .semibold : .medium, relativeTo: .subheadline))
                .fixedSize(horizontal: oneLine, vertical: false)
                .foregroundStyle(ink)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(ground, in: Capsule())
                .overlay { Capsule().strokeBorder(onDeep ? Color.white.opacity(0.35) : HomeTheme.day.green.opacity(on ? 0 : 0.22), lineWidth: 1) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var ink: Color { onDeep ? (on ? HomeTheme.day.ink : .white) : (on ? .white : HomeTheme.day.ink) }
    private var ground: Color { onDeep ? (on ? .white : Color.white.opacity(0.12)) : (on ? HomeTheme.day.button : Color.white.opacity(0.75)) }
}

/// Minus, the value, plus. The value is spoken with its label; swiping up and down changes it.
struct FuelStepper: View {
    let label: String
    let value: String
    var onDeep = false
    var canLess = true
    var canMore = true
    let less: () -> Void
    let more: () -> Void
    @Environment(\.groundInk) private var ground

    private var deep: Bool { onDeep || ground.onDark }

    var body: some View {
        HStack(spacing: 10) {
            button("minus", enabled: canLess, action: less)
            Text(value).font(.system(size: 24, weight: .light)).monospacedDigit().lineLimit(1).fixedSize().frame(minWidth: 62).contentTransition(.numericText())
            button("plus", enabled: canMore, action: more)
        }
        .foregroundStyle(deep ? Color.white : HomeTheme.day.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: if canMore { more() }
            case .decrement: if canLess { less() }
            @unknown default: break
            }
        }
    }

    private func button(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(Color.white.opacity(deep ? 0.16 : 0.85), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.4)
    }
}

/// Chips that wrap onto as many lines as they need.
struct FuelFlow: Layout {
    var spacing: CGFloat = 8
    /// Each row in the middle, under words that are centred.
    var centred = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let rows = place(width: width, subviews: subviews)
        return CGSize(width: proposal.width ?? rows.width, height: rows.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = place(width: bounds.width, subviews: subviews)
        let ends: [CGFloat: CGFloat] = centred ? Dictionary(grouping: rows.points.indices, by: { rows.points[$0].y }).mapValues { row in
            row.map { rows.points[$0].x + min(bounds.width, subviews[$0].sizeThatFits(.unspecified).width) }.max() ?? 0
        } : [:]
        for (index, point) in rows.points.enumerated() {
            let shift = ends[point.y].map { max(0, (bounds.width - $0) / 2) } ?? 0
            subviews[index].place(at: CGPoint(x: bounds.minX + shift + point.x, y: bounds.minY + point.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }

    private func place(width: CGFloat, subviews: Subviews) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var points: [CGPoint] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for view in subviews {
            let ideal = view.sizeThatFits(.unspecified)
            let size = ideal.width > width ? view.sizeThatFits(ProposedViewSize(width: width, height: nil)) : ideal
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            points.append(CGPoint(x: x, y: y))
            x += size.width + spacing
            widest = max(widest, x - spacing)
            line = max(line, size.height)
        }
        return (points, widest, y + line)
    }
}
