import Foundation
import Observation

/// What the phone keeps about a card to complete it, try it again or take it back.
struct OrbiMemory {
    struct DayWrite {
        let date: String
        /// Today's own change before this card wrote.
        let before: DayChange?
        let written: LifeDay
        let entry: OrbiDayEntry
    }

    var work: OrbiWork?
    var mealId: String?
    var drinks: [Drink] = []
    var day: DayWrite?
    var fills: [OrbiFill] = []
    var ticks: [(id: String, moment: SupplementMoment)] = []
    var habits: [String] = []
    var note: String?
    /// The habits this card created, by the offered item's id.
    var created: [String: String] = [:]
}

/// Orbi everywhere (docs/orbi.md): the conversation, and each act carried out through the app's own services, as the member.
/// Nothing here reads or writes a table by itself. It lives with the router, so leaving for a page keeps the conversation.
@MainActor
@Observable
final class OrbiModel {
    var conversation = OrbiConversation()
    /// The words are with the server.
    private(set) var waiting = false
    /// Why there is no answer; the words stay, "Try again" sends them again.
    private(set) var problem: String?
    /// The item the thread scrolls to.
    var focus: String?
    /// Offered things already added, and those being added ("ref|id").
    var added: Set<String> = []
    var busy: Set<String> = []
    var offerErrors: [String: String] = [:]
    /// Earlier cards the member opened again.
    var unfolded: Set<String> = []
    var checkins: [String: CheckinPageModel] = [:]
    var lastUsed = Date()
    /// The page Orbi was called from, by the server's names.
    var page = "home"
    /// The choice about Claude has been read (and made, or there is none to make).
    @ObservationIgnored var choiceSettled = false
    /// Bumped when the server asks for the choice first: the page shows, the words wait.
    private(set) var choiceAsked = 0

    let dependencies: AppDependencies
    @ObservationIgnored weak var router: AppRouter?
    @ObservationIgnored var memory: [String: OrbiMemory] = [:]
    @ObservationIgnored var watchers: [String: MealWatcher] = [:]
    @ObservationIgnored var exercises: [TrainingExercise]?
    @ObservationIgnored var articles: [LibraryArticle]?
    @ObservationIgnored private var queue: Task<Void, Never>?
    @ObservationIgnored private var preparing: Task<Void, Never>?
    @ObservationIgnored private var unsent: String?

    /// A conversation left this long starts again.
    static let forget: TimeInterval = 30 * 60
    static let listMost = 120

    init(dependencies: AppDependencies, router: AppRouter?) {
        self.dependencies = dependencies
        self.router = router
    }

    // MARK: Saying

    /// The barriers the phone holds itself: words that need a person never leave it. An ordinary ache is not one of them.
    static func stops(_ text: String) -> CoachGuard.Reason? {
        let reasons = CoachGuard.reasons(text)
        return [CoachGuard.Reason.emergency, .selfHarm, .eatingDisorder].first(where: reasons.contains)
    }

