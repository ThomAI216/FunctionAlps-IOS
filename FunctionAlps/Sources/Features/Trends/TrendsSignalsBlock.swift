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
    /// A signal nobody answered in this window: its card asks, and opens the check-in.
    let onAnswer: (SignalKind) -> Void
    @Environment(\.groundInk) private var ground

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
                HStack(spacing: 10) {
                    TrendSpark(line: line, tint: ground.onDark ? Color.white : TrendLineChart.tint(kind, score: line.last.flatMap { line.scores[$0] }))
                    let text = line.averageText(average)
                    Text(String(localized: "trends.avgOnly", defaultValue: "avg \(text)"))
                        .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(ground.muted)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                .padding(.horizontal, 12).padding(.vertical, 5)
                .groundPane(radius: 19)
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

    private func panel(_ signal: TrendSignal) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            TrendBand(line: page.line(signal), kind: signal.kind, window: window, onWindow: onWindow, opened: true)
            VStack(alignment: .leading, spacing: 0) {
                said(page.sentenceLines(signal)).padding(.top, 6)
                ways(signal)
            }
            .padding(.horizontal, 26)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { TrendDusk() }
        // As wide as the page, like the functional score's.
        .padding(.horizontal, -12)
    }

    /// Small and quiet, each sentence on a line of its own.
    private func said(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(lines, id: \.self) { Text($0).fixedSize(horizontal: false, vertical: true) }
        }
        .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(ground.muted)
        .groundShade()
        .accessibilityElement(children: .combine)
    }

    /// 44 points each to the finger, a little less to the eye.
    private func ways(_ signal: TrendSignal) -> some View {
        VStack(alignment: .leading, spacing: -8) {
            TrendTextLink(title: String(localized: "trends.detail.byDay", defaultValue: "Day by day"), thin: true) { onDays(signal) }
            if let key = SignalAboutKey(rawValue: signal.rawValue), let learn = onLearn(key) { TrendTextLink(title: key.linkTitle, thin: true, action: learn) }
        }
        .groundShade()
    }
}
