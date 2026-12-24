import Foundation

/// What a card is called, on its own and folded.
enum OrbiTitles {
    static func title(_ card: OrbiCard) -> String {
        switch card.result {
        case .meal(_, let row): row?.name ?? card.act.words ?? kind(.meal)
        case .drinks(let name, _, let count): count > 1 ? "\(count) × \(name)" : name
        case .entry(let entry): entryTitle(entry, name: card.act.name)
        case .ticked(let names, let already): (names + already).joined(separator: ", ")
        case .ache(let form): form.area.title
        // One or a few signals are named; the whole of it is a check-in.
        case .checkin(_, let signals) where !signals.isEmpty && signals.count <= 3: signals.map { SignalText.title($0) }.joined(separator: ", ")
        case .kitchen(let kitchen): kitchen.recipes.map(\.card.title).joined(separator: ", ")
        case .menu(let menu): menu.picks.first?.dish.name ?? kind(.menu)
        case .short(let short): "\(short.title), \(short.minutes) min"
        case .cook(let cook, _): cook.title
        case .play(let play, _): play.title
        case .written(let read): read.title
        case .workoutLog(let log): log.title
        case .exerciseHistory(let history): history.name ?? kind(.exerciseHistory)
        case .recap(let title, _): title
        case .recalled(let recall): recalled(recall)
        case .pantry, .groceries, .days, .spent, .shopList, .shopLive, .shopped, .household: detail(card) ?? kind(card.act.type)
        case .fridge(let foods): foods.map(\.name).joined(separator: ", ")
        default: card.act.type == .question || card.act.type == .plan ? card.act.words ?? kind(card.act.type) : kind(card.act.type)
        }
    }

    /// The member's own word for a workout, else its kind.
    static func entryTitle(_ entry: OrbiDayEntry, name: String?) -> String {
        if let name, !name.isEmpty { return name.prefix(1).uppercased() + String(name.dropFirst()) }
        switch entry {
        case .training(let session): return DayWords.sport(session.kind)
        case .moment(let moment): return DayWords.moment(moment.kind)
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
        case .shopList(let list): (list.recipes.isEmpty ? list.own.map(\.name) : list.recipes.map(\.title)).joined(separator: ", ")
        case .shopLive(let list, _): left(GroceryLogic.counts(list).toBuy)
        case .shopped(let shop): shopped(shop)
        case .household(let told): household(told)
        case .workoutLog(let log): log.line
        case .recalled(.forget(let items)): items.map(\.text).joined(separator: "\n")
        case .recalled(.correct(_, let text, _)): text
        case .recalled(.forgetAll): String(localized: "orbi.known.forgetAll.note", defaultValue: "Everything I know of you, for good. There is no way back.")
        default: card.act.words
        }
    }

    private static func recalled(_ recall: OrbiRecall) -> String {
        switch recall {
        case .read: kind(.memory)
        case .forget: String(localized: "orbi.known.forgotten", defaultValue: "Forgotten")
        case .forgetAll: String(localized: "orbi.known.forgetAll", defaultValue: "Forget everything")
        case .correct: String(localized: "orbi.known.corrected", defaultValue: "Corrected")
        }
    }

    private static func left(_ count: Int) -> String {
        count == 0 ? String(localized: "orbi.shop.none", defaultValue: "Nothing left to buy") : String(localized: "orbi.list.left", defaultValue: "\(count) left to buy")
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
        default: return names.isEmpty ? nil : String(localized: "orbi.list.basket", defaultValue: "In the basket: \(names)")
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

    private static func days(_ days: OrbiDays) -> String { DayWords.change(days.kind) + ", " + when(days) }

    /// "Sat 26 Dec", "Mon 28 Dec – Fri 1 Jan", with the hour and how many they are.
    static func when(_ days: OrbiDays) -> String {
        let first = PlanLogic.dayHeading(for: days.from)
        let dates = days.from == days.to ? first : first + " – " + PlanLogic.dayHeading(for: days.to)
        let people = days.people.map { String(localized: "orbi.days.people", defaultValue: "\($0) people") }
        return [dates, days.at, people].compactMap { $0 }.joined(separator: ", ")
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
        case .workoutLog: String(localized: "orbi.kind.workout", defaultValue: "Workout")
        case .exerciseHistory: String(localized: "orbi.kind.history", defaultValue: "Last times")
        case .memory: String(localized: "orbi.kind.memory", defaultValue: "What I know of you")
        case .recap: String(localized: "orbi.recap.title", defaultValue: "What I wrote down")
        case .kitchen: String(localized: "orbi.kind.kitchen", defaultValue: "From your kitchen")
        case .pantry: String(localized: "orbi.kind.pantry", defaultValue: "Your kitchen")
        case .groceries, .shopping: String(localized: "orbi.kind.groceries", defaultValue: "Your shopping list")
        case .household: String(localized: "orbi.kind.household", defaultValue: "Your home")
        case .play: String(localized: "orbi.kind.play", defaultValue: "For now")
        case .cook: String(localized: "orbi.kind.cook", defaultValue: "Step by step")
        case .mealFix: String(localized: "orbi.kind.mealFix", defaultValue: "Your meal, corrected")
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
