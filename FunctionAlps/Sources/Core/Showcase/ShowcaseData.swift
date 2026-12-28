#if DEBUG
import Foundation

/// The sample member the showcase screenshots show. Invented end to end: "Marie" (a first name only), three weeks
/// of check-ins drifting gently upward, ordinary meals, and an energy / focus / sleep plan. Every day is relative to
/// today, so the screenshots always look current.
enum ShowcaseData {
    static let patientId = "showcase-marie"
    static let userId = "showcase-user"
    static let heroMealId = "showcase-meal-lunch-1"
    static let actionHabitId = "showcase-h-strength"
    static let anatomyHabitId = "showcase-h-rhythm"
    static let breathCardId = "showcase-card-breath"
    static let articleSlug = "showcase-gut-feedback"

    static let supplementPageId = "showcase-supp-magnesium"

    /// Three supplements with a 14-day strip each (oldest first, today last): the pattern is how many of the day's moments
    /// were taken. Magnesium (night) with two misses, vitamin D (morning) almost always, omega-3 (morning + evening) with
    /// partial days. Today: the morning ones ticked, the evening ones still to take.
    static var supplements: [Supplement] {
        func build(_ id: String, _ name: String, dose: String, moments: [String], pattern: [Int], why: String, todayTicks: Int) -> Supplement {
            var strip: [Supplement.StripDay] = []
            var due = 0, taken = 0
            for i in 0..<14 {
                let isToday = i == 13
                let count = isToday ? todayTicks : pattern[i]
                strip.append(.init(date: day(i - 13), due: true, today: isToday,
                                   moments: moments.enumerated().map { .init(moment: $0.element, taken: $0.offset < count) }))
                taken += count
                due += isToday ? count : moments.count
            }
            let pct = due > 0 ? Double(taken) / Double(due) : nil
            let ticks = moments.enumerated().map { Supplement.TodayEntry(moment: $0.element, taken: $0.offset < todayTicks, takenAt: $0.offset < todayTicks ? at(0, 8, 10) : nil) }
            return Supplement(id: id, name: name, doseText: dose, moments: moments, why: why, since: day(-40),
                              today: ticks, observance: .init(days: 14, due: due, taken: taken, pct: pct, band: pct.map { $0 >= 0.85 ? "green" : $0 >= 0.6 ? "blue" : "orange" }, strip: strip))
        }
        return [
            build("showcase-supp-vitd", "Vitamin D3", dose: "2000 IU", moments: ["morning"], pattern: [1,1,1,1,0,1,1,1,1,1,1,1,1,1],
                  why: "Your winter level was low; this brings it back towards the range we aim for.", todayTicks: 1),
            build("showcase-supp-omega", "Omega-3", dose: "1 g EPA + DHA", moments: ["morning", "evening"], pattern: [2,2,1,2,2,0,2,2,1,2,2,2,1,2],
                  why: "Supports steady energy and a calm inflammatory balance.", todayTicks: 1),
            build(supplementPageId, "Magnesium glycinate", dose: "300 mg", moments: ["bedtime"], pattern: [1,1,0,1,1,1,0,1,1,1,1,0,1,1],
                  why: "To help your muscles and nervous system unwind before sleep.", todayTicks: 0),
        ]
    }

