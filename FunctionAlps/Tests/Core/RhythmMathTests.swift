import Foundation
import Testing
@testable import FunctionAlps

@Suite("The rhythm: snacks, meals left out, counts and movement breaks")
struct RhythmMathTests {
    private func meal(_ slot: LifeMeal.Slot, _ at: String, _ place: LifeMeal.Place? = nil) -> LifeMeal { LifeMeal(slot: slot, at: at, place: place) }
    private func snacks(_ life: FoodLife, _ weekday: Int) -> [String] { life.day(weekday: weekday).meals.filter { $0.slot == .snack }.map(\.at) }
    private func strength(_ at: String, _ minutes: Int = 60) -> LifeTraining { LifeTraining(kind: .strength, at: at, minutes: minutes, effort: .medium) }
    private func week(_ change: (inout LifeDay) -> Void) -> FoodLife {
        var life = FoodLife.standard
        life.editDays(Array(1...7), change)
        return life
    }

    // MARK: Meals step

    @Test("Snacks are added at sensible hours, four at most, and each has its own row")
    func addSnacks() {
        var life = FoodLife.standard
        life = MealTimes.addingSnack(to: life)
        #expect(snacks(life, 1) == ["16:30"])
        life = MealTimes.addingSnack(to: life)
        #expect(snacks(life, 1) == ["16:30", "10:30"])
        #expect(MealTimes.rows(in: life) == [.meal(.breakfast), .snack(0), .meal(.lunch), .snack(1), .meal(.dinner)])
        #expect(MealTimes.time(.snack(0), in: life) == "10:30" && MealTimes.time(.snack(1), in: life) == "16:30")
        life = MealTimes.addingSnack(to: MealTimes.addingSnack(to: life))
        #expect(MealTimes.snackCount(life) == 4)
        #expect(MealTimes.addingSnack(to: life) == life)
        for day in life.days {
            let at = day.meals.compactMap { RhythmClock.minutes($0.at) }.sorted()
            #expect(zip(at, at.dropFirst()).allSatisfy { $1 - $0 >= MealTimes.gap })
        }
    }

    @Test("Moving or removing one snack leaves the other alone, on every day")
    func moveOne() {
        let life = MealTimes.addingSnack(to: MealTimes.addingSnack(to: .standard))
        let moved = MealTimes.moving(.snack(0), by: 15, in: life)
        #expect(moved.days.allSatisfy { snacks(moved, $0.weekday) == ["16:30", "10:45"] })
        let left = MealTimes.removingSnack(1, in: moved)
        #expect(left.days.allSatisfy { snacks(left, $0.weekday) == ["10:45"] })
        // Never past another meal.
        var one = life
        for _ in 0..<20 { one = MealTimes.moving(.snack(0), by: 15, in: one) }
        #expect(MealTimes.time(.snack(0), in: one) == "11:45")
    }

    @Test("A day with one snack has the row nearest in time")
    func unevenDays() {
        var life = MealTimes.addingSnack(to: MealTimes.addingSnack(to: .standard))
        life.editDays([3]) { day in day.meals.removeAll { $0.at == "10:30" } }
        let moved = MealTimes.moving(.snack(1), by: 15, in: life)
        #expect(snacks(moved, 3) == ["16:45"] && snacks(moved, 1) == ["16:45", "10:30"])
        #expect(snacks(MealTimes.moving(.snack(0), by: 15, in: life), 3) == ["16:30"])
    }

    @Test("Two snacks later at the weekend, and back")
    func weekendSnacks() {
        let life = MealTimes.addingSnack(to: MealTimes.addingSnack(to: .standard))
        let later = MealTimes.settingWeekend(later: true, in: life)
        #expect(snacks(later, 6) == ["17:30", "11:30"] && snacks(later, 5) == ["16:30", "10:30"])
        #expect(MealTimes.settingWeekend(later: false, in: later) == life)
        // One more snack follows the later weekend.
        let one = MealTimes.addingSnack(to: MealTimes.settingWeekend(later: true, in: .standard))
        #expect(snacks(one, 1) == ["16:30"] && snacks(one, 7) == ["17:30"])
    }

