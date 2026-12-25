import Foundation

/// A change of the day or of the usual week that waits for the member's yes.
struct OrbiPlan: Sendable, Equatable {
    let usual: Bool
    /// Today's date for a change of today; nil for the usual week.
    let date: String?
    let before: LifeDay
    let after: LifeDay
    /// What changed, in words.
    let lines: [String]
    /// The week to store (usual only), and the one it replaces.
    var life: FoodLife?
    var previousLife: FoodLife?
    /// Today's own change before this one.
    var previousChange: DayChange?
}

/// What a card holds once its act is under way.
enum OrbiResult: Sendable, Equatable {
    case nothing
    case meal(id: String, row: MealLog?)
    case drinks(name: String, ml: Int, count: Int)
    case entry(OrbiDayEntry)
    case checkin(day: String, cards: [SignalKind])
    case ticked(names: [String], already: [String])
    case plan(OrbiPlan)
    case answer(CoachReply)
    case workouts([WorkoutLibraryItem])
    case exercises([TrainingExercise])
    case articles([LibraryArticle])
    case bank([ActionCardRow])
    case recipes([RecipeSuggestion])
    case tips([OrbiTip])
    /// The app's own form about an ache. Its answers stay here: never in the history, never to a model.
    case ache(OrbiAche)
    /// Recipes from what is at home. Nothing goes on the list or in the plan without a tap.
    case kitchen(OrbiKitchen)
    /// `gone` were taken off, `added` came in.
    case pantry(added: [String], gone: [String])
    case groceries(added: [String], already: [String])
    /// Waits for a yes. Nothing takes it back afterwards: there is no such service.
    case spent(OrbiSpent)
    /// Waits for a yes.
    case days(OrbiDays)
    case short(OrbiShortSession)
    /// Orbi's own answer, with the articles found for it.
    case reply(OrbiAnswer, [LibraryArticle])
    /// What the photo shows; the member says whether it is right.
    case seen(OrbiSeen)
    /// The foods the kitchen's service read on it, each to keep or not.
    case fridge([OrbiFood])
    case menu(OrbiMenu)
    /// A shopping list proposed: waits for a yes, and stands with an Undo once it is on the groceries.
    case shopList(OrbiShopList)
    /// The list that is there, to tick. `names`: our foods in the member's language, by id.
    case shopLive(GroceryList, names: [String: String])
    /// Ticked, taken off, or put away.
    case shopped(OrbiShop)
    case household(OrbiHousehold)
    /// A recipe to follow step by step.
    case cook(OrbiCook, RecipeCard)
    /// A recipe read on a photo: kept as their own after a yes.
    case written(RecipeRead)
    /// One thing, done here.
    case play(OrbiPlay, OrbiPlayable)
    /// A workout told, with its exercises: waits for a yes, then stands with an Undo.
    case workoutLog(OrbiWorkoutLog)
    case exerciseHistory(OrbiExerciseHistory)
    /// The cards of a stretch once more, as they stand now (`recapped`).
    case recap(title: String, refs: [String])
    /// What he knows, to correct and to forget. A change of it: done, with its way back, except everything at once.
    case known([OrbiKnown.Part])
    case recalled(OrbiRecall)
}

/// Orbi's own words of one turn.
struct OrbiWords: Sendable, Equatable {
    var say: String?
    /// His question, with its answers to tap.
    var asks: OrbiAsk?
    var ask: String? { asks?.text }
    /// Easy · Medium · Hard under the question.
    var effort = false
    /// "Write to your practitioner" under the sentence.
    var referral = false
}

struct OrbiCard: Sendable, Equatable, Identifiable {
    enum State: Sendable, Equatable {
        case working, done
        /// Heard while they still talk: shown whole, written once they have finished.
        case live
        /// A plan waiting for yes or no.
        case asks
        case declined, undone
        case failed(String)
    }

    let ref: String
    var act: OrbiAct
    var state: State = .working
    var result: OrbiResult = .nothing
    var id: String { ref }
}

