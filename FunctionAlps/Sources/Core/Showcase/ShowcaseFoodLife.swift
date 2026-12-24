#if DEBUG
import Foundation

/// A sample week of life, a pantry, recipes and food money for the screenshot build: nobody's real data.
enum ShowcaseFoodLife {
    static let office = LifeWork(kind: .office, start: "08:30", end: "17:30")
    static let home = LifeWork(kind: .home, start: "08:30", end: "17:00")

    static let life: FoodLife = {
        var life = FoodLife.standard
        life.household = .usual(adults: 2, children: 2)
        life.days = (1...7).map { weekday in
            let weekend = weekday > 5
            var day = LifeDay.standard(weekday: weekday)
            day.wake = weekend ? "08:00" : "06:30"
            day.sleep = weekend ? "23:30" : "22:45"
            day.meals = [
                LifeMeal(slot: .breakfast, at: weekend ? "09:00" : "07:30", place: .home),
                LifeMeal(slot: .lunch, at: "12:30", place: weekend ? .home : (weekday == 5 ? .canteen : .lunchbox)),
                LifeMeal(slot: .snack, at: "16:30", place: nil),
                LifeMeal(slot: .dinner, at: "19:30", place: .home),
            ]
            day.work = weekend ? nil : (weekday == 3 ? home : office)
            switch weekday {
            case 2, 4: day.training = [LifeTraining(kind: .strength, at: "18:00", minutes: 60, effort: .medium), walk("13:00")]
            case 6: day.training = [LifeTraining(kind: .endurance, at: "10:30", minutes: 120, effort: .medium)]
            case 7: day.training = [walk("15:00")]
            default: day.training = []
            }
            day.moments = weekend ? quiet("08:00", "17:15", "22:15") : breaks + quiet("06:30", "15:00", "21:30")
            return day
        }
        life.kitchen = WorkKitchen(fridge: true, microwave: true, canteen: true, restaurants: true)
        life.cooking = CookingTime(weekdayMinutes: 30, weekendMinutes: 60, prepWeekday: 7, prepMinutes: 60)
        life.trainingFood = .both
        life.budget = FoodBudgetGoal(weeklyChf: 180)
        life.lastCoffee = "14:00"
        life.followRhythm = true
        life.safety = .ok
        return life
    }()

    private static func walk(_ at: String) -> LifeTraining { LifeTraining(kind: .walk, at: at, minutes: 30, effort: .easy) }

    private static let breaks: [LifeMoment] = ["10:00", "11:15", "14:00", "15:45"].map { LifeMoment(kind: .move, at: $0, minutes: 5) }

    private static func quiet(_ breath: String, _ mindful: String, _ journal: String) -> [LifeMoment] {
        [LifeMoment(kind: .breath, at: breath, minutes: 5), LifeMoment(kind: .mindful, at: mindful, minutes: 10), LifeMoment(kind: .journal, at: journal, minutes: 20)]
    }

    static let read = FoodLifeRead(life: life, saved: true, fromAnswers: [])

    private static let key: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// The sample always opens on a training Tuesday, whatever day the screenshots run.
    static func days(count: Int, life: FoodLife) -> FoodDays {
        let list: [FoodDay] = (0..<max(1, count)).map { offset in
            let date = Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
            var usual = life.day(weekday: (1 + offset) % 7 + 1)
            if offset == 0 { usual.training = usual.training.map(planned) }
            return day(date: key.string(from: date), life: usual)
        }
        return FoodDays(days: list, amountsMove: true, reason: nil)
    }

    /// Today's strength is the one the practice put on the sample calendar (`ShowcaseTraining.schedule`).
    private static func planned(_ session: LifeTraining) -> LifeTraining {
        guard let entry = ShowcaseTraining.schedule.first, entry.startTime == session.at else { return session }
        var session = session
        session.title = entry.title
        session.byPractice = true
        return session
    }

