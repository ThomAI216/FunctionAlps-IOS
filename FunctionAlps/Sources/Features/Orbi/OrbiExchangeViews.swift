import SwiftUI

/// The turn that has the stage: the member's words, Orbi beside his sentence, then the cards.
struct OrbiNowView: View {
    let model: OrbiModel
    let turn: OrbiExchange
    /// What the photo of this turn is, once the member changed it.
    @State private var subject: OrbiSeen.Subject?
    @Environment(AppRouter.self) private var router
    @Environment(\.orbiPaint) private var paint
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.groundInk) private var inks

    /// The photo he is looking at, or that waits to be named.
    private var photo: Data? { model.looking ?? turn.seen.flatMap { model.photo($0.ref) } }
    private var slim: Bool { turn.cards.count > 1 }

    /// The check-in that fills this turn by itself.
    private var checkin: (card: OrbiCard, day: String, signals: [SignalKind])? {
        guard turn.cards.count == 1, let card = turn.cards.first, card.state == .done, !model.corrects.contains(card.ref),
              case .checkin(let day, let signals) = card.result, signals.count > 3 else { return nil }
        return (card, day, signals)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let photo { OrbiPhotoFrame(jpeg: photo, looking: model.waiting).padding(.horizontal, -6) } else if let said = turn.said { OrbiSaidLine(words: said) }
            if let checkin {
                OrbiCheckinSaved(model: model, card: checkin.card, day: checkin.day, signals: checkin.signals) { router.openOrbiPage("home") }
                    .id(checkin.card.ref)
                if let words = turn.words { OrbiAsks(model: model, words: words) }
            } else {
                says
                if let words = turn.words { OrbiAsks(model: model, words: words) }
                if let reply = turn.fixed { CheckinFixedReply(reply: reply, theme: paint.theme, paint: paint) { model.writeLetter() } }
                ForEach(turn.cards) { card in
                    OrbiCardView(model: model, card: card, slim: slim, subject: $subject).id(card.ref)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: His sentence

    private var sentence: String {
        if model.waiting {
            return model.looking == nil ? String(localized: "story.extracting", defaultValue: "Reading what you said…") : String(localized: "orbi.looking", defaultValue: "I'm looking…")
        }
        if let seen = turn.seen, case .seen(let what) = seen.result, model.photo(seen.ref) != nil { return OrbiCardWords.sees(subject ?? what.of) }
        if let say = turn.words?.say { return say }
        if turn.cards.contains(where: { model.corrects.contains($0.ref) }) { return OrbiTitles.kind(.checkin) }
        if turn.words?.ask != nil || turn.fixed != nil || model.problem != nil { return "" }
        return turn.cards.contains(where: \.canUndo) ? String(localized: "orbi.done", defaultValue: "Noted.") : turn.cards.first.map { OrbiTitles.kind($0.act.type) } ?? ""
    }

    private var hint: String? {
        guard !model.waiting, let seen = turn.seen, model.photo(seen.ref) != nil else { return nil }
        return String(localized: "orbi.sees.change", defaultValue: "Something else? Tap to change it.")
    }

    /// The fewer the words, the larger he stands.
    private func globe(_ words: String) -> CGFloat {
        if typeSize.isAccessibilitySize || photo != nil || turn.fixed != nil { return 84 }
        if words.count <= 18 { return slim ? 112 : 160 }
        return words.count <= 46 ? 104 : 92
    }

    private var says: some View {
        let words = sentence
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            OrbiSeat(size: globe(words))
            VStack(alignment: .leading, spacing: 5) {
                if !words.isEmpty {
                    Text(words).font(FATypography.display(words.count > 90 ? 20 : 23, relativeTo: .title2)).lineSpacing(2)
                        .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(words)"))
                }
                if let hint { Text(hint).font(FATypography.sans(14.5, relativeTo: .footnote)) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .foregroundStyle(inks.ink)
        .modifier(CheckinHush(paint: paint))
        .padding(.leading, -6)
    }
}

/// The member's own words, quiet.
struct OrbiSaidLine: View {
    let words: String
    var lines: Int?
    @Environment(\.groundInk) private var inks

    var body: some View {
        // A photo sent without a word is no quotation.
        Text(words == OrbiTitles.kind(.photo) ? words : String(localized: "talk.quote", defaultValue: "“\(words)”")).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3)
            .foregroundStyle(inks.muted)
            .lineLimit(lines)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(String(localized: "coach.a11y.you", defaultValue: "You: \(words)"))
    }
}

/// What he asks back, with the quick answers, and the way to a person.
private struct OrbiAsks: View {
    let model: OrbiModel
    let words: OrbiWords
    @Environment(\.groundInk) private var inks

    var body: some View {
        if words.ask != nil || words.referral {
            VStack(alignment: .leading, spacing: 12) {
                if let ask = words.ask {
                    Text(ask).font(FATypography.display(20, relativeTo: .title3)).foregroundStyle(inks.ink).fixedSize(horizontal: false, vertical: true)
                        .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(ask)"))
                }
                if let choices = words.asks?.choices, !choices.isEmpty {
                    FuelFlow(spacing: 8) {
                        ForEach(choices) { choice in OrbiPill(title: choice.label, on: false) { Task { await model.answer(choice) } } }
                    }
                    .disabled(model.waiting)
                }
                if words.effort { effort }
                if words.referral {
                    FuelButton(title: String(localized: "coach.toMessages", defaultValue: "Write to your practitioner")) { model.writeLetter() }
                }
            }
        }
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

/// An earlier turn: what was said, and a line for each thing that came of it.
struct OrbiEarlierView: View {
    let model: OrbiModel
    let turn: OrbiExchange
    @State private var subject: OrbiSeen.Subject?
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks

    /// A photo that went on to be read somewhere else leaves no line.
    private var cards: [OrbiCard] {
        turn.cards.filter { card in
            if case .seen = card.result { card.state != .declined } else { true }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let said = turn.said { OrbiSaidLine(words: said, lines: 2) }
            if let reply = turn.fixed { CheckinFixedReply(reply: reply, theme: paint.theme, paint: paint) { model.writeLetter() } }
            if turn.cards.isEmpty, let say = turn.words?.say {
                Text(say).font(FATypography.display(18, relativeTo: .headline)).foregroundStyle(inks.ink).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(cards) { card in
                OrbiCardView(model: model, card: card, slim: true, subject: $subject).id(card.ref)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
