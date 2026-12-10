import SwiftUI

/// Continuous 0–100 slider, higher = better: red (left) → green (right) veil, a 5-word state
/// translation above the bar, the score on the right. The thumb carries the FunctionAlps orb (`FAOrbMark`, flowing) in the state's
/// colour — red, orange, yellow, purple, blue, green as the value moves (owner, 2026-10-12: the logo, not mountains; 2026-11-10: the warm side yellow → orange → red, red only when really low, the yellow's text a deeper gold so it reads). Untouched = NO thumb and "Tap to rate": a thumb parked
/// at centre read as an answer, members left it there, tapped Save and nothing was recorded (2026-09-28).
struct FunctionalSliderView: View {
    let spec: SliderSpec
    @Binding var value: Double?
    @State private var dragging = false

    /// Green · blue · purple · yellow · orange · red, by `CheckinEngine.stateColorStep` (owner, 2026-11-10).
    static let ramp: [Color] = [Color(hex: 0x4A8A5C), Color(hex: 0x4F86C6), Color(hex: 0x8E7CC3), Color(hex: 0xE0B12A), Color(hex: 0xE07A2E), Color(hex: 0xD2463A)]
    /// The same steps for TEXT (the word, the score): the yellow deepened to a gold that reads on the glass —
    /// the bright yellow couldn't be read (owner, 2026-11-10).
    static let rampText: [Color] = [Color(hex: 0x4A8A5C), Color(hex: 0x4F86C6), Color(hex: 0x8E7CC3), Color(hex: 0xA97C07), Color(hex: 0xD2651E), Color(hex: 0xD2463A)]
    private static let grey = Color(hex: 0x9CA3AF)

    /// The fill colour of a 0–100 read.
    static func color(for v: Double) -> Color { ramp[CheckinEngine.stateColorStep(v)] }
    /// The text colour of a 0–100 read.
    static func textColor(for v: Double) -> Color { rampText[CheckinEngine.stateColorStep(v)] }

    private var color: Color {
        guard let value else { return Self.grey }
        return Self.color(for: value)
    }
    private var textColor: Color {
        guard let value else { return Self.grey }
        return Self.textColor(for: value)
    }
    private var word: String? {
        guard let value else { return nil }
        let idx = Int((min(100, max(0, value)) / 100 * 4).rounded())
        return spec.words.indices.contains(idx) ? spec.words[idx] : nil
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack {
                Text(spec.label).font(FATypography.callout).foregroundStyle(FAColor.ink)
                Spacer()
                Text(value.map { "\(Int($0))" } ?? "·")
                    .font(FATypography.headline)
                    .foregroundStyle(value == nil ? FAColor.inkMuted : textColor)
                    .monospacedDigit()
            }
            Text(word ?? String(localized: "checkin.slider.tapToRate", defaultValue: "Tap to rate"))
                .font(FATypography.label)
                .foregroundStyle(word == nil ? FAColor.inkMuted : textColor)
            GeometryReader { geo in
                let width = geo.size.width
                let pos = CGFloat(min(100, max(0, value ?? 50))) / 100 * width
                let trackH: CGFloat = dragging ? 13 : 9
                let thumb: CGFloat = dragging ? 33 : 24
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(colors: Self.ramp.reversed().map { $0.opacity(0.33) }, startPoint: .leading, endPoint: .trailing))
                        .frame(height: trackH)
                    if value != nil {
                        Capsule().fill(color).frame(width: max(trackH, pos), height: trackH)
                    }
                    if value != nil {
                        ZStack {
                            Circle().fill(FAColor.cream)
                            Circle().strokeBorder(color, lineWidth: 1.5)
                            FAOrbMark(size: thumb * 0.74, tone: .color(textColor))
                        }
                        .frame(width: thumb, height: thumb)
                        .shadow(color: .black.opacity(0.15), radius: 3, y: 1)
                        .offset(x: pos - thumb / 2)
                    }
                }
                .frame(height: 38)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            dragging = true
                            let fraction = Double(g.location.x) / Double(width)
                            let next: Double = min(100, max(0, fraction * 100))
                            value = next.rounded()
                        }
                        .onEnded { _ in dragging = false }
                )
            }
            .frame(height: 38)
            .animation(.easeOut(duration: 0.12), value: dragging)
            HStack {
                Text(spec.lowLabel).font(FATypography.caption).foregroundStyle(Self.ramp[5])
                Spacer()
                Text(spec.highLabel).font(FATypography.caption).foregroundStyle(Self.ramp[0])
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spec.label)
        .accessibilityValue(value.map { "\(Int($0)) \(word ?? "")" } ?? String(localized: "marker.none", defaultValue: "not recorded"))
        .accessibilityAdjustableAction { direction in
            let current = value ?? 50
            value = direction == .increment ? min(100, current + 5) : max(0, current - 5)
        }
    }
}
