import SwiftUI

/// Home's own signal cards, each with its little line and average. A tap opens the signal in place, under its row and
/// straight on the page's ground: the same band as the functional score's in the signal's colours, the practice's fixed sentence, the way
/// to its days and to its explanation.
struct TrendsSignalsBlock: View {
    let page: TrendsEngine.Page
    let window: TrendWindow
    @Binding var open: TrendSignal?
    let onWindow: (TrendWindow) -> Void
    let onDays: (TrendSignal) -> Void
    let onLearn: (SignalAboutKey) -> (() -> Void)?
    /// The check-in at this signal: from an opened one, and from the card of one nobody answered in this window.
    let onAnswer: (SignalKind) -> Void
    @Environment(\.groundInk) private var ground
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let rows: [[TrendSignal]] = [[.energy, .sleep], [.focus], [.mood, .digestion], [.stress]]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(Self.rows, id: \.self) { row in
                HStack(alignment: .top, spacing: 12) {
                    ForEach(row) { cell($0) }
                }
                .id("trends.row.\(row[0].rawValue)")
                if let open, row.contains(open) {
                    panel(open)
                        .id(open)
                        // Its dusk goes under the cards above and below it.
                        .zIndex(-1)
                        .transition(.opacity.combined(with: .offset(y: 10)))
                }
            }
        }
    }

    // MARK: A card

    private func cell(_ signal: TrendSignal) -> some View {
        let line = page.line(signal)
        let kind = signal.kind
        let step = page.series(signal)?.latest.map(TrendsEngine.step)
        let hours = signal == .sleep ? page.sleep.latest?.minutes.map { Double($0) / 60 } : nil
        // A night from a ring with no answer beside it still has its hours to show.
        let score: Double? = step.map(Double.init) ?? (hours == nil ? nil : 6)
        return VStack(alignment: .leading, spacing: 9) {
            Button {
                if score == nil { onAnswer(kind) } else { withAnimation(.easeOut(duration: 0.35)) { open = open == signal ? nil : signal } }
            } label: {
                SignalCard(kind: kind, title: signal.title, score: score, value: value(signal, step: step, hours: hours), unit: unit(signal, hours: hours),
                           word: step.map { SignalText.word(kind, $0) } ?? "", question: SignalText.question(kind), hours: hours, dark: ground.onDark && score == nil)
            }
            .buttonStyle(.plain)
            .accessibilityHint(score == nil
                ? String(localized: "home.checkin.cta", defaultValue: "Check in")
                : String(localized: "trends.row.hint.expand", defaultValue: "Shows the last days"))
            if let average = line.average {
                TrendAveragePill(line: line, kind: kind, average: average)
                    .padding(.leading, 4)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func value(_ signal: TrendSignal, step: Int?, hours: Double?) -> String {
        if let hours { return SignalText.average(hours) }
        guard let step else { return "" }
        return TrendsFormat.whole(TrendsEngine.reading(signal, marker: Double(FeelingValues.stored(step))))
    }

    private func unit(_ signal: TrendSignal, hours: Double?) -> String {
        if hours != nil { return "h" }
        switch signal {
        case .energy, .mood, .sleep: return "/10"
        case .focus, .digestion, .stress: return ""
        }
    }

    // MARK: Opened in place

    /// Stacked as close as it reads (`TrendStack`).
    private func panel(_ signal: TrendSignal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TrendBand(line: page.line(signal), kind: signal.kind, window: window, onWindow: onWindow, onCheckin: { onAnswer(signal.kind) },
                      goal: page.goal(signal), said: page.shortSentence(signal))
            ways(signal).padding(.horizontal, 26)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { TrendDusk() }
        // As wide as the page, like the functional score's.
        .padding(.horizontal, -12)
    }

    /// One row, a way at each end; one under the other only with the accessibility sizes. 44 points to the finger, less to the eye.
    private func ways(_ signal: TrendSignal) -> some View {
        let large = typeSize.isAccessibilitySize
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            TrendTextLink(title: String(localized: "trends.detail.byDay", defaultValue: "Day by day"), thin: true) { onDays(signal) }
            if !large { Spacer(minLength: 0) }
            if let key = SignalAboutKey(rawValue: signal.rawValue), let learn = onLearn(key) { TrendTextLink(title: key.rowTitle, thin: true, action: learn) }
        }
        .groundShade()
        .padding(.top, 0).padding(.bottom, large ? 0 : -TrendStack.air)
    }
}

/// The average under a signal's card. Grey until the signal has been answered today, then lit in its own colours: a small reason to check in
/// (owner, 2026-12-24). VoiceOver says which of the two it is.
private struct TrendAveragePill: View {
    let line: TrendLine
    let kind: SignalKind
    let average: Double
    @Environment(\.groundInk) private var ground

    var body: some View {
        let lit = line.answeredToday
        let text = line.averageText(average)
        HStack(spacing: 10) {
            TrendSpark(line: line, tint: ground.onDark ? Color.white : TrendLineChart.tint(kind, score: line.last.flatMap { line.scores[$0] }))
            Text(String(localized: "trends.avgOnly", defaultValue: "avg \(text)"))
                .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(lit ? ground.ink : ground.muted)
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .opacity(lit ? 1 : 0.6)
        .padding(.horizontal, 12).padding(.vertical, 5)
        .background { if lit { glow } }
        .modifier(PlainPane(on: !lit))
        .animation(.easeInOut(duration: 0.8), value: lit)
        .accessibilityElement(children: .combine)
        .accessibilityValue(lit ? String(localized: "trends.pill.done", defaultValue: "Answered today")
                                : String(localized: "trends.pill.open", defaultValue: "Not answered today yet"))
    }

    /// The signal's two line colours, thin enough over the navy for white words.
    private var glow: some View {
        let colors = SignalPalette.line(kind, score: line.last.flatMap { line.scores[$0] } ?? 6, light: false)
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return shape
            .fill(LinearGradient(colors: [Color(colors.from).opacity(0.62), Color(colors.to).opacity(0.42)], startPoint: .leading, endPoint: .trailing))
            .overlay { shape.strokeBorder(Color(colors.to).opacity(0.9), lineWidth: 1) }
            .shadow(color: Color(colors.to).opacity(0.45), radius: 9)
    }

    private struct PlainPane: ViewModifier {
        let on: Bool
        @ViewBuilder
        func body(content: Content) -> some View {
            if on { content.groundPane(radius: 19) } else { content }
        }
    }
}
