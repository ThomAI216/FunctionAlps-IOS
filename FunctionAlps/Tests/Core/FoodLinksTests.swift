import Foundation
import Testing
@testable import FunctionAlps

/// The small links between food and the rest of the app: the practice's workouts, a short night, the meal reminders, the
/// supplements beside the food, and the watch's bedtime.
@Suite("Food links")
struct FoodLinksTests {
    private func meal(_ slot: LifeMeal.Slot, _ at: String, _ role: FoodDayMeal.Role? = nil) -> FoodDayMeal {
        FoodDayMeal(slot: slot, at: at, place: nil, role: role, movedFrom: nil, amounts: nil)
    }

    private func own(_ at: String) -> LifeTraining { LifeTraining(kind: .strength, at: at, minutes: 45, effort: .medium) }

    private func practice(_ title: String?, _ at: String) -> LifeTraining {
        LifeTraining(kind: .strength, at: at, minutes: 45, effort: .medium, title: title, byPractice: true)
    }

    private func day(_ training: [LifeTraining], _ meals: [FoodDayMeal], date: String = "2026-12-22", wake: String = "07:00", sleep: String = "23:00", change: DayChange? = nil) -> FoodDay {
        FoodDay(date: date, weekday: 2, wake: wake, sleep: sleep, work: nil, training: training, meals: meals, target: nil, base: nil,
                limits: FoodDayLimits(lastCoffee: "14:00", dinnerBy: "20:00", lightsLow: "22:00"), notes: [], change: change)
    }

    // MARK: The practice's workouts