enum OrbiItem: Sendable, Equatable, Identifiable {
    /// `stopped`: a barrier caught it, so it is never sent again.
    case member(number: Int, text: String, stopped: Bool)
    case orbi(number: Int, words: OrbiWords)
    case fixed(number: Int, reply: CoachReply)
    case card(OrbiCard)
    /// A card of an earlier turn that was corrected: it is up to date there, and shown whole here once more.
    case again(number: Int, ref: String)

    var id: String {
        switch self {
        case .member(let n, _, _), .orbi(let n, _), .fixed(let n, _), .again(let n, _): "t\(n)"
        case .card(let card): card.ref
        }
    }
}

/// One card to carry out: a new one, or one completed by what was just said.
struct OrbiWork: Sendable, Equatable {
    let ref: String
    let isUpdate: Bool
    /// What the member just said about it.
    let change: OrbiAct
}

/// The thread, apart from the microphone, the network and the services.
struct OrbiConversation: Sendable, Equatable {
    private(set) var items: [OrbiItem] = []
    /// The cards of what they are telling now (docs/orbi.md, "While they talk"). Nothing of them is written.
    var live: [OrbiCard] = []
    /// Changed or taken away with a finger: only their words change it again; one taken away does not come back.
    private(set) var touched: Set<String> = []
    private(set) var dropped: [OrbiCard] = []
    /// Changed since the last question left: its answer does not know, and leaves them as they are.
    private var fresh: Set<String> = []
    /// Since when a card waits for its yes, as it stands now.
    private var asked: [String: Date] = [:]
    /// The exploration under way.
    private(set) var thread: OrbiThread?
    private var number = 0
    private var cards = 0

    static let historyTurns = 8
    static let recentActs = 20

    var isEmpty: Bool { items.isEmpty }

    private mutating func next() -> Int { number += 1; return number }

    mutating func said(_ text: String, stopped: Bool = false) {
        // Once the member speaks again, the quick answers of the last question are gone.
        for i in items.indices {
            if case .orbi(let n, var words) = items[i], words.effort || words.asks?.choices.isEmpty == false {
                words.effort = false
                words.asks?.choices = []
                items[i] = .orbi(number: n, words: words)
            }
        }
        items.append(.member(number: next(), text: text, stopped: stopped))
    }

    /// A sentence of the phone's own, without the server.
    mutating func says(_ words: String) { items.append(.orbi(number: next(), words: OrbiWords(say: words))) }

    /// The question he opened with, once they answer it: his turn, and the thread it begins.
    mutating func opens(with ask: OrbiCoachAsk) {
        items.append(.orbi(number: next(), words: OrbiWords(say: nil, asks: ask.asks)))
        thread = OrbiThread(topic: ask.topic, step: ask.step, asking: true, said: [], shown: [], key: nil)
    }

    /// A question of his left aside: nothing goes on from it.
    mutating func leaveQuestion() { thread = nil }

    // MARK: The recap

    /// Fewer than this need none.
    static let recapFrom = 3
    /// The cards a recap has shown already.
    var recapped: [String] {
        var out: [String] = []
        for card in allCards { if case .recap(_, let refs) = card.result { out += refs } }
        return Array(out.suffix(40))
    }

    /// What was written down since the last one, in its order.
    var toRecap: [String] {
        let shown = Set(recapped)
        return allCards.filter { $0.isKept && !shown.contains($0.ref) && ($0.state == .done || $0.state == .asks || $0.state == .working) }.map(\.ref)
    }

    /// The phone's own, after a rest: the same card as the server's.
    mutating func recap(_ title: String, _ refs: [String]) -> String {
        cards += 1
        let ref = "c\(cards)", recap = OrbiRecap(title: title, refs: refs)
        items.append(.card(OrbiCard(ref: ref, act: OrbiAct(type: .recap, payload: .recap(recap)), state: .done, result: .recap(title: title, refs: refs))))
        return ref
    }

    /// What was written down in the turn of this card: the server has not seen those refs.
    func turn(of ref: String) -> [String] {
        exchanges.first { $0.cards.contains { $0.ref == ref } }?.cards.filter { $0.ref != ref && ($0.isKept || Self.keeps.contains($0.act.type)) }.map(\.ref) ?? []
    }
    private static let keeps: Set<OrbiAct.Kind> = [.meal, .mealFix, .drink, .workout, .workoutLog, .moment, .checkin, .supplement, .action, .note, .pantry, .spent]

