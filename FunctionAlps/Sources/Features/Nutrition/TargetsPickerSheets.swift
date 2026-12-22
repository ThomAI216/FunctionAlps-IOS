import SwiftUI

/// The Expo `WheelPickerSheet`: a single wheel over a stepped range, confirm or cancel.
struct WheelPickerSheet: View {
    let title: String
    let value: Double
    let range: ClosedRange<Double>
    let step: Double
    var unit: String = ""
    var format: ((Double) -> String)? = nil
    let onConfirm: (Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Double = 0

    private var values: [Double] {
        var out: [Double] = []
        var v = range.lowerBound
        while v <= range.upperBound + 0.0001 { out.append((v * 100).rounded() / 100); v += step }
        return out
    }

    private func label(_ v: Double) -> String {
        if let format { return format(v) }
        let n = v == v.rounded() ? "\(Int(v))" : String(format: "%.1f", v)
        return unit.isEmpty ? n : "\(n) \(unit)"
    }

    var body: some View {
        VStack(spacing: 8) {
            Capsule().fill(MacroPageStyle.hairline).frame(width: 40, height: 4).padding(.top, 10)
            Text(title).font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(HomeTheme.day.ink).padding(.top, 6)
            Picker(title, selection: $selection) {
                ForEach(values, id: \.self) { v in
                    Text(label(v)).font(FATypography.sans(17, .semibold, relativeTo: .body)).tag(v)
                }
            }
            .pickerStyle(.wheel)
            .frame(height: 180)
            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    Text(String(localized: "common.cancel", defaultValue: "Cancel")).font(FATypography.sans(14, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(Color(hex: 0x1A1A16, opacity: 0.05), in: Capsule()).overlay { Capsule().strokeBorder(MacroPageStyle.hairline, lineWidth: 1) }
                }
                .buttonStyle(.plain)
                Button { onConfirm(selection); dismiss() } label: {
                    Text(String(localized: "action.confirm", defaultValue: "Confirm")).font(FATypography.sans(14, .bold, relativeTo: .body)).foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 13).background(HomeTheme.day.button, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
        }
        .background(FAColor.warm)
        .presentationDetents([.height(340)])
        .presentationDragIndicator(.hidden)
        .onAppear { selection = values.min(by: { abs($0 - value) < abs($1 - value) }) ?? value }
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
        .background(FAColor.warm)
    }
}
