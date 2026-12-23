import Foundation
import Testing
@testable import FunctionAlps

@Suite("The food day as a drawing")
struct FoodDayPictureTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private func log(_ id: String, _ type: MealLog.MealType?, _ hour: Int, _ minute: Int = 0, grams: (Double, Double, Double)? = (27, 68, 25), photo: String? = nil) -> MealLog {
        let at = utc.date(from: DateComponents(year: 2026, month: 12, day: 22, hour: hour, minute: minute)) ?? .distantPast
        return MealLog(id: id, loggedAt: at, mealType: type, totalProteinG: grams?.0, totalCarbsG: grams?.1, totalFatG: grams?.2, photoPath: photo)
    }

    private func meal(_ slot: LifeMeal.Slot, _ at: String) -> LifeMeal { LifeMeal(slot: slot, at: at, place: nil) }

    private func plan(wake: String = "06:30", _ meals: [LifeMeal]? = nil, training: [LifeTraining] = []) -> FoodDayPicture.Plan {
        let usual = [meal(.breakfast, "07:30"), meal(.lunch, "12:30"), meal(.snack, "16:30"), meal(.dinner, "19:30")]
        return FoodDayPicture.Plan(LifeDay(weekday: 2, wake: wake, sleep: "23:00", meals: meals ?? usual, work: nil, training: training))
    }

    private func picture(_ logged: [MealLog], _ plan: FoodDayPicture.Plan?, at hour: Double, extras: FoodDayPicture.Extras = .init()) -> FoodDayPicture {
        FoodDayPicture(logged: logged, plan: plan, extras: extras, minute: Int(hour * 60), calendar: utc)
    }

    @Test("A logged meal takes the place of the planned one, at its real hour and with its own grams")
    func replaces() {
        let day = picture([log("a", .breakfast, 8, 10), log("b", .lunch, 13)], plan(), at: 13.5)
        #expect(day.meals.map(\.id) == ["breakfast-0", "lunch-0", "snack-0", "dinner-0"])
        #expect(day.meals.map(\.state) == [.eaten, .eaten, .coming, .coming])
        #expect(day.meals[1].hour == 13)
        #expect(day.meals[1].carbs == 68)
    }

    @Test("A meal logged without its kind stands for the nearest planned one; far from any it stands alone")
    func withoutKind() {
        let near = picture([log("a", nil, 12)], plan(), at: 12.5)
        #expect(near.meals.first { $0.id == "lunch-0" }?.state == .eaten)
        let far = picture([log("a", nil, 10)], plan(), at: 10.5)
        #expect(far.meals.count == 5)
        #expect(far.meals.contains { $0.id == "a" })
    }

    @Test("A second meal of the same kind does not swallow anything else")
    func twice() {
        let day = picture([log("a", .lunch, 12), log("b", .lunch, 14)], plan(), at: 15)
        #expect(day.meals.filter { $0.state == .eaten }.count == 2)
        #expect(day.meals.filter { $0.slot == .dinner }.count == 1)
    }

    @Test("Unknown amounts are never drawn as known")
    func unknown() {
        let day = picture([log("a", .lunch, 12, grams: nil)], plan(), at: 13)
        #expect(day.meals.allSatisfy { $0.known == 0 && $0.size == 0 })
        #expect(!day.hasAmounts)
        #expect(picture([log("a", .lunch, 12)], nil, at: 13).hasAmounts)
    }

    @Test("Next to nothing in it: its hour, without a digestion")
    func blackCoffee() {
        let day = picture([log("a", .snack, 10, grams: (0.3, 0, 0))], nil, at: 11)
        #expect(day.meals.first?.known == 0)
        #expect(day.meals.first?.digests == 0)
    }

    @Test("Without a rhythm only what was logged; without anything an empty day")
    func withoutPlan() {
        #expect(picture([log("a", .lunch, 12)], nil, at: 13).meals.count == 1)
        let empty = picture([], nil, at: 9)
        #expect(empty.meals.isEmpty && empty.training.isEmpty)
        #expect(empty.first == 6 && empty.last == 23)
    }

    @Test("A planned meal long past and never logged is neither eaten nor coming, and shows no amounts")
    func passed() {
        let day = picture([], plan(), at: 9.5)
        #expect(day.meals.first?.state == .passed)
        #expect(day.meals.first?.digests == 0)
        #expect(picture([], plan(), at: 8.5).meals.first?.state == .coming)
    }

    @Test("Digestion lasts as long as on the day's circle")
    func digestion() {
        let day = picture([], plan(), at: 7)
        #expect(day.meals.first { $0.slot == .lunch }?.digestion == 3.5)
        #expect(day.meals.first { $0.slot == .snack }?.digestion == 1.75)
    }

    @Test("After midnight and very early: the line reaches both, always with now on it")
    func edges() {
        let late = picture([], plan(wake: "10:00", [meal(.lunch, "13:00"), meal(.dinner, "00:30")]), at: 20)
        #expect(late.meals.last?.hour == 24.5)
        #expect(late.last == 27)
        let early = picture([log("a", .breakfast, 4, 30)], nil, at: 4.75)
        #expect(early.first <= 3.5)
        for hour in stride(from: 0.0, to: 24, by: 0.25) {
            let share = picture([], plan(), at: hour)
            #expect((0...1).contains(share.share(share.now)))
        }
    }

    @Test("Training keeps its hours; a walk stands lower")
    func training() {
        let walk = LifeTraining(kind: .walk, at: "13:00", minutes: 30, effort: .easy)
        let strength = LifeTraining(kind: .strength, at: "18:00", minutes: 45, effort: .medium)
        let day = picture([], plan(training: [walk, strength]), at: 9)
        #expect(day.training == [.init(from: 13, to: 13.5, light: true), .init(from: 18, to: 18.75, light: false)])
    }

    @Test("The hours never touch, whatever the width, and an eaten meal keeps its own")
    func labels() {
        let crowded = [log("a", .lunch, 12), log("b", .snack, 12, 40), log("c", .snack, 13, 10)]
        let day = picture(crowded, plan(), at: 14)
        for width in [280.0, 350, 390, 430] {
            for label in [38.0, 52, 60] {
                let labels = day.labels(width: width, inset: 14, label: label)
                #expect(zip(labels, labels.dropFirst()).allSatisfy { $1.x - $0.x >= label })
                #expect(labels.allSatisfy { $0.x >= label / 2 && $0.x <= width - label / 2 })
                #expect(labels.contains { $0.id == "lunch-0" })
            }
        }
        #expect(day.labels(width: 30, inset: 14, label: 38).isEmpty)
    }

    @Test("Marks stand at their hour and change nothing of the food")
    func marks() {
        let coffee = FoodDayPicture.Mark(kind: .coffee, hour: 5, label: "Coffee")
        let day = picture([log("a", .lunch, 12)], nil, at: 13, extras: .init(marks: [.init(kind: .supplement, hour: 21, label: "Magnesium"), coffee]))
        #expect(day.marks.first == coffee)
        #expect(day.first <= 4.5)
        #expect(day.meals == picture([log("a", .lunch, 12)], nil, at: 13).meals)
        #expect(FoodDayWords.spoken(day).contains("Magnesium"))
    }

    @Test("A logged meal is digested as long as the server estimates it; the others as on the circle")
    func estimates() throws {
        let heavy = try #require(FoodDayPicture.Course(drawnMinutes: 285, stepMinutes: 15, digestion: (0..<30).map { pow(2, -pow(Double($0) * 15 / 146, 1.8)) }))
        let day = picture([log("a", .lunch, 12), log("b", .dinner, 20)], plan(), at: 20.5, extras: .init(courses: ["b": heavy]))
        let dinner = try #require(day.meals.first { $0.slot == .dinner })
        #expect(dinner.digestion == 4.75)
        #expect(day.last >= 24.75)
        #expect(dinner.course.count == FoodDayPicture.Course.count && dinner.course.last == 0)
        #expect(zip(dinner.course, dinner.course.dropFirst()).allSatisfy { $0 >= $1 })
        #expect(day.meals.first { $0.slot == .lunch }?.digestion == 3.5)
        #expect(FoodDayPicture.Course(drawnMinutes: 0, stepMinutes: 15, digestion: [1, 0]) == nil)
        #expect(FoodDayPicture.Course(drawnMinutes: 60, stepMinutes: 15, digestion: []) == nil)
    }

    @Test("What is to come fades from now to the end of the day; what was stays")
    func fading() {
        let day = picture([], plan(), at: 12)
        #expect(day.fades(8) == 1 && day.fades(12) == 1)
        let ahead = stride(from: 12.25, through: day.last, by: 0.25).map { day.fades($0) }
        #expect(zip(ahead, ahead.dropFirst()).allSatisfy { $0 > $1 })
        #expect((ahead.last ?? 1) < 0.1)
    }

    @Test("From one picture to the next: the same meal glides, a new one rises, a removed one sinks")
    func glide() throws {
        let before = picture([], plan(), at: 12)
        let after = picture([log("a", .lunch, 13), log("x", .snack, 10)], plan(), at: 12)
        #expect(after.from(before, share: 1) == after)
        let half = after.from(before, share: 0.5)
        let lunch = try #require(half.meals.first { $0.id == "lunch-0" })
        #expect(lunch.hour == 12.75 && lunch.light == 0.5 && lunch.known == 0.5)
        #expect(half.meals.first { $0.id == "x" }?.presence == 0.5)
        let back = before.from(after, share: 0.5)
        #expect(back.meals.first { $0.id == "x" }?.presence == 0.5)
        #expect(before.from(after, share: 1).meals.count == 4)
    }
}

