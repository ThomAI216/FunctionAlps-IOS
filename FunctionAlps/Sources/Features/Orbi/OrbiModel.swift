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
    // The kitchen (OrbiModel+Kitchen)
    var stock: [OrbiStock] = []
    /// The lines this card put on the shopping list.
    var lines: [String] = []
    /// What it did to the groceries (OrbiModel+ShopList).
    var shop: [OrbiShopStep] = []
    /// As it was before the correction, and the week before what they told about their home.
    var mealBefore: MealLog?
    var lifeBefore: FoodLife?
    /// The dish that was planned before this one.
    var planned: OrbiPlanOffer?
    /// Each date as it was before the change.
    var dates: [(day: String, change: DayChange?)] = []
    /// The photo this card is about, and the words that came with it: in memory only, gone once they are used.
    var photo: Data?
    var photoWords = ""
    /// A written recipe, not a kitchen: what goes on after their yes to such photos.
    var photoIsRecipe = false
}

/// What a card did to the pantry, to take it back.
enum OrbiStock: Equatable {
    case new(id: String)
    case more(id: String, grams: Double)
    case finished(PantryItem)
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
    /// The check-ins whose sliders are open on the page.
    var corrects: Set<String> = []
    /// What is open over the page.
    var cover: OrbiCover?
    /// The camera is asked for, and what for.
    var aim: OrbiAim?
    /// The photo that waits for his answer, to show it meanwhile. In memory only.
    private(set) var looking: Data?
    /// What the words said so far would answer in a check-in, shown while they talk (`OrbiModel+Hearing`). Nothing of it is written.
    var hearing: [SignalKind: Int] = [:]
    @ObservationIgnored var hearingRead = ""
    @ObservationIgnored var hearingReads = 0
    /// Who they are: the greeting's name, and the profile the signs of a meal are read against.
    private(set) var member: Member?
    var checkins: [String: CheckinPageModel] = [:]
    /// What a list made by a tap is to be made from, by its card.
    @ObservationIgnored var asks: [String: OrbiShopAsk] = [:]
    var lastUsed = Date()
    /// The card whose photo waits for the member's yes to photos of the kitchen (a consent of its own). The page shows that choice; after the yes,
    /// `confirmPhoto(ref, as: .fridge)` goes on with the same photo.
    var kitchenChoice: String?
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
    @ObservationIgnored private var unsent: Outgoing?
    /// The last 24 hours, on this phone only.
    private(set) var log: OrbiLog
    @ObservationIgnored private let shelf: OrbiLogStore
    @ObservationIgnored private var logged: [String: UUID] = [:]
    @ObservationIgnored private let began = Date()

    /// What goes to the server: words, a photo, or both. Kept until it is answered, so "Try again" can send it.
    struct Outgoing: Sendable {
        let text: String
        var jpeg: Data?
        /// "menu" = the member says it is one; nil = Orbi looks.
        var photoOf: String?
        /// The foods of a kitchen photo, for this question.
        var foods: [OrbiFood] = []
    }

    /// A conversation left this long starts again.
    static let forget: TimeInterval = 30 * 60
    static let listMost = 120

    init(dependencies: AppDependencies, router: AppRouter?, shelf: OrbiLogStore = .shared) {
        self.dependencies = dependencies
        self.router = router
        self.shelf = shelf
        log = shelf.read(userId: dependencies.auth.currentUserId ?? "")
    }

    // MARK: Saying

    /// The barriers the phone holds itself: words that need a person never leave it. An ordinary ache is not one of them.
    static func stops(_ text: String) -> CoachGuard.Reason? {
        let reasons = CoachGuard.reasons(text)
        return [CoachGuard.Reason.emergency, .selfHarm, .eatingDisorder].first(where: reasons.contains)
    }

    func say(_ raw: String) async { await say(raw, photo: nil) }

    /// A photo, with or without words. Orbi says what it is and the member agrees (`confirmPhoto`). `of` "menu": the member said it, and it is read at once.
    func show(_ jpeg: Data, words: String = "", of: String? = nil) async { await say(words, photo: jpeg, of: of) }

    /// The words that waited while their photo was read, with the foods on it. They stand on the page already.
    func ask(_ words: String, foods: [OrbiFood]) async {
        guard !waiting else { return }
        await send(Outgoing(text: words, foods: foods))
    }

