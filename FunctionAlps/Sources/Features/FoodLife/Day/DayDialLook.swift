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

/// One bar as it is drawn. Two of them mix, so a changed day glides instead of jumping.
struct DialMark: Equatable, Sendable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double
    /// A share of the radius.
    var length: Double
    /// Points on the 290 point ring of the mockup.
    var width: Double
    var breath: Double
    /// The meal's dot inside the ring, 0 to 1.
    var dot: Double

    func color(_ opacity: Double) -> Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: opacity) }

    static let blank: [DialMark] = Array(repeating: DialMark(red: 1, green: 1, blue: 1, alpha: 0, length: 0, width: 1.8, breath: 0, dot: 0), count: DialMath.count)

    static func all(_ day: DialDay, selected: DialKind?) -> [DialMark] {
        day.bars.indices.map { mark(day, at: $0, selected: selected) }
    }

    private static func mark(_ day: DialDay, at i: Int, selected: DialKind?) -> DialMark {
        let bar = day.bars[i]
        var tone = DialTint.rgb(bar.kind)
        if bar.kind == .digesting {
            // Digestion fades into what lies under it.
            let under = DialTint.rgb(bar.working ? .work : .awake)
            let share = 0.25 + 0.75 * bar.digestion
            let full = tone
            tone.r = under.r + (full.r - under.r) * share
            tone.g = under.g + (full.g - under.g) * share
            tone.b = under.b + (full.b - under.b) * share
        }
        var alpha: Double
        switch bar.kind {
        case .sleep: alpha = 0.95
        case .awake: alpha = 0.66
        case .work: alpha = 0.92
        case .digesting: alpha = 0.72 + 0.26 * bar.digestion
        case .meal, .training: alpha = 1
        }
        var length = DialMath.length(bar)
        if let selected {
            if day.shows(selected, at: i) { alpha = 1; length *= 1.12 } else { alpha *= 0.24 }
        }
        let starts = bar.kind == .meal && day.bars[(i + DialMath.count - 1) % DialMath.count].kind != .meal
        var width: Double = 1.9
        if bar.kind == .meal { width = 2.5 }
        if bar.kind == .training { width = 3 }
        let breath: Double = bar.kind == .training ? 0.09 : 0.05
        return DialMark(red: tone.r, green: tone.g, blue: tone.b, alpha: alpha, length: length, width: width, breath: breath, dot: starts ? 1 : 0)
    }

    static func mix(_ a: DialMark, _ b: DialMark, _ share: Double) -> DialMark {
        func m(_ x: Double, _ y: Double) -> Double { x + (y - x) * share }
        return DialMark(red: m(a.red, b.red), green: m(a.green, b.green), blue: m(a.blue, b.blue), alpha: m(a.alpha, b.alpha),
                        length: m(a.length, b.length), width: m(a.width, b.width), breath: m(a.breath, b.breath), dot: m(a.dot, b.dot))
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
        let bar = DialDay.Bar(kind: kind, working: kind == .work, asleep: kind == .sleep, digestion: 1)
        return HStack(spacing: 7) {
            // The mark keeps the bar's own length, as on the dial.
            Capsule().fill(onDeep ? DialTint.color(kind) : DialTint.ink(kind))
                .frame(width: kind == .training ? 4 : 3, height: 4 + CGFloat(DialMath.length(bar)) * 72)
                .frame(height: 24)
            Text(DialWords.kind(kind)).font(FATypography.sans(14, relativeTo: .subheadline))
            Text(DialWords.amount(kind, day)).font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).monospacedDigit()
        }
        .foregroundStyle(onDeep ? Color.white : HomeTheme.day.ink)
        .padding(.horizontal, 9)
        .frame(minHeight: 44)
    }
}
