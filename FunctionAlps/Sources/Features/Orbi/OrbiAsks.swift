import SwiftUI

/// His question beside the globe; what he says before it, small over it; and where it stands among the few he asks.
struct OrbiQuestion: View {
    let asks: OrbiAsk
    let before: String?

    var body: some View {
        if asks.of > 1 { steps.padding(.bottom, 3) }
        if let before { Text(before).font(FATypography.display(18, relativeTo: .headline)).lineSpacing(3) }
        Text(asks.text).font(FATypography.display(20, relativeTo: .title3)).lineSpacing(3)
            .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(asks.text)"))
            .accessibilityAddTraits(.isHeader)
    }

    private var steps: some View {
        HStack(spacing: 6) {
            ForEach(1...max(1, asks.of), id: \.self) { step in Capsule().opacity(step <= asks.step ? 1 : 0.28).frame(width: 22, height: 4) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "orbi.ask.step", defaultValue: "Question \(asks.step) of \(asks.of) at most"))
    }
}

/// A small question about one card, just under it. Their own words answer it too.
struct OrbiCardQuestion: View {
    let model: OrbiModel
    let asks: OrbiAsk
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(asks.text).font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(inks.ink)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(CheckinHush(paint: paint))
                .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(asks.text)"))
            if !asks.choices.isEmpty {
                FuelFlow(spacing: 8) {
                    ForEach(asks.choices) { choice in OrbiPill(title: choice.label, on: false) { Task { await model.answer(choice) } } }
                }
                .disabled(model.waiting)
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, -4)
    }
}

/// Under his sentence: a question that came with it, the answers to tap, and the way to a person. Their own words, said or written, are an answer at any time.
struct OrbiAsks: View {
    let model: OrbiModel
    let words: OrbiWords
    /// The question stands beside the globe already.
    var beside = false
    @Environment(\.groundInk) private var inks

    private var choices: [OrbiAsk.Choice] { words.asks?.choices ?? [] }

    var body: some View {
        if words.ask != nil && !beside || !choices.isEmpty || words.effort || words.referral {
            VStack(alignment: .leading, spacing: 12) {
                if let ask = words.ask, !beside {
                    Text(ask).font(FATypography.display(20, relativeTo: .title3)).foregroundStyle(inks.ink).fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(ask)"))
                }
                if !choices.isEmpty { answers }
                if words.effort { effort }
                if words.referral {
                    FuelButton(title: String(localized: "coach.toMessages", defaultValue: "Write to your practitioner")) { model.writeLetter() }
                }
            }
        }
    }

    private var answers: some View {
        VStack(alignment: .leading, spacing: 8) {
            FuelFlow(spacing: 10) {
                ForEach(choices.filter { $0.key != OrbiAsk.pick && $0.key != OrbiAsk.skip }) { choice in
                    OrbiPill(title: choice.label, on: false) { Task { await model.answer(choice) } }
                }
            }
            // The way out: he chooses.
            if let pick = choices.first(where: { $0.key == OrbiAsk.pick || $0.key == OrbiAsk.skip }) { OrbiLink(title: pick.label) { Task { await model.answer(pick) } } }
        }
        .disabled(model.waiting)
    }

    /// The answer goes through the server like any other, which completes the workout just noted.
    private var effort: some View {
        FuelFlow(spacing: 8) {
            answer(String(localized: "orbi.effort.easy", defaultValue: "Easy"), String(localized: "orbi.effort.easy.say", defaultValue: "It was easy."))
            answer(String(localized: "orbi.effort.medium", defaultValue: "Medium"), String(localized: "orbi.effort.medium.say", defaultValue: "It was medium."))
            answer(String(localized: "orbi.effort.hard", defaultValue: "Hard"), String(localized: "orbi.effort.hard.say", defaultValue: "It was hard."))
        }
    }

    private func answer(_ title: String, _ said: String) -> some View {
        OrbiPill(title: title, on: false) { Task { await model.say(said) } }
    }
}

/// "How was it?" after something was used here. No model is asked.
struct OrbiHowWasIt: View {
    let model: OrbiModel
    let ref: String
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(OrbiRating.question).font(FATypography.display(20, relativeTo: .title3)).foregroundStyle(inks.ink)
                .modifier(CheckinHush(paint: paint)).accessibilityAddTraits(.isHeader)
            FuelFlow(spacing: 10) {
                ForEach(OrbiRating.allCases) { how in OrbiPill(title: how.label, on: false, large: true) { model.rate(ref, how) } }
            }
        }
        .padding(.vertical, 4)
    }
}
