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
        case .kitchen, .pantry, .groceries, .spent, .days, .short, .reply, .seen, .fridge, .menu,
             .shopList, .shopLive, .shopped, .household, .cook, .written: OrbiFallbackCard(model: model, card: card, theme: theme)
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
        case .meal, .drinks, .entry, .checkin, .plan, .pantry, .days, .shopList, .shopped, .household, .written: true
        case .groceries(let added, _): !added.isEmpty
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
        case .kitchen(let kitchen): kitchen.recipes.map(\.card.title).joined(separator: ", ")
        case .menu(let menu): menu.picks.first?.dish.name ?? kind(.menu)
        case .short(let short): "\(short.title), \(short.minutes) min"
        case .pantry, .groceries, .days, .spent, .shopList, .shopLive, .shopped, .household: detail(card) ?? kind(card.act.type)
        case .fridge(let foods): foods.map(\.name).joined(separator: ", ")
        case .cook(let cook, _): cook.title
        case .written(let read): read.title
        default: card.act.type == .question || card.act.type == .plan ? card.act.words ?? kind(card.act.type) : kind(card.act.type)
        }
    }

    /// The one line under a newer card's title.
    static func detail(_ card: OrbiCard) -> String? {
        switch card.result {
        case .pantry(let added, let gone): pantry(added, gone)
        case .groceries(let added, let already): (added + already).joined(separator: ", ")
        case .spent(let spent): ["\(GroceryLogic.number(spent.chf)) CHF", spent.label].compactMap { $0 }.joined(separator: ", ")
        case .days(let days): self.days(days)
        case .short(let short): String(localized: "orbi.short.instead", defaultValue: "\(short.minutes) min instead of \(short.fullMinutes)")
        case .shopList(let list): shopList(list)
        case .shopLive(let list, _):
            GroceryLogic.counts(list).toBuy == 0 ? String(localized: "orbi.shop.none", defaultValue: "Nothing left to buy")
                : String(localized: "orbi.shop.left", defaultValue: "\(GroceryLogic.counts(list).toBuy) left to buy")
        case .shopped(let shop): shopped(shop)
        case .household(let told): household(told)
        default: card.act.words
        }
    }

    /// "Baked salmon, Bean chili", else the things they named.
    static func shopList(_ list: OrbiShopList) -> String {
        (list.recipes.isEmpty ? list.own.map(\.name) : list.recipes.map(\.title)).joined(separator: ", ")
    }

    private static func shopped(_ shop: OrbiShop) -> String? {
        let names = shop.lines.map(\.name).joined(separator: ", ")
        switch shop.step {
        case .bought:
            return String(localized: "orbi.shop.away", defaultValue: "Your shopping is in your kitchen")
        case .remove where !names.isEmpty:
            // A food of a dish or of the plan stays in it: it is ticked off, and that is said.
            let kept = shop.lines.filter { $0.how == .tick }.map(\.name).joined(separator: ", "), gone = shop.lines.filter { $0.how != .tick }.map(\.name).joined(separator: ", ")
            var parts: [String] = []
            if !gone.isEmpty { parts.append(String(localized: "orbi.shop.removed", defaultValue: "Taken off: \(gone)")) }
            if !kept.isEmpty { parts.append(String(localized: "orbi.shop.kept", defaultValue: "Ticked off, it belongs to a dish: \(kept)")) }
            return parts.joined(separator: " · ")
        case .untick where !names.isEmpty: return String(localized: "orbi.shop.back", defaultValue: "Back on the list: \(names)")
        default: return names.isEmpty ? nil : String(localized: "orbi.shop.basket", defaultValue: "In the basket: \(names)")
        }
    }

    private static func household(_ told: OrbiHousehold) -> String {
        var parts: [String] = []
        if let adults = told.adults { parts.append(String(localized: "orbi.home.adults", defaultValue: "Adults: \(adults)")) }
        if let children = told.children { parts.append(String(localized: "orbi.home.children", defaultValue: "Children: \(children)")) }
        if let minutes = told.cookWeekday { parts.append(String(localized: "orbi.home.weekday", defaultValue: "\(minutes) min to cook on weekdays")) }
        if let minutes = told.cookWeekend { parts.append(String(localized: "orbi.home.weekend", defaultValue: "\(minutes) min at the weekend")) }
        if let chf = told.budgetChf { parts.append(String(localized: "orbi.home.budget", defaultValue: "\(chf) CHF a week for food")) }
        return parts.joined(separator: ", ")
    }

    private static func pantry(_ added: [String], _ gone: [String]) -> String {
        var parts: [String] = []
        if !added.isEmpty { parts.append(added.joined(separator: ", ")) }
        if !gone.isEmpty {
            let names = gone.joined(separator: ", ")
            parts.append(String(localized: "orbi.pantry.gone", defaultValue: "Finished: \(names)"))
        }
        return parts.joined(separator: " · ")
    }

    private static func days(_ days: OrbiDays) -> String {
        let first = PlanLogic.dayHeading(for: days.from)
        let when = days.from == days.to ? first : first + " – " + PlanLogic.dayHeading(for: days.to)
        return DayWords.change(days.kind) + ", " + when
    }

    static func missing(_ foods: [String]) -> String {
        let names = foods.joined(separator: ", ")
        return String(localized: "orbi.kitchen.missing", defaultValue: "Still to buy: \(names)")
    }

    static func subject(_ subject: OrbiSeen.Subject) -> String {
        switch subject {
        case .meal: String(localized: "orbi.photo.meal", defaultValue: "A meal")
        case .menu: String(localized: "orbi.photo.menu", defaultValue: "A menu")
        case .supplement: String(localized: "orbi.photo.supplement", defaultValue: "A supplement")
        case .fridge: String(localized: "orbi.photo.fridge", defaultValue: "My kitchen")
        case .recipe: String(localized: "orbi.photo.recipe", defaultValue: "A recipe")
        case .other: String(localized: "orbi.photo.other", defaultValue: "Something else")
        }
    }

    static func kind(_ type: OrbiAct.Kind) -> String {
        switch type {
        case .kitchen: String(localized: "orbi.kind.kitchen", defaultValue: "From your kitchen")
        case .shopping: String(localized: "orbi.kind.groceries", defaultValue: "Your shopping list")
        case .household: String(localized: "orbi.kind.household", defaultValue: "Your home")
        case .cook: String(localized: "orbi.kind.cook", defaultValue: "Step by step")
        case .mealFix: String(localized: "orbi.kind.mealFix", defaultValue: "Your meal, corrected")
        case .pantry: String(localized: "orbi.kind.pantry", defaultValue: "Your kitchen")
        case .groceries: String(localized: "orbi.kind.groceries", defaultValue: "Your shopping list")
        case .spent: String(localized: "orbi.kind.spent", defaultValue: "What you paid")
        case .dayChange: String(localized: "orbi.kind.days", defaultValue: "A different day")
        case .workoutShort: String(localized: "orbi.kind.short", defaultValue: "A shorter session")
        case .answer: String(localized: "orbi.kind.answer", defaultValue: "An answer")
        case .seen: String(localized: "orbi.kind.seen", defaultValue: "What I see")
        case .menu: String(localized: "orbi.kind.menu", defaultValue: "The menu")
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
