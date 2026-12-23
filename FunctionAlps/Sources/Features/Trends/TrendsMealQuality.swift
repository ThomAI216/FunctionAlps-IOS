import SwiftUI

/// "Your meals" on Trends (owner, 2026-12-22): the three food scores as wide cards, each with its average over the chosen window and
/// its line, day by day, over the quality's own drawing, filled to that average and faint enough to leave the line alone.
/// Counted from the meals the page already read. Without a scored meal the block stays away: the plates
/// under it already say that nothing was logged.
struct TrendsMealQualityBlock: View {
    let page: TrendsEngine.Page
    @State private var explaining: MealScoreKind?
    @Environment(\.groundInk) private var ground

    var body: some View {
        let history = ScoreHistory.build(food: page.food, days: page.days)
        let kinds: [MealScoreKind] = MealScoreKind.allCases.filter { ScoreHistory.hasEnoughData(history, $0, min: 1) }
        if !kinds.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    FuelHeading(String(localized: "trends.meals.title", defaultValue: "Your meals"))
                    Text(String(localized: "trends.meals.note", defaultValue: "Your average over \(page.days.count) days, out of 100."))
                        .font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(ground.muted)
                        .fixedSize(horizontal: false, vertical: true)
                        .groundShade().padding(.horizontal, ground.inset)
                }
                VStack(spacing: 12) {
                    ForEach(kinds) { kind in
                        if let average = ScoreHistory.recentAvg(history, kind, lastN: history.count) {
                            card(kind, average: average, values: ScoreHistory.series(history, kind))
                        }
                    }
                }
                .fuelClock()
                ScoreLegalNote(withCarbs: kinds.contains(.glycemic))
                    .padding(16)
                    .groundPane(radius: 24)
            }
            .sheet(item: $explaining) { ScoreExplainerView(kind: $0).offGround() }
            #if DEBUG
            .onAppear { if let kind = Showcase.scoreKind { explaining = kind } }
            #endif
        }
    }

    private func card(_ kind: MealScoreKind, average: Int, values: [Double?]) -> some View {
        Button { explaining = kind } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(kind.title).font(FATypography.display(23, relativeTo: .title3))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Text(verbatim: "\(average)").font(.system(size: 36, weight: .light)).tracking(-1.5).monospacedDigit()
                        .contentTransition(.numericText())
                }
                FuelCurve(values: values, minSpan: 16, joinFrom: 3).frame(height: 84).padding(.horizontal, -8)
                    .background { FuelInstrument(kind: kind.drawing, value: Double(average) / 100).opacity(0.3).padding(.horizontal, -14).padding(.vertical, 4) }
            }
            .fuelGroundCard(kind.look, padding: 20, radius: 36)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "trends.meals.a11y", defaultValue: "\(kind.title), average \(average) out of 100"))
    }
}
