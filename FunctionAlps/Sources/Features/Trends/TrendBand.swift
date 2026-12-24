import SwiftUI

/// The days to look at and, close under them, the curve: one low band, straight on the page's ground, the same for the functional score at
/// the top of Trends and for a signal opened under its card (owner, 2026-12-24). No day is written under it; VoiceOver reads them all.
struct TrendBand: View {
    let line: TrendLine
    /// nil = the functional score.
    let kind: SignalKind?
    let window: TrendWindow
    let onWindow: (TrendWindow) -> Void
    /// Opened under its card: with the average of the chosen days at the right, what is to say about them under it, and a thinner curve
    /// (`TrendStack`). nil: the block at the top of the page, where the tide lies behind the curve.
    var said: [String]?

    @Environment(\.groundInk) private var ground
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The days are 44 points high to the finger and look half of that: what follows comes up under them.
    var body: some View {
        if let said {
            VStack(alignment: .trailing, spacing: 0) {
                head(opened: true)
                words(said).padding(.top, -TrendStack.under)
                if line.logged > 0 { curve(opened: true) }
            }
            .padding(.top, -TrendStack.air)
        } else {
            VStack(alignment: .leading, spacing: -8) {
                head(opened: false)
                curve(opened: false)
            }
        }
    }

    private func head(opened: Bool) -> some View {
        HStack(spacing: 8) {
            TrendWindowPicker(selection: window, onSelect: onWindow)
            if opened {
                Spacer(minLength: 0)
                average
            }
        }
        .groundShade()
        .padding(.horizontal, 26)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// Small, at the right under the average, over the free place under the days. Two sentences take a line each, one alone may take two.
    private func words(_ lines: [String]) -> some View {
        let most: Int? = typeSize.isAccessibilitySize ? nil : (lines.count > 1 ? 1 : 2)
        return VStack(alignment: .trailing, spacing: 0) {
            ForEach(lines, id: \.self) { Text($0).lineLimit(most).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true) }
        }
        .font(FATypography.sans(TrendStack.words, relativeTo: .footnote)).foregroundStyle(ground.muted)
        .multilineTextAlignment(.trailing)
        .groundShade()
        .padding(.horizontal, 26)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    /// VoiceOver has it with the curve.
    @ViewBuilder
    private var average: some View {
        if let text = line.average.map(line.averageText) {
            Text(String(localized: "trends.average.only", defaultValue: "Average \(text)"))
                .font(FATypography.sans(13, relativeTo: .subheadline)).monospacedDigit()
                .foregroundStyle(ground.muted)
                .contentTransition(.numericText())
                .lineLimit(1).minimumScaleFactor(0.75)
                .accessibilityHidden(true)
        }
    }

    private func curve(opened: Bool) -> some View {
        TrendLineChart(line: line, kind: kind, height: opened ? TrendStack.curve(line) : TrendsTop.curve, top: opened ? TrendStack.over : 30,
                       dated: false, low: opened)
            .background(alignment: .top) { if !opened { tide } }
            .allowsHitTesting(false)
            .overlay { spoken }
    }

    private var tide: some View {
        LivingTide(height: TrendsTop.tide).opacity(TrendsTop.behind).offset(y: -TrendsTop.shore)
    }

    private var spoken: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(kind.map(SignalText.title) ?? String(localized: "trends.score.name", defaultValue: "Functional Score"))
            .accessibilityValue(line.spoken)
    }
}

/// Behind what is opened straight on Trends' ground: a breath of the page's own navy, over the whole width, that comes and goes so slowly
/// that no shape shows. What is opened floats (owner, 2026-12-24): it is as faint as small words allow where the ground is at its lightest.
struct TrendDusk: View {
    nonisolated static let share: Double = 0.33
    /// How far it takes to come and to go, above and below what stands on it.
    nonisolated static let soft: CGFloat = 110
    /// The dark close around a coloured line, before it is blurred.
    nonisolated static let halo: Double = 0.6

    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(stops: Self.stops, startPoint: .top, endPoint: .bottom).frame(height: Self.soft)
            Self.tone(1)
            LinearGradient(stops: Self.stops, startPoint: .bottom, endPoint: .top).frame(height: Self.soft)
        }
        .padding(.vertical, -Self.soft)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func tone(_ part: Double) -> Color { Color(hex: LivingPage.trends.deepTone, opacity: share * part) }

    private static let stops: [Gradient.Stop] = (0...10).map { step in
        let t: Double = Double(step) / 10
        return Gradient.Stop(color: tone(LivingMath.smooth(0, 1, t)), location: CGFloat(t))
    }
}