@Suite("The top of Food")
struct FoodScanTopTests {
    private func log(_ id: String, ago hours: Double, photo: String?) -> MealLog {
        MealLog(id: id, loggedAt: Date(timeIntervalSince1970: 1_800_000_000 - hours * 3600), photoPath: photo)
    }

    private func planned(_ type: MealLog.MealType, image: String?, logged: String? = nil, excluded: Bool = false) -> PlannedMeal {
        let recipe = PlannedRecipe(id: "r", title: "Chickpea bowl", slug: nil, imagePath: image, prepMinutes: nil, cookMinutes: nil, servings: nil, variantKind: nil, own: false, kcalPerServing: nil)
        return PlannedMeal(slotId: type.rawValue, momentUid: nil, moment: nil, mealType: type, note: nil, portions: 1, servings: 1, swapped: false, swapKind: nil,
                           recipe: recipe, prescribedId: nil, prescribedTitle: nil, excluded: excluded, alternativeIds: [], loggedMealId: logged)
    }

    private func pick(_ meals: [PlannedMeal], logs: [MealLog] = [], hour: Int = 12, style: FoodScanTop.Style = .photo) -> FoodScanTop.Picture {
        FoodScanTop.picture(style: style, plan: PlanDay(date: "2026-12-22", planId: "p", meals: meals), meals: logs, hour: hour) { $0.hasPrefix("https://") }
    }