    func say(_ raw: String) async {
        let text = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000))
        guard text.count >= 2, !waiting else { return }
        lastUsed = Date()
        problem = nil
        if let reason = Self.stops(text) {
            conversation.said(text, stopped: true)
            conversation.fixed(CoachCopy.reply(for: reason))
            focus = conversation.items.last?.id
            return
        }
        conversation.said(text)
        focus = conversation.items.last?.id
        await send(text)
    }

    /// After a failure: the words are still on the page.
    func sendAgain() async {
        guard let unsent, !waiting else { return }
        problem = nil
        await send(unsent)
    }

    private func send(_ text: String) async {
        waiting = true
        defer { waiting = false }
        unsent = text
        await prepare()
        do {
            let reply = try await dependencies.backend.orbi(request(text))
            unsent = nil
            let work = conversation.received(reply)
            focus = work.first?.ref ?? conversation.items.last?.id
            if !work.isEmpty { run(work) }
        } catch OrbiError.choiceRequired {
            choiceSettled = false
            CoachFeature.isOpenForMember = false
            CoachFeature.offersOrbi = true
            problem = Self.words(.choiceRequired)
            choiceAsked += 1
        } catch let error as OrbiError {
            problem = Self.words(error)
        } catch {
            problem = await words(error)
        }
    }

    // MARK: The lists Orbi may offer from

    /// Read once per conversation, each failing soft: what could not be read is simply not offered.
    func prepare() async {
        if let preparing { await preparing.value; return }
        let task = Task { await self.readLists() }
        preparing = task
        await task.value
    }

    private func readLists() async {
        async let drinks: Void = readDrinks()
        async let supplements: Void = readSupplements()
        async let habits: Void = readHabits()
        async let workouts: Void = dependencies.training.loadLibrary()
        async let library: Void = readLibrary()
        _ = await (drinks, supplements, habits, workouts, library)
    }

    private func readDrinks() async {
        if dependencies.drinks.catalogue.isEmpty { await dependencies.drinks.load() }
    }

    private func readSupplements() async {
        if case .idle = dependencies.supplements.phase { await dependencies.supplements.load() }
    }

    func readHabits() async {
        let habits = dependencies.habits, today = ISO8601.dayString(Date())
        if habits.plan?.day != today, let member = try? await dependencies.members.currentMember() {
            await habits.load(patientId: member.patientId, day: today)
        }
        await habits.loadBank()
    }

    private func readLibrary() async {
        exercises = try? await dependencies.backend.exerciseLibrary()
        if let member = try? await dependencies.members.currentMember() {
            articles = await dependencies.library.articles(patientId: member.patientId)?.filter { !$0.locked }
        }
    }

    var workouts: [WorkoutLibraryItem] {
        if case .loaded(let items) = dependencies.training.library { return items }
        return []
    }

    var bank: [ActionCardRow] {
        if case .loaded(let cards) = dependencies.habits.bank { return cards }
        return []
    }

    var french: Bool { ConsentLogic.locale() == "fr" }

    private func named(_ id: String, _ name: String) -> OrbiNamed { OrbiNamed(id: id, name: String(name.prefix(70))) }

    private func request(_ text: String) -> OrbiRequest {
        let locale = ConsentLogic.locale()
        let kind: CheckinSheet.Kind = MomentSlot.current(hour: HomeClock.hour()) == .morning ? .morning : .daily
        let actions = dependencies.habits.actions(band: nil).map { named($0.id, $0.title) }
        var request = OrbiRequest(
            text: text, locale: locale, timeZone: TimeZone.current.identifier, page: page, menu: CheckinSheet.menu(kind),
            history: conversation.history,
            drinks: dependencies.drinks.catalogue.prefix(Self.listMost).map { named($0.key, $0.name(french: french)) },
            actions: Array(actions.prefix(Self.listMost)),
            supplements: dependencies.supplements.supplements.filter(\.isActive).prefix(Self.listMost).map { named($0.id, $0.name) },
            recent: conversation.recent)
        request.workouts = workouts.prefix(Self.listMost).map { item in
            let detail: [String?] = [WorkoutShelf.title(item.title), item.estMinutes.map { "\($0) min" }, item.level]
            return named(item.id, detail.compactMap { $0 }.joined(separator: ", "))
        }
        request.exercises = (exercises ?? []).prefix(Self.listMost).compactMap { exercise in
            guard let name = ActionCardLogic.pick(exercise.name, exercise.nameFr, locale: locale) else { return nil }
            return named(exercise.id, name)
        }
        // The server keeps 60 characters of an id: a longer slug would come back cut.
        request.articles = (articles ?? []).filter { $0.slug.count <= 60 }.prefix(Self.listMost).map { named($0.slug, $0.title) }
        request.bank = bank.prefix(Self.listMost).map { named($0.id, ActionCardLogic.pick($0.title, $0.titleFr, locale: locale) ?? $0.title) }
        return request
    }

    // MARK: Doing

    /// One thing after the other: two changes of the same day or check-in must not cross.
    func chain(_ job: @escaping @MainActor () async -> Void) {
        let previous = queue
        queue = Task {
            await previous?.value
            await job()
        }
    }

    private func run(_ work: [OrbiWork]) {
        for item in work {
            memory[item.ref, default: OrbiMemory()].work = item
            chain { await self.perform(item, alone: work.count == 1) }
        }
    }

    private func perform(_ work: OrbiWork, alone: Bool) async {
        switch work.change.type {
        // The analysis takes its time: the next card does not wait for it.
        case .meal: Task { await self.meal(work) }
        case .drink: await drink(work)
        case .workout, .moment: await dayEntry(work)
        case .checkin: await checkin(work)
        case .supplement: await supplement(work)
        case .action: await action(work)
        case .note: await note(work)
        case .plan: await plan(work)
        case .question: await question(work)
        case .message, .photo: ready(work.ref)
        case .discomfort: ache(work.ref)
        case .open: openPage(work.ref, at: alone)
        case .showWorkouts, .showExercises, .showArticles, .suggestActions, .recipes, .tips: await offer(work)
        }
    }

    func retry(_ ref: String) {
        guard let work = memory[ref]?.work else { return }
        conversation.set(ref, state: .working)
        chain { await self.perform(work, alone: false) }
    }

    func undo(_ ref: String) {
        chain { await self.takeBack(ref) }
    }

    private func takeBack(_ ref: String) async {
        guard let card = conversation.card(ref) else { return }
        let done: Bool
        switch card.result {
        case .meal: done = await removeMeal(ref)
        case .drinks: done = await removeDrinks(ref)
        case .entry: done = await removeEntry(ref)
        case .checkin: done = await removeCheckin(ref)
        case .plan(let plan): done = await revert(ref, plan)
        default:
            switch card.act.type {
            case .supplement: done = await untick(ref)
            case .action: done = await undoHabits(ref)
            case .note: done = await removeNote(ref)
            default: done = true
            }
        }
        guard done else { return }
        conversation.set(ref, state: .undone)
        changed()
    }

    // MARK: A card's end

    func finish(_ ref: String, _ result: OrbiResult? = nil) {
        conversation.set(ref, state: .done, result: result)
        changed()
    }

    /// Nothing to write: the card stands and waits for the member.
    func ready(_ ref: String, _ result: OrbiResult? = nil) { conversation.set(ref, state: .done, result: result) }

    func fail(_ ref: String, _ message: String) { conversation.set(ref, state: .failed(message)) }

    func fail(_ ref: String, _ error: any Error) async { fail(ref, await words(error)) }

    /// What changed elsewhere: Home reads again.
    func changed() { router?.homeChanges += 1 }

    /// The page's leaving: what was moved on a card is written.
    func flush() async {
        for model in checkins.values { await model.flush() }
    }

    func words(_ error: any Error) async -> String {
        if let life = error as? FoodLifeError {
            switch life {
            case .consentRequired: return Self.words(.consentRequired)
            case .aiOff: return Self.words(.aiOff)
            case .dailyLimit: return String(localized: "coach.limit", defaultValue: "That is all my questions for today. Come back tomorrow.")
            case .unreadable: return Self.words(.unreadable)
            }
        }
        if let coach = error as? CoachError {
            switch coach {
            case .consentRequired: return Self.words(.consentRequired)
            case .aiOff: return Self.words(.aiOff)
            case .dailyLimit: return String(localized: "coach.limit", defaultValue: "That is all my questions for today. Come back tomorrow.")
            }
        }
        guard let app = error as? AppError else { return AppError.unknown(detail: "orbi").userMessage }
        Log.error(app, in: Log.data, context: "orbi")
        if case .unauthorized = app { await dependencies.auth.handleUnauthorized() }
        return app.userMessage
    }

    static func words(_ error: OrbiError) -> String {
        switch error {
        case .consentRequired: String(localized: "coach.consent", defaultValue: "To answer, I need your agreement to the processing of your health data. You can give it in your consents.")
        case .choiceRequired: String(localized: "orbi.error.choice", defaultValue: "Orbi needs your agreement first.")
        case .aiOff: String(localized: "coach.aiOff", defaultValue: "AI is turned off for your account, so I can't answer. Your practitioner can help you turn it back on.")
        case .unreadable: String(localized: "orbi.error.unreadable", defaultValue: "I didn't catch that. Say it another way?")
        case .unavailable: String(localized: "orbi.error.unavailable", defaultValue: "I can't answer just now. Try again in a moment.")
        }
    }

    static var couldNot: String { String(localized: "orbi.error.couldNot", defaultValue: "I couldn't do this one.") }
}
