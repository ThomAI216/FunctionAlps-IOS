import SwiftUI

/// Choosing an action (approved picture "Choisir une action", 2026-12-24): the cards the practice lets members add themselves
/// (`habit_bank.member_can_add`), by the signal they are for. A card opens its page; the plus adds it at a moment of the member's choosing.
/// Adding makes the member's OWN habit; nothing here touches what the clinician prescribed.
/// States (rule 5): loading, failed with retry, empty (the practice has not opened any yet), loaded.
struct ActionBankView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: ActionSignal?
    @State private var showsAll = false
    /// The card being added.
    @State private var adding: String?
    @State private var writeFailed = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                LibraryBackButton(label: String(localized: "habit.card.title", defaultValue: "Your actions")) { dismiss() }
                ActionTitle(title: String(localized: "bank.open", defaultValue: "Choose an action")).padding(.top, 4)
                content
            }
            .padding(.horizontal, 16)
            .padding(.bottom, FASpacing.navBarClearance)
            .reportsUnderClock()
            .steadyWidth()
        }
        .clockVeil()
        .foregroundStyle(HomeTheme.day.ink)
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task { await dependencies.habits.loadBank() }
        .alert(String(localized: "error.title", defaultValue: "Something went wrong"), isPresented: $writeFailed) {
            Button(String(localized: "action.ok", defaultValue: "OK"), role: .cancel) {}
        } message: {
            Text(String(localized: "bank.writeFailed", defaultValue: "Your plan could not be updated. Please try again."))
        }
    }

    @ViewBuilder
    private var content: some View {
        let habits = dependencies.habits
        switch habits.bank {
        case .idle, .loading:
            FALoadingState().frame(minHeight: 320)
        case .failed(let message):
            FAErrorState(title: String(localized: "bank.error", defaultValue: "Couldn't load the actions"), message: message) {
                Task { await habits.retryBank() }
            }
            .padding(.top, 60)
        case .loaded(let cards):
            let pick = ActionPick(cards: cards, plan: habits.plan)
            if let first = pick.signals.first {
                chips(pick.signals, on: chosen ?? first)
                if showsAll { everything(pick) } else { some(pick, chosen ?? first) }
            } else {
                FAEmptyState(title: String(localized: "bank.empty.title", defaultValue: "No actions to add yet"),
                             message: String(localized: "bank.empty.message", defaultValue: "Your practice adds them here as they are written."))
                    .padding(.top, 60)
            }
        }
    }

    // MARK: The signals

    private func chips(_ signals: [ActionSignal], on: ActionSignal) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(signals) { signal in
                    ActionSignalChip(signal: signal, on: signal == on && !showsAll) {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            chosen = signal
                            showsAll = false
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.horizontal, -16)
        .padding(.top, 16)
    }

    // MARK: The cards

    @ViewBuilder
    private func some(_ pick: ActionPick, _ signal: ActionSignal) -> some View {
        let shown = Array(pick.cards(signal).prefix(ActionPick.first))
        let beside = pick.beside(signal)
        ActionTitle(title: signal.heading, line: room(shown), size: 25).padding(.top, 26)
        ForEach(shown) { entry in card(entry, others: false) }
        if !beside.isEmpty {
            ActionTitle(title: String(localized: "pick.others", defaultValue: "For your other signals"), size: 25).padding(.top, 34)
            ForEach(beside) { entry in card(entry, others: true) }
        }
        if pick.hasMore(than: signal) {
            Button { withAnimation(.easeInOut(duration: 0.25)) { showsAll = true } } label: {
                ActionWay(title: String(localized: "pick.all", defaultValue: "All actions"))
            }
            .buttonStyle(.plain)
            .padding(.top, 12)
        }
    }

    @ViewBuilder
    private func everything(_ pick: ActionPick) -> some View {
        ForEach(pick.signals) { signal in
            ActionTitle(title: signal.heading, size: 25).padding(.top, 30)
            ForEach(pick.cards(signal)) { entry in card(entry, others: false) }
        }
    }

    private func card(_ entry: ActionPick.Entry, others: Bool) -> some View {
        ActionPickCard(entry: entry, others: others, plan: dependencies.habits.plan, busy: adding == entry.id) { slot in add(entry.card, slot) }
            .padding(.top, 12)
    }

    private func add(_ card: ActionCardRow, _ slot: HabitSlot?) {
        guard adding == nil else { return }
        adding = card.id
        Task {
            let ok = await dependencies.habits.add(card: card, slot: slot)
            adding = nil
            if ok { UINotificationFeedbackGenerator().notificationOccurred(.success) } else { writeFailed = true }
        }
    }

    /// "Room for 2 more in your evening routine."
    private func room(_ shown: [ActionPick.Entry]) -> String? {
        guard let plan = dependencies.habits.plan, let room = ActionPick.room(shown, plan: plan) else { return nil }
        let left = room.left
        switch room.slot {
        case .morning:
            if left == 0 { return String(localized: "pick.full.morning", defaultValue: "Your morning routine is full for now.") }
            return left == 1 ? String(localized: "pick.room.morning.one", defaultValue: "Room for one more in your morning routine.")
                : String(localized: "pick.room.morning", defaultValue: "Room for \(left) more in your morning routine.")
        case .midday:
            if left == 0 { return String(localized: "pick.full.day", defaultValue: "Your day is full for now.") }
            return left == 1 ? String(localized: "pick.room.day.one", defaultValue: "Room for one more during your day.")
                : String(localized: "pick.room.day", defaultValue: "Room for \(left) more during your day.")
        case .evening:
            if left == 0 { return String(localized: "pick.full.evening", defaultValue: "Your evening routine is full for now.") }
            return left == 1 ? String(localized: "pick.room.evening.one", defaultValue: "Room for one more in your evening routine.")
                : String(localized: "pick.room.evening", defaultValue: "Room for \(left) more in your evening routine.")
        }
    }
}

