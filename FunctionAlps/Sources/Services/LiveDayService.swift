import Foundation
import Observation

/// What really happened today, read again after every change of it (a check-in, a meal, a word to Orbi, Health) and shared by everything
/// that draws the day: Home, "Your day", the signals' pages, the supplements' wheel and the widget. It reads and never writes; what the day
/// looks like from it is `LiveDay`.
@MainActor
@Observable
final class LiveDayService {
    private(set) var facts = DayFacts()

    private let backend: any FunctionAlpsBackend
    private let members: MemberService
    private let wearables: WearableService
    private let auth: AuthService
    private let words: OrbiLogStore
    private let defaults: UserDefaults
    @ObservationIgnored private var waiting: Task<Void, Never>?
    @ObservationIgnored private var turn = 0
    /// The device's night and the workouts are asked for as well.
    @ObservationIgnored private var whole = true
    /// The server's estimates, by meal: minutes until it is digested.
    @ObservationIgnored private var spans: [String: Int] = [:]

    private static let clockKey = "fa.liveDay.nightClock"
    /// Several changes in a row are read once.
    private static let settling: Duration = .milliseconds(300)

    init(backend: any FunctionAlpsBackend, members: MemberService, wearables: WearableService, auth: AuthService, words: OrbiLogStore = .shared, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.members = members
        self.wearables = wearables
        self.auth = auth
        self.words = words
        self.defaults = defaults
    }

    /// Something of the day changed. `whole`: Health or a workout may have, too.
    func follow(whole more: Bool = false) {
        whole = whole || more
        waiting?.cancel()
        waiting = Task { [weak self] in
            try? await Task.sleep(for: Self.settling)
            guard !Task.isCancelled, let self else { return }
            // Apart from the wait, so that the next change never cuts a read short.
            Task { await self.read() }
        }
    }

    /// The member signed out.
    func reset() {
        waiting?.cancel()
        turn += 1
        whole = true
        spans = [:]
        facts = DayFacts()
        defaults.removeObject(forKey: Self.clockKey)
    }

    // MARK: Reading

    /// What cannot be read stays as it was known.
    func read(now: Date = Date()) async {
        turn += 1
        let mine = turn, deep = whole
        guard let member = auth.currentUserId, let patientId = try? await members.patientId() else { return }
        let day = PlanLogic.dayKey(now)
        if facts.day != day { spans = [:] }
        async let mealRows = backend.meals(patientId: patientId, since: Calendar.current.startOfDay(for: now))
        async let momentRows = backend.checkinMoments(patientId: patientId, day: day)
        let meals = try? await mealRows
        let moments = try? await momentRows
        var next = facts.on(day)
        if let meals { next.meals = meals.map { meal($0) } }
        if let moments { next.told = told(moments, member: member, day: day, now: now) }
        if mine == turn, next != facts { facts = next }

        if deep, let night = await wearables.lastNightAnySource(patientId: patientId, now: now), night.day == day { next.device = LastNight.Word(night) }
        if deep, let done = try? await backend.memberWorkouts() {
            next.workouts = done.filter { $0.day == day }.map { workout in
                DayFacts.Workout(minute: DialClock.minutes(workout.at), minutes: workout.minutes, title: workout.title, sport: workout.kind == "mobility" ? .yoga : LifeTraining.Kind(rawValue: workout.kind))
            }
        }
        // A newer read is on its way, or somebody else is signed in.
        guard mine == turn, auth.currentUserId == member else { return }
        whole = false
        if next != facts { facts = next }
        await readSpans(meals ?? [], turn: mine)
    }

    private func meal(_ log: MealLog) -> DayFacts.Meal {
        let known = MealTruth.logged([log])[0]
        return DayFacts.Meal(id: log.id, slot: known.slot, minute: known.minute, digests: Self.isEmpty(log) ? 0 : spans[log.id])
    }

    /// A black coffee logged as a meal: there is nothing to digest.
    private static func isEmpty(_ log: MealLog) -> Bool {
        guard log.isAnalysed, let protein = log.totalProteinG, let carbs = log.totalCarbsG, let fat = log.totalFatG else { return false }
        return protein * 4 + carbs * 4 + fat * 9 < 10
    }

    /// How long each meal takes, once the server has read it. Quiet: without an estimate it keeps the usual length.
    private func readSpans(_ meals: [MealLog], turn mine: Int) async {
        for log in meals where log.isAnalysed && spans[log.id] == nil && !Self.isEmpty(log) {
            guard let profile = (try? await backend.mealDigestion(mealId: log.id)) ?? nil, profile.drawnMinutes > 0 else { continue }
            guard mine == turn else { return }
            spans[log.id] = profile.drawnMinutes
        }
        guard mine == turn else { return }
        let next = meals.map { meal($0) }
        if !meals.isEmpty, next != facts.meals { facts.meals = next }
    }

    // MARK: The night

    /// Everything the member said about last night today: the check-in's clock (what Orbi understood is in it), what they told him that did not get there, and the words in the check-in's note.
    private func told(_ moments: [CheckinMoment], member: String, day: String, now: Date) -> [LastNight.Word] {
        var out: [LastNight.Word] = []
        // The morning owns the night; an older version kept it in the evening's row.
        if let moment = moments.last(where: { $0.slot == .morning && LastNight.Word($0) != nil }) ?? moments.last(where: { LastNight.Word($0) != nil }) {
            let clock = NightClock.next(defaults.data(forKey: Self.clockKey).flatMap { try? JSONDecoder().decode(NightClock.self, from: $0) }, day: day, moment: moment)
            if let clock { defaults.set(try? JSONEncoder().encode(clock), forKey: Self.clockKey) }
            if let word = LastNight.Word(moment, since: clock?.since) { out.append(word) }
        }
        let minute = DrinkLogic.minute(of: now)
        for entry in words.read(userId: member, now: now).entries where PlanLogic.dayKey(entry.at) == day && !entry.isTakenBack && entry.night != true {
            guard let said = entry.said, let hours = SpokenNight.hours(in: said, now: minute) else { continue }
            out.append(LastNight.Word(bed: hours.bed, wake: hours.wake, at: entry.at))
        }
        // The note outlives this phone's 24 hours with Orbi, but nobody knows when a sentence came into it: only when nothing else tells.
        if out.isEmpty, let hours = moments.compactMap(\.note).reversed().lazy.compactMap({ SpokenNight.hours(in: $0, now: minute) }).first {
            out.append(LastNight.Word(bed: hours.bed, wake: hours.wake))
        }
        return out
    }
}

private extension OrbiLog.Entry {
    /// The check-in these words made was undone: they do not count.
    var isTakenBack: Bool {
        let checkins = done.filter { $0.kind == "checkin" }
        return !checkins.isEmpty && checkins.allSatisfy(\.undone)
    }
}
