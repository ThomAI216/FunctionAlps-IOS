import Foundation

/// Today as Home has just read it, in the few words the widgets need.
struct OrbiWidgetDay: Equatable {
    var day: String
    var sleepTold: Bool
    var lastAnswer: Int?
    var workout: OrbiWidgetState.Workout?
    var actions: [OrbiWidgetState.Action]
    var times: [String: Int]
}

/// Keeps the widgets true: writes the day where they read it, and sends the ticks made on them. The phone redraws them only when
/// something changed.
@MainActor
final class OrbiWidgetSync {
    private let shelf: OrbiShelf
    private let supplements: SupplementService
    private let habits: HabitsService
    private let track: TrackService
    private let members: MemberService
    private let auth: AuthService
    private let now: @Sendable () -> Date
    private let refresh: () -> Void
    /// The last state known, for a phone whose shelf cannot be read.
    private var kept = OrbiWidgetState()
    private var sending = false
    /// A line was ticked while others were being sent.
    private var sendAgain = false

    init(shelf: OrbiShelf = .shared, supplements: SupplementService, habits: HabitsService, track: TrackService, members: MemberService, auth: AuthService,
         now: @escaping @Sendable () -> Date = { Date() }, refresh: @escaping () -> Void = OrbiShelf.refreshWidgets) {
        self.shelf = shelf
        self.supplements = supplements
        self.habits = habits
        self.track = track
        self.members = members
        self.auth = auth
        self.now = now
        self.refresh = refresh
        supplements.onList = { [weak self] in self?.take($0) }
    }

    /// The shelf first: a widget may have added a tick.
    var state: OrbiWidgetState { shelf.load() ?? kept }
    /// What the widgets say at this moment.
    var face: OrbiFace { OrbiFace.make(state, at: now()) }

    private func change(_ edit: (inout OrbiWidgetState) -> Void) {
        let before = state
        var after = before
        edit(&after)
        // A tick is worth sending until the next day is over.
        let yesterday = HabitEngine.shift(ISO8601.dayString(now()), by: -1)
        after.ticks.removeAll { $0.day < yesterday }
        if after.talkKey.isEmpty { after.talkKey = UUID().uuidString.lowercased() }
        guard after != before else { return }
        kept = after
        shelf.save(after)
        refresh()
    }

    /// Opens Orbi listening; only the app and its widgets can write it.
    var talkLink: URL? {
        change { _ in }
        return URL(string: "functionalps://orbi/talk?k=\(state.talkKey)")
    }

    // MARK: What the app read

    func take(_ day: OrbiWidgetDay) {
        guard auth.currentUserId != nil else { return }
        change {
            $0.day = day.day
            $0.sleepTold = day.sleepTold
            $0.lastAnswer = day.lastAnswer
            $0.workout = day.workout
            $0.actions = day.actions
            $0.times = day.times
            #if DEBUG
            $0.pretend = Showcase.widgetMinute
            #endif
        }
    }

    func take(_ list: [Supplement]) {
        guard auth.currentUserId != nil else { return }
        let days = Self.pillDays(list, from: now())
        change { $0.pills = days }
    }

    /// The supplements of today and of the six days after it, by the same rule as their reminders.
    static func pillDays(_ list: [Supplement], from now: Date, calendar: Calendar = .current) -> [OrbiWidgetState.PillDay] {
        let today = calendar.startOfDay(for: now)
        return (0..<7).compactMap { offset in
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { return nil }
            let weekday = (calendar.component(.weekday, from: date) + 5) % 7 + 1   // 1 = Monday
            let due = list.filter { $0.isActive && (offset == 0 ? $0.dueToday : SupplementReminders.isDue($0, daysAhead: offset, weekday: weekday)) }
            let pills = OrbiWidgetState.PillMoment.allCases.flatMap { at -> [OrbiWidgetState.Pill] in
                guard let moment = SupplementMoment(rawValue: at.rawValue) else { return [] }
                return due.filter { $0.slots.contains(moment) }.map { .init(id: $0.id, name: $0.name, at: at, taken: offset == 0 && $0.isTaken(moment)) }
            }
            return .init(day: ISO8601.dayString(date, calendar: calendar), pills: pills)
        }
    }

