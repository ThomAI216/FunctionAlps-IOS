import SwiftUI

/// The dial's colours: a warm family that stays bright on the deep moving ground.
enum DialTint {
    typealias RGB = (r: Double, g: Double, b: Double)

    static func rgb(_ kind: DialKind) -> RGB {
        switch kind {
        case .sleep: return hex(0xC3A6FF)
        case .awake: return hex(0xF3F4EC)
        case .work: return hex(0xBFDCFF)
        case .training: return hex(0xFF9D42)
        case .meal: return hex(0xA5F07C)
        case .digesting: return hex(0xE6F08C)
        case .calm: return hex(0x6EF0E2)
        case .writing: return hex(0xFF9EC9)
        }
    }

    /// The same families, dark enough to read on the cream sheet.
    static func ink(_ kind: DialKind) -> Color {
        switch kind {
        case .sleep: return Color(hex: 0x6B4BC4)
        case .awake: return Color(hex: 0x8A8F86)
        case .work: return Color(hex: 0x3F6FA8)
        case .training: return Color(hex: 0xD9640F)
        case .meal: return Color(hex: 0x3E8A2E)
        case .digesting: return Color(hex: 0x9AA32A)
        case .calm: return Color(hex: 0x1E9E92)
        case .writing: return Color(hex: 0xCF4A86)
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
            ForEach(day.kinds, id: \.self) { kind in entry(kind) }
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
