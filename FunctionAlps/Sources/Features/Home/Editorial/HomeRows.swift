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
        if let hour = Showcase.homeHour { return hour * 60 }
        #endif
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

/// The day's actions as Home's lines: the check-in, the kickoff routine, the plan's habits and the track's, each in its part of the day.
/// It gathers only; what is due, done and in a row is decided where it always was (`HabitEngine`, `KickoffRowLogic`, `TrackHabits`).
@MainActor
enum HomeRows {
    static func build(_ dependencies: AppDependencies, today: TodaySnapshot, hour: Int, showsTrack: Bool, showsRoutine: Bool) -> [HomeActionRow] {
        let now = HabitSlot.current(hour: hour)
        let checkinDone = today.isDone(.morning)
        var rows: [HomeActionRow] = []

        if showsRoutine {
            // Missed in the morning, the check-in stays on the day's list as long as it can still be a morning one.
            let late = now == .midday && HabitEngine.showsMorningCheckin(.midday, hour: hour, done: checkinDone)
            rows.append(HomeActionRow(id: "checkin", title: String(localized: "home.carousel.morning", defaultValue: "Morning check-in"),
                                      slot: late ? .midday : .morning, streak: 0, done: checkinDone, kind: .checkin))
            let wake = SleepSpecials.clock(CheckinEngine.moment(for: .morning, in: today.moments)?.sleepWakeTime)
            if let kickoff = KickoffRowLogic.row(focus: dependencies.focus.focus, slot: now, morningCheckinDone: checkinDone, run: dependencies.focus.kickoffRun, wakeTime: wake) {
                rows.append(HomeActionRow(id: "kickoff", title: String(localized: "kickoff.row.title", defaultValue: "Kickoff morning routine"),
                                          slot: now, streak: 0, done: kickoff.done, kind: .kickoff))
            }
            if case .loaded(let plan) = dependencies.habits.phase {
                let band = dependencies.focus.focus?.readiness?.bandValue
                for slot in HabitSlot.order {
                    for action in HabitEngine.routineNow(plan, hour: HomeRoutine.hour(of: slot, now: hour), band: band).actions {
                        rows.append(HomeActionRow(id: "habit." + action.id, title: action.title, slot: slot, streak: action.streak, done: action.done, kind: .habit(action)))
                    }
                }
            }
        }

        let track = dependencies.track
        if showsTrack, let day = track.today {
            for moment in DayMoment.order {
                for action in HabitPack.actions(day.actions, in: moment) {
                    let card = action.habitBankId.flatMap { track.cards[$0] }
                    rows.append(HomeActionRow(id: "track." + action.key, title: TrackLogic.actionTitle(action, card: card, locale: track.locale), slot: slot(moment),
                                              streak: TrackHabits.streak(key: action.key, days: track.days, activity: track.activity, today: day.day),
                                              done: track.isDone(action), kind: .track(action)))
                }
            }
        }
        return rows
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

    private static func slot(_ moment: DayMoment) -> HabitSlot {
        switch moment {
        case .morning: .morning
        case .midday, .afternoon: .midday
        case .evening: .evening
        }
    }
}
