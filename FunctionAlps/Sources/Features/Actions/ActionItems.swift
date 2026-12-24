import SwiftUI

/// One action of the day, ready for its card.
struct ActionItem: Identifiable {
    let row: HomeActionRow
    let look: ActionLook
    /// "Midday · 10 min".
    let when: String
    /// The practice's card; nil for the check-in and the kickoff.
    var content: ActionCardContent? = nil
    /// The sentence that opens the card.
    var why: String? = nil
    /// A prescribed training session opens in place of the timer.
    var session: String? = nil
    var detail: Route? = nil

    var id: String { row.id }
    var title: String { HomeDay.shortName(row.title) }
    var minutes: Int? { session == nil ? content.flatMap(ActionDay.timer) : nil }

    var curve: BreathPace? { content.flatMap(look.curve) }

    var doing: ActionDoing? {
        guard let content, let minutes else { return nil }
        return ActionDoing(id: id, title: title, look: look, minutes: minutes, pace: BreathPace.guide(content), breath: content.kind == .breath)
    }
}

/// Gathers the day's cards from Home's own lines (`HomeRows`): what is due, done and in a row is decided there.
@MainActor
enum ActionItems {
    static func build(_ dependencies: AppDependencies, today: TodaySnapshot, minuteOfDay: Int) -> [ActionItem] {
        var trackDay: Int?
        if case .today(let day) = dependencies.track.mode { trackDay = day }
        let rows = HomeRows.build(dependencies, today: today, hour: minuteOfDay / 60, showsTrack: trackDay != nil,
                                  showsRoutine: TrackLogic.showsRoutine(trackDay: trackDay), whole: true)
        let life = dependencies.foodLife, date = today.day
        let day = YourDay.dial(read: life.read, today: life.days[date], weekday: YourDay.weekday(date))
        return HomeDay.arranged(HomeDay.clocked(rows, day: day), wake: day.wake, bed: day.bed).map { item($0, dependencies) }
    }

    private static func item(_ row: HomeActionRow, _ dependencies: AppDependencies) -> ActionItem {
        switch row.kind {
        case .checkin:
            return ActionItem(row: row, look: .checkin, when: part(row.slot), detail: .checkin(.morning))
        case .kickoff:
            return ActionItem(row: row, look: .kickoff, when: part(row.slot), detail: .kickoff)
        case .habit(let action):
            return habit(row, action, dependencies.habits.plan)
        case .track(let action):
            return track(row, action, dependencies.track)
        }
    }

    private static func habit(_ row: HomeActionRow, _ action: HabitAction, _ plan: HabitPlan?) -> ActionItem {
        let habit = plan?.habits.first { $0.id == action.id }
        let card = habit?.habitBankId.flatMap { plan?.cards[$0] }
        let content = ActionCardLogic.content(card: card, habit: habit, locale: TodayFocus.locale())
        let look = habit.map { ActionLook.of($0, card: card) } ?? ActionLook.of(titles: [row.title], kind: action.cardKind, pillar: nil)
        let moment: String = action.slot == nil ? String(localized: "plan.slot.anytime", defaultValue: "Anytime") : part(row.slot)
        return ActionItem(row: row, look: look, when: when(row, moment, content.durationMin), content: content,
                          why: ActionDay.opening(content.why ?? action.detail ?? content.description),
                          session: habit?.linkedTrainingSessionId?.lowercased(), detail: .action(action.id))
    }

    private static func track(_ row: HomeActionRow, _ action: TrackAction, _ track: TrackService) -> ActionItem {
        let card = action.habitBankId.flatMap { track.cards[$0] }
        let content = card.map { ActionCardLogic.content(card: $0, habit: nil, locale: track.locale) }
        let how = TrackLogic.text(action.howEn, action.howFr, locale: track.locale)
        let look = card.map(ActionLook.of) ?? ActionLook.of(titles: [row.title], kind: nil, pillar: nil)
        return ActionItem(row: row, look: look, when: when(row, action.dayMoment.label, content?.durationMin), content: content,
                          why: ActionDay.opening(content?.why ?? content?.description ?? how), detail: .habit(action.key))
    }

    /// Its own hour when it has one, else its part of the day; then how long it takes.
    private static func when(_ row: HomeActionRow, _ moment: String, _ minutes: Int?) -> String {
        let first: String = row.clock.map { DialClock.text($0) } ?? moment
        guard let minutes else { return first }
        let time = String(localized: "action.minutes", defaultValue: "\(minutes) min")
        return first + " · " + time
    }

    static func part(_ slot: HabitSlot) -> String {
        switch slot {
        case .morning: String(localized: "actions.when.morning", defaultValue: "In the morning")
        case .midday: HabitSlot.midday.label
        case .evening: String(localized: "actions.when.evening", defaultValue: "In the evening")
        }
    }

    /// Ticks or unticks where the action lives, and says whether it was written.
    static func toggle(_ row: HomeActionRow, _ dependencies: AppDependencies) async -> Bool {
        switch row.kind {
        case .checkin, .kickoff:
            return true
        case .habit(let action):
            let habits = dependencies.habits
            await habits.toggle(action)
            guard let plan = habits.plan else { return false }
            return (HabitEngine.completionId(plan.completions, habit: action.id, on: plan.day) != nil) == !action.done
        case .track(let action):
            let track = dependencies.track
            await track.toggle(action)
            return track.isDone(action) == !row.done
        }
    }
}
