import SwiftUI

/// The turn that has the stage, under the globe: the member's words, Orbi's sentence, his question, then the cards.
struct OrbiNowView: View {
    let model: OrbiModel
    let turn: OrbiExchange
    /// What the photo of this turn is, once the member changed it.
    @State private var subject: OrbiSeen.Subject?
    @Environment(AppRouter.self) private var router
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks

    /// The photo he is looking at, or that waits to be named.
    private var photo: Data? { model.looking ?? turn.seen.flatMap { model.photo($0.ref) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let photo { OrbiPhotoFrame(jpeg: photo, looking: model.waiting).padding(.horizontal, -6) } else if let said = turn.said { OrbiSaidLine(words: said) }
            if let saved = model.savedCheckin(turn) {
                OrbiCheckinSaved(model: model, card: saved.card, day: saved.day, signals: saved.signals) { router.openOrbiPage("home") }
                    .id(saved.card.ref)
                if let words = turn.words { OrbiAsks(model: model, words: words) }
            } else {
                says
                if let words = turn.words { OrbiAsks(model: model, words: words) }
                if let reply = turn.fixed { CheckinFixedReply(reply: reply, theme: paint.theme, paint: paint) { model.writeLetter() } }
                cards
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
                OrbiCardView(model: model, card: card, slim: turn.cards.count > 1, most: shown[card.ref] ?? .max, subject: $subject).id(card.ref)
                    .environment(\.orbiAlone, shown.values.reduce(0, +) == 1)
            }
        }
        if hidden > 0 {
            OrbiLink(title: String(localized: "orbi.pile.more", defaultValue: "See \(hidden) more"), wide: true) { model.unfolded.insert(all) }
        }
    }

    // MARK: His sentence

    private var sentence: String {
        if model.waiting {
            return model.looking == nil ? String(localized: "story.extracting", defaultValue: "Reading what you said…") : String(localized: "orbi.looking", defaultValue: "I'm looking…")
        }
        if let seen = turn.seen, case .seen(let what) = seen.result, model.photo(seen.ref) != nil { return OrbiCardWords.sees(subject ?? what.of) }
        if let say = turn.words?.say { return say }
        if turn.cards.contains(where: { model.corrects.contains($0.ref) }) { return OrbiTitles.kind(.checkin) }
        if turn.words?.ask != nil || turn.words?.asks != nil || turn.fixed != nil || model.problem != nil { return "" }
        return turn.cards.contains(where: \.canUndo) ? String(localized: "orbi.done", defaultValue: "Noted.") : turn.cards.first.map { OrbiTitles.kind($0.act.type) } ?? ""
    }

    private var hint: String? {
        guard !model.waiting, let seen = turn.seen, model.photo(seen.ref) != nil else { return nil }
        return String(localized: "orbi.sees.change", defaultValue: "Something else? Tap to change it.")
    }

    /// Before a question his sentence steps back: the question is what waits.
    private func size(_ words: String) -> CGFloat {
        if turn.words?.asks != nil { return 21 }
        return words.count > 160 ? 22 : words.count > 70 ? 26 : 31
    }

    @ViewBuilder
    private var says: some View {
        let words = sentence
        if !words.isEmpty || hint != nil {
            VStack(alignment: .leading, spacing: 5) {
                if !words.isEmpty {
                    Text(words).font(FATypography.display(size(words), relativeTo: .title)).lineSpacing(3)
                        .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(words)"))
                }
                if let hint { Text(hint).font(FATypography.sans(14.5, relativeTo: .footnote)) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(inks.ink)
            .modifier(CheckinHush(paint: paint))
        }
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