    private static func day(date: String, life day: LifeDay) -> FoodDay {
        let trains = day.training.contains { $0.kind != .walk }
        let long = day.training.contains { $0.minutes >= 90 }
        let base = FoodAmounts(kcal: 1960, proteinG: 95, carbsG: 210, fatG: 70)
        let target = FoodAmounts(kcal: trains ? 2160 : 1810, proteinG: 95, carbsG: trains ? 260 : 173, fatG: 70)
        let shares: [LifeMeal.Slot: (Double, Double, Double)] = trains
            ? [.breakfast: (0.28, 0.26, 0.33), .lunch: (0.28, 0.26, 0.33), .snack: (0.14, 0.19, 0.05), .dinner: (0.3, 0.29, 0.29)]
            : [.breakfast: (0.286, 0.286, 0.294), .lunch: (0.286, 0.286, 0.294), .snack: (0.143, 0.143, 0.118), .dinner: (0.286, 0.286, 0.294)]
        let meals: [FoodDayMeal] = day.meals.map { meal in
            let s = shares[meal.slot] ?? (0.25, 0.25, 0.25)
            let p = Int(Double(target.proteinG) * s.0), c = Int(Double(target.carbsG) * s.1), f = Int(Double(target.fatG) * s.2)
            let role: FoodDayMeal.Role? = trains ? (meal.slot == .snack ? .before : (meal.slot == .dinner ? .after : nil)) : nil
            return FoodDayMeal(slot: meal.slot, at: meal.at, place: meal.place, role: role, movedFrom: nil, amounts: FoodAmounts(kcal: p * 4 + c * 4 + f * 9, proteinG: p, carbsG: c, fatG: f))
        }
        var notes: [FoodDayNote] = []
        let dinner: Double = Double(meals.last?.amounts?.proteinG ?? 0)
        if trains { notes.append(FoodDayNote(code: "carbs_before", value: nil, at: "16:30")); notes.append(FoodDayNote(code: "protein_after", value: dinner, at: "19:30")) }
        if long { notes.append(FoodDayNote(code: "long_day_more", value: nil, at: nil)) }
        return FoodDay(date: date, weekday: day.weekday, wake: day.wake, sleep: day.sleep, work: day.work, training: day.training, moments: day.moments, meals: meals, target: target, base: base,
                       limits: FoodDayLimits(lastCoffee: "13:45", dinnerBy: "20:15", lightsLow: "21:45"), notes: notes, change: nil)
    }

    private static func item(_ id: String, _ name: String, _ place: PantryItem.Place, _ grams: Double?, of start: Double?, aisle: String, daysLeft: Int? = nil, portions: Double? = nil, recipe: String? = nil) -> PantryItem {
        PantryItem(id: id, foodItemId: "food-" + id, name: name, nameFr: nil, aisleCode: aisle, place: place, grams: grams, gramsStart: start, qtyText: nil,
                   portions: portions, recipeId: recipe, imagePath: nil, useBy: nil, daysLeft: daysLeft, source: recipe == nil ? "groceries" : "cooked")
    }

    static let pantry = Pantry(items: [
        item("spinach", "Spinach", .fridge, 180, of: 400, aisle: "produce", daysLeft: 2),
        item("yogurt", "Greek yogurt", .fridge, 650, of: 1000, aisle: "dairy_eggs", daysLeft: 6),
        item("salmon", "Salmon fillet", .fridge, 300, of: 600, aisle: "meat_fish", daysLeft: 1),
        item("soup", "Red lentil soup with lemon", .fridge, nil, of: nil, aisle: "other", daysLeft: 3, portions: 2, recipe: "r-soup"),
        item("peas", "Peas", .freezer, 500, of: 750, aisle: "frozen"),
        item("quinoa", "Quinoa", .cupboard, 340, of: 500, aisle: "grains_pasta"),
        item("chickpeas", "Chickpeas", .cupboard, 480, of: 480, aisle: "tins_jars"),
    ], cookNow: Array(recipes.prefix(3)))

