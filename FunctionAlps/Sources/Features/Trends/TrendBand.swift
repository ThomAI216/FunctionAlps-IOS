import SwiftUI

/// The days to look at and, close under them, the curve: one low band, straight on the page's ground, the same for the functional score at
/// the top of Trends and for a signal opened under its card (owner, 2026-12-24). No day is written under it; VoiceOver reads them all.
struct TrendBand: View {
    let line: TrendLine
    /// nil = the functional score.
    let kind: SignalKind?
    let window: TrendWindow
    let onWindow: (TrendWindow) -> Void
    /// Opened under its card: with the average of the chosen days at the right. Otherwise the tide lies behind.
    var opened = false

    @Environment(\.groundInk) private var ground

    /// The days are 44 points high to the finger and look half of that: the curve comes up under them.
    var body: some View {
        VStack(alignment: .leading, spacing: -8) {
            head
            if line.logged > 0 || !opened { curve }
        }
    }

    private var head: some View {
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

    private var curve: some View {
        TrendLineChart(line: line, kind: kind, height: TrendsTop.curve, top: 30, dated: false)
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
