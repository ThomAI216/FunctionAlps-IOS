import SwiftUI

/// One line of the day's actions, whatever it comes from.
struct HomeActionRow: Identifiable {
    enum Kind { case checkin, kickoff, habit(HabitAction), track(TrackAction) }
    let id: String
    let title: String
    let slot: HabitSlot
    let streak: Int
    let done: Bool
    let kind: Kind
}

/// The actions of the moment, straight on the page. A tap ticks one: its streak shows, then it leaves; a second tap in that moment
/// takes it back. When a part of the day is finished the next one takes its place. The whole day stays behind the Actions pill.
struct HomeRoutineBlock: View {
    /// Above the rows, where the page needs one ("Today's essentials").
    var title: String? = nil
    let now: HabitSlot
    let rows: [HomeActionRow]
    /// The plan is still being read: no conclusion yet.
    let waiting: Bool
    /// The day's actions could not be read: the block says so instead of "all done".
    let failed: Bool
    let onRetry: () -> Void
    let onToggle: (HomeActionRow) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router
    /// Rows just ticked, still on screen for a moment.
    @State private var ticked: Set<String> = []
    @State private var runs: [String: Int] = [:]
    /// Rows ticked here: the delayed step below still holds the rows as they were at the tap.
    @State private var sent: Set<String> = []
    /// The part kept on screen while its last action leaves, and while "Morning done" shows.
    @State private var held: HabitSlot?
    @State private var finished: HabitSlot?

    private static let green = Color(hex: 0x1F5138)

    private func open(_ slot: HabitSlot) -> [HomeActionRow] { rows.filter { $0.slot == slot && !$0.done } }
    private var slot: HabitSlot { held ?? HomeRoutine.slot(now: now) { open($0).count } }

    var body: some View {
        let slot = self.slot
        // At most five on the page; as one leaves, the next comes in.
        let visible = Array(rows.filter { $0.slot == slot && (!$0.done || ticked.contains($0.id)) }.prefix(5))
        // While the plan is still being read there is nothing to say, and no empty card either.
        if !(visible.isEmpty && waiting && !failed) {
            VStack(alignment: .leading, spacing: 0) {
                if let title { Text(title).font(FATypography.sans(16, relativeTo: .headline)).padding(.top, 8).padding(.bottom, 2).accessibilityAddTraits(.isHeader) }
                lines(slot, visible)
            }
            .padding(.horizontal, 20).padding(.vertical, 8)
            .modifier(HomeDeepCard(look: .actions))
            .animation(.easeInOut(duration: 0.4), value: visible.map(\.id))
        }
    }

