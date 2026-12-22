import Foundation
import Observation

/// "How do you feel?": the quick check-in, five sliders. It adds no store of its own: every answer goes where the full check-in
/// keeps it, and starts from what is saved there, so a quick answer never wipes a longer one.
/// - sleep: the MORNING slot (`refreshed`), with last night's hours when a watch recorded them;
/// - mood and energy: before 14:00 the day's feeling (`patient_day_feelings`, never in the day's medians), after it the daily slot;
/// - focus: the slot of the moment; digestion: the day's gut row (`comfort`).
/// Only what the member moved is written.
@MainActor
@Observable
final class FeelViewModel {
    let slot: MomentSlot
    private(set) var values = FeelingValues()
    private(set) var touched: Set<SignalKind> = []
    private(set) var pace: DayPace?
    private(set) var paceTouched = false
    private(set) var loaded = false
    private(set) var isSaving = false
    var saveError: String?
    private(set) var loadFailed = false

    /// Last night, as a watch recorded it.
    private(set) var night: WearableNight?

    private let checkins: CheckinService
    private let gut: GutService
    private let members: MemberService
    private let auth: AuthService
    private let wearables: WearableService?
    private let day: String

    init(checkins: CheckinService, gut: GutService, members: MemberService, auth: AuthService, wearables: WearableService?, slot: MomentSlot? = nil) {
        self.checkins = checkins
        self.gut = gut
        self.members = members
        self.auth = auth
        self.wearables = wearables
        self.slot = (slot ?? checkins.currentSlot) == .morning ? .morning : .evening
        day = checkins.today
    }

    var hasChanges: Bool { !touched.isEmpty || paceTouched }
    /// Digestion alone is a digestion answer, not the moment's check-in: the reminder stays.
    var countsAsCheckin: Bool { paceTouched || !touched.subtracting([.digestion]).isEmpty }
    /// "How do you want to take on today?" is the morning's question.
    var asksPace: Bool { slot == .morning }

    func set(_ kind: SignalKind, _ value: Int) {
        values[kind] = min(10, max(1, value))
        touched.insert(kind)
    }

    func choose(_ next: DayPace) {
        pace = next
        paceTouched = true
    }

    // MARK: Opening

    func load() async {
        loadFailed = false
        do {
            let member = try await members.currentMember()
            let id = member.patientId
            async let moments = checkins.moments(patientId: id, day: day)
            async let feelingRead = checkins.dayFeeling(patientId: id, day: day)
            async let gutRead = gut.load(patientId: id, day: day)
            let feeling = try await feelingRead
            let comfort = try await gutRead.today?.answers[.comfort]?.sliders["comfort"].map { Int($0.rounded()) }
            let read = FeelingValues.today(moments: try await moments, feeling: feeling, gut: comfort)
            for kind in FeelingValues.order where !touched.contains(kind) { values[kind] = read[kind] }
            if !paceTouched { pace = DayPace.from(motivation: feeling?.motivation) }
            loaded = true
            if let wearables { night = await wearables.lastNightAnySource(patientId: id) }
        } catch {
            loadFailed = true
            await report(error, context: "feel.load")
        }
    }

    // MARK: Saving

    /// Writes what was moved. False = something did not save (`saveError`); what is on screen stays, and saving again is safe:
    /// every write starts from the server's current row.
    func save() async -> Bool {
        saveError = nil
        guard hasChanges else { return true }
        isSaving = true
        defer { isSaving = false }
        do {
            let id = try await members.currentMember().patientId
            let moments = try await checkins.moments(patientId: id, day: day)
            if slot == .morning {
                try await saveMorningSlot(id, moments, withFocus: true)
                try await saveFeeling(id)
            } else {
                try await saveMorningSlot(id, moments, withFocus: false)
                try await saveDailySlot(id, moments)
            }
            try await saveDigestion(id)
            touched = []
            paceTouched = false
            return true
        } catch {
            await report(error, context: "feel.save")
            saveError = (error as? AppError)?.userMessage ?? String(describing: error)
            return false
        }
    }

    private func answer(_ kind: SignalKind) -> Double? {
        guard touched.contains(kind), let value = values[kind] else { return nil }
        return Double(FeelingValues.stored(value))
    }

