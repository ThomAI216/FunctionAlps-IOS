import SwiftUI

/// The dial's colours, bright on the deep moving grounds (owner, 2026-12-23): sleep violet, meals gold, movement orange, work blue,
/// free time green from a morning lime to an evening sea green.
enum DialTint {
    typealias RGB = (r: Double, g: Double, b: Double)

    static func rgb(_ kind: DialKind) -> RGB {
        switch kind {
        case .sleep: return hex(0xC3A6FF)
        case .awake: return free(0.5)
        case .work: return hex(0x80A6FF)
        case .training: return hex(0xFF8E46)
        case .meal: return hex(0xFFCE60)
        case .digesting: return hex(0xE6F08C)
        case .calm: return hex(0x6EF0E2)
        case .writing: return hex(0xFF9EC9)
        }
    }

    /// A short exercise snack or walk: a lighter orange.
    static var snack: RGB { hex(0xFFA860) }
    /// Free time that has passed: a pale grey-green.
    static var past: RGB { hex(0xC9D1CC) }

    /// Free time by the hour: 0 = waking up, 1 = bed.
    static func free(_ along: Double) -> RGB {
        let u: Double = min(1, max(0, along))
        let red: Double = (184 - 104 * u) / 255
        let green: Double = (240 - 18 * u) / 255
        let blue: Double = (120 + 58 * u) / 255
        return (red, green, blue)
    }

    /// The same families, dark enough to read on the cream sheet.
    static func ink(_ kind: DialKind) -> Color {
        switch kind {
        case .sleep: return Color(hex: 0x6B4BC4)
        case .awake: return Color(hex: 0x3F8050)
        case .work: return Color(hex: 0x3B63B8)
        case .training: return Color(hex: 0xC2560A)
        case .meal: return Color(hex: 0x946200)
        case .digesting: return Color(hex: 0x7C8420)
        case .calm: return Color(hex: 0x16857A)
        case .writing: return Color(hex: 0xC23D7B)
        }
    }

    static func color(_ kind: DialKind) -> Color {
        let c = rgb(kind)
        return Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: 1)
    }

    private static func hex(_ value: UInt32) -> RGB {
        (Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255)
    }
}

/// What each bar is, with its hours. With `selected` a tap lights only that kind on the dial; a second tap lights all again.
struct DialLegend: View {
    let day: DialDay
    private let selected: Binding<DialKind?>?
    private let onDeep: Bool

    init(day: DialDay, selected: Binding<DialKind?>? = nil, onDeep: Bool = true) {
        self.day = day
        self.selected = selected
        self.onDeep = onDeep
    }

    var body: some View {
        FuelFlow(spacing: 4) {
            // Digestion has no colour of its own on the ring: those hours are drawn as free time.
            ForEach(day.kinds.filter { $0 != .digesting }, id: \.self) { kind in entry(kind) }
        }
    }

    @ViewBuilder
    private func entry(_ kind: DialKind) -> some View {
        if let selected {
            let on = selected.wrappedValue == kind
            Button {
                selected.wrappedValue = on ? nil : kind
            } label: {
                label(kind).background(Color.white.opacity(on ? 0.2 : 0), in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .opacity(selected.wrappedValue == nil || on ? 1 : 0.6)
            .accessibilityLabel(DialWords.legend(kind, day))
            .accessibilityHint(String(localized: "life.dial.legendHint", defaultValue: "Lights only these hours on the dial"))
            .accessibilityAddTraits(on ? .isSelected : [])
        } else {
            label(kind)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(DialWords.legend(kind, day))
        }
    }

    private func label(_ kind: DialKind) -> some View {
        HStack(spacing: 7) {
            DialKey(kind: kind, onDeep: onDeep)
            Text(DialWords.name(kind, day)).font(FATypography.sans(14, relativeTo: .subheadline))
            Text(DialWords.amount(kind, day)).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).monospacedDigit()
        }
        .foregroundStyle(onDeep ? Color.white : HomeTheme.day.ink)
        .padding(.horizontal, 9)
        .frame(minHeight: 44)
    }
}

/// One bar of a kind beside its name. It keeps the bar's own length, as on the dial.
struct DialKey: View {
    let kind: DialKind
    var onDeep = true

    var body: some View {
        let bar = DialDay.Bar(kind: kind, working: kind == .work, asleep: kind == .sleep, digestion: 1)
        Capsule().fill(onDeep ? DialTint.color(kind) : DialTint.ink(kind))
            .frame(width: kind == .training ? 4 : 3, height: 4 + CGFloat(DialMath.length(bar)) * 72)
            .frame(height: 24)
            .accessibilityHidden(true)
    }
}
