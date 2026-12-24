import SwiftUI

/// The three food scores on Trends as wide cards (owner, 2026-12-22), each with its average over the chosen window and its line, day by
/// day, over the quality's own drawing, filled to that average and faint enough to leave the line alone. What a score is stands on
/// the page the card opens (`ScorePage`) and in VoiceOver's hint, not on the card (owner, 2026-12-24). Counted from the meals the page already read. Without a scored meal the block stays away: the
/// plates under it already say that nothing was logged.
struct TrendsMealQualityBlock: View {
    let page: TrendsEngine.Page
    @State private var explaining: MealScoreKind?

    var body: some View {
        let history = ScoreHistory.build(food: page.food, days: page.days)
        let kinds: [MealScoreKind] = MealScoreKind.allCases.filter { ScoreHistory.hasEnoughData(history, $0, min: 1) }
        if !kinds.isEmpty {
            VStack(spacing: 12) {
                ForEach(kinds) { kind in
                    if let average = ScoreHistory.recentAvg(history, kind, lastN: history.count) {
                        card(kind, average: average, values: ScoreHistory.series(history, kind))
                    }
                }
            }
            .fuelClock()
            .sheet(item: $explaining) { ScoreExplainerView(kind: $0).offGround() }
            #if DEBUG
            .onAppear { if let kind = Showcase.scoreKind { explaining = kind } }
            #endif
        }
    }

    private func card(_ kind: MealScoreKind, average: Int, values: [Double?]) -> some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        return Button { explaining = kind } label: {
            VStack(alignment: .leading, spacing: 4) {
                head(kind, average: average)
                FuelCurve(values: values, minSpan: 16, joinFrom: 3).frame(height: 76).padding(.horizontal, -8)
                    .background { FuelInstrument(kind: kind.drawing, value: Double(average) / 100).opacity(0.3).padding(.horizontal, -14).padding(.vertical, 4) }
            }
            .foregroundStyle(Color.white)
            .padding(.horizontal, 20).padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { FuelGround(kind.look) }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "trends.meals.a11y", defaultValue: "\(kind.title), average \(average) out of 100"))
        .accessibilityHint(kind == .glycemic ? ScoreLegal.aboutBody + " " + ScoreLegal.carbNote : ScoreLegal.aboutBody)
    }

    private func head(_ kind: MealScoreKind, average: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(kind.title).font(FATypography.display(23, relativeTo: .title3))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(verbatim: "\(average)").font(.system(size: 36, weight: .light)).tracking(-1.5).monospacedDigit()
                .contentTransition(.numericText())
        }
    }
}