    /// Signed out: nothing of this member stays on the Home Screen.
    func clear() {
        kept = OrbiWidgetState()
        shelf.remove()
        refresh()
    }

    // MARK: What was ticked on a widget

    /// Writes the waiting ticks to the member's day. It runs when a widget is touched, also with the app closed, and each time the app opens.
    func send() async {
        guard !sending else { sendAgain = true; return }
        sending = true
        defer { sending = false }
        repeat {
            sendAgain = false
            await sendOnce()
        } while sendAgain
    }

    private func sendOnce() async {
        guard !state.ticks.isEmpty else { return }
        if auth.currentUserId == nil { await auth.restore() }
        guard let member = auth.currentUserId else { return }
        let ticks = state.ticks
        var sent: [OrbiWidgetState.Tick] = []

        var pills: [PillGroup: [OrbiWidgetState.Tick]] = [:]
        for tick in ticks {
            guard let pill = OrbiWidgetState.pill(tick.row) else { continue }
            pills[PillGroup(moment: pill.moment, day: tick.day, done: tick.done), default: []].append(tick)
        }
        for (group, ticks) in pills {
            guard let moment = SupplementMoment(rawValue: group.moment.rawValue) else { continue }
            let ids = ticks.compactMap { OrbiWidgetState.pill($0.row)?.id }
            let written = await supplements.record(group.done, ids: ids, moment: moment, day: group.day)
            sent += ticks.filter { tick in OrbiWidgetState.pill(tick.row).map { written.contains($0.id) } ?? false }
        }
        // Habits and the track are ticked for today only, as in the app.
        let today = ISO8601.dayString(now())
        if ticks.contains(where: { $0.day == today && $0.row.hasPrefix("track.") }) { await track.load() }   // the track's day may be yesterday's
        for tick in ticks where tick.day == today {
            if tick.row.hasPrefix("habit."), await habit(String(tick.row.dropFirst("habit.".count)), done: tick.done, day: today) { sent.append(tick) }
            if tick.row.hasPrefix("track."), await trackAction(String(tick.row.dropFirst("track.".count)), done: tick.done) { sent.append(tick) }
        }
        guard !sent.isEmpty, auth.currentUserId == member else { return }
        YourDayStore.keep(sent)
        change { state in
            // The line keeps what was written even when Home has not read the day again.
            for tick in sent where tick.day == state.day {
                for i in state.actions.indices where state.actions[i].row == tick.row { state.actions[i].done = tick.done }
            }
            for tick in sent {
                guard let day = state.pills.firstIndex(where: { $0.day == tick.day }), let pill = state.pills[day].pills.firstIndex(where: { $0.row == tick.row }) else { continue }
                state.pills[day].pills[pill].taken = tick.done
            }
            state.ticks.removeAll { sent.contains($0) }
        }
    }

    private struct PillGroup: Hashable {
        let moment: OrbiWidgetState.PillMoment
        let day: String
        let done: Bool
    }

    private func habit(_ id: String, done: Bool, day: String) async -> Bool {
        if habits.plan?.day != day {
            guard let patientId = try? await members.patientId() else { return false }
            await habits.load(patientId: patientId, day: day)
        }
        guard let plan = habits.plan, plan.day == day else { return false }
        func isDone(_ plan: HabitPlan) -> String? { HabitEngine.completionId(plan.completions, habit: id, on: day) }
        let completion = isDone(plan)
        if (completion != nil) != done {
            await habits.toggle(HabitAction(id: id, title: "", detail: nil, slot: nil, completionId: completion, streak: 0))
        }
        return habits.plan.map { (isDone($0) != nil) == done } ?? false
    }

    private func trackAction(_ key: String, done: Bool) async -> Bool {
        guard let action = track.today?.actions.first(where: { $0.key == key }) else { return false }
        if track.isDone(action) != done { await track.toggle(action) }
        return track.isDone(action) == done
    }
}
