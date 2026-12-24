import SwiftUI

/// The phone's clock as Home reads it; a showcase scene can set it (the shots are all taken at nine in the morning).
enum HomeClock {
    static func hour(at date: Date = Date()) -> Int {
        #if DEBUG
        if let hour = Showcase.homeHour { return hour }
        #endif
        return Calendar.current.component(.hour, from: date)
    }

    static func minuteOfDay(at date: Date = Date()) -> Int {
        #if DEBUG
        if let clock = Showcase.homeClock { return Int(clock * 60) }
        #endif
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    /// The ground Home stands on now.
    static func page(at date: Date = Date()) -> LivingPage {
        #if DEBUG
        if let clock = Showcase.homeClock { return .home(hour: clock) }
        #endif
        return .home(at: date)
    }
}

/// The day's actions as Home's lines: the check-in, the kickoff routine, the plan's habits and the track's, each in its part of the day.
/// It gathers only; what is due, done and in a row is decided where it always was (`HabitEngine`, `KickoffRowLogic`, `TrackHabits`).
@MainActor
enum HomeRows {
    static func build(_ dependencies: AppDependencies, today: TodaySnapshot, hour: Int, showsTrack: Bool, showsRoutine: Bool, whole: Bool = false) -> [HomeActionRow] {
        let now = HabitSlot.current(hour: hour)
        let checkinDone = today.isDone(.morning)
        var rows: [HomeActionRow] = []

        if showsRoutine {
            // Missed in the morning, the check-in stays on the day's list as long as it can still be a morning one.
            let late = now == .midday && HabitEngine.showsMorningCheckin(.midday, hour: hour, done: checkinDone)
            rows.append(HomeActionRow(id: "checkin", title: String(localized: "home.carousel.morning", defaultValue: "Morning check-in"),
                                      slot: late ? .midday : .morning, streak: 0, done: checkinDone, kind: .checkin, look: .checkin))
            let wake = SleepSpecials.clock(CheckinEngine.moment(for: .morning, in: today.moments)?.sleepWakeTime)
            if let kickoff = KickoffRowLogic.row(focus: dependencies.focus.focus, slot: now, morningCheckinDone: checkinDone, run: dependencies.focus.kickoffRun, wakeTime: wake) {
                rows.append(HomeActionRow(id: "kickoff", title: String(localized: "kickoff.row.title", defaultValue: "Kickoff morning routine"),
                                          slot: now, streak: 0, done: kickoff.done, kind: .kickoff, look: .light))
            }
        }
        return rows + own(dependencies, hour: hour, showsTrack: showsTrack, showsRoutine: showsRoutine, whole: whole)
    }

    /// The member's own actions: the plan's habits and the track's. `whole` = every one of them, not only each routine's first ones.
    static func own(_ dependencies: AppDependencies, hour: Int, showsTrack: Bool, showsRoutine: Bool, whole: Bool = false) -> [HomeActionRow] {
        var rows: [HomeActionRow] = []
        if showsRoutine, case .loaded(let plan) = dependencies.habits.phase {
            let band = dependencies.focus.focus?.readiness?.bandValue
            let workouts = dependencies.schedule.entries.filter { $0.scheduledOn == plan.day }
            for slot in HabitSlot.order {
                for action in HabitEngine.routineNow(plan, hour: HomeRoutine.hour(of: slot, now: hour), band: band, whole: whole).actions {
                    let habit = plan.habits.first { $0.id == action.id }
                    let session = habit?.linkedTrainingSessionId?.lowercased()
                    let look = HomeActionLook(card: action.cardKind, pillar: habit?.pillar, slot: slot, workout: session != nil)
                    // The workout this habit stands for has its hour on the member's calendar.
                    let clock = session.flatMap { id in ScheduleLogic.minutes(ofTime: workouts.first { $0.sessionId.lowercased() == id }?.startTime) }
                    rows.append(HomeActionRow(id: "habit." + action.id, title: action.title, slot: slot, streak: action.streak, done: action.done,
                                              kind: .habit(action), look: look, clock: clock, doneAt: plan.completions.first { $0.id == action.completionId }?.minute()))
                }
            }
        }

        let track = dependencies.track
        if showsTrack, let day = track.today {
            for moment in DayMoment.order {
                for action in HabitPack.actions(day.actions, in: moment) {
                    let card = action.habitBankId.flatMap { track.cards[$0] }
                    let slot = self.slot(moment)
                    let look = HomeActionLook(key: action.key, card: card?.cardKind.flatMap(ActionCardKind.init(rawValue:)), pillar: card?.pillar, slot: slot)
                    rows.append(HomeActionRow(id: "track." + action.key, title: TrackLogic.actionTitle(action, card: card, locale: track.locale), slot: slot,
                                              streak: TrackHabits.streak(key: action.key, days: track.days, activity: track.activity, today: day.day),
                                              done: track.isDone(action), kind: .track(action), look: look, doneAt: track.doneMinute(action)))
                }
            }
        }
        return rows
    }