    /// The workout they can still correct with words: the last one told.
    var workout: OrbiWorkoutDraft? {
        for card in allCards.reversed() where card.state != .undone && card.state != .declined { if case .workoutLog(let log) = card.result { return OrbiWorkoutDraft(ref: card.ref, draft: log) } }
        return nil
    }

    /// What the server's reply makes of the exploration.
    mutating func explored(_ reply: OrbiReply, said: String) { thread = OrbiThread.next(thread, said: said, reply: reply) }

    mutating func fixed(_ reply: CoachReply) { items.append(.fixed(number: next(), reply: reply)) }

    /// A reply: its words, then one card per new act. An act with a known ref changes its card where it stands.
    /// `byTouch`: they changed it where it stands, and are looking at it.
    mutating func received(_ reply: OrbiReply, byTouch: Bool = false) -> [OrbiWork] {
        if let fixedReply = reply.fixed {
            endLive()
            fixed(CoachReply(answer: fixedReply.answer, suggestions: [], kind: fixedReply.kind == "emergency" ? .emergency : .referral))
            return []
        }
        // A tap on an earlier card comes through here too, and leaves the paragraph under way alone.
        let over = reply.mode == "end"
        var work: [OrbiWork] = over ? settle(reply) : []
        var new: [OrbiItem] = work.compactMap { item in live.first { $0.ref == item.ref }.map(OrbiItem.card) }
        let told = over ? Set(work.map(\.ref) + dropped.map(\.ref) + reply.gone) : []
        if over { endLive() }
        var refs: [String?] = []
        var workout = false
        for act in reply.acts {
            refs.append(act.ref)
            if let ref = act.ref {
                // Its card was made on the way, and holds this already.
                if told.contains(ref) { continue }
                guard let i = index(ref), case .card(var card) = items[i], card.act.type == act.type, card.state != .undone else { continue }
                card.act = card.act.settled(act)
                card.state = .working
                items[i] = .card(card)
                let shown = new.contains { if case .again(_, ref) = $0 { true } else { false } }
                if !byTouch, !shown, card.isKept, earlierCards.contains(ref) { new.append(.again(number: next(), ref: ref)) }
                work.append(OrbiWork(ref: ref, isUpdate: true, change: act))
            } else {
                cards += 1
                let ref = "c\(cards)"
                refs[refs.count - 1] = ref
                new.append(.card(OrbiCard(ref: ref, act: act)))
                work.append(OrbiWork(ref: ref, isUpdate: false, change: act))
                if act.type == .workout, act.effort == nil { workout = true }
            }
        }
        items += new
        if reply.say != nil || reply.ask != nil || reply.referral {
            var asks = reply.asks
            if let at = asks?.forAct, refs.indices.contains(at) { asks?.forRef = refs[at] }
            let words = OrbiWords(say: reply.say, asks: asks, effort: workout && reply.asks?.choices.isEmpty == true, referral: reply.referral)
            items.append(.orbi(number: next(), words: words))
        }
        return work
    }

    // MARK: While they talk

    /// A breath's reply: cards that changed in their place, new ones at the end, mistakes gone. `preview` = what a card holds, worked out without writing anything.
    mutating func heard(_ reply: OrbiReply, preview: (OrbiAct) -> OrbiResult) {
        live.removeAll { reply.gone.contains($0.ref) && !touched.contains($0.ref) }
        for act in reply.acts {
            if let ref = act.ref {
                if fresh.contains(ref) { continue }
                guard let i = live.firstIndex(where: { $0.ref == ref }), live[i].act.type == act.type else { continue }
                live[i].act = act
                live[i].result = preview(act)
                touched.remove(ref)
            } else {
                cards += 1
                live.append(OrbiCard(ref: "c\(cards)", act: act, state: .live, result: preview(act)))
            }
        }
    }

    mutating func change(live ref: String, preview: (OrbiAct) -> OrbiResult, _ change: (inout OrbiAct) -> Void) {
        guard let i = live.firstIndex(where: { $0.ref == ref }) else { return }
        change(&live[i].act)
        live[i].result = preview(live[i].act)
        touched.insert(ref)
        fresh.insert(ref)
    }

