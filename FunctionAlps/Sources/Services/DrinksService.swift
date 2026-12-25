import Foundation
import Observation

/// What the member drinks, one shared copy: the food page, the drinks page and Home's quick add read the same days.
/// The server works out what is in a drink and answers the whole day after every write.
@MainActor
@Observable
final class DrinksService {
    enum Phase: Equatable { case idle, loading, loaded, failed(String), unavailable }

    private(set) var phase: Phase = .idle
    private(set) var catalogue: [DrinkKind] = []
    private(set) var favourites: [DrinkFavourite] = []
    private(set) var days: [String: DrinkDay] = [:]
    /// What was just added, one or several, so it can be taken back with one tap.
    private(set) var justAdded: [Drink] = []
    /// What is being added right now; a second tap waits.
    private(set) var adding: DrinkFavourite?
    private(set) var message: String?
    /// Whether they drink alcohol and caffeine, as last known; kept on the phone so that nobody who said no sees a glass of wine flash up.
    private(set) var habits: DrinkHabits
    /// The server has answered, or cannot know: until then, and without an earlier answer, no alcohol is offered.
    private(set) var habitsKnown: Bool

    private let backend: any FunctionAlpsBackend
    private let auth: AuthService
    @ObservationIgnored let now: @Sendable () -> Date
    @ObservationIgnored private let defaults: UserDefaults
    private static let habitsKey = "drinks.habits"
    /// The read on its way. Whoever asks meanwhile waits for that one.
    @ObservationIgnored private var reading: Task<Void, Never>?
    /// The writes saved, by the day they answered. A read of that day that was already on its way is older: it is let go.
    /// The day on which the days before were read.
    @ObservationIgnored private var pastRead: String?
    @ObservationIgnored private var written: [String: Int] = [:]

    init(backend: any FunctionAlpsBackend, auth: AuthService, defaults: UserDefaults = .standard, now: @escaping @Sendable () -> Date = { Date() }) {
        self.backend = backend
        self.auth = auth
        self.defaults = defaults
        self.now = now
        let kept = defaults.data(forKey: Self.habitsKey).flatMap { try? JSONDecoder().decode(DrinkHabits.self, from: $0) }
        habits = kept ?? DrinkHabits()
        habitsKnown = kept != nil
    }

    /// The day of a drink runs from four to four (`DrinkNight`).
    var todayKey: String { DrinkNight.day(of: now()) }
    var yesterdayKey: String { key(before: todayKey) }
    func key(before day: String) -> String {
        guard let noon = PlanLogic.date(from: day), let eve = Calendar.current.date(byAdding: .day, value: -1, to: noon) else { return day }
        return PlanLogic.dayKey(eve)
    }
    /// What was drunk since midnight, for the food pages, whose day follows the clock. Nil while today is not known.
    var clockToday: [Drink]? {
        guard let today else { return nil }
        let day = PlanLogic.dayKey(now()), eve = days[yesterdayKey]?.drinks ?? []
        return (eve + today.drinks).filter { PlanLogic.dayKey($0.takenAt) == day }
    }
    var today: DrinkDay? { days[todayKey] }
    var quick: [DrinkFavourite] { DrinkLogic.quick(favourites, catalogue: catalogue) }
    func kind(_ key: String?) -> DrinkKind? { key.flatMap { key in catalogue.first { $0.key == key } } }

    /// Today's caffeine by the clock, for the day's dial (`DrinkLogic.caffeineMarks`).
    var caffeineTimes: [(minute: Int, mg: Double)] { DrinkLogic.caffeineTimes(today?.drinks ?? []) }

    // MARK: What they drink at all

    var showsAlcohol: Bool { habitsKnown && habits.alcohol != DrinkHabits.Answer.none }
    var takesNoCaffeine: Bool { habits.caffeine == DrinkHabits.Answer.none }
    /// The list as this member is offered it. `also`: one they had all the same.
    func offered(also key: String? = nil) -> [DrinkKind] { DrinkHabits.offered(catalogue, alcohol: showsAlcohol, also: key) }
    var buttons: [DrinkButton] {
        DrinkButton.all(minute: DrinkLogic.minute(of: now()), days: Array(days.values), favourites: favourites, catalogue: catalogue, habits: habits, showsAlcohol: showsAlcohol)
    }

    /// Said by the member; nil leaves the other answer as it is. It holds at once and goes back when it could not be written.
    func say(alcohol: DrinkHabits.Answer? = nil, caffeine: DrinkHabits.Answer? = nil) async -> Bool {
        let before = habits, known = habitsKnown
        message = nil
        var next = habits
        if let alcohol { next.alcohol = alcohol; next.alcoholFrom = .member }
        if let caffeine { next.caffeine = caffeine; next.caffeineFrom = .member }
        keep(next)
        do {
            keep(try await backend.setDrinkHabits(alcohol: alcohol, caffeine: caffeine))
            return true
        } catch {
            habits = before
            habitsKnown = known
            store()
            message = await handle(error, "drinks.habits").userMessage
            return false
        }
    }

    func loadHabits() async {
        do { keep(try await backend.drinkHabits()) } catch {
            // A database that does not know the question yet: nobody said anything. Any other miss leaves what was known.
            if case .notFound = (error as? AppError) ?? .unknown(detail: "") { habitsKnown = true } else { Log.data.error("drinks.habits: not read") }
        }
    }

    private func keep(_ fresh: DrinkHabits) {
        habits = fresh
        habitsKnown = true
        store()
    }

    private func store() {
        if habitsKnown, let data = try? JSONEncoder().encode(habits) { defaults.set(data, forKey: Self.habitsKey) } else { defaults.removeObject(forKey: Self.habitsKey) }
    }

