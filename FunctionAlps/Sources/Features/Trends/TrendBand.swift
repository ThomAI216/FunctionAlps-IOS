import SwiftUI

/// The days to look at and, close under them, the curve: one low band, straight on the page's ground, the same for the functional score at
/// the top of Trends and for a signal opened under its card (owner, 2026-12-24). No day is written under it; VoiceOver reads them all.
struct TrendBand: View {
    let line: TrendLine
    /// nil = the functional score.
    let kind: SignalKind?
    let window: TrendWindow
    let onWindow: (TrendWindow) -> Void
    /// The check-in, on the same row as the days.
    let onCheckin: () -> Void
    /// The care plan's goal for an opened signal.
    var goal: SignalGoal?
    /// Opened under its card: the one small line under the curve (`TrendStack`). nil: the block at the top of the page, where the tide lies
    /// behind the curve.
    var said: String?

    @Environment(\.groundInk) private var ground
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The days are 44 points high to the finger and look half of that: what follows comes up under them.
    var body: some View {
        if let said {
            VStack(alignment: .leading, spacing: 0) {
                head
                if let kind, line.logged > 0 {
                    TrendSignalChart(line: line, kind: kind, goal: goal)
                        .allowsHitTesting(false)
                        .overlay { spoken }
                        .padding(.top, -TrendStack.under)
                }
                words(said).padding(.top, TrendStack.gap)
            }
            .padding(.top, -TrendStack.air)
        } else {
            VStack(alignment: .leading, spacing: -8) {
                head
                TrendLineChart(line: line, kind: kind, height: TrendsTop.curve, top: 30, dated: false)
                    .background(alignment: .top) { tide }
                    .allowsHitTesting(false)
                    .overlay { spoken }
            }
        }
    }

    private var head: some View {
        HStack(spacing: 8) {
            TrendWindowPicker(selection: window, onSelect: onWindow).groundShade().layoutPriority(1)
            Spacer(minLength: 0)
            TrendCheckinButton(line: line, kind: kind, action: onCheckin)
        }
            .padding(.horizontal, 26)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// One long, small line; with the accessibility sizes as many as it takes.
    private func words(_ text: String) -> some View {
        let large = typeSize.isAccessibilitySize
        return Text(text)
            .font(FATypography.sans(TrendStack.words, relativeTo: .footnote)).foregroundStyle(ground.muted)
            .lineLimit(large ? nil : 1).minimumScaleFactor(large ? 1 : 0.75)
            .groundShade()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 26)
    }

    private var tide: some View {
        LivingTide(height: TrendsTop.tide).opacity(TrendsTop.behind).offset(y: -TrendsTop.shore)
    }

    private var spoken: some View {
        Color.clear
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(kind.map(SignalText.title) ?? String(localized: "trends.score.name", defaultValue: "Functional Score"))
            .accessibilityValue(spokenLine)
    }

    private var spokenLine: String {
        guard let aim = goal?.text else { return line.spoken }
        return line.spoken + ". " + String(localized: "trends.chart.goal", defaultValue: "Goal \(aim)")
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