    mutating func drop(live ref: String) {
        guard let i = live.firstIndex(where: { $0.ref == ref }) else { return }
        dropped.append(live.remove(at: i))
        touched.insert(ref)
    }

    /// Nothing of the paragraph stays: it was dropped, or its cards are those of the turn now.
    mutating func endLive() { live = []; touched = []; dropped = []; fresh = [] }

    /// A question leaves with the cards as they stand.
    mutating func asksLive() { fresh = [] }

    /// What goes back with the next breath, and with the end. One they took away goes too, so that it is not made again.
    var cardsSoFar: [OrbiLiveCard] { (live + dropped).map { OrbiLiveCard(ref: $0.ref, act: $0.act, touched: touched.contains($0.ref)) } }

    /// The paragraph is over: each card as he corrected it last, to be written now. The page keeps them where they stand.
    private mutating func settle(_ reply: OrbiReply) -> [OrbiWork] {
        live.removeAll { reply.gone.contains($0.ref) && !fresh.contains($0.ref) }
        for i in live.indices {
            if !fresh.contains(live[i].ref), let act = reply.acts.first(where: { $0.ref == live[i].ref && $0.type == live[i].act.type }) { live[i].act = act }
            live[i].act.ref = nil
            live[i].state = .working
        }
        return live.map { OrbiWork(ref: $0.ref, isUpdate: false, change: $0.act) }
    }

    private func index(_ ref: String) -> Int? {
        items.firstIndex { if case .card(let card) = $0 { card.ref == ref } else { false } }
    }

    func card(_ ref: String) -> OrbiCard? {
        guard let i = index(ref), case .card(let card) = items[i] else { return nil }
        return card
    }

    /// The cards of earlier turns: they fold to one line once the member speaks again.
    var earlierCards: Set<String> {
        guard let last = items.lastIndex(where: { if case .member = $0 { true } else { false } }) else { return [] }
        return Set(items[..<last].compactMap { if case .card(let card) = $0 { card.ref } else { nil } })
    }

    var allCards: [OrbiCard] { items.compactMap { if case .card(let card) = $0 { card } else { nil } } }

    mutating func edit(_ ref: String, _ change: (inout OrbiAct) -> Void) {
        guard let i = index(ref), case .card(var card) = items[i] else { return }
        change(&card.act)
        items[i] = .card(card)
    }

    /// What waits for a yes, and since when it stands there as it is.
    var waiting: [(card: OrbiCard, since: Date)] { allCards.filter { $0.state == .asks }.map { ($0, asked[$0.ref] ?? .distantPast) } }

    /// They went on talking before he answered: it is one sentence.
    mutating func reword(said text: String, stopped: Bool = false) {
        guard case .member(let n, _, _) = items.last else { return }
        items[items.count - 1] = .member(number: n, text: text, stopped: stopped)
    }

    mutating func set(_ ref: String, state: OrbiCard.State? = nil, result: OrbiResult? = nil, now: Date = Date()) {
        guard let i = index(ref), case .card(var card) = items[i] else { return }
        // Asked anew, or what it asks has changed.
        if state == .asks || (card.state == .asks && result != nil && result != card.result) { asked[ref] = now }
        if let state { card.state = state }
        if let result { card.result = result }
        items[i] = .card(card)
    }

    /// The member changed the words of a message before sending it.
    mutating func reword(_ ref: String, _ words: String) {
        guard let i = index(ref), case .card(var card) = items[i] else { return }
        card.act.words = words
        items[i] = .card(card)
    }

    /// What the server is told was already done, so "it was hard" completes it instead of adding another.
    var recent: [OrbiRecent] {
        // The ache form is nobody's to complete but the member's.
        allCards.filter { $0.act.type != .discomfort && $0.act.type != .recap && $0.act.type != .memory && ($0.state == .done || $0.state == .working || $0.state == .asks) }
            .suffix(Self.recentActs)
            .map { OrbiRecent(ref: $0.ref, type: $0.act.type.rawValue, about: Self.about($0)) }
    }