    @Test("A meal left out keeps its line, and comes back beside the others")
    func skipping() {
        let without = MealTimes.skipping(.breakfast, in: .standard)
        #expect(MealTimes.skips(.breakfast, in: without))
        #expect(MealTimes.rows(in: without) == [.meal(.breakfast), .meal(.lunch), .meal(.dinner)])
        let again = MealTimes.puttingBack(.breakfast, in: without)
        #expect(MealTimes.time(.meal(.breakfast), in: again) == "08:00")
        let only = MealTimes.skipping(.dinner, in: MealTimes.skipping(.lunch, in: .standard))
        #expect(only.days.allSatisfy { $0.meals.map(\.slot) == [.breakfast] })
        #expect(!MealTimes.canSkip(.breakfast, in: only))
        let busy = week { $0.meals = [meal(.snack, "12:45"), meal(.dinner, "19:30")] }
        #expect(MealTimes.time(.meal(.lunch), in: MealTimes.puttingBack(.lunch, in: busy)) == "12:00")
    }

    @Test("Snacks are named after their hour, numbered when two are close")
    func names() {
        let names = RhythmWords.meals([(.breakfast, "08:00"), (.snack, "10:30"), (.lunch, "12:30"), (.snack, "15:00"), (.snack, "17:00")])
        #expect(Set(names).count == 5)
        #expect(names[3].hasSuffix(" 1") && names[4].hasSuffix(" 2") && !names[1].hasSuffix("1"))
    }

    @Test("Each snack keeps the place another page saved")
    func snackPlaces() {
        let stored = week { $0.meals = [meal(.lunch, "12:30", .canteen), meal(.snack, "10:30", .lunchbox), meal(.snack, "16:30", .home)] }
        var bare = stored
        bare.editDays(Array(1...7)) { day in day.meals = day.meals.map { $0.placed(nil) } }
        let saved = stored.taking([.meals], from: MealTimes.moving(.snack(1), by: 15, in: bare))
        #expect(saved.day(weekday: 2).meals.map(\.place) == [.canteen, .lunchbox, .home])
        #expect(snacks(saved, 2) == ["10:30", "16:45"])
    }

    // MARK: One number of meals and snacks

    @Test("Two snacks set in My targets are in the week, and the chosen times stay")
    func fits() {
        let own = week { $0.meals = [meal(.breakfast, "07:15"), meal(.lunch, "13:00"), meal(.dinner, "20:15")] }
        let two = MealCounts(meals: 3, snacks: 2).applied(to: own)
        #expect(MealCounts.usual(two) == MealCounts(meals: 3, snacks: 2))
        #expect(two.days.allSatisfy { Array($0.meals.prefix(3)) == own.day(weekday: $0.weekday).meals })
        // The last one added goes first.
        #expect(snacks(MealCounts(meals: 3, snacks: 1).applied(to: two), 1) == ["16:30"])
        #expect(MealCounts(meals: 3, snacks: 0).applied(to: two) == own)
        #expect(MealCounts(meals: 3, snacks: 2).applied(to: two) == two)
    }

    @Test("Breakfast is the first meal to go; every count can be reached and one meal always stays")
    func mealsCount() {
        #expect(MealCounts(meals: 2, snacks: 0).applied(to: .standard).day(weekday: 1).meals.map(\.slot) == [.lunch, .dinner])
        #expect(MealCounts(meals: 1, snacks: 0).applied(to: .standard).day(weekday: 1).meals.map(\.slot) == [.dinner])
        for meals in 1...3 {
            for snacks in 0...4 {
                for from in [FoodLife.standard, MealCounts(meals: 1, snacks: 4).applied(to: .standard)] {
                    let life = MealCounts(meals: meals, snacks: snacks).applied(to: from)
                    #expect(MealCounts.usual(life) == MealCounts(meals: meals, snacks: snacks))
                }
            }
        }
    }