    @Test("The planned recipe of this meal first, then the member's own last photo, then the drawing")
    func order() {
        let logs = [log("old", ago: 30, photo: "a/old.jpg"), log("new", ago: 2, photo: "a/new.jpg"), log("words", ago: 1, photo: nil)]
        #expect(pick([planned(.lunch, image: "https://x.ch/a.jpg")], logs: logs) == .planned(path: "https://x.ch/a.jpg", title: "Chickpea bowl"))
        #expect(pick([planned(.dinner, image: "https://x.ch/a.jpg")], logs: logs) == .own(path: "a/new.jpg"))
        #expect(pick([planned(.lunch, image: "stored/path.jpg")], logs: logs) == .own(path: "a/new.jpg"))
        #expect(pick([]) == .drawing)
    }

    @Test("A meal already eaten or no longer fitting is not shown again")
    func skips() {
        #expect(pick([planned(.lunch, image: "https://x.ch/a.jpg", logged: "m")]) == .drawing)
        #expect(pick([planned(.lunch, image: "https://x.ch/a.jpg", excluded: true)]) == .drawing)
    }

    @Test("The other version always draws")
    func drawing() {
        #expect(pick([planned(.lunch, image: "https://x.ch/a.jpg")], style: .drawing) == .drawing)
    }
}