/// A signal to choose: its colour when it is the one shown.
private struct ActionSignalChip: View {
    let signal: ActionSignal
    let on: Bool
    let action: () -> Void

    private var tones: [Color] { signal.theme.ground.base.map { Color(hex: $0) } }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Circle().fill(on ? Color.white : tones[1]).frame(width: 12, height: 12).accessibilityHidden(true)
                Text(signal.label).font(FATypography.sans(15, on ? .semibold : .regular, relativeTo: .subheadline)).fixedSize()
            }
            .foregroundStyle(on ? Color.white : HomeTheme.day.ink)
            .padding(.leading, 12).padding(.trailing, 16).padding(.vertical, 8)
            .frame(minHeight: 44)
            .background {
                if on {
                    LinearGradient(colors: [tones[0], tones[2]], startPoint: .topLeading, endPoint: .bottomTrailing)
                } else {
                    Color.white.opacity(0.75)
                }
            }
            .clipShape(Capsule())
            .overlay { Capsule().strokeBorder(HomeTheme.day.green.opacity(on ? 0 : 0.16), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// One action to choose: when it is for, its name, a sentence, its drawing, and the plus.
private struct ActionPickCard: View {
    let entry: ActionPick.Entry
    /// Under "your other signals" the card names its signal first.
    let others: Bool
    let plan: HabitPlan?
    let busy: Bool
    let onAdd: (HabitSlot?) -> Void

    private var content: ActionCardContent { ActionCardLogic.content(card: entry.card, habit: nil, locale: TodayFocus.locale()) }

    private func line(_ content: ActionCardContent) -> String {
        let slot = entry.card.defaultSlot.flatMap(HabitSlot.init(rawValue:))
        let moment = slot?.label ?? String(localized: "plan.slot.anytime", defaultValue: "Anytime")
        let minutes: String? = content.durationMin.map { String(localized: "action.minutes", defaultValue: "\($0) min") }
        return [others ? entry.look.signal.label : nil, moment, minutes].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        let content = self.content
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: Route.bankCard(entry.id)) {
                ActionHeading(line: line(content), title: content.title, look: entry.look).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(content.title)
            .accessibilityValue(line(content))
            .accessibilityHint(String(localized: "action.a11y.open", defaultValue: "Opens how to do it"))
            .accessibilityAddTraits(.isButton)
            HStack(alignment: .bottom, spacing: 14) {
                Text(content.description ?? "").font(FATypography.sans(15.5, relativeTo: .body))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                plus(content.title)
            }
        }
        .padding(.leading, 20).padding(.trailing, 18).padding(.vertical, 18)
        .actionCard(entry.look.theme)
    }

    @ViewBuilder
    private func plus(_ title: String) -> some View {
        if entry.added {
            ActionDoneMark(size: 46)
                .accessibilityHidden(false)
                .accessibilityLabel(String(localized: "bank.added", defaultValue: "Added"))
        } else if let plan {
            ActionAddMenu(card: entry.card, plan: plan, onAdd: onAdd) {
                ZStack {
                    Circle().fill(Color.white)
                    if busy { ProgressView().tint(HomeTheme.day.ink) } else { Image(systemName: "plus").font(.system(size: 19, weight: .medium)).foregroundStyle(HomeTheme.day.ink) }
                }
                .frame(width: 46, height: 46)
                .opacity(ActionAddMenu<EmptyView>.isFull(plan) ? 0.5 : 1)
            }
            .accessibilityLabel(String(localized: "pick.add.a11y", defaultValue: "Add to my plan: \(title)"))
        }
    }
}