    /// The member's own actions as dots, for `YourDayCard` on the other pages. The check-in is not among them: only Home has read it.
    static func dots(_ dependencies: AppDependencies, day: DialDay) -> [DialAction] {
        let minute = HomeClock.minuteOfDay()
        return HomeDay.dots(HomeDay.clocked(today(dependencies), day: day), now: HabitSlot.current(hour: minute / 60), wake: day.wake, bed: day.bed, minute: minute)
    }

    /// Those that count today: the track's while the member is on it, the plan's when it shows its routine. `whole` as in `own`.
    static func today(_ dependencies: AppDependencies, whole: Bool = false) -> [HomeActionRow] {
        var trackDay: Int?
        if case .today(let day) = dependencies.track.mode { trackDay = day }
        return own(dependencies, hour: HomeClock.hour(), showsTrack: trackDay != nil, showsRoutine: TrackLogic.showsRoutine(trackDay: trackDay), whole: whole)
    }

    /// The plan is still being read.
    static func isWaiting(_ dependencies: AppDependencies) -> Bool {
        switch dependencies.habits.phase {
        case .idle, .loading: true
        default: false
        }
    }

    static func failedToRead(_ dependencies: AppDependencies, showsTrack: Bool) -> Bool {
        if case .failed = dependencies.habits.phase { return true }
        return showsTrack && dependencies.track.today == nil && dependencies.track.contentError != nil
    }

    static func retry(_ dependencies: AppDependencies) {
        let habits = dependencies.habits, track = dependencies.track
        Task {
            if case .failed = habits.phase { await habits.retry() }
            if track.contentError != nil { await track.retry() }
        }
    }

    /// Ticks (or unticks) a row where it lives. The check-in and the kickoff are pages, not ticks.
    static func toggle(_ row: HomeActionRow, _ dependencies: AppDependencies) {
        switch row.kind {
        case .checkin, .kickoff: break
        case .habit(let action):
            // The row on screen may be a tick old: toggle what the plan holds now.
            let habits = dependencies.habits
            Task { await habits.toggle(action) }
        case .track(let action):
            let track = dependencies.track
            Task { await track.toggle(action) }
        }
    }

    /// The lines a widget can show, in the order of the day. The check-in is Orbi's own question there.
    static func widgetActions(_ rows: [HomeActionRow]) -> [OrbiWidgetState.Action] {
        HomeDay.arranged(rows, wake: nil, bed: nil).compactMap { row in
            let part: OrbiWidgetState.Part = switch row.part {
            case .morning: .morning
            case .midday: .midday
            case .evening: .evening
            }
            let title = HomeDay.shortName(row.title)
            switch row.kind {
            case .checkin: return nil
            case .kickoff: return .init(row: row.id, title: title, part: part, done: row.done, link: "functionalps://focus/kickoff")
            case .habit, .track: return .init(row: row.id, title: title, part: part, done: row.done)
            }
        }
    }

    private static func slot(_ moment: DayMoment) -> HabitSlot {
        switch moment {
        case .morning: .morning
        case .midday, .afternoon: .midday
        case .evening: .evening
        }
    }
}