@Suite("One meal's digestion as a drawing")
struct MealDigestionTests {
    private func sample(start: Double = 12.67, minutes: Int = 210, grams: (protein: Double, carbs: Double, fat: Double) = (34, 39, 60)) -> MealDigestion {
        MealDigestion(start: start, drawnMinutes: minutes, stepMinutes: 15, digestion: [1, 0.8, 0.5, 0.2, 0], protein: [0, 0.2, 0.4, 0.2, 0],
                      carbs: [0, 1, 0.5, 0.2, 0], fat: [0, 0.1, 0.2, 0.3, 0.1], grams: grams)
    }

    @Test("Each line stands as high as its grams against a usual meal")
    func heights() {
        let meal = sample()
        #expect(abs((meal.protein.max() ?? 0) - 1) < 0.0001)
        #expect(abs((meal.carbs.max() ?? 0) - 0.5) < 0.0001)
        #expect(abs((meal.fat.max() ?? 0) - 1.05) < 0.0001)
        #expect(sample(grams: (0, 0, 0)).carbs.allSatisfy { $0 == 0 })
    }

    @Test("Smooth through the steps, nothing before the meal or after the last step")
    func values() {
        let meal = sample()
        #expect(abs(meal.value(meal.going, at: 0.5) - 0.5) < 0.0001)
        #expect(meal.value(meal.going, at: -1) == 0)
        #expect(meal.value(meal.going, at: 9) == 0)
        #expect(meal.value([], at: 0.3) == 0)
    }

    @Test("The first bite and two to four more hours, apart from each other")
    func hours() {
        for minutes in [60, 90, 120, 210, 285, 420] {
            for start in [7.5, 12.67, 19.95, 23.5] {
                let labels = sample(start: start, minutes: minutes).labels(width: 350, inset: 16, label: 38)
                #expect((3...5).contains(labels.count), "\(minutes) from \(start): \(labels.map(\.text))")
                #expect(zip(labels, labels.dropFirst()).allSatisfy { $1.x - $0.x >= 38 })
            }
        }
        #expect(sample().labels(width: 350, inset: 16, label: 38).map(\.text).first == DialClock.text(760))
    }
}

@Suite("The five small instruments")
struct FuelShareTests {
    @Test func aShareNeedsAValueAndATarget() {
        #expect(FuelShare(kind: .protein, value: 24, target: 96).fraction == 0.25)
        #expect(FuelShare(kind: .protein, value: 200, target: 96).fraction == 1)
        #expect(FuelShare(kind: .protein, value: 24).fraction == 0)
        #expect(FuelShare(kind: .protein, value: nil, target: 96).fraction == 0)
    }

    @Test func nothingLoggedIsNoDataForAllFive() {
        let shares = FuelShare.all(meals: [], profile: nil)
        #expect(shares.map(\.kind) == FuelShare.Kind.allCases)
        #expect(shares.allSatisfy { $0.value == nil })
    }

    @Test func theyFillInASecondAndAHalf() {
        #expect(FuelInstrument.filled(after: 0) == 0)
        #expect(FuelInstrument.filled(after: 1.75) == 1)
        #expect(FuelInstrument.filled(after: 1) > 0.5)
    }
}