    private static func recipe(_ id: String, _ title: String, _ minutes: (Int, Int), _ macros: (Double, Double, Double, Double), tags: [String], magnesium: Double, home: (Int, Int), missing: [String], chf: Double, photo: Bool = false, favourite: Bool = false) -> RecipeSuggestion {
        RecipeSuggestion(id: id, title: title, imagePath: photo ? "plate-demo.jpg" : nil, prepMinutes: minutes.0, cookMinutes: minutes.1, servings: 2, tags: tags,
                         kcal: macros.0, proteinG: macros.1, carbsG: macros.2, fatG: macros.3, fiberG: 9, nutrientAmount: magnesium, atHome: home.0, needed: home.1, missing: missing, chfPerPortion: chf, favourite: favourite)
    }

    /// The salmon again, with what it brings in DHA.
    static let fish = recipe("r-salmon", "Baked salmon, broccoli and new potatoes", (10, 25), (580, 38, 42, 27), tags: ["dinner", "oily-fish", "gluten-free"], magnesium: 1180, home: (3, 5), missing: ["Broccoli", "New potatoes"], chf: 9.4, photo: true, favourite: true)

    static let recipes: [RecipeSuggestion] = [
        recipe("r-salmon", "Baked salmon, broccoli and new potatoes", (10, 25), (580, 38, 42, 27), tags: ["dinner", "oily-fish", "gluten-free"], magnesium: 96, home: (3, 5), missing: ["Broccoli", "New potatoes"], chf: 9.4, photo: true, favourite: true),
        recipe("r-bowl", "Chickpea, quinoa and avocado bowl", (15, 15), (610, 27, 68, 25), tags: ["lunch", "vegan", "lunchbox"], magnesium: 142, home: (4, 6), missing: ["Avocado", "Lemon"], chf: 4.2, photo: true),
        recipe("r-soup", "Red lentil soup with lemon", (10, 25), (520, 29, 66, 13), tags: ["lunch", "vegan", "freezes-well", "batch-friendly"], magnesium: 88, home: (2, 5), missing: ["Red lentils", "Carrots", "Lemon"], chf: 2.6),
        recipe("r-tofu", "Tofu and vegetable stir fry with rice", (15, 12), (540, 28, 62, 19), tags: ["dinner", "vegan", "quick"], magnesium: 118, home: (2, 6), missing: ["Tofu", "Peppers", "Rice", "Ginger"], chf: 4.9),
        recipe("r-oats", "Overnight oats with berries and walnuts", (10, 0), (420, 22, 48, 16), tags: ["breakfast", "vegetarian", "quick"], magnesium: 104, home: (2, 4), missing: ["Oats", "Berries"], chf: 2.1),
    ]

    static func budget() -> FoodBudgetWeek {
        let days = days(count: 7, life: life).days
        let meals: [FoodBudgetWeek.Meal] = days.enumerated().map { i, day in
            let r = recipes[i % 4]
            return .init(date: day.date, slotId: "showcase-slot-\(i)-dinner", mealType: "dinner", title: r.title, chf: (r.chfPerPortion ?? 0) * 3)
        }
        let swaps: [FoodBudgetWeek.Swap] = [
            .init(date: days[0].date, slotId: "showcase-slot-0-dinner", fromTitle: recipes[0].title, recipeId: "r-soup", title: recipes[2].title, imagePath: nil, savesChf: 20.4),
            .init(date: days[4].date, slotId: "showcase-slot-4-dinner", fromTitle: recipes[0].title, recipeId: "r-bowl", title: recipes[1].title, imagePath: "plate-demo.jpg", savesChf: 15.6),
        ]
        return FoodBudgetWeek(from: days[0].date, to: days[6].date, weeklyChf: 180, estimateChf: 204, spentChf: 62.5, pricedShare: 0.86, meals: meals, swaps: swaps, atFloor: false)
    }

