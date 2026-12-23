import SwiftUI

// What the meal (or the day) carried, read as a colour chart: one band per group of nutrients, each in its own colour,
// closed. Opening a band keeps its colour and grows it — a hairline, then one line per nutrient on the same ground, white
// words and numbers, each nutrient's own drawing at its left. Minerals are teal, vitamins violet, amino acids green,
// carotenoids amber, the other compounds indigo (owner, 2026-12-23).
//
// The percentages on the lines are of the published reference intakes the database sends; the micronutrient score above
// the card is built on the practice's own targets, which are not the same figures. Neither number is changed here: the
// card says what its own percentages are of, and the score's own note says what it is built on.

/// The colours of the bands: each one dark enough for white words along its whole run (checked, white at 100 % is better
/// than 6:1 and at 85 % better than 4.8:1 on every stop).
enum NutrientBandColours {
    static func stops(_ tint: FuelTint) -> [Gradient.Stop] {
        let hexes: (UInt32, UInt32, UInt32, UInt32) = {
            switch tint {
            case .vitamins: (0x381787, 0x5528A5, 0x733DB0, 0x8146B2)
            case .minerals: (0x0E3F58, 0x12566B, 0x176670, 0x1B6E66)
            case .fattyAcids: (0x6A2A0C, 0x80390E, 0x984C16, 0x8B4410)
            case .aminoAcids: (0x06382A, 0x0A4931, 0x125E3A, 0x1F7042)
            case .carotenoids: (0x5E3204, 0x6A3B06, 0x80490A, 0x8D550F)
            case .compounds: (0x251866, 0x362489, 0x4C339C, 0x5F3F9E)
            case .carbs: (0x15348C, 0x18469A, 0x195BA8, 0x1D65A6)
            case .fat: (0x7C5600, 0x7A5800, 0x805D00, 0x765B03)
            case .fibre: (0x0E4A45, 0x135745, 0x1E6543, 0x2E6E3F)
            case .kcal: (0x0E6A50, 0x227041, 0x7C5215, 0x9C420C)
            case .micros, .protein: (0x1C2F8C, 0x3E318F, 0x6D3FA9, 0x7F4AAC)
            }
        }()
        return [
            .init(color: Color(hex: hexes.0), location: 0),
            .init(color: Color(hex: hexes.1), location: 0.4),
            .init(color: Color(hex: hexes.2), location: 0.78),
            .init(color: Color(hex: hexes.3), location: 1),
        ]
    }
}

/// The drawing that stands for a whole group on its closed band.
enum NutrientGroupGlyph {
    static func key(for groupCode: String) -> String {
        switch groupCode {
        case "vitamin": "vitamin_c_mg"
        case "mineral": "magnesium_mg"
        case "amino_acid": "leucine_g"
        case "fatty_acid": "dha_g"
        case "carotenoid": "beta_carotene_mcg"
        case "other": "caffeine_mg"
        case "carbohydrate": "glucose_g"
        case "fat_class": "cholesterol_mg"
        case "fibre": "fiber_g"
        case "energy_macro": "energy_kcal"
        case "omega_metric": "omega6_omega3_ratio"
        default: "water_g"
        }
    }
}

struct NutrientGroupsCard: View {
    let payload: NutrientPayload
    /// Group codes to leave out: the meal page already shows the macros above this card.
    var hidden: Set<String> = []
    /// Opened at the start — the meal page opens none, the showcase opens one.
    var openAtFirst: Set<String> = []
    @State private var open: Set<String> = []
    @State private var started = false

    private var groups: [NutrientPayload.Group] {
        payload.groups.filter { !hidden.contains($0.code) }
    }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(groups) { group in
                NutrientBandView(group: group, isOpen: open.contains(group.code)) {
                    withAnimation(.easeInOut(duration: 0.28)) {
                        if open.contains(group.code) { open.remove(group.code) } else { open.insert(group.code) }
                    }
                }
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            open = openAtFirst
        }
    }
}

/// One band: closed it is the group's colour, its drawing, how many of it the meal measured, a white bar and a chevron.
/// Open it keeps the same colour and grows one line per nutrient.
struct NutrientBandView: View {
    let group: NutrientPayload.Group
    let isOpen: Bool
    let toggle: () -> Void

    private var tint: FuelTint { FuelTint(groupTint: group.tint) }

    private var countWord: String {
        String(localized: "meal.nutrients.band.count", defaultValue: "\(group.coverage.withData) of \(group.coverage.total)")
    }

    /// The bar is the share of the group the meal has numbers for — a count, not a health number.
    private var fraction: Double {
        group.coverage.total > 0 ? Double(group.coverage.withData) / Double(group.coverage.total) : 0
    }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: toggle) { head }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(group.name), \(countWord)")
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(isOpen
                    ? String(localized: "meal.nutrients.band.close", defaultValue: "Closes this group")
                    : String(localized: "meal.nutrients.band.open", defaultValue: "Opens every nutrient of this group"))
            if isOpen { panel }
        }
        .background(LinearGradient(stops: NutrientBandColours.stops(tint), startPoint: .leading, endPoint: .trailing))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var head: some View {
        HStack(spacing: 14) {
            NutrientGlyph(nutrientKey: NutrientGroupGlyph.key(for: group.code), lineScale: 1.1)
                .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .firstTextBaseline) {
                    Text(group.name)
                        .font(FATypography.sans(16, .medium))
                        .foregroundStyle(.white)
                    Spacer(minLength: 8)
                    Text(countWord)
                        .font(FATypography.sans(12))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.9))
                }
                MicroWhiteBar(fraction: fraction)
            }
            Image(systemName: "chevron.down")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .rotationEffect(.degrees(isOpen ? 180 : 0))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .contentShape(Rectangle())
    }

    private var panel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Rectangle()
                .fill(.white.opacity(0.35))
                .frame(height: 0.7)
                .padding(.horizontal, 16)
            if group.nutrients.contains(where: { $0.percent != nil }) {
                Text(String(localized: "meal.nutrients.ofWhat",
                            defaultValue: "The percentages are of the published daily reference intake."))
                    .font(FATypography.sans(11))
                    .foregroundStyle(.white.opacity(0.88))
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
            }
            ForEach(group.nutrients) { line in
                NutrientBandLine(line: line)
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 14)
        .transition(.opacity)
    }
}
