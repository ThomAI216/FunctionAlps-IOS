import SwiftUI

/// One line of the thread: the member's words, Orbi's sentence, a fixed answer, or a card.
struct OrbiItemView: View {
    let model: OrbiModel
    let item: OrbiItem
    let theme: HomeTheme
    @Environment(AppRouter.self) private var router

    var body: some View {
        switch item {
        case .member(_, let text, _): member(text)
        case .orbi(_, let words): orbi(words)
        case .fixed(_, let reply): CheckinFixedReply(reply: reply, theme: theme) { router.push(.messages) }
        case .card(let card): OrbiCardView(model: model, card: card, theme: theme)
        }
    }

    private func member(_ text: String) -> some View {
        Text(String(localized: "talk.quote", defaultValue: "“\(text)”"))
            .font(FATypography.display(20, relativeTo: .title3)).foregroundStyle(theme.muted)
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .accessibilityLabel(String(localized: "coach.a11y.you", defaultValue: "You: \(text)"))
    }

    private func orbi(_ words: OrbiWords) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach([words.say, words.ask].compactMap { $0 }, id: \.self) { sentence in
                Text(sentence).font(FATypography.display(23, relativeTo: .title2)).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(String(localized: "coach.a11y.orbi", defaultValue: "Orbi: \(sentence)"))
            }
            if words.effort { effort }
            if words.referral {
                CoachActionButton(title: String(localized: "coach.toMessages", defaultValue: "Write to your practitioner"), symbol: "message") { router.push(.messages) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The answer goes through the server like any other, which completes the workout just noted.
    private var effort: some View {
        HStack(spacing: 8) {
            answer(String(localized: "orbi.effort.easy", defaultValue: "Easy"), String(localized: "orbi.effort.easy.say", defaultValue: "It was easy."))
            answer(String(localized: "orbi.effort.medium", defaultValue: "Medium"), String(localized: "orbi.effort.medium.say", defaultValue: "It was medium."))
            answer(String(localized: "orbi.effort.hard", defaultValue: "Hard"), String(localized: "orbi.effort.hard.say", defaultValue: "It was hard."))
        }
    }

    private func answer(_ title: String, _ said: String) -> some View {
        TalkButton(title: title, theme: theme, main: false) { Task { await model.say(said) } }
    }
}