    /// For the model: a list that is proposed can still be changed, one that is on the groceries cannot. No food and no dish of it is named.
    static func about(_ card: OrbiCard) -> String {
        if case .workoutLog(let log) = card.result { return String(((card.state == .asks ? "proposed, waits for a yes: " : "saved: ") + log.line).prefix(120)) }
        var list: OrbiShopList?
        if case .shopping(let shop) = card.act.payload { list = shop.list }
        if case .shopList(let now) = card.result { list = now }
        guard let list else { return shown(card.result) ?? about(card.act) }
        let people = list.ask.people.map { ", \($0) people" } ?? ""
        return (card.state == .asks ? "list proposed, waits for a yes" : "list put on the groceries") + ": from \(list.ask.from), \(list.ask.days) days" + people
    }

    /// What he offered, by name, so that "the breathing one" can be found again.
    private static func shown(_ result: OrbiResult) -> String? {
        let names: [String]
        switch result {
        case .workouts(let list): names = list.map(\.title)
        case .articles(let list): names = list.map(\.title)
        case .bank(let list): names = list.map(\.title)
        case .recipes(let list): names = list.map(\.title)
        default: return nil
        }
        return "shown: " + String(names.enumerated().map { "\($0.offset + 1) \($0.element)" }.joined(separator: "; ").prefix(110))
    }

    static func about(_ act: OrbiAct) -> String {
        let parts: [String?] = [act.words, act.name, act.kind, act.id, act.slot, act.at, act.minutes.map { "\($0) min" }, act.effort, act.page, act.query, act.of, night(act), titles(act)]
        return String(parts.compactMap { $0 }.joined(separator: ", ").prefix(120))
    }

    /// The hours they told, so that "no, at six" finds its card.
    private static func night(_ act: OrbiAct) -> String? {
        guard let night = act.night else { return nil }
        return [night.bed.map { "to bed \($0)" }, night.wake.map { "up \($0)" }].compactMap { $0 }.joined(separator: " ")
    }

    /// So that "the second one" can be found again: recipes and dishes by name. What is at home, money and a photo's foods are never named here.
    private static func titles(_ act: OrbiAct) -> String? {
        switch act.payload {
        case .kitchen(let kitchen): kitchen.recipes.map(\.card.title).joined(separator: "; ")
        case .menu(let menu): menu.picks.map(\.dish.name).joined(separator: "; ")
        case .short(let short): "\(short.minutes) min"
        case .days(let days): "\(days.kind.rawValue) \(days.from)"
        case .shopping(let shop): shop.step.rawValue
        case .cook(let cook): cook.title
        case .mealFix(let fix): fix.name
        case .play(let play): play.title
        case .workoutLog(let log): log.line
        case .history(let history): history.name
        default: nil
        }
    }

    /// The turns before what the member says now.
    var history: [OrbiTurn] {
        var turns: [OrbiTurn] = []
        for item in items {
            switch item {
            case .member(_, let text, false): turns.append(OrbiTurn(role: "member", text: String(text.prefix(600))))
            case .orbi(_, let words): turns.append(OrbiTurn(role: "orbi", text: [words.say, words.ask].compactMap { $0 }.joined(separator: " ")))
            case .card(let card):
                // His own answer is part of what was said.
                if case .answer(let answer) = card.act.payload { turns.append(OrbiTurn(role: "orbi", text: String(answer.words.prefix(600)))) }
            case .member, .fixed, .again: break
            }
        }
        if case .member(_, _, false) = items.last, !turns.isEmpty { turns.removeLast() }
        return Array(turns.suffix(Self.historyTurns))
    }

    /// The questions already answered, then this one: what the coach is asked.
    func coachHistory(_ question: String) -> [CoachMessage] {
        var messages: [CoachMessage] = []
        for card in allCards where card.act.type == .question {
            guard case .answer(let reply) = card.result, reply.kind == .answer, let asked = card.act.words else { continue }
            messages.append(CoachMessage(role: .user, text: String(asked.prefix(CoachLogic.maxCharacters))))
            messages.append(CoachMessage(role: .assistant, text: String(reply.answer.prefix(CoachLogic.maxCharacters))))
        }
        messages.append(CoachMessage(role: .user, text: String(question.prefix(CoachLogic.maxCharacters))))
        return Array(messages.suffix(CoachLogic.maxMessages))
    }
}
