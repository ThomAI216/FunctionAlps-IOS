import SwiftUI

/// The newer cards in their plainest form, until each has its own (docs/orbi.md, "The acts"): the words, and every tap `OrbiModel` can carry out.
struct OrbiFallbackCard: View {
    let model: OrbiModel
    let card: OrbiCard
    let theme: HomeTheme
    @Environment(AppRouter.self) private var router
    @State private var running: TrainingSession?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            switch card.result {
            case .kitchen(let kitchen): self.kitchen(kitchen)
            case .short(let short): self.short(short)
            case .reply(let answer, let articles): reply(answer, articles)
            case .seen(let seen): self.seen(seen)
            case .fridge(let foods): fridge(foods)
            case .menu(let menu): self.menu(menu)
            case .shopList, .shopLive, .cook, .written: OrbiShopFallback(model: model, card: card, theme: theme)
            default: plain
            }
        }
        .fullScreenCover(item: $running) { session in
            TrainingRunFlow(session: session, entryId: entryId) { running = nil }
        }
    }

    private var plain: some View {
        VStack(alignment: .leading, spacing: 12) {
            OrbiPlainCard(title: OrbiTitles.kind(card.act.type), detail: OrbiTitles.detail(card), theme: theme)
            if card.state == .asks {
                TalkButton(title: String(localized: "orbi.yes", defaultValue: "Yes"), theme: theme, main: true) { model.yes(card.ref) }
                TalkButton(title: String(localized: "life.different.leave", defaultValue: "Leave it"), theme: theme, main: false) { model.leaveIt(card.ref) }
            }
            error(card.ref)
        }
    }

    @ViewBuilder
    private func error(_ key: String) -> some View {
        if let message = model.offerErrors[key] {
            Text(message).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Added with a tap, taken back with another.
    @ViewBuilder
    private func offer(_ key: String, _ title: String, done: String, add: @escaping () -> Void) -> some View {
        if model.added.contains(key) {
            HStack {
                Text(done).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(theme.muted)
                Spacer()
                TalkLink(title: String(localized: "story.undo", defaultValue: "Undo"), theme: theme) { model.takeOff(key) }
            }
        } else {
            TalkButton(title: title, theme: theme, main: false, busy: model.busy.contains(key), action: add)
        }
        error(key)
    }

    // MARK: The kitchen

    private func kitchen(_ kitchen: OrbiKitchen) -> some View {
        ForEach(kitchen.recipes) { recipe in
            VStack(alignment: .leading, spacing: 10) {
                OrbiRecipes(recipes: [recipe.card], prep: false, theme: theme)
                Text(recipe.why).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
                if !recipe.missing.isEmpty {
                    Text(OrbiTitles.missing(recipe.missing)).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                    offer(card.ref + "|list|" + recipe.id, String(localized: "orbi.kitchen.list", defaultValue: "Add them to my list"),
                          done: String(localized: "orbi.kitchen.listed", defaultValue: "On your list.")) { model.addMissing(recipe, ref: card.ref) }
                }
                if recipe.plan != nil {
                    offer(card.ref + "|plan|" + recipe.id, String(localized: "orbi.kitchen.plan", defaultValue: "Put it in my plan"),
                          done: String(localized: "orbi.kitchen.planned", defaultValue: "In your plan.")) { model.putInPlan(recipe, ref: card.ref) }
                }
            }
        }
    }

    // MARK: Training

    private var entryId: String? { if case .short(let short) = card.result { short.entryId } else { nil } }

    @ViewBuilder
    private func short(_ short: OrbiShortSession) -> some View {
        OrbiPlainCard(title: short.title, detail: OrbiTitles.detail(card), theme: theme)
        TalkButton(title: String(localized: "orbi.short.start", defaultValue: "Start"), theme: theme, main: true) {
            Task {
                if let session = await model.shortened(short) { running = session } else { whole(short) }
            }
        }
        TalkButton(title: String(localized: "orbi.short.whole", defaultValue: "Keep the whole session"), theme: theme, main: false) { whole(short) }
    }

    private func whole(_ short: OrbiShortSession) {
        router.push(.trainingEntry(sessionId: short.sessionId, entryId: short.entryId))
    }

    // MARK: His answer

    @ViewBuilder
    private func reply(_ answer: OrbiAnswer, _ articles: [LibraryArticle]) -> some View {
        Text(answer.words).font(FATypography.sans(17, relativeTo: .body)).lineSpacing(4).foregroundStyle(theme.ink).fixedSize(horizontal: false, vertical: true)
        if !articles.isEmpty { OrbiArticles(items: articles, theme: theme) }
    }

    // MARK: A photo, a menu

    @ViewBuilder
    private func seen(_ seen: OrbiSeen) -> some View {
        if card.state == .done, !model.added.contains(card.ref + "|photo") {
            ForEach([OrbiSeen.Subject.meal, .menu, .supplement, .fridge, .recipe], id: \.self) { subject in
                TalkButton(title: OrbiTitles.subject(subject), theme: theme, main: subject == seen.of) { model.confirmPhoto(card.ref, as: subject) }
            }
            error(card.ref)
        }
    }

    /// Here only what the photo shows clearly is kept; the card to come asks about each.
    @ViewBuilder
    private func fridge(_ foods: [OrbiFood]) -> some View {
        let clear = foods.filter { $0.sure != false }
        OrbiPlainCard(title: OrbiTitles.kind(.seen), detail: foods.map(\.name).joined(separator: ", "), theme: theme)
        if !clear.isEmpty {
            offer(card.ref + "|pantry", String(localized: "orbi.fridge.keep", defaultValue: "Keep them in my kitchen"),
                  done: String(localized: "orbi.fridge.kept", defaultValue: "In your kitchen.")) { model.keepFoods(card.ref, names: Set(clear.map(\.name))) }
        }
    }

    @ViewBuilder
    private func menu(_ menu: OrbiMenu) -> some View {
        ForEach(Array(menu.picks.enumerated()), id: \.offset) { _, pick in
            Button { model.take(pick.dish, ref: card.ref) } label: { OrbiPlainCard(title: pick.dish.name, detail: pick.why, theme: theme) }.buttonStyle(.plain)
        }
        if menu.nothingNoted == true {
            Text(String(localized: "menu.allergy", defaultValue: "Tell the restaurant about any allergy. We know of none for you."))
                .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
        }
    }
}
