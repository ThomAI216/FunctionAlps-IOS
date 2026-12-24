import Foundation

/// The page where an action is chosen: the bank sorted by signal. Pure; the page only draws it.
struct ActionPick {
    struct Entry: Identifiable {
        let card: ActionCardRow
        let look: ActionLook
        /// Already in the member's plan.
        let added: Bool
        var id: String { card.id }
    }

    let entries: [Entry]
    /// How many cards of the chosen signal show before "All actions", and how many of the others.
    static let first = 3, others = 2

    init(cards: [ActionCardRow], plan: HabitPlan?) {
        let own = PlanAccess.cardIds(in: plan)
        entries = cards.map { Entry(card: $0, look: ActionLook.of($0), added: own.contains($0.id)) }
    }

    /// The signals that have a card, in the order of the chips.
    var signals: [ActionSignal] { ActionSignal.allCases.filter { signal in entries.contains { $0.look.signal == signal } } }

    /// The cards of a signal, what can still be added first.
    func cards(_ signal: ActionSignal) -> [Entry] {
        let own = entries.filter { $0.look.signal == signal }
        return own.filter { !$0.added } + own.filter(\.added)
    }

    /// One card each from the signals beside the chosen one.
    func beside(_ signal: ActionSignal) -> [Entry] {
        Array(signals.filter { $0 != signal }.compactMap { cards($0).first { !$0.added } }.prefix(Self.others))
    }

    /// Anything the short page leaves out.
    func hasMore(than signal: ActionSignal) -> Bool { entries.count > min(Self.first, cards(signal).count) + beside(signal).count }

    /// The routine most of these cards are for, and how many more it can take.
    static func room(_ shown: [Entry], plan: HabitPlan) -> (slot: HabitSlot, left: Int)? {
        let slots = shown.map { $0.card.defaultSlot.flatMap(HabitSlot.init(rawValue:)) ?? .midday }
        guard let slot = HabitSlot.order.max(by: { a, b in slots.filter { $0 == a }.count < slots.filter { $0 == b }.count }), !slots.isEmpty else { return nil }
        return (slot, max(0, RoutineRules.cap(slot, plan: plan) - RoutineRules.count(slot, plan: plan)))
    }
}
