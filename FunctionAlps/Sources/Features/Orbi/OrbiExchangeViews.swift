import SwiftUI

/// The turn that has the stage: the member's words, Orbi beside his sentence or his question, then the cards.
struct OrbiNowView: View {
    let model: OrbiModel
    let turn: OrbiExchange
    /// He is here; else his place is kept while he listens at the end.
    var seated = true
    /// They are speaking: what he answered meanwhile waits until they have stopped. The cards come without a word.
    var hushed = false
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
                if let words = turn.words, !hushed { OrbiAsks(model: model, words: words, beside: question != nil) }
                if let reply = turn.fixed { CheckinFixedReply(reply: reply, theme: paint.theme, paint: paint) { model.writeLetter() } }
                cards
                OrbiAgain(model: model, cards: turn.again)
                // Used while they went on talking: its card is further up.
                if let ref = model.rating, !turn.cards.contains(where: { $0.ref == ref }) { OrbiHowWasIt(model: model, ref: ref) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: The cards

    private var all: String { "all|" + turn.id }

    /// One proposal is one large card, two are two; what is beyond waits behind a line.
    @ViewBuilder
    private var cards: some View {
        let open = model.unfolded.contains(all)
        let shown = OrbiPile.shown(turn.cards, most: open ? .max : OrbiPile.most)
        let hidden = OrbiPile.proposed(turn.cards) - shown.values.reduce(0, +)
        ForEach(turn.cards) { card in
            if shown[card.ref] != 0 {
                OrbiCardView(model: model, card: card, most: shown[card.ref] ?? .max, subject: $subject).id(card.ref)
                    .environment(\.orbiAlone, shown.values.reduce(0, +) == 1)
            }
        }
        if hidden > 0 {
            OrbiLink(title: String(localized: "orbi.pile.more", defaultValue: "See \(hidden) more"), wide: true) { model.unfolded.insert(all) }
        }
    }

    // MARK: His sentence

    /// His question has the place of his line: with answers to tap, or when he says nothing else.
    private var question: OrbiAsk? {
        guard !model.waiting, !hushed, turn.seen == nil, let asks = turn.words?.asks, !asks.choices.isEmpty || turn.words?.say == nil else { return nil }
        return asks
    }

    private var sentence: String {
        if hushed { return "" }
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
        let words = question?.text ?? sentence
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            OrbiSeat(size: globe(words), taken: seated)
            VStack(alignment: .leading, spacing: 5) {
                if let question {
                    OrbiQuestion(asks: question, before: turn.words?.say)
                } else if !words.isEmpty {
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

/// Corrected in this turn: whole and up to date, as it stands in its own place too.
struct OrbiAgain: View {
    let model: OrbiModel
    let cards: [OrbiCard]

    var body: some View {
        ForEach(cards) { card in OrbiCardView(model: model, card: card, subject: .constant(nil)).id("again|" + card.ref) }
    }
}

/// An earlier turn: what was said, what he answered, and everything that was written down, whole.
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
            if let say = turn.words?.say {
                Text(say).font(FATypography.display(18, relativeTo: .headline)).foregroundStyle(inks.ink).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(cards) { card in
                OrbiCardView(model: model, card: card, subject: $subject).id(card.ref)
            }
            OrbiAgain(model: model, cards: turn.again)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