    func reset() {
        habits = DrinkHabits(); habitsKnown = false; store()
        phase = .idle; catalogue = []; favourites = []; days = [:]
        justAdded = []; adding = nil; message = nil; written = [:]; pastRead = nil
    }

    // MARK: Reading

    /// Keeps what is on screen while it reads again. When it returns, the read is over: the list is there or `phase` says why not.
    func load() async {
        if let reading { return await reading.value }
        let work = Task {
            await read()
            reading = nil
        }
        reading = work
        await work.value
    }

    private func read() async {
        if phase != .loaded { phase = .loading }
        message = nil
        let key = todayKey, before = written[key]
        do {
            async let day = backend.drinks(day: key)
            async let list = catalogue.isEmpty ? backend.drinkCatalogue() : catalogue
            // Before the list: what is offered from it depends on this.
            await loadHabits()
            // The list first: it stays when only the day could not be read.
            catalogue = try await list
            let fresh = try await day
            if written[key] == before { keep(fresh) }
            phase = .loaded
        } catch {
            let app = await handle(error, "drinks.load")
            // The database does not know drinks yet: the card stays away.
            if case .notFound = app { phase = .unavailable } else if phase != .loaded { phase = .failed(app.userMessage) }
            return
        }
        await loadFavourites()
    }

    func loadDay(_ key: String) async {
        let before = written[key]
        do {
            let fresh = try await backend.drinks(day: key)
            if written[key] == before { keep(fresh) }
        } catch { message = await handle(error, "drinks.day").userMessage }
    }

    /// The six days before today, once: what they usually drink at this hour (`DrinkUsual`). Quiet when a day cannot be read.
    func loadPast() async {
        let today = now()
        guard pastRead != todayKey else { return }
        pastRead = todayKey
        let keys = (1...6).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: today) }.map { DrinkNight.day(of: $0) }.filter { days[$0] == nil }
        let backend = self.backend
        let read = await withTaskGroup(of: DrinkDay?.self) { group in
            for key in keys { group.addTask { try? await backend.drinks(day: key) } }
            var found: [DrinkDay] = []
            for await day in group { if let day { found.append(day) } }
            return found
        }
        // Signed out meanwhile, or read by the page itself.
        guard pastRead == DrinkNight.day(of: today) else { return }
        for day in read where days[day.day] == nil { days[day.day] = day }
    }

    /// Where the drinks screen opens now.
    var usualNow: DrinkFavourite? { DrinkUsual.start(minute: DrinkLogic.minute(of: now()), days: Array(days.values), favourites: favourites, catalogue: offered(), free: takesNoCaffeine) }

    /// The card stands without them.
    private func loadFavourites() async {
        if let list = try? await backend.favouriteDrinks() { favourites = list }
    }

    // MARK: Writing. Each answers true when it was saved.

    func add(_ usual: DrinkFavourite, via: DrinkDraft.Via = .app) async {
        await add([DrinkDraft(key: usual.key, label: usual.label, ml: usual.ml, servings: usual.servings, via: via)], day: todayKey)
    }

    @discardableResult
    func add(_ drafts: [DrinkDraft], day: String) async -> Bool {
        guard adding == nil, let first = drafts.first else { return false }
        adding = DrinkFavourite(key: first.key, label: first.label, ml: first.ml, servings: first.servings)
        defer { adding = nil }
        // A day not read yet: nobody can tell the new ones from the old, so there is nothing to take back.
        let before = days[day].map { Set($0.drinks.map(\.id)) }
        return await write("drinks.add") {
            let fresh = try await self.backend.addDrinks(drafts, day: day)
            self.justAdded = before.map { known in Array(fresh.drinks.filter { !known.contains($0.id) && $0.key == first.key }.suffix(drafts.count)) } ?? []
            return fresh
        }
    }

    /// `day` is where it stood: moved to another day, it leaves that one.
    func update(_ drink: Drink, ml: Int, servings: Double? = nil, at: Date, day: String, to newDay: String) async -> Bool {
        let moved = DrinkLogic.minute(of: at) != DrinkLogic.minute(of: drink.takenAt) || newDay != day
        let saved = await write("drinks.update") {
            try await self.backend.updateDrink(id: drink.id, ml: ml == drink.ml ? nil : ml, servings: servings, at: moved ? at : nil, day: moved ? newDay : nil)
        }
        if saved, newDay != day { await loadDay(day) }
        return saved
    }

    @discardableResult
    func remove(_ drink: Drink) async -> Bool {
        await write("drinks.remove") { try await self.backend.removeDrink(id: drink.id) }
    }

    func undo() async {
        for drink in justAdded.reversed() {
            guard await remove(drink) else { return }
            justAdded.removeAll { $0.id == drink.id }
        }
    }

    /// "Added" has been read.
    func forgetAdded(_ ids: [String]) { if justAdded.map(\.id) == ids { justAdded = [] } }

    private func write(_ what: StaticString, _ work: () async throws -> DrinkDay) async -> Bool {
        message = nil
        do {
            let fresh = try await work()
            written[fresh.day, default: 0] += 1
            keep(fresh)
        } catch {
            message = await handle(error, what).userMessage
            return false
        }
        await loadFavourites()
        return true
    }

    private func keep(_ day: DrinkDay) {
        days[day.day] = day
        let there = Set(days.values.flatMap { $0.drinks.map(\.id) })
        justAdded.removeAll { !there.contains($0.id) }
    }

    private func handle(_ error: any Error, _ what: StaticString) async -> AppError {
        let app = (error as? AppError) ?? .unknown(detail: String(describing: error))
        Log.error(app, in: Log.data, context: what)
        if case .unauthorized = app { await auth.handleUnauthorized() }
        return app
    }
}
