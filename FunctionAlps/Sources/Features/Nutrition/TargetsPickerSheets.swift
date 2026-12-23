import SwiftUI

/// The system's rolling wheel, the one hours turn on, for a list of amounts. Used on its own and inside `WheelPickerSheet`.
struct RollingWheel: View {
    let title: String
    let values: [Double]
    var height: CGFloat = 180
    let label: (Double) -> String
    @Binding var selection: Double

    var body: some View {
        Picker(title, selection: $selection) {
            ForEach(values, id: \.self) { v in
                Text(label(v)).font(FATypography.sans(17, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink).tag(v)
            }
        }
        .pickerStyle(.wheel)
        .labelsHidden()
        .frame(height: height)
        .clipped()
    }
}

/// The Expo `WheelPickerSheet`: a single wheel over a stepped range, confirm or cancel. Always light: the wheel took the phone's own
/// text colour, so in dark mode its values were white on this cream sheet and it looked empty (owner, 2026-12-22).
struct WheelPickerSheet: View {
    let title: String
    let step: Double
    var unit: String = ""
    let range: ClosedRange<Double>
    let onConfirm: (Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Double

    /// The wheel opens on the member's value: a selection that is not on it would leave the wheel where it is.
    init(title: String, value: Double, range: ClosedRange<Double>, step: Double, unit: String = "", onConfirm: @escaping (Double) -> Void) {
        self.title = title
        self.range = range
        self.step = step
        self.unit = unit
        self.onConfirm = onConfirm
        let steps: [Double] = Self.values(range, step: step)
        _selection = State(initialValue: steps.min(by: { abs($0 - value) < abs($1 - value) }) ?? value)
    }

    private static func values(_ range: ClosedRange<Double>, step: Double) -> [Double] {
        var out: [Double] = []
        var v = range.lowerBound
        while v <= range.upperBound + 0.0001 { out.append((v * 100).rounded() / 100); v += step }
        return out
    }

    private func label(_ v: Double) -> String {
        let n = v == v.rounded() ? "\(Int(v))" : String(format: "%.1f", v)
        return unit.isEmpty ? n : "\(n) \(unit)"
    }

    var body: some View {
        VStack(spacing: 8) {
            Capsule().fill(MacroPageStyle.hairline).frame(width: 40, height: 4).padding(.top, 10)
            Text(title).font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink).padding(.top, 6)
            RollingWheel(title: title, values: Self.values(range, step: step), label: label, selection: $selection)
            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    Text(String(localized: "common.cancel", defaultValue: "Cancel")).font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Color(hex: 0x1A1A16, opacity: 0.05), in: Capsule()).overlay { Capsule().strokeBorder(MacroPageStyle.hairline, lineWidth: 1) }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                Button { onConfirm(selection); dismiss() } label: {
                    Text(String(localized: "action.confirm", defaultValue: "Confirm")).font(FATypography.sans(15, .bold, relativeTo: .body)).foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity, minHeight: 48).background(HomeTheme.day.button, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .foregroundStyle(HomeTheme.day.ink)
        .presentationDetents([.height(340)])
        .presentationDragIndicator(.hidden)
        .presentationBackground(FAColor.warm)
        .environment(\.colorScheme, .light)
        .preferredColorScheme(.light)
    }
}

struct ActivityPickerSheet: View {
    let selected: ActivityLevel
    let onPick: (ActivityLevel) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(MacroPageStyle.hairline).frame(width: 40, height: 4).padding(.top, 10).padding(.bottom, 12)
            Text(String(localized: "targets.field.activity", defaultValue: "Activity Level")).font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink).padding(.bottom, 8)
            ForEach(Array(ActivityLevel.allCases.enumerated()), id: \.element.id) { index, level in
                Button { onPick(level) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(level.title).font(FATypography.sans(15, .bold, relativeTo: .body)).foregroundStyle(level == selected ? HomeTheme.day.green : HomeTheme.day.ink)
                            Text(level.body).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                        }
                        Spacer()
                        if level == selected { Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(HomeTheme.day.green) }
                    }
                    .padding(.vertical, 14)
                    .overlay(alignment: .bottom) { if index < ActivityLevel.allCases.count - 1 { Rectangle().fill(MacroPageStyle.hairline).frame(height: 1) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 24)
        .presentationBackground(FAColor.warm)
        .environment(\.colorScheme, .light)
        .preferredColorScheme(.light)
    }
}
