import SwiftUI

/// "Add to my plan" at a moment of the member's choosing, the card's own suggestion first. A routine that is full (3 · 6 · 3, or 2 each
/// for a new member) is listed but cannot be picked: a full routine is the point where adding more burns people out (owner, 2026-10-06).
struct ActionAddMenu<Mark: View>: View {
    let card: ActionCardRow
    let plan: HabitPlan
    let onAdd: (HabitSlot?) -> Void
    @ViewBuilder let mark: Mark

    private var choices: [HabitSlot?] {
        let suggested = card.defaultSlot.flatMap(HabitSlot.init(rawValue:))
        let all: [HabitSlot?] = [.morning, .midday, .evening, nil]
        return [suggested] + all.filter { $0 != suggested }
    }

    /// Every routine is full.
    static func isFull(_ plan: HabitPlan) -> Bool { HabitSlot.order.allSatisfy { !RoutineRules.canAdd(to: $0, plan: plan) } }

    var body: some View {
        Menu {
            ForEach(Array(choices.enumerated()), id: \.offset) { _, slot in choice(slot) }
        } label: {
            mark
        }
        .disabled(Self.isFull(plan))
        .accessibilityHint(String(localized: "bank.add.hint", defaultValue: "Choose the moment of the day"))
    }

    @ViewBuilder
    private func choice(_ slot: HabitSlot?) -> some View {
        let routine = slot ?? .midday
        let label = slot?.label ?? String(localized: "plan.slot.anytime", defaultValue: "Anytime")
        if RoutineRules.canAdd(to: routine, plan: plan) {
            Button(label) { onAdd(slot) }
        } else {
            let count = RoutineRules.count(routine, plan: plan), cap = RoutineRules.cap(routine, plan: plan)
            Button(String(localized: "routine.full.option", defaultValue: "\(label) · full (\(count)/\(cap))")) {}
                .disabled(true)
        }
    }
}