    @Test("The two extra fields are read, optional, and never sent back")
    func decoding() throws {
        let json = #"[{"kind":"strength","at":"18:00","minutes":45,"effort":"medium","title":" Full body ","by_practice":true},{"kind":"yoga","at":"07:00","minutes":30,"effort":"easy"}]"#
        let list = try JSON.decode([LifeTraining].self, from: Data(json.utf8))
        #expect(list[0].isPractice && list[0].practiceTitle == "Full body")
        #expect(!list[1].isPractice && list[1].practiceTitle == nil)
        #expect(list[1] == LifeTraining(kind: .yoga, at: "07:00", minutes: 30, effort: .easy))
        let sent = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(list[0])) as? [String: Any])
        #expect(Set(sent.keys) == ["kind", "at", "minutes", "effort"])
    }

    @Test("A title without by_practice is not the practice's")
    func titleAlone() {
        var training = own("18:00")
        training.title = "Mine"
        #expect(training.practiceTitle == nil)
        #expect(DayWords.training(training) == DayWords.sport(.strength))
        #expect(DayWords.training(practice("Full body", "18:00")) == "Full body")
        #expect(DayWords.training(practice(nil, "18:00")) == DayWords.sport(.strength))
    }

    @Test("A day changed by hand keeps the practice's workout as a plain session")
    func editable() {
        #expect(LifeDayEdit.editable(day([practice("Full body", "18:00")], [])).training == [own("18:00")])
    }

    @Test("The dial names it")
    func dial() {
        let dial = DialDay(day([practice("Full body", "18:00")], []))
        #expect(DialWords.name(at: 18 * 60 + 5, in: dial).contains("Full body"))
        #expect(DialWords.summary(dial).contains("Full body"))
    }

    // MARK: A workout and its food day

    @Test("Matched by the practice's title or by the same time, else not at all")
    func matching() {
        let food = day([practice("Full body", "18:00"), own("07:30")], [])
        #expect(WorkoutFood.training(title: "full body ", at: nil, in: food)?.at == "18:00")
        #expect(WorkoutFood.training(title: "Something else", at: "07:30", in: food)?.at == "07:30")
        #expect(WorkoutFood.training(title: "Something else", at: "09:00", in: food) == nil)
        #expect(WorkoutFood.training(title: "Something else", at: nil, in: food) == nil)
        // The member's own strength is not the practice's workout, whatever it is called.
        #expect(WorkoutFood.training(title: DayWords.sport(.strength), at: nil, in: day([own("18:00")], [])) == nil)
        let twice = day([practice("Full body", "07:30"), practice("Full body", "18:00")], [])
        #expect(WorkoutFood.training(title: "Full body", at: "18:00", in: twice)?.at == "18:00")
    }

    @Test("The meals on both sides, as the server marked them")
    func around() throws {
        let food = day([practice("Full body", "18:00")], [meal(.breakfast, "08:00"), meal(.lunch, "12:30", .before), meal(.dinner, "19:45", .after)])
        let found = try #require(WorkoutFood.planned(title: "Full body", at: "18:00", in: food))
        #expect(found.before?.at == "12:30" && found.after?.at == "19:45")
        let line = WorkoutFood.line(found)
        #expect(line.contains("12:30") && line.contains("19:45") && line.contains(" · "))
        #expect(WorkoutFood.planned(title: "Full body", at: "18:00", in: day([practice("Full body", "18:00")], [meal(.lunch, "12:30")])) == nil)
    }

    @Test("A meal beyond another training belongs to that one; dinner after midnight is still after")
    func aroundTwo() {
        let morning = own("07:30"), evening = own("18:00")
        let food = day([morning, evening], [meal(.breakfast, "08:30", .after), meal(.lunch, "12:30"), meal(.dinner, "19:30", .after)])
        #expect(WorkoutFood.around(evening, in: food) == WorkoutFood.Around(before: nil, after: food.meals[2]))
        let early = day([morning, evening], [meal(.breakfast, "07:10", .before), meal(.dinner, "19:30", .after)])
        #expect(WorkoutFood.around(evening, in: early).before == nil)
        #expect(WorkoutFood.around(morning, in: early).after == nil)
        let late = day([own("23:00")], [meal(.dinner, "00:15", .after)], sleep: "02:00")
        #expect(WorkoutFood.around(own("23:00"), in: late).after?.at == "00:15")
    }

    @Test("Once done, only today's meal still to come")
    func afterwards() {
        let food = day([practice("Full body", "18:00")], [meal(.lunch, "12:30", .before), meal(.dinner, "19:45", .after)])
        func next(_ today: String, _ now: Int) -> WorkoutFood.Around? { WorkoutFood.next(title: "Full body", at: "18:00", in: food, today: today, now: now) }
        #expect(next("2026-12-22", 19 * 60) == WorkoutFood.Around(before: nil, after: food.meals[1]))
        #expect(next("2026-12-22", 20 * 60) == nil)
        #expect(next("2026-12-23", 19 * 60) == nil)
    }

    // MARK: A short night

    private func focus(_ id: String, needsCheckin: Bool = false) -> TodayFocus {
        TodayFocus(day: "2026-12-22", needsCheckin: needsCheckin, offers: [],
                   cell: FocusCell(id: id, headline: "", line: "", tone: "soft", practitionerLine: nil, hardMorning: true, kickoff: nil))
    }

    @Test("Only the server's short night cells ask; a low feeling after a good night does not", arguments: [("P1", true), ("P5", true), ("PX", true), ("OG3", false), ("G2", false)])
    func cells(id: String, asks: Bool) {
        #expect(ShortNight.asks(focus: focus(id), saved: true, day: day([], []), answered: nil, hour: 8) == asks)
    }

    @Test("Never twice, never over a change, never without a saved week or late in the day")
    func quiet() {
        func asks(_ focus: TodayFocus?, saved: Bool = true, _ food: FoodDay?, answered: String? = nil, hour: Int = 8) -> Bool {
            ShortNight.asks(focus: focus, saved: saved, day: food, answered: answered, hour: hour)
        }
        let food = day([], [])
        #expect(asks(focus("P2"), food, answered: "2026-12-21"))
        #expect(!asks(focus("P2"), food, answered: "2026-12-22"))
        #expect(!asks(focus("P2"), day([], [], change: DayChange(kind: .guests, people: 4))))
        #expect(!asks(focus("P2"), saved: false, food))
        #expect(!asks(focus("P2"), nil))
        #expect(!asks(focus("P2"), day([], [], date: "2026-12-23")))
        #expect(!asks(focus("P2"), food, hour: HomeLayout.eveningHour))
        #expect(!asks(focus("P2", needsCheckin: true), food))
        #expect(!asks(nil, food))
    }

    // MARK: The meal reminders

    private func life(lunch: String, dinner: String, sleep: String = "23:00") -> FoodLife {
        var life = FoodLife.standard
        life.days = (1...7).map { weekday in
            LifeDay(weekday: weekday, wake: "07:00", sleep: sleep, meals: [LifeMeal(slot: .lunch, at: lunch, place: nil), LifeMeal(slot: .dinner, at: dinner, place: nil)], work: nil, training: [])
        }
        return life
    }

    @Test("Only the member's own times count, and a worked-out date wins over the week")
    func times() throws {
        let read = FoodLifeRead(life: life(lunch: "12:00", dinner: "19:00"), saved: true, fromAnswers: [])
        let moved = day([], [meal(.lunch, "13:15"), meal(.dinner, "20:00")])
        let times = try #require(MealReminderTimes(read: read, days: [moved]))
        #expect(times.day("2026-12-22", weekday: 2)?.lunch == 13 * 60 + 15)
        #expect(times.day("2026-12-29", weekday: 2)?.lunch == 12 * 60)
        #expect(MealReminderTimes(read: FoodLifeRead(life: .standard, saved: false, fromAnswers: ["sleep"]), days: [moved]) == nil)
        #expect(MealReminderTimes(read: FoodLifeRead(life: .standard, saved: false, fromAnswers: ["meals"]), days: []) != nil)
        #expect(MealReminderTimes(read: nil, days: []) == nil)
    }

    @Test("An hour later, before bed and before quiet hours; without room the fixed time stays")
    func clamp() {
        let usual = MealReminderTimes.Day(wake: 420, sleep: 1380, lunch: nil, dinner: nil)
        var prefs = NotificationPrefs.default
        prefs.quietHoursEnabled = true; prefs.quietStart = "22:00"; prefs.quietEnd = "07:30"
        func at(_ meal: String, _ day: MealReminderTimes.Day? = nil) -> String? {
            MealReminderTimes.reminder(after: DialClock.minutes(meal), on: day ?? usual, prefs: prefs).map(DialClock.text)
        }
        #expect(at("12:30") == "13:30")
        #expect(at("21:15") == "21:45")
        #expect(at("21:45") == nil)
        #expect(at("20:30", .init(wake: 420, sleep: 1260, lunch: nil, dinner: nil)) == "20:45")
        #expect(at("00:30") == nil)
        prefs.quietHoursEnabled = false
        #expect(at("22:00") == "22:45")
        // Bed after midnight: the reminder still belongs to its own day.
        #expect(at("23:15", .init(wake: 540, sleep: 90, lunch: nil, dinner: nil)) == "23:45")
        #expect(MealReminderTimes.reminder(after: nil, on: usual, prefs: prefs) == nil)
    }

    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return c
    }()

    /// Tuesday 22 December 2026, at a time of day.
    private func date(_ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: hour, minute: minute))!
    }

    @Test("The two meal reminders move, and there are as many as before")
    func planner() throws {
        var state = NotificationPlanner.State(now: date(9))
        let fixed = NotificationPlanner.plan(prefs: .default, state: state, calendar: calendar)
        state.mealTimes = MealReminderTimes(read: FoodLifeRead(life: life(lunch: "13:15", dinner: "20:15"), saved: true, fromAnswers: []), days: [])
        #expect(state != NotificationPlanner.State(now: date(9)))
        let own = NotificationPlanner.plan(prefs: .default, state: state, calendar: calendar)
        #expect(Set(own.map(\.id)) == Set(fixed.map(\.id)) && own.count == fixed.count)
        #expect(fixed.first { $0.id == "meal.lunch.2026-12-22" }?.fireAt == date(13, 30))
        #expect(own.first { $0.id == "meal.lunch.2026-12-22" }?.fireAt == date(14, 15))
        #expect(own.first { $0.id == "meal.dinner.2026-12-22" }?.fireAt == date(21, 15))
        // A lunch logged at 14:00, after the old fixed time, still silences the moved reminder.
        state.now = date(14, 5)
        state.mealsToday = [date(14)]
        #expect(!NotificationPlanner.plan(prefs: .default, state: state, calendar: calendar).contains { $0.id == "meal.lunch.2026-12-22" })
        // Times nobody told change nothing.
        state = NotificationPlanner.State(now: date(9))
        state.mealTimes = MealReminderTimes()
        #expect(NotificationPlanner.plan(prefs: .default, state: state, calendar: calendar) == fixed)
    }

    // MARK: Supplements beside the food

    private func nutrient(_ extra: String) throws -> CoachNutrient {
        try JSON.decode(CoachNutrient.self, from: Data(#"{"key":"magnesium","amount":168,"meals_with":2,"meals_total":2,"week_average":null,"week_days":0\#(extra)}"#.utf8))
    }

    @Test("Orbi's nutrient card: its own line, and the food figure stays the food's")
    func coach() throws {
        let plain = try nutrient("")
        #expect(plain.fromSupplements == nil && CoachCardWords.nutrientSupplements(plain, unit: "mg") == nil)
        let both = try nutrient(#","from_supplements":{"amount":120,"unit":"mg","from":["Magnesium"]}"#)
        #expect(both.amount == 168)
        #expect(CoachCardWords.nutrientSupplements(both, unit: "mg")?.contains("120 mg") == true)
        #expect(try nutrient(#","from_supplements":{"amount":"many"}"#).fromSupplements == nil)
        #expect(try nutrient(#","from_supplements":null"#).fromSupplements == nil)
        let micro = try nutrient(#","from_supplements":{"amount":20,"unit":"ug","from":[]}"#)
        #expect(CoachCardWords.nutrientSupplements(micro, unit: "mcg")?.contains("20 mcg") == true)
    }

    // MARK: The usual bedtime

    @Test("Offered when nothing was typed, or when it is over half an hour away")
    func bedtime() {
        #expect(BedtimeSuggestion.time(watch: "23:10", shown: "23:00", own: false) == "23:10")
        #expect(BedtimeSuggestion.time(watch: "23:00", shown: "23:00", own: false) == nil)
        #expect(BedtimeSuggestion.time(watch: "23:10", shown: "22:40", own: true) == nil)
        #expect(BedtimeSuggestion.time(watch: "23:11", shown: "22:40", own: true) == "23:11")
        #expect(BedtimeSuggestion.time(watch: "00:20", shown: "23:30", own: true) == "00:20")
        #expect(BedtimeSuggestion.time(watch: nil, shown: "23:00", own: false) == nil)
        // A night worker's morning bedtime does not fit the page's slider.
        #expect(BedtimeSuggestion.time(watch: "08:00", shown: "23:00", own: false) == nil)
    }
}

/// The shared food life: a finished workout reads its day again; the short night question is answered once.
@Suite("Food links: the service")
@MainActor
struct FoodLinksServiceTests {
    private nonisolated static let day = #"{"date":"2026-12-22","weekday":2,"wake":"07:00","sleep":"23:00","work":null,"training":[{"kind":"strength","at":"18:00","minutes":45,"effort":"medium","title":"Full body","by_practice":true}],"meals":[],"target":null,"base":null,"limits":{"last_coffee":"14:00","dinner_by":"20:00","lights_low":"22:00"},"notes":[],"change":null}"#

    private func make(failing: Bool = false) -> (FoodLifeService, MockTransport, UserDefaults) {
        let transport = MockTransport(Array(repeating: { @Sendable request in
            let name = request.url.lastPathComponent
            let body = name == "food-day" ? #"{"days":[\#(Self.day)],"amounts_move":false,"reason":"rhythm_off"}"# : "{}"
            return HTTPResponse(status: failing ? 500 : 200, headers: ["Content-Type": "application/json"], body: Data(body.utf8))
        }, count: 20))
        let store = InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture))
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: transport), store: store)
        let requester = AuthorizedRequester(sessions: sessions, transport: transport)
        let backend = SupabaseBackend(rest: PostgRESTClient(environment: Fixtures.environment, requester: requester),
                                      functions: EdgeFunctionClient(environment: Fixtures.environment, requester: requester),
                                      storage: StorageClient(environment: Fixtures.environment, requester: requester))
        let defaults = UserDefaults(suiteName: "food-links-tests-\(UUID().uuidString)")!
        return (FoodLifeService(backend: backend, defaults: defaults), transport, defaults)
    }

    @Test("A finished workout: the day is read again and the pages are told")
    func workout() async throws {
        let (service, _, _) = make()
        try await service.loadDays(count: 1)
        let before = service.version
        await service.workoutDone(on: "2026-12-22")
        #expect(service.version == before + 1)
        #expect(service.days["2026-12-22"]?.training.first?.practiceTitle == "Full body")
    }

    @Test("A read that fails leaves no old day behind")
    func workoutOffline() async {
        let (service, _, _) = make(failing: true)
        await service.workoutDone(on: "2026-12-22")
        #expect(service.days["2026-12-22"] == nil && service.version == 1)
    }

    @Test("Answered once a day, kept over a restart, forgotten at sign-out")
    func answered() {
        let (service, _, defaults) = make()
        #expect(service.shortNightAnswered == nil)
        service.answerShortNight(day: "2026-12-22")
        #expect(FoodLifeService(backend: service.backend, defaults: defaults).shortNightAnswered == "2026-12-22")
        service.reset()
        #expect(FoodLifeService(backend: service.backend, defaults: defaults).shortNightAnswered == nil)
    }

    @Test("A tap that could not be stored is not an answer")
    func failedTap() async {
        let (service, _, _) = make(failing: true)
        await #expect(throws: (any Error).self) { try await service.sleptBadly(day: "2026-12-22") }
        #expect(service.shortNightAnswered == nil)
    }
}