    static func prep() -> PrepPlan {
        let days = days(count: 7, life: life).days
        return PrepPlan(day: days[5].date, minutes: 60, dishes: [
            .init(recipeId: "r-soup", title: recipes[2].title, imagePath: nil, portions: 4, prepMinutes: 10, cookMinutes: 25, freezes: true, dates: [days[0].date, days[2].date],
                  steps: ["Rinse the lentils and chop the carrots and onion.", "Soften the onion in olive oil for five minutes.", "Add lentils, carrots and stock, simmer for twenty minutes."]),
            .init(recipeId: "r-bowl", title: recipes[1].title, imagePath: "plate-demo.jpg", portions: 4, prepMinutes: 15, cookMinutes: 15, freezes: false, dates: [days[1].date, days[3].date],
                  steps: ["Cook the quinoa and let it cool.", "Drain the chickpeas and mix with lemon and oil.", "Pack in four boxes, avocado on the day."]),
        ])
    }

    static let menu = MenuScan(dishes: [
        .init(name: "Grilled trout, lentils and greens", price: "34", fit: .best, marks: ["protein", "vegetables"], avoid: false),
        .init(name: "Chicken, roast vegetables, rice", price: "29", fit: .good, marks: ["protein", "carbs_after"], avoid: false),
        .init(name: "Walnut and pear salad", price: "22", fit: .other, marks: ["vegetables"], avoid: true),
        .init(name: "Cheese fondue", price: "31", fit: .other, marks: ["rich"], avoid: false),
    ])
}

extension ShowcaseBackend {
    func foodLife() async throws -> FoodLifeRead { ShowcaseFoodLife.read }
    func saveFoodLife(_ life: FoodLife) async throws -> FoodLifeRead { FoodLifeRead(life: life, saved: true, fromAnswers: []) }
    func foodDays(from: String?, count: Int, preview: FoodLife?) async throws -> FoodDays { ShowcaseFoodLife.days(count: count, life: preview ?? ShowcaseFoodLife.life) }
    func setDayChange(_ change: DayChange?, day: String) async throws {}
    func foodLifeTalk(text: String, life: FoodLife, asked: [String], locale: String) async throws -> FoodLifeTalk {
        FoodLifeTalk(life: life, changed: ["sleep", "work"], weekdays: [1, 2, 3, 4, 5], ask: "training")
    }
    func pantry() async throws -> Pantry { ShowcaseFoodLife.pantry }
    func addToPantry(_ drafts: [PantryDraft]) async throws -> Pantry { ShowcaseFoodLife.pantry }
    func updatePantryItem(id: String, grams: Double?, portions: Double?, place: PantryItem.Place?, finished: Bool) async throws -> Pantry { ShowcaseFoodLife.pantry }
    func stockPantry(planId: String?, periodStart: String?) async throws -> Pantry { ShowcaseFoodLife.pantry }
    func cooked(recipeId: String, portions: Double, kept: Double, place: PantryItem.Place) async throws -> Pantry { ShowcaseFoodLife.pantry }
    func homeGroceries() async throws -> GroceryList { try await groceryList() }
    func recipes(_ query: RecipeQuery) async throws -> [RecipeSuggestion] {
        // The sample amounts are magnesium's: a page of fish oil shows the fish only.
        guard let nutrient = query.nutrient, ["dha", "epa"].contains(where: nutrient.hasPrefix) else { return ShowcaseFoodLife.recipes }
        return [ShowcaseFoodLife.fish]
    }
    func setRecipeFavourite(id: String, on: Bool) async throws {}
    func foodBudget() async throws -> FoodBudgetWeek { ShowcaseFoodLife.budget() }
    func addPaid(_ draft: PaidDraft) async throws -> FoodBudgetWeek { ShowcaseFoodLife.budget() }
    func prepPlan() async throws -> PrepPlan { ShowcaseFoodLife.prep() }
    func scanMenu(imageBase64: String, locale: String, timeZone: String) async throws -> MenuScan { ShowcaseFoodLife.menu }
}
#endif
