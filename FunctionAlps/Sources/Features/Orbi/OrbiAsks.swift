import SwiftUI

/// What he asks back, large, with answers to tap; their own words, said or written, are an answer at any time. And the way to a person.
struct OrbiAsks: View {
    let model: OrbiModel
    let words: OrbiWords
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks

    var body: some View {
        if let asks = words.asks { question(asks) } else if words.ask != nil || words.referral {
            VStack(alignment: .leading, spacing: 12) {
                if let ask = words.ask { text(ask, 26) }
                if words.effort { effort }
                if words.referral {
                    FuelButton(title: String(localized: "coach.toMessages", defaultValue: "Write to your practitioner")) { model.writeLetter() }
                }
            }
        }
    }

    private func text(_ words: String, _ size: CGFloat) -> some View {
        Text(words).font(FATypography.display(size, relativeTo: .largeTitle)).lineSpacing(3).foregroundStyle(inks.ink)
            .fixedSize(horizontal: false, vertical: true)
            .modifier(CheckinHush(paint: paint))
            .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(words)"))
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: An exploration

    private func question(_ asks: OrbiAsk) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if asks.of > 1 { steps(asks) }
            text(asks.text, 34)
            FuelFlow(spacing: 10) {
                ForEach(asks.choices.filter { $0.key != OrbiAsk.pick }) { choice in
                    OrbiPill(title: choice.label, on: false, large: true) { model.answer(choice) }
                }
            }
            // The way out: he chooses.
            if let pick = asks.choices.first(where: { $0.key == OrbiAsk.pick }) { OrbiLink(title: pick.label) { model.answer(pick) } }
        }
        .disabled(model.waiting)
        .padding(.top, 4)
    }

    private func steps(_ asks: OrbiAsk) -> some View {
        HStack(spacing: 6) {
            ForEach(1...max(1, asks.of), id: \.self) { step in
                Capsule().fill(inks.ink.opacity(step <= asks.step ? 1 : 0.28)).frame(width: 26, height: 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "orbi.ask.step", defaultValue: "Question \(asks.step) of \(asks.of) at most"))
    }

    // MARK: How hard it was

    /// The answer goes through the server like any other, which completes the workout just noted.
    private var effort: some View {
        FuelFlow(spacing: 8) {
            answer(String(localized: "orbi.effort.easy", defaultValue: "Easy"), String(localized: "orbi.effort.easy.say", defaultValue: "It was easy."))
            answer(String(localized: "orbi.effort.medium", defaultValue: "Medium"), String(localized: "orbi.effort.medium.say", defaultValue: "It was medium."))
            answer(String(localized: "orbi.effort.hard", defaultValue: "Hard"), String(localized: "orbi.effort.hard.say", defaultValue: "It was hard."))
        }
    }

    private func answer(_ title: String, _ said: String) -> some View {
        OrbiPill(title: title, on: false, large: true) { Task { await model.say(said) } }
    }
}

/// "How was it?" after something was used here. No model is asked.
struct OrbiHowWasIt: View {
    let model: OrbiModel
    let ref: String
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks

    var body: some View {
        if model.rating == ref {
            VStack(alignment: .leading, spacing: 14) {
                Text(String(localized: "orbi.rate.title", defaultValue: "How was it?")).font(FATypography.display(28, relativeTo: .title)).foregroundStyle(inks.ink)
                    .modifier(CheckinHush(paint: paint)).accessibilityAddTraits(.isHeader)
                FuelFlow(spacing: 10) {
                    ForEach(OrbiRating.allCases, id: \.self) { how in OrbiPill(title: words(how), on: false, large: true) { model.rate(ref, how) } }
                }
            }
            .padding(.top, 4)
        }
    }

    private func words(_ how: OrbiRating) -> String {
        switch how {
        case .good: String(localized: "orbi.rate.good", defaultValue: "Good")
        case .soso: String(localized: "orbi.rate.soso", defaultValue: "So-so")
        case .notForMe: String(localized: "orbi.rate.no", defaultValue: "Not for me")
        }
    }
}