    @ViewBuilder
    private func lines(_ slot: HabitSlot, _ visible: [HomeActionRow]) -> some View {
        if failed {
            note(title: String(localized: "habit.card.error", defaultValue: "Couldn't load your actions"), text: nil, symbol: "arrow.clockwise", action: onRetry)
        }
        if rows.allSatisfy({ $0.id == "checkin" }) && !failed && !waiting {
            // No action of their own yet: the check-in while it is open, and the way to a first action.
            ForEach(visible) { line($0) }
            NavigationLink(value: Route.actionBank) {
                noteLabel(title: String(localized: "bank.open", defaultValue: "Choose an action"),
                          text: String(localized: "lock.actions.message", defaultValue: "Meanwhile, you can pick a foundation action to start with."), symbol: "plus")
            }
            .buttonStyle(.plain)
        } else if visible.isEmpty && (failed || waiting) {
            EmptyView()
        } else if !rows.contains(where: { $0.slot == slot }) {
            noteLabel(title: String(localized: "home.routine.none", defaultValue: "Nothing left for now"), text: nil, symbol: "checkmark")
        } else if visible.isEmpty {
            let allDone = rows.allSatisfy(\.done)
            noteLabel(title: allDone ? String(localized: "home.routine.allDone", defaultValue: "All done for today") : doneTitle(finished ?? slot),
                      text: allDone ? String(localized: "home.routine.tomorrow", defaultValue: "See you tomorrow morning.")
                          : finished != nil ? String(localized: "home.routine.next", defaultValue: "Here is what comes next.") : nil,
                      symbol: "checkmark")
                .transition(.opacity)
        } else {
            ForEach(visible) { row in
                line(row)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity, removal: .move(edge: .trailing).combined(with: .opacity)))
            }
        }
    }

    @ViewBuilder
    private func line(_ row: HomeActionRow) -> some View {
        switch row.kind {
        case .checkin:
            NavigationLink(value: Route.checkin(.morning)) { label(row) }.buttonStyle(.plain).accessibilityElement(children: .combine)
        case .kickoff:
            NavigationLink(value: Route.kickoff) { label(row) }.buttonStyle(.plain).accessibilityElement(children: .combine)
        case .habit(let action):
            tickable(row, detail: .action(action.id))
        case .track(let action):
            tickable(row, detail: .habit(action.key))
        }
    }

    private func tickable(_ row: HomeActionRow, detail: Route) -> some View {
        Button { tap(row) } label: { label(row) }
            .buttonStyle(.plain)
            .accessibilityLabel(row.done ? String(localized: "plan.a11y.done", defaultValue: "Done: \(row.title)")
                                : String(localized: "plan.a11y.markDone", defaultValue: "Mark as done: \(row.title)"))
            .accessibilityValue(streakText(row.streak))
            .contextMenu { Button { router.push(detail) } label: { Label(String(localized: "home.routine.how", defaultValue: "How to do it"), systemImage: "book") } }
    }

    private func label(_ row: HomeActionRow) -> some View {
        let ticked = self.ticked.contains(row.id)
        return HStack(spacing: 12) {
            ZStack {
                Circle().strokeBorder(Color.white.opacity(0.65), lineWidth: 1.6)
                if ticked {
                    Circle().fill(Color.white)
                    Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Self.green)
                }
            }
            .frame(width: 30, height: 30)
            .accessibilityHidden(true)
            Text(row.title)
                .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(Color.white.opacity(ticked ? 0.7 : 1))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            badge(row, ticked: ticked)
        }
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func badge(_ row: HomeActionRow, ticked: Bool) -> some View {
        switch row.kind {
        case .checkin, .kickoff:
            Text(String(localized: "action.breath.start", defaultValue: "Start"))
                .font(FATypography.sans(14, .semibold, relativeTo: .callout)).foregroundStyle(Self.green)
                .padding(.horizontal, 15).frame(height: 32)
                .background(Color.white, in: Capsule())
        case .habit, .track:
            HStack(spacing: 4) {
                Image(systemName: "flame").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                Text(streakText(row.streak)).font(FATypography.sans(13, .semibold, relativeTo: .footnote)).monospacedDigit()
            }
            .foregroundStyle(ticked ? Color(hex: 0x2B1303) : Color(hex: 0xFFDDB0))
            .padding(.horizontal, ticked ? 11 : 0).frame(height: 30)
            .background(ticked ? Color(hex: 0xF28A45) : Color.clear, in: Capsule())
            .scaleEffect(ticked && !reduceMotion ? 1.06 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.55), value: ticked)
        }
    }

    private func streakText(_ days: Int) -> String {
        if days < 1 { return String(localized: "track.card.new", defaultValue: "New") }
        if days == 1 { return String(localized: "home.streak.one", defaultValue: "1 day") }
        return String(localized: "home.streak.many", defaultValue: "\(days) days")
    }

    private func doneTitle(_ slot: HabitSlot) -> String {
        switch slot {
        case .morning: String(localized: "home.routine.morningDone", defaultValue: "Morning done")
        case .midday: String(localized: "home.routine.dayDone", defaultValue: "Day done")
        case .evening: String(localized: "home.routine.eveningDone", defaultValue: "Evening done")
        }
    }

    private func note(title: String, text: String?, symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { noteLabel(title: title, text: text, symbol: symbol) }.buttonStyle(.plain)
    }

    private func noteLabel(title: String, text: String?, symbol: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 18, weight: .bold)).foregroundStyle(Self.green)
                .frame(width: 44, height: 44).background(Color.white, in: Circle()).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                if let text { Text(text).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(Color.white.opacity(0.78)) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 72)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Ticking

    private func tap(_ row: HomeActionRow) {
        let id = row.id
        if ticked.contains(id) {
            ticked.remove(id)
            sent.remove(id)
            runs[id, default: 0] += 1
            onToggle(row)
            if ticked.isEmpty { held = nil }
            return
        }
        guard !row.done else { return }
        let part = slot
        held = part
        finished = nil
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { _ = ticked.insert(id) }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        runs[id, default: 0] += 1
        let run = runs[id]
        sent.insert(id)
        onToggle(row)
        Task {
            try? await Task.sleep(for: .milliseconds(1700))
            guard runs[id] == run, ticked.contains(id) else { return }
            ticked.remove(id)
            guard ticked.isEmpty else { return }
            guard open(part).allSatisfy({ sent.contains($0.id) }) else { held = nil; return }
            finished = part
            try? await Task.sleep(for: .milliseconds(1900))
            guard ticked.isEmpty else { return }
            held = nil
            finished = nil
        }
    }
}