    @Test("A day set by hand stays while the usual day agrees; a fourth meal is a snack")
    func counts() {
        var life = MealCounts(meals: 3, snacks: 1).applied(to: .standard)
        life.editDays([7]) { day in day.meals.removeAll { $0.slot == .snack } }
        #expect(MealCounts(meals: 3, snacks: 1).applied(to: life) == life)
        #expect(MealCounts(meals: 4, snacks: 1) == MealCounts(meals: 3, snacks: 2))
        #expect(MealCounts.wanted(meals: nil, snacks: 2, in: life) == MealCounts(meals: 3, snacks: 2))
    }

    // MARK: Movement breaks

    @Test("Breaks stand in the working hours, beside meals and sessions")
    func breaks() {
        var day = LifeDay.standard(weekday: 1)
        day.work = LifeWork(kind: .office, start: "08:30", end: "17:30")
        day.meals.append(meal(.snack, "16:30"))
        day.training = [strength("12:00", 45)]
        for count in 1...MovementBreaks.most {
            let times = MovementBreaks.times(count, on: day).compactMap(RhythmClock.minutes)
            #expect(times.count == count)
            #expect(times.allSatisfy { $0 >= 510 && $0 + 5 <= 1050 })
            #expect(times.allSatisfy { !(690..<795).contains($0) && !(975..<1005).contains($0) })
            #expect(zip(times, times.dropFirst()).allSatisfy { $1 - $0 >= 30 })
        }
        #expect(MovementBreaks.times(0, on: day).isEmpty)
    }

    @Test("Switching breaks on, changing the count and switching off keep the other small moments")
    func setBreaks() {
        var life = FoodLife.standard
        life.editDays([1]) { $0.moments = [LifeMoment(kind: .breath, at: "21:30", minutes: 5)] }
        let on = MovementBreaks.setting(3, on: Array(1...7), in: life)
        #expect(MovementBreaks.weekdays(in: on) == Array(1...7) && MovementBreaks.perDay(on) == 3)
        #expect(on.day(weekday: 1).moments?.contains { $0.kind == .breath } == true)
        #expect(on.days.allSatisfy { ($0.moments ?? []).filter { $0.kind == .move }.allSatisfy { $0.minutes == 5 } })
        #expect(MovementBreaks.weekdays(in: MovementBreaks.setting(0, on: [6, 7], in: on)) == [1, 2, 3, 4, 5])
        #expect(MovementBreaks.setting(0, on: Array(1...7), in: on) == life)
        #expect(life.taking([.moments], from: on) == on && life.taking([.meals, .training], from: on) == life)
    }

    @Test("Breaks follow a session that moves, unless they were moved by hand")
    func follow() {
        let on = MovementBreaks.setting(3, on: Array(1...7), in: .standard)
        var next = on
        next.editDays([2]) { day in day.training = [strength(MovementBreaks.breaks(on: day)[1])] }
        let followed = MovementBreaks.following(from: on, to: next)
        #expect(followed.day(weekday: 2).moments != on.day(weekday: 2).moments)
        #expect(followed.day(weekday: 1) == on.day(weekday: 1))
        var hand = on
        hand.editDays([2]) { $0.moments?[0].at = "08:45" }
        var after = hand
        after.editDays([2]) { $0.training = [strength("18:00")] }
        #expect(MovementBreaks.following(from: hand, to: after) == after)
    }

    // MARK: Sessions and the end of the questions

    @Test("Another session of the day stands clear of the first")
    func another() {
        var day = LifeDay.standard(weekday: 2)
        day.training = [strength("18:00")]
        #expect(LifeSession.another(on: day).training.map(\.at) == ["18:00", "07:00"])
        day.training = [strength("07:00"), strength("12:00"), strength("18:00")]
        #expect(LifeSession.another(on: day) == day)
    }

