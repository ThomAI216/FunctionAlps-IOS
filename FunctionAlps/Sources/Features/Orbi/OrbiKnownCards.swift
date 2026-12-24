import SwiftUI

/// What he knows, on his page: each note can be put right or forgotten where it stands.
struct OrbiKnownCard: View {
    let model: OrbiModel
    let ref: String
    let parts: [OrbiKnown.Part]

    var body: some View {
        OrbiDeepCard(tone: .plan) {
            VStack(alignment: .leading, spacing: 12) {
                OrbiKnownView(parts: parts, busy: model.busy, onCorrect: { model.correctNote($0, $1, on: ref) }, onForget: { model.forgetNote($0, on: ref) })
                OrbiOfferError(model: model, key: ref)
            }
            .padding(.bottom, 8)
        }
    }
}

/// One exercise over time: how it went last, the best, and the line between them.
struct OrbiHistoryCard: View {
    let history: OrbiExerciseHistory

    var body: some View {
        OrbiDeepCard(tone: .move) {
            VStack(alignment: .leading, spacing: 14) {
                Text(history.name ?? OrbiTitles.kind(.exerciseHistory)).font(FATypography.display(28, relativeTo: .title)).accessibilityAddTraits(.isHeader)
                ExerciseTimes(history: history, most: 4)
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, 8)
        }
    }
}

/// The curve, the best and the times. On his card and on the page of the exercise.
struct ExerciseTimes: View {
    let history: OrbiExerciseHistory
    var most = Int.max
    @Environment(\.groundInk) private var inks

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if history.curve.count >= 2 {
                TrendCurve(values: history.curve, tint: inks.ink, showAllDots: true).frame(height: 76).padding(.bottom, 12).accessibilityHidden(true)
            }
            if let best = history.best, !best.line.isEmpty {
                row(String(localized: "training.done.best", defaultValue: "The best"), best.line, strong: true)
                OrbiRule()
            }
            ForEach(Array(history.times.prefix(most).enumerated()), id: \.offset) { index, time in
                if index > 0 { OrbiRule() }
                row(TrendsFormat.monthDay(time.on), time.line.isEmpty ? "–" : time.line)
            }
        }
        .foregroundStyle(inks.ink)
    }

    private func row(_ title: String, _ figures: String, strong: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title).font(FATypography.sans(15.5, relativeTo: .callout)).frame(maxWidth: .infinity, alignment: .leading)
            Text(figures).font(FATypography.sans(17, strong ? .semibold : .regular, relativeTo: .body)).monospacedDigit().multilineTextAlignment(.trailing)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}