    private func say(_ raw: String, photo: Data?, of: String? = nil) async {
        let text = String(raw.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000))
        guard text.count >= 2 || photo != nil, !waiting else { return }
        lastUsed = Date()
        problem = nil
        if let reason = Self.stops(text) {
            // Neither the words nor the photo leave the phone, and nothing of it is kept.
            conversation.said(text, stopped: true)
            conversation.fixed(CoachCopy.reply(for: reason))
            focus = conversation.items.last?.id
            return
        }
        conversation.said(text.isEmpty ? OrbiTitles.kind(.photo) : text)
        focus = conversation.items.last?.id
        await send(Outgoing(text: text, jpeg: photo, photoOf: of))
    }

    /// After a failure: the words are still on the page.
    func sendAgain() async {
        guard let unsent, !waiting else { return }
        problem = nil
        await send(unsent)
    }

    private func send(_ out: Outgoing) async {
        waiting = true
        defer { waiting = false }
        unsent = out
        looking = out.jpeg
        await prepare()
        do {
            let reply = try await dependencies.backend.orbi(request(out))
            unsent = nil
            looking = nil
            let work = conversation.received(reply)
            for item in work where item.change.type == .seen {
                memory[item.ref, default: OrbiMemory()].photo = out.jpeg
                memory[item.ref, default: OrbiMemory()].photoWords = out.text
            }
            keep(out, reply, work)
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

    /// An act the member asked for by a tap on a card ("I'll have the trout"): the same road as one they said, in the same line of the day.
    func act(_ act: OrbiAct, from ref: String) {
        let work = conversation.received(OrbiReply(acts: [act]))
        for item in work { logged[item.ref] = logged[ref] }
        focus = work.first?.ref
        if !work.isEmpty { run(work) }
    }

    // MARK: The last 24 hours

    /// The reply is there: its line in the day. A fixed answer leaves nothing.
    private func keep(_ out: Outgoing, _ reply: OrbiReply, _ work: [OrbiWork]) {
        guard reply.fixed == nil, dependencies.auth.currentUserId == log.userId else { return }
        let entry = OrbiLog.Entry(id: UUID(), at: Date(), said: out.text.isEmpty ? nil : String(out.text.prefix(OrbiLog.textMost)))
        // A card completed by these words stays on the line it was made on.
        for item in work where logged[item.ref] == nil { logged[item.ref] = entry.id }
        log.add(entry, now: Date())
        relog(entry.id, reply: OrbiLogWords.reply(reply), photo: OrbiLogWords.photo(reply, sent: out.jpeg != nil))
    }

    private func relog(_ id: UUID, reply: String? = nil, photo: String? = nil) {
        let cards = conversation.allCards.filter { logged[$0.ref] == id }
        let done: [OrbiLog.Done] = cards.compactMap { card in
            var line = OrbiLogWords.done(card)
            if card.act.type == .message, added.contains(card.ref + "|sent") { line?.title = OrbiLogWords.sent }
            return line
        }
        log.set(done, reply: reply, photo: photo, for: id)
        // Signed out meanwhile: nothing is written again.
        if dependencies.auth.currentUserId == log.userId { shelf.write(log) }
    }

    /// "Clear all" on the history page.
    func clearLog() {
        log.clear()
        logged = [:]
        shelf.clear()
    }

    #if DEBUG
    /// The screenshots' day.
    func showcase(_ day: OrbiLog) { log = day }
    #endif

    // MARK: The lists Orbi may offer from

    /// Read once per conversation, each failing soft: what could not be read is simply not offered.
    func prepare() async {
        if let preparing { await preparing.value; return }
        let task = Task { await self.readLists() }
        preparing = task
        await task.value
    }

    private func readLists() async {
        member = try? await dependencies.members.currentMember()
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

    private func request(_ out: Outgoing) -> OrbiRequest {
        let locale = ConsentLogic.locale()
        let kind: CheckinSheet.Kind = MomentSlot.current(hour: HomeClock.hour()) == .morning ? .morning : .daily
        let actions = dependencies.habits.actions(band: nil).map { named($0.id, $0.title) }
        var request = OrbiRequest(
            text: out.text, locale: locale, timeZone: TimeZone.current.identifier, page: page, menu: CheckinSheet.menu(kind),
            history: history,
            drinks: dependencies.drinks.catalogue.prefix(Self.listMost).map { named($0.key, $0.name(french: french)) },
            actions: Array(actions.prefix(Self.listMost)),
            supplements: dependencies.supplements.supplements.filter(\.isActive).prefix(Self.listMost).map { named($0.id, $0.name) },
            recent: conversation.recent)
        request.image = out.jpeg?.base64EncodedString()
        request.photoOf = out.photoOf
        request.proposal = proposal
        if !out.foods.isEmpty { request.kitchenSeen = out.foods.map { OrbiKitchenFood(name: $0.name, foodItemId: $0.foodItemId) } }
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

    /// This conversation; when it has just begun, the end of the day's earlier ones before it.
    private var history: [OrbiTurn] {
        let now = conversation.history
        return log.turns(before: began, now: Date(), limit: OrbiConversation.historyTurns - now.count) + now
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

    func run(_ work: [OrbiWork]) {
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
        case .kitchen, .workoutShort, .answer, .seen, .menu: await present(work)
        case .pantry: await pantry(work)
        case .groceries: await groceries(work)
        case .spent, .dayChange: askFirst(work.ref)
        case .shopping: await shopping(work)
        case .mealFix: Task { await self.fixMeal(work) }
        case .household: await household(work)
        case .cook: await cook(work)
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
        case .meal where card.act.type == .mealFix: done = await restoreMeal(ref)
        case .shopList, .shopLive: done = await removeLines(ref)
        case .shopped:
            let away = await removeStock(ref)
            done = away ? await takeOffGroceries(ref) : false
        case .household: done = await restoreHousehold(ref)
        case .written: done = await removeWritten(ref)
        case .meal: done = await removeMeal(ref)
        case .drinks: done = await removeDrinks(ref)
        case .entry: done = await removeEntry(ref)
        case .checkin: done = await removeCheckin(ref)
        case .plan(let plan): done = await revert(ref, plan)
        case .pantry: done = await removeStock(ref)
        case .groceries: done = await removeLines(ref)
        case .days: done = await removeDays(ref)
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
        logCard(ref)
        changed()
    }

    // MARK: A card's end

    func finish(_ ref: String, _ result: OrbiResult? = nil) {
        conversation.set(ref, state: .done, result: result)
        logCard(ref)
        changed()
    }

    /// Nothing to write: the card stands and waits for the member.
    func ready(_ ref: String, _ result: OrbiResult? = nil) {
        conversation.set(ref, state: .done, result: result)
        logCard(ref)
    }

    /// The card's line in the last 24 hours, as it stands now.
    func logCard(_ ref: String) {
        if let id = logged[ref] { relog(id) }
    }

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