    @Test("Three questions; the end lets the amounts follow, unless the practitioner looks first")
    @MainActor
    func finish() {
        #expect(LifeRhythmView.Step.allCases == [.meals, .training, .around, .result])
        var life = FoodLife.standard
        life.finishRhythm()
        #expect(life.safety == .ok && life.followRhythm)
        life.practitionerFirst(true)
        let asked = life
        life.finishRhythm()
        #expect(life == asked && life.safety == .practitioner && !life.followRhythm)
        life.practitionerFirst(false)
        #expect(life.safety == .ok && life.followRhythm)
        // Someone who said "not yet" to the amounts keeps that when the questions are done again.
        life.followRhythm = false
        life.finishRhythm()
        #expect(!life.followRhythm)
    }
}

@Suite("My targets and the week keep one number of meals and snacks")
@MainActor
struct MealCountsServiceTests {
    private func make(meals: Int?, snacks: Int?, saved: Bool) -> (FoodLifeService, StubBackend) {
        let backend = StubBackend()
        backend.patientId = "patient-1"
        backend.life = FoodLifeRead(life: .standard, saved: saved, fromAnswers: [])
        backend.profile = MemberProfile(sex: nil, age: nil, heightCm: nil, weightKg: nil, activityLevel: nil, healthGoals: [], currentComplaints: [], dietaryPattern: nil,
                                        targetCalories: 2900, targetProteinG: 200, targetCarbsG: 300, targetFatG: 100, goalMode: nil, onboardingCompletedAt: nil, locale: nil,
                                        mealsPerDay: meals, snacksPerDay: snacks)
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: MockTransport([])),
                                      store: InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture)))
        let defaults = UserDefaults(suiteName: "meal-counts-tests-\(UUID().uuidString)")!
        return (FoodLifeService(backend: backend, members: MemberService(sessions: sessions, backend: backend), defaults: defaults), backend)
    }

    @Test("The rhythm opens with the snacks set in My targets")
    func opens() async throws {
        let (service, _) = make(meals: 3, snacks: 2, saved: true)
        let read = try await service.loadLife()
        #expect(await service.targetCounts(for: read.life) == MealCounts(meals: 3, snacks: 2))
        let (silent, _) = make(meals: nil, snacks: nil, saved: true)
        #expect(await silent.targetCounts(for: read.life) == nil)
    }

    @Test("Saving the rhythm writes the two numbers, and only when they differ")
    func writes() async throws {
        let (service, backend) = make(meals: 3, snacks: 2, saved: true)
        try await service.loadLife()
        try await service.save(MealCounts(meals: 3, snacks: 2).applied(to: .standard), settlesCounts: true)
        #expect(backend.mealCounts.isEmpty)
        try await service.save(MealCounts(meals: 2, snacks: 3).applied(to: .standard), settlesCounts: true)
        #expect(backend.mealCounts == [MealCounts(meals: 2, snacks: 3)])
    }

    @Test("A page that does not touch the meals leaves My targets alone")
    func others() async throws {
        let (service, backend) = make(meals: 3, snacks: 2, saved: true)
        try await service.loadLife()
        var life = service.life
        life.lastCoffee = "13:00"
        try await service.save(life)
        #expect(backend.mealCounts.isEmpty)
    }

    @Test("Validating My targets changes a saved week, never one nobody saved")
    func follows() async {
        let (service, backend) = make(meals: 3, snacks: 2, saved: true)
        await service.followTargets(meals: 3, snacks: 2)
        #expect(MealCounts.usual(service.life) == MealCounts(meals: 3, snacks: 2) && backend.lifeSaves == 1)
        await service.followTargets(meals: 3, snacks: 2)
        #expect(backend.lifeSaves == 1)
        let (fresh, untouched) = make(meals: 3, snacks: 2, saved: false)
        await fresh.followTargets(meals: 3, snacks: 2)
        #expect(untouched.lifeSaves == 0)
    }
}
