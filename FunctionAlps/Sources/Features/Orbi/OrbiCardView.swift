import SwiftUI

/// One card of the conversation, whole. Earlier offers, and what was taken back, are one line that opens again with a tap.
struct OrbiCardView: View {
    let model: OrbiModel
    let card: OrbiCard
    /// How many of the things it proposes show (`OrbiPile`).
    var most = Int.max
    @Binding var subject: OrbiSeen.Subject?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if model.folds(card) { OrbiFoldedCard(card: card, onOpen: unfold) } else { whole }
    }

    private func unfold() {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.4)) { _ = model.unfolded.insert(card.ref) }
    }

    @ViewBuilder
    private var whole: some View {
        switch card.result {
        case .meal(let id, let row): meal(id, row)
        case .kitchen(let kitchen): OrbiKitchenCards(model: model, card: card, kitchen: kitchen)
        case .short(let short): OrbiShortCard(model: model, card: card, short: short)
        case .reply(let answer, let articles): OrbiAnswerCard(model: model, answer: answer, articles: articles)
        case .answer(let reply): OrbiCoachAnswer(reply: reply)
        case .menu(let menu): OrbiMenuCard(model: model, card: card, menu: menu)
        case .seen(let seen): OrbiSeenCard(model: model, card: card, chosen: $subject, seen: seen)
        case .fridge(let foods): OrbiFridgeCard(model: model, card: card, foods: foods)
        case .ache(let form): OrbiAcheView(model: model, ref: card.ref, form: form)
        case .plan(let plan): OrbiPlanCard(model: model, card: card, plan: plan)
        case .workouts, .exercises, .articles, .bank, .recipes, .tips: OrbiOfferCards(model: model, card: card, most: most)
        case .shopList(let list): OrbiShoppingCard(list: OrbiShopping(list, proposed: card.state != .done), touch: .proposal(model, card, list))
        case .shopLive(let list, let names): OrbiShoppingCard(list: OrbiShopping(list: list, names: names), touch: .live(model, card, list))
        case .play(let play, let thing): OrbiPlayCard(model: model, card: card, play: play, thing: thing)
        case .cook(let cook, let recipe): OrbiCookCard(model: model, card: card, cook: cook, recipe: recipe)
        case .drinks, .entry, .checkin, .ticked, .pantry, .groceries, .spent, .days, .shopped, .household, .written: OrbiWrittenCard(model: model, card: card)
        case .workoutLog(let log): OrbiWorkoutLogCard(model: model, card: card, log: log)
        case .exerciseHistory(let history): OrbiHistoryCard(history: history)
        case .recap(let title, let refs): OrbiRecapCard(model: model, title: title, refs: refs)
        case .known(let parts): OrbiKnownCard(model: model, ref: card.ref, parts: parts)
        case .recalled(.forgetAll): OrbiAskCard(model: model, card: card, title: OrbiTitles.title(card), detail: OrbiTitles.detail(card) ?? "", tone: .plan, figure: .art(.talk)) { EmptyView() }
        case .recalled: OrbiSlimCard(model: model, card: card, title: OrbiTitles.title(card), detail: OrbiTitles.detail(card), tone: .plan, figure: .art(.talk))
        case .nothing: bare
        }
    }

    private func meal(_ id: String?, _ row: MealLog?) -> some View {
        OrbiMealCard(model: model, card: card, id: id, row: row)
    }

    /// Before anything came back, and the cards that only wait for the member.
    @ViewBuilder
    private var bare: some View {
        switch card.act.type {
        case .meal: meal(nil, nil)
        case .message: OrbiLetterCard(model: model, card: card)
        case .photo: OrbiPhotoAsk(model: model, card: card)
        case .seen: OrbiSeenCard(model: model, card: card, chosen: $subject, seen: OrbiSeen(of: .other))
        // A list on its way, or that could not be read, says so; another page is one quiet tap, because they asked to see it.
        case .open where card.act.page != "groceries": OrbiOpenCard(page: card.act.page ?? "home")
        default:
            OrbiSlimCard(model: model, card: card, title: OrbiTitles.kind(card.act.type), detail: card.act.words, tone: OrbiTone(card.act.type), figure: OrbiCardWords.figure(card.act.type))
        }
    }
}

/// What was offered from the app.
private struct OrbiOfferCards: View {
    let model: OrbiModel
    let card: OrbiCard
    let most: Int

    var body: some View {
        switch card.result {
        case .workouts(let items): OrbiWorkouts(model: model, ref: card.ref, items: Array(items.prefix(most)))
        case .exercises(let items): OrbiExercises(model: model, ref: card.ref, items: items, area: nil, title: OrbiTitles.kind(.showExercises))
        case .articles(let items): OrbiArticles(model: model, items: Array(items.prefix(most)))
        case .bank(let cards): OrbiBank(model: model, ref: card.ref, cards: Array(cards.prefix(most)))
        case .recipes(let recipes): OrbiRecipes(model: model, recipes: Array(recipes.prefix(most)), prep: card.act.prep == true)
        case .tips(let tips): OrbiTips(tips: Array(tips.prefix(most)))
        default: EmptyView()
        }
    }
}

/// What was written, or waits for a yes to be.
private struct OrbiWrittenCard: View {
    let model: OrbiModel
    let card: OrbiCard