    static var calendar: Calendar { .current }
    static var now: Date { Date() }
    static func day(_ offset: Int) -> String { ISO8601.dayString(calendar.date(byAdding: .day, value: offset, to: now) ?? now, calendar: calendar) }
    static func at(_ offset: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        let start = calendar.startOfDay(for: calendar.date(byAdding: .day, value: offset, to: now) ?? now)
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: start) ?? start
    }

    /// A smooth climb with a little day-to-day texture, never random (the screenshots must be reproducible).
    static func curve(_ daysAgo: Int, from start: Double, to end: Double, wobble: Double = 4, phase: Double = 0) -> Int {
        let t = 1 - Double(daysAgo) / 20
        let base = start + (end - start) * max(0, min(1, t))
        return Int((base + wobble * sin(Double(daysAgo) * 1.7 + phase)).rounded())
    }

    // MARK: Profile

    static func profile(onboarded: Bool) -> MemberProfile {
        MemberProfile(
            sex: .female, age: 48, heightCm: 168, weightKg: 66, activityLevel: "moderate",
            healthGoals: ["energy", "focus", "sleep"], currentComplaints: ["low energy", "brain fog", "poor sleep"],
            dietaryPattern: "omnivore", targetCalories: 1900, targetProteinG: 105, targetCarbsG: 210, targetFatG: 68,
            goalMode: .maintain, onboardingCompletedAt: onboarded ? at(-24, 9) : nil, adultConfirmedAt: at(-24, 9), locale: "en"
        )
    }

    // MARK: Check-ins

    /// The last 21 days; today only once the evening check-in is done (the "done" screenshot).
    static func dailyCheckins(includeToday: Bool) -> [DailyCheckin] {
        (0...20).compactMap { ago -> DailyCheckin? in
            if ago == 0 && !includeToday { return nil }
            if ago == 5, Showcase.homeClock != nil { return nil }   // a day without one, so that Home's week shows it
            return DailyCheckin(
                day: day(-ago), functionalCompletedAt: at(-ago, 20, 40), gutCompletedAt: at(-ago, 20, 42),
                energy: curve(ago, from: 55, to: 78, phase: 0.3), mood: curve(ago, from: 58, to: 80, phase: 1.1),
                sleep: curve(ago, from: 52, to: 74, phase: 2.0), calmness: curve(ago, from: 50, to: 72, phase: 2.7),
                gutOverall: curve(ago, from: 56, to: 79, phase: 0.8)
            )
        }
    }

    static func eveningMoment() -> CheckinMoment {
        var m = CheckinMoment(slot: .evening, submittedAt: at(0, 20, 40))
        // Different reads on purpose (owner): mood good, energy in the middle, focus drained.
        m.energyBody = 52; m.energyMind = 22; m.energyStability = 45; m.energyOverall = 45
        m.moodScore = 84; m.stressScore = 40
        m.pills = ["worst_dip": ["afternoon"], "flavour_pos": ["content", "motivated"], "drivers": ["sleep", "movement"],
                   "kept_up": ["mind_racing", "screen"], "woke_why": ["bathroom", "thirst"]]
        // Last night, set on the dial: a late, broken night (shows the follow-up questions).
        m.sleepBedTime = "23:20"; m.sleepWakeTime = "06:45"; m.sleepDurationMin = 445
        m.sleepLatencyBand = "30_60"; m.sleepWakeCount = "1_2"; m.sleepRefreshed = 48
        return m
    }

    /// Last night as an Oura ring filed it (the catalogue's sleep rows, `wearable_daily`): in bed 23:05 → 06:50 local
    /// (UTC+1), asleep 7 h 02, 12 minutes to fall asleep, one wake-up.
    static func ouraNight(day: String) -> [WearableNightRow] {
        let tz = 60
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: tz * 60)!
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, let wake = cal.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 6, minute: 50)) else { return [] }
        let bed = wake.addingTimeInterval(-(7 * 3600 + 45 * 60))
        func row(_ type: Int, _ value: Double) -> WearableNightRow {
            WearableNightRow(day: day, dataTypeId: type, dataSourceId: 1_000_018, value: value, timezoneOffset: tz)
        }
        return [
            row(WearableNightAssembler.start, bed.timeIntervalSince1970), row(WearableNightAssembler.end, wake.timeIntervalSince1970),
            row(WearableNightAssembler.duration, 7 * 3600 + 2 * 60), row(WearableNightAssembler.latency, 12 * 60),
            row(WearableNightAssembler.interruptions, 1),
        ]
    }

    static func gutHistory() -> [GutDay] {
        (1...20).map { ago in
            GutDay(day: day(-ago), comfort: curve(ago, from: 55, to: 80, phase: 0.5), stool: curve(ago, from: 60, to: 78, phase: 1.4),
                   reactions: curve(ago, from: 58, to: 82, phase: 2.2), overall: curve(ago, from: 56, to: 79, phase: 0.8),
                   stoolQuality: 4, stoolFrequency: 1, completedAt: at(-ago, 20, 42))
        }
    }

    // MARK: Meals

    private struct Plate {
        let type: MealLog.MealType, hour: Int, minute: Int, name: String, photo: String?
        let items: [MealItem], scores: MealScores
    }

    /// Public food photos stand in for the member's own; the hero lunch uses the plate bundled with the app.
    private static let porridge = "https://images.unsplash.com/photo-1517673400267-0251440c45dc?w=1200&q=80"
    private static let salmonBowl = "https://images.unsplash.com/photo-1546069901-ba9599a7e63c?w=1200&q=80"
    private static let dinnerPlate = "https://images.unsplash.com/photo-1504674900247-0877df9cc836?w=1200&q=80"
    static let bundledPlate = "showcase/plate-demo.jpg"

    private static let breakfast = Plate(type: .breakfast, hour: 7, minute: 45, name: "Oat porridge with berries and walnuts", photo: porridge, items: [
        MealItem(name: "rolled oats", estimatedGrams: 50, kcal: 190, proteinG: 6.5, carbsG: 32, fatG: 3.4, fiberG: 5, flags: ["whole_grain", "fiber"]),
        MealItem(name: "blueberries", estimatedGrams: 80, kcal: 46, proteinG: 0.6, carbsG: 11.6, fatG: 0.3, fiberG: 1.9, flags: ["polyphenols"]),
        MealItem(name: "walnuts", estimatedGrams: 15, kcal: 98, proteinG: 2.3, carbsG: 2.1, fatG: 9.8, fiberG: 1, flags: ["omega3"]),
        MealItem(name: "Greek yoghurt", estimatedGrams: 100, kcal: 97, proteinG: 9, carbsG: 3.9, fatG: 5, flags: ["fermented"]),
    ], scores: MealScores(inflammation: 82, glycemic: 74, digestion: 86))

    private static let lunch = Plate(type: .lunch, hour: 12, minute: 40, name: "Quinoa bowl with chicken and roasted vegetables", photo: bundledPlate, items: [
        MealItem(name: "grilled chicken breast", estimatedGrams: 120, kcal: 198, proteinG: 37, carbsG: 0, fatG: 4.3),
        MealItem(name: "quinoa", estimatedGrams: 150, kcal: 180, proteinG: 6.6, carbsG: 32, fatG: 2.9, fiberG: 4.2, flags: ["whole_grain", "fiber"]),
        MealItem(name: "roasted courgette and peppers", estimatedGrams: 140, kcal: 70, proteinG: 2, carbsG: 9, fatG: 3.2, fiberG: 3, flags: ["plants", "fiber"]),
        MealItem(name: "spinach", estimatedGrams: 40, kcal: 9, proteinG: 1.2, carbsG: 1.4, fatG: 0.2, fiberG: 0.9, flags: ["leafy_greens"]),
        MealItem(name: "olive oil and lemon dressing", estimatedGrams: 12, kcal: 96, proteinG: 0, carbsG: 0.4, fatG: 10.6, flags: ["olive_oil"]),
    ], scores: MealScores(inflammation: 84, glycemic: 79, digestion: 81))

    private static let dinner = Plate(type: .dinner, hour: 19, minute: 30, name: "Baked salmon, sweet potato and green beans", photo: dinnerPlate, items: [
        MealItem(name: "baked salmon", estimatedGrams: 130, kcal: 270, proteinG: 28, carbsG: 0, fatG: 17, flags: ["omega3"],
                 micros: ["epa_mg": 740, "dha_mg": 1180, "vitamin_d_mcg": 13, "b12_mcg": 4.6, "selenium_mcg": 36, "iodine_mcg": 30, "phosphorus_mg": 320, "potassium_mg": 480, "magnesium_mg": 35, "choline_mg": 100]),
        MealItem(name: "sweet potato", estimatedGrams: 150, kcal: 129, proteinG: 2.4, carbsG: 30, fatG: 0.2, fiberG: 4.5, flags: ["fiber"],
                 micros: ["vitamin_a_mcg": 590, "potassium_mg": 510, "magnesium_mg": 28, "vitamin_c_mg": 29, "iron_mg": 1, "calcium_mg": 45, "zinc_mg": 0.4]),
        MealItem(name: "green beans", estimatedGrams: 100, kcal: 31, proteinG: 1.8, carbsG: 7, fatG: 0.2, fiberG: 2.7, flags: ["plants"],
                 micros: ["folate_mcg": 40, "vitamin_c_mg": 12, "magnesium_mg": 23, "iron_mg": 1, "zinc_mg": 0.9, "potassium_mg": 250, "calcium_mg": 37]),
    ], scores: MealScores(inflammation: 88, glycemic: 72, digestion: 80))

    private static let snack = Plate(type: .snack, hour: 10, minute: 30, name: "Apple and almonds", photo: nil, items: [
        MealItem(name: "apple", estimatedGrams: 150, kcal: 78, proteinG: 0.4, carbsG: 21, fatG: 0.3, fiberG: 3.6, flags: ["fiber"]),
        MealItem(name: "almonds", estimatedGrams: 20, kcal: 116, proteinG: 4.2, carbsG: 4.3, fatG: 10, fiberG: 2.5),
    ], scores: MealScores(inflammation: 80, glycemic: 76, digestion: 78))

    private static let yoghurt = Plate(type: .snack, hour: 16, minute: 10, name: "Yoghurt and walnuts", photo: nil, items: [
        MealItem(name: "Greek yoghurt", estimatedGrams: 125, kcal: 121, proteinG: 11, carbsG: 5, fatG: 6, flags: ["fermented"]),
        MealItem(name: "walnuts", estimatedGrams: 15, kcal: 98, proteinG: 2.3, carbsG: 2.1, fatG: 9.8, fiberG: 1, flags: ["omega3"]),
    ], scores: MealScores(inflammation: 86, glycemic: 73, digestion: 46))

    /// Round sample amounts for the number pages: generic food, nobody's data. Vitamin K2 and biotin stay empty, as in the food tables.
    private static func micros(_ type: MealLog.MealType) -> [String: Double] {
        switch type {
        case .breakfast:
            ["leucine_g": 2.1, "caffeine_mg": 95, "beta_carotene_mcg": 1200, "magnesium_mg": 118, "iron_mg": 3.4, "zinc_mg": 2.6, "calcium_mg": 190, "selenium_mcg": 14, "iodine_mcg": 28, "potassium_mg": 520, "phosphorus_mg": 390,
             "vitamin_c_mg": 8, "vitamin_d_mcg": 0.2, "b12_mcg": 0.8, "folate_mcg": 58, "vitamin_a_mcg": 40, "vitamin_e_mg": 1.6, "omega3_g": 1.4, "ala_g": 1.4, "choline_mg": 42]
        case .lunch:
            ["leucine_g": 2.8, "caffeine_mg": 70, "beta_carotene_mcg": 1900, "magnesium_mg": 132, "iron_mg": 4.1, "zinc_mg": 3.2, "calcium_mg": 120, "selenium_mcg": 31, "iodine_mcg": 12, "potassium_mg": 980, "phosphorus_mg": 440,
             "vitamin_c_mg": 64, "vitamin_d_mcg": 0.3, "b12_mcg": 0.5, "folate_mcg": 140, "vitamin_a_mcg": 420, "vitamin_e_mg": 4.1, "omega3_g": 0.2, "ala_g": 0.2, "choline_mg": 118]
        case .dinner:
            ["magnesium_mg": 86, "iron_mg": 2.2, "zinc_mg": 1.5, "calcium_mg": 84, "selenium_mcg": 38, "iodine_mcg": 34, "potassium_mg": 1240, "phosphorus_mg": 410,
             "vitamin_c_mg": 41, "vitamin_d_mcg": 13, "b12_mcg": 4.6, "folate_mcg": 72, "vitamin_a_mcg": 610, "vitamin_e_mg": 3.8, "omega3_g": 2.3, "ala_g": 0.2, "epa_mg": 740, "dha_mg": 1180, "choline_mg": 121]
        default:
            ["magnesium_mg": 62, "iron_mg": 0.9, "zinc_mg": 0.7, "calcium_mg": 61, "selenium_mcg": 1, "iodine_mcg": 1, "potassium_mg": 310, "phosphorus_mg": 112,
             "vitamin_c_mg": 7, "vitamin_d_mcg": 0, "b12_mcg": 0, "folate_mcg": 13, "vitamin_a_mcg": 5, "vitamin_e_mg": 5.4, "omega3_g": 0, "ala_g": 0, "choline_mg": 15]
        }
    }

    private static func meal(_ p: Plate, ago: Int, id: String) -> MealLog {
        let sum: (KeyPath<MealItem, Double?>) -> Double = { key in p.items.compactMap { $0[keyPath: key] }.reduce(0, +) }
        // A little day-to-day movement in the scores, so the history does not look copied.
        let nudge = Int((sin(Double(ago) * 2.3) * 5).rounded())
        return MealLog(
            id: id, loggedAt: at(-ago, p.hour, p.minute), mealType: p.type, name: p.name, source: p.photo == nil ? .text : .photo,
            analysisStatus: .complete, totalCalories: sum(\.kcal), totalProteinG: sum(\.proteinG), totalCarbsG: sum(\.carbsG),
            totalFatG: sum(\.fatG), photoPath: p.photo, totalFiberG: sum(\.fiberG), items: p.items,
            scores: MealScores(inflammation: min(96, p.scores.inflammation + nudge), glycemic: min(96, p.scores.glycemic - nudge),
                               digestion: min(96, p.scores.digestion + nudge)),
            micros: micros(p.type).mapValues { ($0 * (1 + 0.12 * sin(Double(ago) * 1.7)) * 10).rounded() / 10 }
        )
    }

    /// Breakfast and a snack so far today (the morning screenshots); three meals every earlier day.
    static func meals(since: Date) -> [MealLog] {
        var out: [MealLog] = [meal(snack, ago: 0, id: "showcase-meal-snack-0"), meal(breakfast, ago: 0, id: "showcase-meal-breakfast-0"),
                              meal(yoghurt, ago: 1, id: "showcase-meal-snack-1")]
        for ago in 1...20 {
            out.append(meal(dinner, ago: ago, id: "showcase-meal-dinner-\(ago)"))
            out.append(meal(lunch, ago: ago, id: "showcase-meal-lunch-\(ago)"))
            out.append(meal(breakfast, ago: ago, id: "showcase-meal-breakfast-\(ago)"))
        }
        return out.filter { $0.loggedAt >= since && $0.loggedAt <= now }
    }

    /// The salmon dinner again, told in words instead of photographed.
    static let drawnMealId = "showcase-meal-drawn"
    static func meal(id: String) -> MealLog? {
        guard id == drawnMealId else { return meals(since: .distantPast).first { $0.id == id } }
        return meal(Plate(type: dinner.type, hour: dinner.hour, minute: dinner.minute, name: dinner.name, photo: nil, items: dinner.items, scores: dinner.scores), ago: 1, id: id)
    }

    // MARK: Scores (the shape `member-scores` returns, so it decodes like the real thing)

    static func scores() -> MemberScores? {
        func series(_ from: Double, _ to: Double, _ phase: Double) -> String {
            (0..<14).map { i in String(curve(13 - i, from: from, to: to, wobble: 2.5, phase: phase)) }.joined(separator: ",")
        }
        let json = """
        {"day":"\(day(0))","trend":"up",
         "composite":{"score":74,"basis":"checkins_meals","pillars":{"vitality":76,"metabolic":71,"nutrition":75}},
         "vitality":{"score":76,"series14d":[\(series(66, 76, 0.4))],"tip":null,"factors":[
           {"key":"energy","label":"Energy","value":77,"weight":0.3,"status":"good","detail":null},
           {"key":"sleep","label":"Sleep","value":72,"weight":0.3,"status":"good","detail":null},
           {"key":"mood","label":"Mood","value":79,"weight":0.2,"status":"good","detail":null},
           {"key":"calm","label":"Calm","value":70,"weight":0.2,"status":"watch","detail":null}]},
         "metabolic":{"score":71,"series14d":[\(series(63, 71, 1.2))],"tip":null,"factors":[
           {"key":"glycemic","label":"Carb quality","value":74,"weight":0.5,"status":"good","detail":null},
           {"key":"rhythm","label":"Meal rhythm","value":68,"weight":0.5,"status":"watch","detail":null}]},
         "nutrition":{"score":75,"series14d":[\(series(67, 75, 2.1))],"tip":null,"factors":[
           {"key":"plants","label":"Plants & fibre","value":81,"weight":0.4,"status":"good","detail":null},
           {"key":"protein","label":"Protein","value":72,"weight":0.3,"status":"good","detail":null},
           {"key":"fat","label":"Fat quality","value":73,"weight":0.3,"status":"good","detail":null}]},
         "gut":{"score":78,"series14d":[\(series(64, 78, 0.9))],"tip":null,"factors":[]},
         "compositeSeries14d":[\(series(65, 74, 0.6))],
         "wearable":null}
        """
        // `member-scores` answers in camelCase (decoded without key conversion, like the real call).
        return try? JSONDecoder().decode(MemberScores.self, from: Data(json.utf8))
    }

    // MARK: The plan — energy, focus and sleep back, the 40–60 story (owner, 2026-10-02)

    static let objective = "Get your energy, focus and deep sleep back"

    static let cards: [String: ActionCardRow] = {
        var rhythm = ActionCardRow(id: "showcase-card-rhythm", title: "Morning circadian routine")
        rhythm.pillar = "sleep"; rhythm.cardKind = "routine"; rhythm.durationMin = 10; rhythm.defaultSlot = "morning"
        rhythm.description = "Set your body clock for the day: same wake time, daylight, water before coffee."
        rhythm.easyTitle = "Daylight at the window"; rhythm.easyDescription = "Five minutes by an open window with your first glass of water."
        rhythm.revTitle = "Walk in the morning light"; rhythm.revDescription = "Fifteen minutes outside before your first screen."
        rhythm.howMd = "1. Get up at the same time every day, weekends included.\n2. Within 30 minutes of waking, 10 minutes of outdoor daylight.\n3. A large glass of water before your first coffee.\n4. Breakfast with protein within the first two hours."
        rhythm.generalWhy = "Your body clock runs your energy, focus and sleep. A regular wake time and morning light are the strongest signals you can give it."
        rhythm.resources = [.init(kind: "youtube", query: "morning sunlight circadian rhythm routine"),
                            .init(kind: "article", slug: articleSlug, title: "Listening to your body, week by week")]
        rhythm.titleFr = "Routine circadienne du matin"
        rhythm.descriptionFr = "Réglez votre horloge interne pour la journée : même heure de lever, lumière du jour, eau avant le café."
        rhythm.easyTitleFr = "La lumière à la fenêtre"; rhythm.easyDescriptionFr = "Cinq minutes devant une fenêtre ouverte avec votre premier verre d’eau."
        rhythm.revTitleFr = "Marcher dans la lumière du matin"; rhythm.revDescriptionFr = "Quinze minutes dehors avant votre premier écran."
        rhythm.howMdFr = "1. Levez-vous à la même heure chaque jour, week-end compris.\n2. Dans les 30 minutes après le réveil, 10 minutes de lumière du jour dehors.\n3. Un grand verre d’eau avant votre premier café.\n4. Un petit-déjeuner avec des protéines dans les deux premières heures."
        rhythm.generalWhyFr = "Votre horloge interne règle votre énergie, votre concentration et votre sommeil. Une heure de lever régulière et la lumière du matin sont les signaux les plus forts que vous puissiez lui donner."
        rhythm.memberCanAdd = true
        var snack = ActionCardRow(id: "showcase-card-snack", title: "Protein snack mid-afternoon")
        snack.pillar = "nutrition"; snack.cardKind = "nutrition"; snack.durationMin = 5; snack.defaultSlot = "midday"
        snack.description = "A small protein snack around 4 pm, instead of something sweet."
        snack.howMd = "1. Greek yoghurt with a handful of nuts.\n2. Or a boiled egg and a piece of fruit.\n3. Or hummus with raw vegetables."
        snack.generalWhy = "A protein snack keeps your energy steadier through the late afternoon and takes the edge off the evening hunger."
        snack.titleFr = "Collation protéinée en milieu d’après-midi"
        snack.descriptionFr = "Une petite collation protéinée vers 16 h, à la place de quelque chose de sucré."
        snack.howMdFr = "1. Un yaourt grec avec une poignée de noix.\n2. Ou un œuf dur et un fruit.\n3. Ou du houmous avec des légumes crus."
        snack.generalWhyFr = "Une collation protéinée garde votre énergie plus stable en fin d’après-midi et calme la faim du soir."
        var strength = ActionCardRow(id: "showcase-card-strength", title: "Strength session")
        strength.pillar = "exercise"; strength.cardKind = "movement"; strength.durationMin = 25; strength.defaultSlot = "midday"
        strength.description = "Twice a week: four moves, three rounds, no equipment."
        strength.easyTitle = "Two rounds"; strength.easyDescription = "Same four moves, two rounds, longer rests."
        strength.revTitle = "Four rounds"; strength.revDescription = "Four rounds, or hold a backpack for the squats."
        strength.howMd = "1. 12 squats to a chair.\n2. 10 push-ups against a table or the floor.\n3. 12 rows with a backpack.\n4. 30-second plank.\n5. Rest one minute and repeat for three rounds."
        strength.generalWhy = "Muscle is your capacity reserve. Two short sessions a week keep you strong, steady and energetic in everyday life."
        strength.resources = [.init(kind: "youtube", query: "beginner full body strength workout no equipment 20 minutes")]
        strength.titleFr = "Séance de renforcement"
        strength.descriptionFr = "Deux fois par semaine : quatre mouvements, trois tours, sans matériel."
        strength.easyTitleFr = "Deux tours"; strength.easyDescriptionFr = "Les mêmes quatre mouvements, deux tours, avec des pauses plus longues."
        strength.revTitleFr = "Quatre tours"; strength.revDescriptionFr = "Quatre tours, ou un sac à dos chargé pour les squats."
        strength.howMdFr = "1. 12 squats jusqu’à une chaise.\n2. 10 pompes contre une table ou au sol.\n3. 12 tirages avec un sac à dos.\n4. 30 secondes de gainage.\n5. Une minute de repos, puis recommencez, trois tours en tout."
        strength.generalWhyFr = "Le muscle est votre réserve de capacité. Deux courtes séances par semaine vous gardent fort, stable et plein d’énergie au quotidien."
        var walk = ActionCardRow(id: "showcase-card-walk", title: "10-minute walk after lunch")
        walk.pillar = "exercise"; walk.cardKind = "movement"; walk.durationMin = 10; walk.defaultSlot = "midday"
        walk.description = "An easy walk straight after lunch, outside if you can."
        walk.howMd = "1. Leave within 15 minutes of finishing lunch.\n2. Walk at a pace where you can still talk.\n3. Ten minutes is enough."
        walk.generalWhy = "Moving after a meal helps your body use what you just ate, and it is the best antidote to the afternoon dip."
        walk.titleFr = "Marche de 10 minutes après le déjeuner"
        walk.descriptionFr = "Une marche tranquille juste après le déjeuner, dehors si possible."
        walk.howMdFr = "1. Partez dans les 15 minutes qui suivent la fin du repas.\n2. Marchez à un rythme où vous pouvez encore parler.\n3. Dix minutes suffisent."
        walk.generalWhyFr = "Bouger après un repas aide votre corps à utiliser ce que vous venez de manger, et c’est le meilleur remède au coup de mou de l’après-midi."
        walk.memberCanAdd = true
        // Its ladder (owner, 2026-10-06): the walk after lunch → a walk every half hour → a brisk 30 minutes. The
        // two levels above are the real cards (docs/action-cards/huberman/lot-b-exercise.json).
        walk.nextLevelId = "showcase-card-walk2"
        var walk2 = ActionCardRow(id: "showcase-card-walk2", title: "Walk five minutes every half hour")
        walk2.pillar = "exercise"; walk2.cardKind = "movement"; walk2.durationMin = 5; walk2.defaultSlot = "midday"
        walk2.description = "For every 30 minutes sitting or standing still, get up and walk for at least five."
        walk2.howMd = "1. Set a gentle reminder for every 30 minutes you spend sitting or standing still.\n2. When it goes off, get up and walk or pace for at least 5 minutes.\n3. Indoors counts: the corridor, the stairs or a few laps of the room.\n4. Turn phone calls that do not need a screen into walking calls, inside or out.\n5. Had a day of long sitting? Plan a little more walking for tomorrow.\n6. If something hurts, slow down or stop.\n7. If walking is not possible: in the study behind this card, a 3-minute bout of squats every 45 minutes worked as well as 3-minute walking breaks."
        walk2.generalWhy = "Long stretches of sitting leave your big leg muscles idle. A few minutes of walking puts them back to work, and working muscles can help use up sugar from your meals — walking does this better than simply standing up."
        walk2.titleFr = "Cinq minutes de marche toutes les demi-heures"
        walk2.descriptionFr = "Pour chaque demi-heure assis ou debout sans bouger, levez-vous et marchez au moins cinq minutes."
        walk2.howMdFr = "1. Programmez un rappel discret toutes les 30 minutes passées assis ou debout sans bouger.\n2. Quand il sonne, levez-vous et marchez ou faites les cent pas au moins 5 minutes.\n3. L’intérieur compte aussi : le couloir, les escaliers ou quelques tours de la pièce.\n4. Transformez les appels qui ne demandent pas d’écran en appels en marchant, dedans ou dehors.\n5. Une journée très assise ? Prévoyez un peu plus de marche pour le lendemain.\n6. Si quelque chose fait mal, ralentissez ou arrêtez-vous.\n7. Si marcher n’est pas possible : dans l’étude dont s’inspire cette carte, 3 minutes de squats toutes les 45 minutes ont fait aussi bien que des pauses de marche de 3 minutes."
        walk2.generalWhyFr = "Les longues périodes assises laissent les grands muscles des jambes au repos. Quelques minutes de marche les remettent au travail, et des muscles actifs peuvent aider à utiliser le sucre des repas — marcher le fait mieux que simplement se lever."
        walk2.easyTitle = "One walking phone call"
        walk2.easyDescription = "Just one today: take a call on your feet and keep walking until it ends."
        walk2.easyTitleFr = "Un appel en marchant"
        walk2.easyDescriptionFr = "Une seule fois aujourd’hui : prenez un appel debout et marchez jusqu’à la fin."
        walk2.nextLevelId = "showcase-card-walk3"
        var walk3 = ActionCardRow(id: "showcase-card-walk3", title: "A brisk 30-minute walk")
        walk3.pillar = "exercise"; walk3.cardKind = "movement"; walk3.durationMin = 30; walk3.defaultSlot = "midday"
        walk3.description = "Thirty minutes of walking at a brisk pace, outdoors when you can."
        walk3.howMd = "1. Choose a route you can walk for 30 minutes, outdoors when possible.\n2. Walk briskly — clearly faster than a stroll, at a pace you can keep the whole way.\n3. Look ahead and around you rather than at your phone.\n4. Take the stairs rather than a lift or escalator whenever the route offers them.\n5. Over the weeks, let your pace get a little quicker.\n6. If something hurts, slow down or stop."
        walk3.generalWhy = "Walking keeps the big leg muscles contracting again and again, which can help your body use sugar as fuel and keep your heart and blood vessels working well. Walking forward with your eyes on the scene around you, rather than on a screen, can also help you feel calmer."
        walk3.titleFr = "Une marche d’un bon pas, 30 minutes"
        walk3.descriptionFr = "Trente minutes de marche d’un bon pas, dehors quand c’est possible."
        walk3.howMdFr = "1. Choisissez un parcours de 30 minutes de marche, dehors si possible.\n2. Marchez d’un bon pas — nettement plus vite qu’en flânant, à un rythme que vous tenez jusqu’au bout.\n3. Regardez devant vous et autour de vous plutôt que votre téléphone.\n4. Prenez les escaliers plutôt que l’ascenseur ou l’escalator chaque fois que le parcours en offre.\n5. Au fil des semaines, laissez votre allure s’accélérer un peu.\n6. Si quelque chose fait mal, ralentissez ou arrêtez-vous."
        walk3.generalWhyFr = "La marche fait travailler encore et encore les grands muscles des jambes, ce qui peut aider le corps à utiliser le sucre comme carburant et entretenir le cœur et les vaisseaux. Avancer en regardant le paysage autour de vous, plutôt qu’un écran, peut aussi aider à vous sentir plus calme."
        walk3.easyTitle = "Split it in two"
        walk3.easyDescription = "Same 30 minutes, in two shorter walks — one in the morning, one in the evening."
        walk3.revTitle = "Go for 40 to 60 minutes"
        walk3.revDescription = "Same brisk pace, 40 to 60 minutes in all."
        walk3.easyTitleFr = "En deux fois"
        walk3.easyDescriptionFr = "Les mêmes 30 minutes, en deux marches plus courtes — une le matin, une le soir."
        walk3.revTitleFr = "Allez jusqu’à 40 à 60 minutes"
        walk3.revDescriptionFr = "Le même bon pas, 40 à 60 minutes en tout."
        // The breathing card: the only kind with its own pacer — shown from the bank, as a member discovers it.
        var breath = ActionCardRow(id: breathCardId, title: "Slow breathing before bed")
        breath.pillar = "sleep"; breath.cardKind = "breath"; breath.durationMin = 5; breath.defaultSlot = "evening"
        breath.description = "Five minutes of slow, even breathing in bed, eyes closed."
        breath.easyTitle = "Ten slow breaths"; breath.easyDescription = "Just ten breaths with the circle, then let go."
        breath.howMd = "1. Lie on your back, one hand on your belly.\n2. Breathe in gently through your nose as the circle grows.\n3. Breathe out slowly as it shrinks.\n4. If your mind wanders, come back to the circle."
        breath.generalWhy = "A slow, even breathing rhythm is a simple way to let the day go before sleep."
        breath.resources = [.init(kind: "youtube", query: "slow breathing exercise before sleep 5 minutes")]
        breath.titleFr = "Respiration lente avant le coucher"
        breath.descriptionFr = "Cinq minutes de respiration lente et régulière au lit, les yeux fermés."
        breath.easyTitleFr = "Dix respirations lentes"; breath.easyDescriptionFr = "Seulement dix respirations avec le cercle, puis laissez aller."
        breath.howMdFr = "1. Allongez-vous sur le dos, une main sur le ventre.\n2. Inspirez doucement par le nez pendant que le cercle grandit.\n3. Expirez lentement pendant qu’il rétrécit.\n4. Si votre esprit s’évade, revenez au cercle."
        breath.generalWhyFr = "Un rythme de respiration lent et régulier est une façon simple de laisser partir la journée avant de dormir."
        breath.memberCanAdd = true
        var pause = ActionCardRow(id: "showcase-card-pause", title: "Breathing, 5 min")
        pause.pillar = "mind"; pause.cardKind = "breath"; pause.durationMin = 5; pause.defaultSlot = "midday"
        pause.description = "Five minutes of slow, even breathing, away from the screen."
        pause.titleFr = "Respiration, 5 min"
        pause.descriptionFr = "Cinq minutes de respiration lente et régulière, loin de l’écran."
        return [rhythm.id: rhythm, snack.id: snack, strength.id: strength, walk.id: walk, walk2.id: walk2, walk3.id: walk3, breath.id: breath, pause.id: pause]
    }()

    private static func habit(_ id: String, _ title: String, slot: String?, card: String, pillar: String, rule: String = "FREQ=DAILY") -> HabitRow {
        HabitRow(id: id, carePlanItemId: "item-\(id)", title: title, description: nil, frequencyRule: rule, status: "active",
                 source: "prescribed", pillar: pillar, slot: slot, appearsAfterHabitId: nil, easyTitle: nil, easyDescription: nil,
                 revTitle: nil, revDescription: nil, createdAt: ISO8601.string(at(-24, 10)), habitBankId: card)
    }

    /// Twice a week, today one of the two days (so the session shows in today's actions).
    private static func twiceAWeek(including today: String) -> String {
        let codes = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"]
        let dow = HabitEngine.weekday(today) ?? 2
        return "FREQ=WEEKLY;BYDAY=\(codes[dow]),\(codes[(dow + 3) % 7])"
    }

    static func habitPlan(day today: String) -> HabitPlan {
        // A prescription's title is written in the member's language (it wins over the card's title in the app).
        let fr = TodayFocus.locale() == "fr"
        var habits = [
            habit("showcase-h-rhythm", fr ? "Routine circadienne du matin" : "Morning circadian routine", slot: "morning",
                  card: "showcase-card-rhythm", pillar: "sleep"),
            habit(actionHabitId, fr ? "Séance de renforcement · deux fois par semaine" : "Strength session · twice a week", slot: "midday",
                  card: "showcase-card-strength", pillar: "exercise", rule: twiceAWeek(including: today)),
            habit("showcase-h-walk", fr ? "Marche de 10 minutes après le déjeuner" : "10-minute walk after lunch", slot: "midday",
                  card: "showcase-card-walk", pillar: "exercise"),
            habit("showcase-h-snack", fr ? "Collation protéinée en milieu d’après-midi" : "Protein snack mid-afternoon", slot: "midday",
                  card: "showcase-card-snack", pillar: "nutrition"),
            habit("showcase-h-pause", fr ? "Respiration, 5 min" : "Breathing, 5 min", slot: "midday", card: "showcase-card-pause", pillar: "mind"),
            habit("showcase-h-screens", fr ? "Écrans éteints" : "Screens off", slot: "evening", card: "", pillar: "sleep"),
        ]
        // The strength session is the one on her workout calendar, at 18:00.
        habits[1].trainingSessionId = ShowcaseTraining.sessionId
        var completions: [HabitCompletionRow] = []
        for ago in 1...20 {
            for (i, h) in habits.enumerated() where (ago + i) % 5 != 0
                && HabitEngine.isDue(h.frequencyRule, on: day(-ago), start: nil) {   // most due days, not every one
                completions.append(HabitCompletionRow(id: "c-\(h.id)-\(ago)", habitId: h.id, completionDate: day(-ago)))
            }
        }
        // Today fills up with the scene's hour.
        let hour = Showcase.homeHour ?? 9
        var done = ["showcase-h-rhythm"]
        if hour >= 17 { done += ["showcase-h-walk", "showcase-h-pause", "showcase-h-snack"] }
        if hour >= 20 { done.append(actionHabitId) }
        completions += done.map { HabitCompletionRow(id: "c-\($0)-today", habitId: $0, completionDate: today) }
        var plan = HabitPlan(
            day: today,
            header: HabitPlanHeader(id: "showcase-plan", title: "Care plan", startDate: day(-24), objectiveLine: objective),
            phases: [
                HabitPlanPhase(phaseKey: "p1", weekStart: 1, weekEnd: 2, title: "Reset your circadian rhythm", summary: nil),
                HabitPlanPhase(phaseKey: "p2", weekStart: 3, weekEnd: 6, title: "Build the foundations of functional capacity",
                               summary: "With your body clock steadier, we build capacity: protein at every meal, strength training twice a week and movement after meals."),
                HabitPlanPhase(phaseKey: "p3", weekStart: 7, weekEnd: 10, title: "Improve metabolic flexibility", summary: nil),
            ],
            habits: habits, completions: completions
        )
        plan.goals = [
            "Steady energy from morning to evening, without the 3 pm crash",
            "Ninety minutes of sharp focus when you need it",
            "Sleep through the night and wake up rested five days out of seven",
            "Feel strong and capable in everyday life again",
        ]
        plan.priorities = ["Morning light", "Protein at every meal", "Strength twice a week", "Move after meals"]
        plan.cards = cards
        return plan
    }

    static let carePlan: CarePlan = {
        var plan = CarePlan(
        title: "Care plan", startDate: "", practitioner: "",
        goals: ["Steady energy from morning to evening", "Sleep through the night"],
        sections: [
            CarePlan.Section(category: "Rhythm & sleep", symbol: "sun.max", colorHex: 0xC9962E, items: [
                CarePlan.Item(id: "s1", text: "Same wake time every day, daylight within 30 minutes", status: .active),
                CarePlan.Item(id: "s2", text: "Screens off 30 minutes before bed, bedroom cool and dark", status: .active),
            ]),
            CarePlan.Section(category: "Nutrition", symbol: "leaf", colorHex: 0x4A8A5C, items: [
                CarePlan.Item(id: "s3", text: "Protein at every meal, a palm-sized portion", status: .active),
                CarePlan.Item(id: "s4", text: "A protein snack mid-afternoon instead of something sweet", status: .active),
                CarePlan.Item(id: "s5", text: "Coffee before noon only", status: .completed),
            ]),
            CarePlan.Section(category: "Movement", symbol: "figure.strengthtraining.traditional", colorHex: 0xC07A3B, items: [
                CarePlan.Item(id: "s6", text: "Strength training twice a week", status: .active),
                CarePlan.Item(id: "s7", text: "A 10-minute walk after lunch", status: .active),
            ]),
            CarePlan.Section(category: "Focus", symbol: "brain.head.profile", colorHex: 0x5B6FA8, items: [
                CarePlan.Item(id: "s8", text: "Work in 90-minute blocks with a 5-minute break outside", status: .active),
            ]),
        ]
        )
        plan.approach = """
        We start with your body clock. A steady wake time and morning light settle your sleep, and steadier sleep is what lets your energy hold through the afternoon.

        Then we build capacity: **protein at every meal**, strength training twice a week and a short walk after lunch.

        Once energy is steadier, we work on focus and on how your body handles food through the day.
        """
        plan.planGoals = [
            CarePlan.Goal(id: "g1", statement: "Wake at the same time every day", phaseKey: "p1", baseline: nil, target: nil, unit: nil, cadence: "every morning"),
            CarePlan.Goal(id: "g2", statement: "Rate your energy at 3 pm higher", phaseKey: "p2", baseline: 4, target: 7, unit: "/10", cadence: "every evening"),
            CarePlan.Goal(id: "g3", statement: "Protein at every main meal", phaseKey: "p2", baseline: nil, target: nil, unit: nil, cadence: "daily"),
            CarePlan.Goal(id: "g4", statement: "Strength training twice a week", phaseKey: "p2", baseline: nil, target: 2, unit: "sessions a week", cadence: nil),
            CarePlan.Goal(id: "g5", statement: "Sleep through the night five days out of seven", phaseKey: nil, baseline: nil, target: 5, unit: "nights a week", cadence: nil),
        ]
        plan.supplements = [
            CarePlan.Supplement(id: "u1", name: "Magnesium glycinate", dosage: "300 mg", timing: "evening, with dinner",
                                why: "To help your muscles and nervous system unwind before sleep."),
            CarePlan.Supplement(id: "u2", name: "Vitamin D3", dosage: "2000 IU", timing: "morning, with food",
                                why: "Your winter level was low; this brings it back towards the range we aim for."),
            CarePlan.Supplement(id: "u3", name: "Omega-3", dosage: "1 g EPA + DHA", timing: "with lunch",
                                why: "Supports steady energy and a calm inflammatory balance."),
        ]
        plan.tests = [
            CarePlan.Test(id: "t1", name: "Thyroid panel", state: .ordered),
            CarePlan.Test(id: "t2", name: "Vitamin D and ferritin", state: .resulted),
        ]
        plan.reviewDate = "4 December 2026"
        plan.expectations = """
        In the next two weeks most people notice falling asleep more easily. Energy tends to follow after three to four weeks.

        Some days will be harder than others; that is normal. We look at the whole picture together at the review.
        """
        return plan
    }()

    // MARK: Library (real topic covers — public practice content, not member data)

    static let coverBase = "https://ndojytvvlvlbgtodujkf.supabase.co/storage/v1/object/public/content-public/library/covers/"
    static let covers: [LibraryTopicCoverRow] = ["energie", "foundations", "hormones", "inflammation", "intestin", "mouvement", "nutrition", "sommeil", "stress"]
        .map { LibraryTopicCoverRow(topic: $0, imageUrl: coverBase + "\($0)-20260930T100753Z.webp") }

    static func libraryRaw() -> LibraryRaw {
        var raw = LibraryRaw()
        let demo = LibraryDemo.tracks
        raw.tracks = demo.enumerated().map { i, t in
            LibraryRawTrack(id: "showcase-track-\(i)", slug: String(t.slug.dropFirst(5)), title: t.title, description: t.description, pillar: t.pillar,
                            coverStyle: nil, position: i + 1, requiresStage: nil, requiresTrackId: nil)
        }
        for (i, t) in demo.enumerated() {
            for lesson in t.lessons {
                let slug = "showcase-\(lesson.contentSlug.dropFirst(5))"
                raw.lessons.append(LibraryRawLesson(trackId: "showcase-track-\(i)", position: lesson.position, contentSlug: slug))
                raw.list.append(LibraryListRow(slug: slug, title: lesson.title, summary: nil, publishedAt: nil, tags: [t.pillar ?? "foundations"], isLocked: false, coverUrl: nil))
                if lesson.done { raw.progress.append(LibraryRawProgress(trackId: "showcase-track-\(i)", contentSlug: slug)) }
            }
        }
        raw.list.append(LibraryListRow(slug: articleSlug, title: "Listening to your body, week by week", summary: "The weekly loop: act, notice, adjust.",
                                       publishedAt: nil, tags: ["intestin"], isLocked: false, coverUrl: nil))
        for r in LibraryDemo.resources {
            raw.list.append(LibraryListRow(slug: "showcase-\(r.slug.dropFirst(5))", title: r.title, summary: r.summary, publishedAt: nil,
                                           tags: [r.supplement ? "supplement" : (r.pillar ?? "foundations")], isLocked: false, coverUrl: nil))
        }
        raw.access = .open
        raw.priorityTrackIds = ["showcase-track-0"]
        raw.plan = LibraryRawPlan(id: "showcase-plan", title: objective, startDate: day(-24))
        raw.planObjectives = ["Steady energy from morning to evening"]
        return raw
    }

    // MARK: Messages — a question, the practitioner's answer, two resources sent with it (one opened)

    /// The practice's two real people by name and title; no photo (the showcase has no network and bundles none), so the initials show.
    static func careTeam() -> [CareMember] {
        [CareMember(userId: "showcase-team-1", name: "Thomas Convent", firstName: "Thomas", title: "Coach", titleFr: "Coach", isPrimary: true),
         CareMember(userId: "showcase-team-2", name: "Alessandra Ginsburg", firstName: "Alessandra", title: "Nutrition expert", titleFr: "Experte en nutrition")]
    }

    static let replyMessageId = "showcase-msg-reply"

    static func messages() -> [PatientMessage] {
        let thread = [
            PatientMessage(id: "showcase-msg-1", mine: true, text: "I keep crashing after lunch around 3 pm, even on days I sleep well. Is it what I eat at lunch?",
                           createdAt: at(-1, 14, 10), unread: false, context: nil),
            PatientMessage(id: replyMessageId, mine: false,
                           text: "Good question, and a common pattern. Two things to try this week: a short walk right after lunch, and a lunch that holds you (half vegetables, a palm of protein, a quarter complex carbs). I've put two resources in your library that show exactly how.",
                           createdAt: at(-1, 16, 25), unread: false, context: nil),
            PatientMessage(id: "showcase-msg-3", mine: true, text: "Thank you! Starting tomorrow.", createdAt: at(-1, 18, 2), unread: false, context: nil),
        ]
        return MessagingLogic.attach(messageResources(), to: thread)
    }

    static func messageResources() -> [MessageResource] {
        [
            MessageResource(id: "showcase-res-1", messageId: replyMessageId, slug: "showcase-post-meal-walking", title: "Post-Meal Walking", kind: .action,
                            createdAt: at(-1, 16, 25), openedAt: at(-1, 18, 0)),
            MessageResource(id: "showcase-res-2", messageId: replyMessageId, slug: "showcase-breathing-exercises", title: "A lunch that holds you", kind: .resource,
                            createdAt: at(-1, 16, 26), openedAt: nil),
        ]
    }

    static let personalTrackId = "5a0c0000-0000-4000-8000-0000000000a1"

    /// A personal mini track sent with the reply: a named track, the practice's own message, two articles (the first already
    /// opened) and an action card, so the page shows a done, a current and an upcoming step.
    static func personalTracks() -> [PersonalTrack] {
        [PersonalTrack(
            id: personalTrackId, title: "Your afternoon energy",
            intro: "Marie, here is what I would try first.\nTwo small things, in this order. We will look at how it went when we speak next.",
            createdAt: at(-1, 16, 25), originMessageId: replyMessageId,
            items: [
                PersonalTrackItem(position: 1, kind: .article("showcase-post-meal-walking")),   // opened in the sample: shows a done step
                PersonalTrackItem(position: 2, kind: .article("showcase-breathing-exercises")),   // the current step
                PersonalTrackItem(position: 3, kind: .action(breathCardId)),
            ])]
    }

    static func libraryItem(slug: String) -> LibraryGetRow? {
        let title = libraryRaw().list.first { $0.slug == slug }?.title ?? "Listening to your body, week by week"
        return LibraryGetRow(title: title, tags: ["intestin"], bodyMd: LibraryDemo.readerBody, locked: false)
    }
}
#endif