    /// `member_submit_checkin` replaces the whole slot row, so each write starts from what the row already holds.
    private func saveMorningSlot(_ id: String, _ moments: [CheckinMoment], withFocus: Bool) async throws {
        let refreshed = answer(.sleep)
        let mind = withFocus ? answer(.focus) : nil
        guard refreshed != nil || mind != nil else { return }
        let saved = CheckinEngine.moment(for: .morning, in: moments)
        var answers = CheckinEngine.answersFromMoment(saved)
        if let refreshed {
            var sleep = answers[.sleep] ?? .empty
            sleep.sliders["refreshed"] = refreshed
            if saved?.hasSleep != true, let night {
                if let bed = night.bedTime { sleep.specials.bedTime = bed }
                if let wake = night.wakeTime { sleep.specials.wakeTime = wake }
                if let duration = night.durationMin { sleep.specials.durationMin = duration }
                if let latency = night.latency { sleep.specials.latency = latency }
                if let wakeCount = night.wakeCount { sleep.specials.wakeCount = wakeCount }
            }
            answers[.sleep] = sleep
        }
        if let mind { answers[.energy, default: .empty].sliders["mind"] = mind }
        _ = try await checkins.save(slot: .morning, answers: answers, catalogPills: CheckinEngine.catalogPills(from: saved), note: saved?.note, patientId: id, day: day)
    }

    private func saveDailySlot(_ id: String, _ moments: [CheckinMoment]) async throws {
        let mood = answer(.mood), body = answer(.energy), mind = answer(.focus)
        guard mood != nil || body != nil || mind != nil else { return }
        let saved = CheckinEngine.moment(for: .evening, in: moments)
        var answers = CheckinEngine.answersFromMoment(saved)
        if let mood { answers[.mood, default: .empty].sliders["mood"] = mood }
        if let body { answers[.energy, default: .empty].sliders["body"] = body }
        if let mind { answers[.energy, default: .empty].sliders["mind"] = mind }
        _ = try await checkins.save(slot: .evening, answers: answers, catalogPills: CheckinEngine.catalogPills(from: saved), note: saved?.note, patientId: id, day: day)
    }

    private func saveFeeling(_ id: String) async throws {
        let mood = answer(.mood), energy = answer(.energy)
        guard mood != nil || energy != nil || paceTouched else { return }
        var feeling = try await checkins.dayFeeling(patientId: id, day: day) ?? DayFeeling(day: day)
        if let mood { feeling.mood = Int(mood) }
        if let energy { feeling.energy = Int(energy) }
        if paceTouched, let pace { feeling.motivation = pace.motivation }
        let m = feeling.mood.map(Double.init), e = feeling.energy.map(Double.init), w = feeling.motivation.map(Double.init)
        feeling.pills = DayFeelingSchema.cleanedPills(feeling.pills, mood: m, energy: e, motivation: w)
        feeling.endRule = MorningRules.rule(mood: m, energy: e, motivation: w).id
        try await checkins.saveDayFeeling(feeling, patientId: id)
    }

    private func saveDigestion(_ id: String) async throws {
        guard let comfort = answer(.digestion) else { return }
        let state = try await gut.load(patientId: id, day: day)
        var answers = state.today?.answers ?? .blank
        answers[.comfort, default: .empty].sliders["comfort"] = comfort
        if answers[.reactions]?.specials.reactionsScore == nil {
            let rated = state.meals.filter { ISO8601.dayString($0.loggedAt) == state.day }.compactMap { state.reactions[$0.id] }
            answers[.reactions, default: .empty].specials.reactionsScore = GutEngine.mealReactionsScore(rated)
        }
        try await gut.save(patientId: id, answers: answers, notes: state.today?.notes, redFlags: state.today?.redFlags ?? .none, day: day)
    }

    private func report(_ error: Error, context: StaticString) async {
        guard let error = error as? AppError else {
            Log.data.error("\(context, privacy: .public): \(String(describing: error), privacy: .public)")
            return
        }
        Log.error(error, in: Log.data, context: context)
        if case .unauthorized = error { await auth.handleUnauthorized() }
    }
}
