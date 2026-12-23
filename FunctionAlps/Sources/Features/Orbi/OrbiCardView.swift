import SwiftUI

/// One card of the conversation: what was done, how it stands, and the way back. Earlier turns' cards fold to one line.
struct OrbiCardView: View {
    let model: OrbiModel
    let card: OrbiCard
    let theme: HomeTheme

    private var folded: Bool {
        card.state != .asks && card.state != .working && !model.unfolded.contains(card.ref) && model.conversation.earlierCards.contains(card.ref)
    }

    var body: some View {
        if folded {
            foldedLine
        } else if card.state == .undone {
            OrbiPlainCard(title: OrbiTitles.title(card), detail: String(localized: "orbi.undone", defaultValue: "Taken back."), theme: theme)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                content
                footer
            }
        }
    }

    private var foldedLine: some View {
        Button { model.unfolded.insert(card.ref) } label: {
            HStack(spacing: 10) {
                Text(OrbiTitles.title(card)).font(FATypography.sans(15, .semibold, relativeTo: .callout)).foregroundStyle(theme.ink)
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.muted).accessibilityHidden(true)
            }
            .padding(.horizontal, 18).frame(minHeight: 48)
            .modifier(HomeGlass(theme: theme, radius: 20))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var content: some View {
        switch card.result {
        case .meal(let id, let row): OrbiMealCard(id: id, row: row, words: card.act.words, theme: theme)
        case .drinks(let name, let ml, let count):
            OrbiPlainCard(title: name, detail: count > 1 ? "\(count) × \(ml) ml" : "\(ml) ml", theme: theme)
        case .entry(let entry): OrbiEntryCard(entry: entry, name: card.act.name)
        case .checkin(let day, let cards): checkin(day, cards)
        case .ticked(let names, let already): ticked(names, already)
        case .plan(let plan): OrbiPlanCard(model: model, card: card, plan: plan)
        case .answer(let reply): answer(reply)
        case .workouts(let items): OrbiWorkouts(model: model, ref: card.ref, items: items, theme: theme)
        case .exercises(let items): OrbiExercises(model: model, ref: card.ref, key: card.ref + "|routine", items: items, area: nil, theme: theme)
        case .articles(let items): OrbiArticles(items: items, theme: theme)
        case .bank(let cards): OrbiBank(model: model, ref: card.ref, cards: cards, theme: theme)
        case .recipes(let recipes): OrbiRecipes(recipes: recipes, prep: card.act.prep == true, theme: theme)
        case .tips(let tips): OrbiTips(tips: tips, theme: theme)
        case .ache(let form): OrbiAcheView(model: model, ref: card.ref, form: form, theme: theme)
        case .nothing: bare
        }
    }

    /// Before anything came back, and the cards that only wait for the member.
    @ViewBuilder
    private var bare: some View {
        switch card.act.type {
        case .meal: OrbiMealCard(id: nil, row: nil, words: card.act.words, theme: theme)
        case .message: OrbiDraft(words: card.act.words ?? "", theme: theme)
        case .photo: OrbiPhotoCard(model: model, card: card, theme: theme)
        case .open: OrbiOpenCard(page: card.act.page ?? "home", theme: theme)
        default: OrbiPlainCard(title: OrbiTitles.kind(card.act.type), detail: card.act.words, theme: theme)
        }
    }

    @ViewBuilder
    private func checkin(_ day: String, _ cards: [SignalKind]) -> some View {
        if let checkin = model.checkins[day] {
            ForEach(cards) { kind in
                CheckinCard(model: checkin, kind: kind, dark: theme.dark, open: .constant(false), brief: true, slim: cards.count > 2)
            }
        }
    }

    private func ticked(_ names: [String], _ already: [String]) -> some View {
        VStack(spacing: 10) {
            if !names.isEmpty {
                OrbiPlainCard(title: names.joined(separator: ", "), detail: String(localized: "orbi.ticked", defaultValue: "Ticked for today."), theme: theme)
            }
            if !already.isEmpty {
                OrbiPlainCard(title: already.joined(separator: ", "), detail: String(localized: "orbi.ticked.already", defaultValue: "Already ticked."), theme: theme)
            }
        }
    }

    private func answer(_ reply: CoachReply) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(reply.answer).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(4).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(reply.cards.enumerated()), id: \.offset) { _, coachCard in CoachCardView(card: coachCard) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: How it stands

    private var canUndo: Bool {
        switch card.result {
        case .meal, .drinks, .entry, .checkin, .plan: true
        case .ticked(let names, _): !names.isEmpty
        case .nothing: card.act.type == .note
        default: false
        }
    }

    @ViewBuilder
    private var footer: some View {
        switch card.state {
        case .working:
            // A meal says it on its own card.
            if card.act.type != .meal {
                HStack(spacing: 10) {
                    ProgressView().tint(theme.ink)
                    Text(String(localized: "orbi.working", defaultValue: "One moment…")).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(theme.muted)
                }
            }
        case .failed(let message):
            VStack(alignment: .leading, spacing: 4) {
                Text(message).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                TalkLink(title: String(localized: "action.retry", defaultValue: "Try again"), theme: theme) { model.retry(card.ref) }
            }
        case .done:
            if canUndo {
                TalkLink(title: String(localized: "story.undo", defaultValue: "Undo"), theme: theme) { model.undo(card.ref) }
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        case .declined:
            Text(String(localized: "orbi.declined", defaultValue: "Left as it was.")).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(theme.muted)
        case .asks, .undone:
            EmptyView()
        }
    }
}

/// What a card is called, on its own and folded.
enum OrbiTitles {
    static func title(_ card: OrbiCard) -> String {
        switch card.result {
        case .meal(_, let row): row?.name ?? card.act.words ?? kind(.meal)
        case .drinks(let name, _, let count): count > 1 ? "\(count) × \(name)" : name
        case .entry(let entry): OrbiEntryCard.title(entry, name: card.act.name)
        case .ticked(let names, let already): (names + already).joined(separator: ", ")
        case .ache(let form): form.area.title
        default: card.act.type == .question || card.act.type == .plan ? card.act.words ?? kind(card.act.type) : kind(card.act.type)
        }
    }

    static func kind(_ type: OrbiAct.Kind) -> String {
        switch type {
        case .meal: String(localized: "orbi.kind.meal", defaultValue: "Meal")
        case .drink: String(localized: "orbi.kind.drink", defaultValue: "Drink")
        case .workout: String(localized: "orbi.kind.workout", defaultValue: "Workout")
        case .moment: String(localized: "orbi.kind.moment", defaultValue: "A quiet moment")
        case .checkin: String(localized: "orbi.kind.checkin", defaultValue: "Check-in")
        case .supplement: String(localized: "orbi.kind.supplement", defaultValue: "Supplements")
        case .action: String(localized: "orbi.kind.action", defaultValue: "Your actions")
        case .plan: String(localized: "orbi.kind.plan", defaultValue: "Your day")
        case .question: String(localized: "orbi.kind.question", defaultValue: "Your question")
        case .open: String(localized: "orbi.kind.open", defaultValue: "A page")
        case .message: String(localized: "orbi.kind.message", defaultValue: "Your message")
        case .note: String(localized: "orbi.kind.note", defaultValue: "Note for today")
        case .showWorkouts: String(localized: "orbi.kind.workouts", defaultValue: "Workouts")
        case .showExercises: String(localized: "orbi.kind.exercises", defaultValue: "Exercises")
        case .showArticles: String(localized: "orbi.kind.articles", defaultValue: "To read")
        case .suggestActions: String(localized: "orbi.kind.bank", defaultValue: "Ideas for your plan")
        case .recipes: String(localized: "orbi.kind.recipes", defaultValue: "Recipes")
        case .tips: String(localized: "orbi.kind.tips", defaultValue: "A few ideas")
        case .photo: String(localized: "orbi.kind.photo", defaultValue: "Photo")
        case .discomfort: String(localized: "orbi.ache.area.other", defaultValue: "Something in your body")
        }
    }
}
