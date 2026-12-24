import SwiftUI

/// One action's own page (approved picture, 2026-12-24), opened from "Your actions", the plan page or the action bank: its levels on its
/// signal's colour, the last four weeks, then what to do, how, a demonstration, why, and what to read: the practice's action card
/// (CLINICAL → Action cards), around the clinician's habit when there is one. Every word is the practice's (rule 6); the app adds the
/// controls only.
///
/// From a habit: "Done" is today's check-off (the same completion the Home row writes); "Not today" records
/// nothing — the action comes back at its next moment, which is what the line says; a member's OWN action can be
/// removed. From the bank: "Add to my plan" at the moment the member picks (the card's suggestion first).
/// A habit without a card still opens, on its own words.
struct ActionCardView: View {
    enum Source: Hashable {
        case habit(String)
        case bankCard(String)
        /// From the Foundation Track's day: the card read with the track (`TrackService.cards`), on the day's
        /// version, nothing to add or tick here — the tick lives on the day's card.
        case trackCard(String, face: String)
        /// From Today's focus ("Do it now"): a bank card with the two focus buttons — add it to the morning routine, start the kickoff.
        case focusCard(String)
    }

    @Environment(AppDependencies.self) var dependencies
    @Environment(AppRouter.self) var router
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) var openURL
    let source: Source

    @State var face: HabitFace?
    @State private var skipped = false
    @State var busy = false
    @State var writeFailed = false
    /// The published-cards read has finished (success or not): until then a card missing from the bank may still turn up.
    @State private var laddersTried = false
    @State var doing: ActionDoing?
    /// The server's answer to a level-up it refused, in words.
    @State var levelNote: String?

    /// What the page has to show.
    private enum Page {
        case loading
        case failed(String)
        case missing
        case card(Shown)
    }

    private struct Shown {
        let content: ActionCardContent
        let slot: HabitSlot?
        let face: HabitFace
        let look: ActionLook
        var habit: HabitRow? = nil
        var card: ActionCardRow? = nil
        var plan: HabitPlan? = nil

        var title: String {
            switch face {
            case .easy: content.easyTitle ?? content.title
            case .progression: content.furtherTitle ?? content.title
            case .standard: content.title
            }
        }
    }

    var body: some View {
        let page = resolved
        let look: ActionLook? = shownLook(page)
        ActionPage(theme: look?.theme ?? .foundations, backLabel: backText) {
            if case .card(let shown) = page { head(shown) }
        } sheet: {
            sheet(page)
        }
        .fullScreenCover(item: $doing) { task in
            ActionDoingView(doing: task) { finished() }
        }
        .task {
            if source.isBank || source.isFocus { await dependencies.habits.loadBank() }
            await dependencies.habits.loadLadders()
            laddersTried = true
        }
        .alert(String(localized: "error.title", defaultValue: "Something went wrong"), isPresented: $writeFailed) {
            Button(String(localized: "action.ok", defaultValue: "OK"), role: .cancel) {}
        } message: {
            Text(String(localized: "bank.writeFailed", defaultValue: "Your plan could not be updated. Please try again."))
        }
    }

    // MARK: What to show

    private var resolved: Page {
        let habits = dependencies.habits
        if case .trackCard(let cardId, let trackFace) = source {
            guard let card = dependencies.track.cards[cardId] else { return .missing }
            let content = ActionCardLogic.content(card: card, habit: nil, locale: TodayFocus.locale())
            return .card(Shown(content: content, slot: card.defaultSlot.flatMap(HabitSlot.init(rawValue:)), face: face ?? TrackLogic.habitFace(trackFace),
                               look: ActionLook.of(card)))
        }
        switch habits.phase {
        case .idle, .loading:
            return .loading
        case .failed(let message):
            return .failed(message)
        case .loaded(let plan):
            switch source {
            case .habit(let habitId):
                guard let habit = plan.habits.first(where: { $0.id == habitId }) else { return .missing }
                return .card(habitShown(plan: plan, habit: habit))
            case .bankCard(let cardId), .focusCard(let cardId):
                if let card = bankCard(cardId, plan: plan) {
                    let content = ActionCardLogic.content(card: card, habit: nil, locale: TodayFocus.locale())
                    return .card(Shown(content: content, slot: card.defaultSlot.flatMap(HabitSlot.init(rawValue:)), face: face ?? .standard,
                                       look: ActionLook.of(card), card: card, plan: plan))
                }
                if case .loading = habits.bank { return .loading }
                return laddersTried ? .missing : .loading
            case .trackCard:
                return .missing
            }
        }
    }

    private func habitShown(plan: HabitPlan, habit: HabitRow) -> Shown {
        let locale = TodayFocus.locale()
        let card = habit.habitBankId.flatMap { plan.cards[$0] }
        let content = ActionCardLogic.content(card: card, habit: habit, locale: locale)
        let todayFace = HabitEngine.face(HabitEngine.words(habit, card: card, locale: locale), band: dependencies.focus.focus?.readiness?.bandValue).face
        return Shown(content: content, slot: habit.slotValue, face: face ?? todayFace, look: ActionLook.of(habit, card: card), habit: habit, plan: plan)
    }

    private func bankCard(_ id: String, plan: HabitPlan) -> ActionCardRow? {
        if case .loaded(let cards) = dependencies.habits.bank, let card = cards.first(where: { $0.id == id }) { return card }
        if let card = plan.cards[id] { return card }
        // A card the practice put in a personal track need not be in the member-add bank: any published card the
        // member may read is enough to show it (and to add it).
        return dependencies.habits.ladderCards?.first { $0.id == id }
    }

    private func shownLook(_ page: Page) -> ActionLook? {
        if case .card(let shown) = page { return shown.look }
        return nil
    }

    private var backText: String {
        source.isTrack
            ? String(localized: "track.title", defaultValue: "Foundation Track")
            : source.isFocus
            ? String(localized: "focus.title", defaultValue: "Today's focus")
            : source.isBank
            ? String(localized: "bank.open", defaultValue: "Choose an action")
            : String(localized: "habit.card.title", defaultValue: "Your actions")
    }

    // MARK: Head

    @ViewBuilder
    private func head(_ shown: Shown) -> some View {
        ActionHeading(line: metaLine(shown), title: shown.title, look: shown.look, size: 31, drawing: 76)
        if let habit = shown.habit, let plan = shown.plan, let ladder = dependencies.habits.ladder(for: habit) {
            ActionLadderPath(ladder: ladder, habit: habit, plan: plan, busy: busy, note: levelNote) { tryNext(habit) }
                .padding(.top, 26)
        }
    }

    /// "Stress · 5 min"; a card of the bank also says when it is for. A habit says that below.
    private func metaLine(_ shown: Shown) -> String {
        let anytime = String(localized: "plan.slot.anytime", defaultValue: "Anytime")
        let moment: String? = shown.habit == nil ? (shown.slot?.label ?? anytime) : nil
        let minutes: String? = shown.content.durationMin.map { String(localized: "action.minutes", defaultValue: "\($0) min") }
        return [shown.look.signal.label, moment, minutes].compactMap { $0 }.joined(separator: " · ")
    }

    // MARK: Sheet

    @ViewBuilder
    private func sheet(_ page: Page) -> some View {
        switch page {
        case .loading:
            FALoadingState()
        case .failed(let message):
            FAErrorState(title: String(localized: "plan.error.title", defaultValue: "Couldn't load your plan"), message: message) {
                Task { await dependencies.habits.retry() }
            }
        case .missing:
            FAEmptyState(title: String(localized: "action.missing.title", defaultValue: "This action is no longer in your plan"),
                         message: String(localized: "action.missing.message", defaultValue: "Your practitioner may have changed it."))
        case .card(let shown):
            if let habit = shown.habit, let plan = shown.plan {
                ActionWeeksView(weeks: ActionWeeks.make(habit, completions: plan.completions, today: plan.day), ink: shown.look.theme.ink)
                settings(habit).padding(.top, 24).padding(.bottom, 34)
            }
            cardBody(shown.content, face: shown.face, look: shown.look, session: shown.habit?.linkedTrainingSessionId != nil)
            if let habit = shown.habit, let plan = shown.plan { habitFoot(plan: plan, habit: habit) }
            if let card = shown.card, let plan = shown.plan { bankFoot(plan: plan, card: card) }
        }
    }

    @ViewBuilder
    private func habitFoot(plan: HabitPlan, habit: HabitRow) -> some View {
        let dueToday = habit.isActive && HabitEngine.isDue(habit.frequencyRule, on: plan.day, start: habit.createdDay)
        let completionId = HabitEngine.completionId(plan.completions, habit: habit.id, on: plan.day)
        if let sessionId = habit.linkedTrainingSessionId { trainingEntry(sessionId) }
        if dueToday { actions(habit: habit, completionId: completionId, plan: plan) }
    }

    /// Its moment of the day, and the way to another action. Only the member's own can be exchanged or removed: a prescribed one is the
    /// clinician's.
    private func settings(_ habit: HabitRow) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "actions.moment", defaultValue: "Moment")).font(FATypography.sans(16, relativeTo: .body))
                Text(habit.slotValue.map { $0 == .midday ? $0.routineTitle : $0.label } ?? String(localized: "plan.slot.anytime", defaultValue: "Anytime"))
                    .font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            }
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .accessibilityElement(children: .combine)
            PlanRule()
            if habit.isSelfInitiated {
                NavigationLink(value: Route.actionBank) { row(String(localized: "actions.change", defaultValue: "Choose another action"), chevron: true) }
                    .buttonStyle(.plain)
                PlanRule()
                Button { remove(habit) } label: { row(String(localized: "bank.remove", defaultValue: "Remove from my plan"), chevron: false) }
                    .buttonStyle(.plain)
                    .disabled(busy)
                PlanRule()
            }
        }
    }

    private func row(_ title: String, chevron: Bool) -> some View {
        HStack(spacing: 14) {
            Text(title).font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            if chevron { PlanChevron() }
        }
        .foregroundStyle(HomeTheme.day.ink)
        .frame(minHeight: 64)
        .contentShape(Rectangle())
    }

    /// A prescribed training session: the habit opens it (overview, exercises, guided player).
    private func trainingEntry(_ sessionId: String) -> some View {
        FuelButton(title: String(localized: "training.open", defaultValue: "Open the session")) {
            router.push(.training(sessionId.lowercased()))
        }
        .padding(.top, 24)
    }

    @ViewBuilder
    private func bankFoot(plan: HabitPlan, card: ActionCardRow) -> some View {
        if let own = PlanAccess.habit(for: card.id, in: plan) {
            Text(String(localized: "bank.inPlan", defaultValue: "In your plan ✓"))
                .font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
            if own.isSelfInitiated { removeButton(own) }
            if source.isFocus { kickoffButton }
        } else if source.isFocus {
            focusButtons(card, plan: plan)
        } else {
            addMenu(card, plan: plan)
        }
    }

    /// Today's focus, under the card: "Add to my morning routine" (the card joins the member's own plan, in the morning — the same
    /// mechanism as "Add to my plan", with the moment decided) and "Start the kickoff morning routine" when the day's cell offers it.
    /// A full morning routine is said, not hidden (the owner's cap: 3, or 2 for a new member).
    @ViewBuilder
    private func focusButtons(_ card: ActionCardRow, plan: HabitPlan) -> some View {
        let room = RoutineRules.canAdd(to: .morning, plan: plan)
        FAButton(title: String(localized: "focus.addMorning", defaultValue: "Add to my morning routine"), isLoading: busy, isEnabled: room) {
            add(card, slot: .morning)
        }
        .padding(.top, 24)
        if !room {
            Text(String(localized: "routine.full.all", defaultValue: "Your routines are full for now. Move an action up a level or remove one to make room."))
                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
        kickoffButton
    }

    /// "Start the kickoff morning routine" — only on the days whose focus offers it.
    @ViewBuilder
    private var kickoffButton: some View {
        if let cell = dependencies.focus.focus?.cell, FocusCardLogic.kickoff(cell) != nil {
            FAButton(title: String(localized: "focus.kickoff.start", defaultValue: "Start the kickoff morning routine"), style: .secondary) {
                router.push(.kickoff)
            }
        }
    }

    @ViewBuilder
    private func addMenu(_ card: ActionCardRow, plan: HabitPlan) -> some View {
        let full = ActionAddMenu<EmptyView>.isFull(plan)
        ActionAddMenu(card: card, plan: plan) { add(card, slot: $0) } mark: {
            HStack(spacing: 8) {
                if busy { ProgressView().tint(.white) }
                Text(String(localized: "bank.add", defaultValue: "Add to my plan")).font(FATypography.headline)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(HomeTheme.day.button, in: Capsule())
        }
        .disabled(busy)
        .padding(.top, 24)
        if full {
            Text(String(localized: "routine.full.all", defaultValue: "Your routines are full for now. Move an action up a level or remove one to make room."))
                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                .padding(.top, 8)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func add(_ card: ActionCardRow, slot: HabitSlot?) {
        busy = true
        Task {
            let ok = await dependencies.habits.add(card: card, slot: slot)
            busy = false
            if !ok { writeFailed = true }
        }
    }

    private func remove(_ habit: HabitRow) {
        busy = true
        Task {
            let ok = await dependencies.habits.remove(ownHabitId: habit.id)
            busy = false
            if ok { if case .habit = source { dismiss() } } else { writeFailed = true }
        }
    }

    private func removeButton(_ habit: HabitRow) -> some View {
        Button { remove(habit) } label: {
            Text(String(localized: "bank.remove", defaultValue: "Remove from my plan"))
                .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(busy)
        .padding(.top, 6)
    }

    /// The time ran to its end: a habit due today is done, unless it already was. A card that is not in the plan has nothing to tick.
    private func finished() {
        guard case .habit(let id) = source, let plan = dependencies.habits.plan, let habit = plan.habits.first(where: { $0.id == id }),
              habit.isActive, HabitEngine.isDue(habit.frequencyRule, on: plan.day, start: habit.createdDay) else { return }
        Task {
            if await !dependencies.habits.markDoneToday(habitId: id) { writeFailed = true }
        }
    }

    @ViewBuilder
    private func actions(habit: HabitRow, completionId: String?, plan: HabitPlan) -> some View {
        let done = completionId != nil
        let action = HabitAction(id: habit.id, title: habit.title, detail: nil, slot: habit.slotValue, completionId: completionId,
                                 streak: HabitEngine.currentStreak(habit, completions: plan.completions, today: plan.day))
        VStack(spacing: 8) {
            if skipped && !done {
                Text(String(localized: "action.notToday.note", defaultValue: "Noted. It comes back at its next moment — no problem."))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            FuelButton(title: done
                       ? String(localized: "action.done.undo", defaultValue: "Done ✓ · Undo")
                       : String(localized: "action.card.done", defaultValue: "Done")) {
                let habits = dependencies.habits
                Task { await habits.toggle(action) }
            }
            if !done && !skipped {
                Button { skipped = true } label: {
                    Text(String(localized: "action.notToday", defaultValue: "Not today"))
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 28)
    }
}

private extension ActionCardView.Source {
    var isBank: Bool { if case .bankCard = self { return true } else { return false } }
    var isFocus: Bool { if case .focusCard = self { return true } else { return false } }
    var isTrack: Bool { if case .trackCard = self { return true } else { return false } }
}
