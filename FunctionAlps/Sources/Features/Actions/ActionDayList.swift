import SwiftUI

/// "Your actions" (approved pictures, 2026-12-24): morning, day and evening, a coloured card each. A done one is a single line; ticking
/// one shows what it adds up to, and the next.
struct ActionDayList: View {
    let today: TodaySnapshot
    let minuteOfDay: Int
    /// A sentence of the day, under the count.
    let note: String?
    /// The page goes back up, where the ticked one stands.
    let onTop: () -> Void

    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The card opened in place, one at a time.
    @State private var open: String?
    @State private var ticked: String?
    @State private var doing: ActionDoing?
    /// Being written: a second touch meanwhile would send the same tick twice.
    @State private var writing: Set<String> = []
    @State private var writeFailed = false

    private var now: HabitSlot { HabitSlot.current(hour: minuteOfDay / 60) }
    private var showsTrack: Bool {
        if case .today = dependencies.track.mode { return true }
        return false
    }

    var body: some View {
        let items = ActionItems.build(dependencies, today: today, minuteOfDay: minuteOfDay)
        let just = items.first { $0.id == ticked && $0.row.done }
        VStack(alignment: .leading, spacing: 0) {
            ActionTitle(title: String(localized: "habit.card.title", defaultValue: "Your actions"), line: count(items))
            if let note, just == nil {
                Text(note).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4).padding(.top, 8)
            }
            if let just { moment(just, items) } else { whole(items) }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: just?.id)
        .onChange(of: just?.id) { _, id in
            if id != nil { onTop() }
        }
        .fullScreenCover(item: $doing) { task in
            ActionDoingView(doing: task) { finished(task) }
        }
        .alert(String(localized: "error.title", defaultValue: "Something went wrong"), isPresented: $writeFailed) {
            Button(String(localized: "action.ok", defaultValue: "OK"), role: .cancel) {}
        } message: {
            Text(String(localized: "bank.writeFailed", defaultValue: "Your plan could not be updated. Please try again."))
        }
        .task(id: dependencies.foodLife.version) { await YourDay.load(dependencies.foodLife, date: today.day) }
        #if DEBUG
        .task { await pose() }
        #endif
    }

    private func count(_ items: [ActionItem]) -> String? {
        guard items.contains(where: { !$0.row.opensPage }) else { return nil }
        let done = ActionDay.done(items.map(\.row)), all = items.count
        return String(localized: "actions.count", defaultValue: "\(done) of \(all) done today")
    }

    // MARK: The whole day

    @ViewBuilder
    private func whole(_ items: [ActionItem]) -> some View {
        let own = items.contains { !$0.row.opensPage }
        ForEach(ActionDay.parts(items.map(\.row))) { part in
            ActionTitle(title: Self.title(part.slot), size: 22).padding(.top, part.slot == ActionDay.parts(items.map(\.row)).first?.slot ? 22 : 30)
            ForEach(items.filter { $0.row.part == part.slot }) { item in
                card(item).padding(.top, item.row.done || item.row.opensPage ? 10 : 12)
            }
        }
        if HomeRows.failedToRead(dependencies, showsTrack: showsTrack) {
            FAErrorState(title: String(localized: "habit.card.error", defaultValue: "Couldn't load your actions"),
                         message: String(localized: "error.title", defaultValue: "Something went wrong")) { HomeRows.retry(dependencies) }
        } else if HomeRows.isWaiting(dependencies), !own {
            FALoadingState().frame(minHeight: 160)
        } else {
            if !own {
                Text(String(localized: "lock.actions.message", defaultValue: "Meanwhile, you can pick a foundation action to start with."))
                    .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4).padding(.top, 22)
            }
            choose
        }
    }

    @ViewBuilder
    private func card(_ item: ActionItem) -> some View {
        if item.row.done || item.row.opensPage {
            ActionQuietCard(item: item) { tick(item) }
        } else {
            dayCard(item)
        }
    }

    private func dayCard(_ item: ActionItem) -> some View {
        ActionDayCard(item: item, open: open == item.id) {
            withAnimation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.86)) { open = open == item.id ? nil : item.id }
        } onTick: {
            tick(item)
        } onStart: {
            doing = item.doing
        }
    }

    private var choose: some View {
        NavigationLink(value: Route.actionBank) { ActionWay(title: String(localized: "bank.open", defaultValue: "Choose an action")) }
            .buttonStyle(.plain)
            .padding(.top, 14)
    }

    private static func title(_ slot: HabitSlot) -> String { slot == .midday ? slot.routineTitle : slot.label }

    // MARK: Just ticked

    @ViewBuilder
    private func moment(_ just: ActionItem, _ items: [ActionItem]) -> some View {
        ActionDoneCard(item: just) { tick(just) }.id("done." + just.id).padding(.top, 20)
        if let next = ActionDay.next(items.map(\.row), now: now, after: just.id), let item = items.first(where: { $0.id == next.id }) {
            ActionTitle(title: Self.next(next.part, now: now), size: 22).padding(.top, 34)
            dayCard(item).padding(.top, 12).modifier(ActionComes()).id("next." + item.id)
        } else {
            ActionTitle(title: items.allSatisfy(\.row.done) ? String(localized: "home.routine.allDone", defaultValue: "All done for today")
                        : String(localized: "home.routine.none", defaultValue: "Nothing left for now"), size: 22).padding(.top, 34)
        }
        Button { ticked = nil } label: { ActionWay(title: String(localized: "actions.whole", defaultValue: "All your actions today")) }
            .buttonStyle(.plain)
            .padding(.top, 14)
    }

    /// "Next, this evening".
    private static func next(_ part: HabitSlot, now: HabitSlot) -> String {
        guard part != now else { return String(localized: "actions.next", defaultValue: "Next") }
        return part == .evening ? String(localized: "actions.next.evening", defaultValue: "Next, this evening")
            : String(localized: "actions.next.day", defaultValue: "Next, during the day")
    }

    // MARK: Ticking

    private func tick(_ item: ActionItem) {
        guard !writing.contains(item.id) else { return }
        writing.insert(item.id)
        let undo = item.row.done
        ticked = undo ? nil : item.id
        open = nil
        if !undo { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
        Task {
            let written = await ActionItems.toggle(item.row, dependencies)
            writing.remove(item.id)
            if !written { writeFailed = true }
        }
    }

    /// The time is over: the action is done, unless it already was.
    private func finished(_ task: ActionDoing) {
        let items = ActionItems.build(dependencies, today: today, minuteOfDay: minuteOfDay)
        if let item = items.first(where: { $0.id == task.id }), !item.row.done { tick(item) }
    }

    #if DEBUG
    /// The showcase's scenes of this page: a card open, one being done, one just ticked.
    private func pose() async {
        guard Showcase.screen == .actionOpen || Showcase.screen == .actionDoing || Showcase.screen == .actionDone else { return }
        try? await Task.sleep(for: .seconds(2))
        let items = ActionItems.build(dependencies, today: today, minuteOfDay: minuteOfDay)
        guard let item = items.first(where: { $0.look.sign == .breath && !$0.row.done }) else { return }
        switch Showcase.screen {
        case .actionOpen: open = item.id
        case .actionDoing: doing = item.doing
        default: tick(item)
        }
    }
    #endif
}

/// A way on in words, in the middle of the page.
struct ActionWay: View {
    let title: String

    var body: some View {
        HStack(spacing: 5) {
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).multilineTextAlignment(.center)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
        }
        .foregroundStyle(HomeTheme.day.green)
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }
}