    private var tone: OrbiTone { OrbiTone(card.act.type) }
    private var figure: OrbiFigure { OrbiCardWords.figure(card.act.type) }

    var body: some View {
        switch card.result {
        case .drinks(let name, let ml, let count):
            OrbiSlimCard(model: model, card: card, title: OrbiCardWords.drink(name, count), detail: OrbiCardWords.drinkDetail(ml: ml, count: count, at: card.act.at),
                         tone: .drink, figure: .sketch(.cups(count))) { OrbiDrinkTools(model: model, card: card, ml: ml, count: count) }
        case .entry(let entry):
            OrbiSlimCard(model: model, card: card, title: OrbiTitles.entryTitle(entry, name: card.act.name), detail: OrbiCardWords.entry(entry),
                         tone: OrbiCardWords.tone(entry), figure: OrbiCardWords.figure(entry)) { OrbiEntryTools(model: model, card: card, entry: entry) }
        case .checkin(let day, let signals): OrbiCheckinCard(model: model, card: card, day: day, signals: signals)
        case .ticked(let names, let already): ticked(names, already)
        case .pantry(let added, _) where added.isEmpty: simple(OrbiTitles.kind(.pantry), OrbiTitles.detail(card), tone, figure)
        case .pantry(let added, _):
            OrbiSlimCard(model: model, card: card, title: OrbiTitles.kind(.pantry), detail: OrbiTitles.detail(card), tone: tone, figure: figure) {
                OrbiStockTools(model: model, card: card, foods: added)
            }
        case .groceries(let added, let already): groceries(added, already)
        case .days(let days):
            OrbiAskCard(model: model, card: card, title: DayWords.change(days.kind), detail: OrbiTitles.when(days), tone: .plan, figure: .art(.contour)) {
                OrbiDaysTools(model: model, card: card, days: days)
            }
        case .spent(let spent):
            OrbiAskCard(model: model, card: card, title: Kitchen.paid(spent.chf), detail: spent.label ?? OrbiTitles.kind(.spent),
                        note: String(localized: "orbi.spent.note", defaultValue: "Once noted, I can't take it back from here."), tone: .kitchen, figure: .art(.hob)) {
                OrbiSpentTools(model: model, card: card, spent: spent)
            }
        case .shopped: simple(OrbiTitles.kind(.shopping), OrbiTitles.detail(card), tone, figure)
        case .household(let told):
            OrbiSlimCard(model: model, card: card, title: OrbiTitles.kind(.household), detail: OrbiTitles.detail(card), tone: tone, figure: figure) {
                OrbiHouseholdTools(model: model, card: card, told: told)
            }
        case .written(let read):
            OrbiAskCard(model: model, card: card, title: read.title, detail: read.ingredients.map(\.name).joined(separator: ", "), tone: .kitchen, figure: .art(.hob)) { EmptyView() }
        default: EmptyView()
        }
    }

    private func simple(_ title: String, _ detail: String?, _ tone: OrbiTone, _ figure: OrbiFigure) -> some View {
        OrbiSlimCard(model: model, card: card, title: title, detail: detail, tone: tone, figure: figure)
    }

    private func ticked(_ names: [String], _ already: [String]) -> some View {
        let all = names.isEmpty ? already : names
        let words = names.isEmpty ? String(localized: "orbi.ticked.already", defaultValue: "Already ticked.") : String(localized: "orbi.ticked", defaultValue: "Ticked for today.")
        let more: String? = names.isEmpty || already.isEmpty ? nil : String(localized: "orbi.ticked.already", defaultValue: "Already ticked.") + " " + already.joined(separator: ", ")
        return simple(all.joined(separator: ", "), [words, more].compactMap { $0 }.joined(separator: "\n"), tone, figure)
    }

    private func groceries(_ added: [String], _ already: [String]) -> some View {
        let there: String? = already.isEmpty ? nil : String(localized: "orbi.list.already", defaultValue: "Already on it: \(already.joined(separator: ", "))")
        let new: String? = added.isEmpty ? nil : added.joined(separator: ", ")
        // A tap: the whole list, here.
        return OrbiSlimCard(model: model, card: card, title: OrbiTitles.kind(.groceries), detail: [new, there].compactMap { $0 }.joined(separator: "\n"), tone: tone, figure: figure) {
            OrbiLink(title: String(localized: "orbi.shop.whole", defaultValue: "See what is left to buy")) { model.showList() }
        }
    }
}

/// An earlier card: its colour and its name.
struct OrbiFoldedCard: View {
    let card: OrbiCard
    let onOpen: () -> Void
    @Environment(\.orbiPaint) private var paint
    @Environment(\.groundInk) private var inks

    private var gone: Bool { card.state == .undone }

    private var words: String {
        gone ? OrbiTitles.title(card) + " · " + String(localized: "orbi.undone", defaultValue: "Taken back.") : OrbiTitles.title(card)
    }

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Capsule().fill(Color(OrbiTone(card.act.type).tint(dark: paint.dark)).opacity(gone ? 0.4 : 1)).frame(width: 5, height: 24)
                Text(words).font(FATypography.sans(15, .medium, relativeTo: .callout)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                if !gone { Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true) }
            }
            .foregroundStyle(inks.ink)
            .padding(.horizontal, 16).frame(minHeight: 48)
            .modifier(CheckinPane(paint: paint, radius: 20))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(gone)
    }
}
