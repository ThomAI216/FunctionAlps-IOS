#if DEBUG
import SwiftUI

/// The members-showcase screenshots (owner, 2026-10-02): the app, signed in as a SAMPLE member ("Marie", three
/// weeks of check-ins and meals, an energy / focus / sleep plan), opened straight on one screen. Debug builds only — the
/// whole folder is compiled out of Release, so TestFlight and the App Store never contain it — and it reads no
/// network data: `ShowcaseBackend` answers every call from the samples below. Nothing here is a real person.
///
/// Launched by the `Screenshots` workflow: `-FAShowcase <screen>` (see `Screen`).
enum Showcase {
    enum Screen: String, CaseIterable {
        case today, todayBottom = "today-bottom", profile, checkin, checkinMood = "checkin-mood", checkinDone = "checkin-done", meal, food, trends, careplan, action, library, episode, symptoms, article, onboarding
        /// The practice's answer with resources, and the mini track they land on (2026-11-05).
        case messages, sentTrack = "sent-track", personalTrack = "personal-track"
        /// The action-card anatomy for the content brief: one complete card from the top, middle and bottom, a breathing card, the bank.
        case card, cardMiddle = "card-middle", cardBottom = "card-bottom", cardBreath = "card-breath", bank
        /// The approved pictures of the action cards (2026-12-24): the day, a card open, one being done, just ticked, an action's own page,
        /// choosing one, and the fifteen drawings.
        case actionToday = "action-today", actionOpen = "action-open", actionDoing = "action-doing", actionDone = "action-done"
        case actionLevel = "action-level", actionPick = "action-pick", actionSigns = "action-signs"
        /// The Foundation Track, screen by screen, on real content (`ShowcaseTrack`): Home on a day, a questionnaire step,
        /// a track action's card, the day's read, the approved day-7 summary.
        case track, trackQuestionnaire = "track-q", trackCard = "track-card", trackRead = "track-read", trackSummary = "track-summary"
        /// The daily functional check-in rework (owner, 2026-11-10): the sleep card, a wearable's night, the stool card,
        /// the red-flag card with the voice note, the Bristol chart open over the stool card.
        case checkinSleep = "checkin-sleep", checkinWearable = "checkin-wearable", checkinStool = "checkin-stool", checkinNote = "checkin-note", bristolChart = "bristol-chart"
        /// The moment after a validated meal ("Bon appétit"), over Home.
        case bonAppetit = "bon-appetit"
        /// "My health plan" scrolled to the goals and to the supplements (owner, 2026-11-10).
        case careplanMiddle = "careplan-middle", careplanBottom = "careplan-bottom"
        /// The Trends rework (owner-validated mockup v2, 2026-11-10): the page from its middle and its bottom, the Energy row
        /// opened in place, and the pages behind it — Sleep, Digestion, a device (Oura), the patterns the practitioner shared.
        case trendsMiddle = "trends-middle", trendsBottom = "trends-bottom", trendsEnergyOpen = "trends-energy-open", trendsStressOpen = "trends-stress-open"
        /// Supplement ticking (2026-11-13): Home's "Supplements today", one supplement's page, and Trends' "taken per day" strips.
        case supplementsHome = "supplements-home", supplementPage = "supplement-page", trendsSupplements = "trends-supplements"
        /// "Your supplements today" on the wheel; `-FAPage caffeine` with one chosen, `-FAPage checking` before anything is approved.
        case supplementWheel = "supplement-wheel"
        /// Home at the supplements' card, when a moment is near.
        case homeSupplements = "home-supplements"
        case trendsStress = "trends-stress", trendsStressDays = "trends-stress-days", trendsSleep = "trends-sleep", trendsDigestion = "trends-digestion", trendsDevice = "trends-device", trendsPatterns = "trends-patterns"
        /// The signal explanations (owner, 2026-11-11): "About energy" from its top and scrolled to the plate and the actions,
        /// "About sleep", "About digestion", "About stress", the influences and the map of connections, and the score's page.
        case signalAboutEnergy = "signal-about-energy", signalAboutEnergyBottom = "signal-about-energy-bottom"
        case signalAboutEnergyMiddle = "signal-about-energy-middle", signalAboutStressMiddle = "signal-about-stress-middle"
        case signalAboutSleep = "signal-about-sleep", signalAboutDigestion = "signal-about-digestion"
        case signalAboutStress = "signal-about-stress", signalAboutScore = "signal-about-score"
        /// The score's six signals, and an explanation's related reading (2026-12-23).
        case signalAboutScoreSix = "signal-about-score-six", signalAboutReading = "signal-about-reading"
        /// The new Library (2026-11-10): the soft-lock sheet, search results, a read with Practice it, a video in the app's player.
        /// (`library` itself is its home.)
        case libraryLocked = "library-locked", librarySearch = "library-search", libraryRead = "library-read", libraryWatch = "library-watch"
        /// Inside a track: its lessons as a path (approved mockup "Library", 2026-12-23).
        case libraryTrack = "library-track"
        /// The habit screens (2026-11-10): the track's actions of the day, a habit's page with a streak, a page on its first day.
        case habits, habitPage = "habit-page", habitFirst = "habit-first"
        /// The new MORNING check-in (owner-validated 2026-11-12): the top (sleep + "Feeling for the day"), the bottom (reveal row,
        /// the note, the yesterday prompt) and the two old end screens.
        /// The check-in on Home's ground at three hours (owner, 2026-12-23): dawn, the open cards at noon, the day's one at night.
        case checkinDawn = "checkin-dawn", checkinNoon = "checkin-noon", checkinNight = "checkin-night"
        case morningTop = "morning-top", morningBottom = "morning-bottom", morningYesterday = "morning-yesterday"
        /// The morning told to Orbi (2026-12-23): he offers it, the cards arrive while the member talks, and the end.
        case talkOffer = "talk-offer", talkLive = "talk-live", talkOver = "talk-over"
        case morningEndGreen = "morning-end-green", morningEndLowEnergy = "morning-end-lowenergy"
        /// Today's focus (owner-approved matrix, 2026-11-12): Home's card on P1 · P5 (with the practitioner line) · G1, the habit-choice
        /// sheet, an action opened from it (the two focus buttons), the kickoff morning routine (first step, finish) and the evening follow-up.
        case focusP1 = "focus-p1", focusP5 = "focus-p5", focusG1 = "focus-g1", focusSheet = "focus-sheet", focusAction = "focus-action"
        case focusKickoff = "focus-kickoff", focusKickoffDone = "focus-kickoff-done", focusEvening = "focus-evening"
        /// The page the morning check-in opens once saved (owner, 2026-11-13), on P1 and on P5.
        case focusPageP1 = "focus-page-p1", focusPageP5 = "focus-page-p5"
        /// Home's "During the day" list with the green "Kickoff morning routine" row (owner, 2026-11-13): not done, and done.
        case focusHome = "focus-home", focusHomeDone = "focus-home-done"
        /// The same row past its deadline (Missed), finished after it (Done late), and a Foundation Track member's Home with it.
        /// The editorial Home (2026-12-22) at midday, before a workout and in the evening; the quick check-in; the two workout pages.
        case homeMidday = "home-midday", homeTraining = "home-training", homeEvening = "home-evening", homeEveningBottom = "home-evening-bottom"
        /// The Home Screen's widgets at their real sizes (`-FAPage small|medium|medium-2|large|large-2|large-3|lock`), and what they open in the app.
        case widgets, orbiAsk = "orbi-ask", orbiSupplements = "orbi-supplements"
        /// Home at its food: the next planned meal at midday and in the evening, and the scan for a member without a plan.
        case homeRecipe = "home-recipe", homeRecipeEvening = "home-recipe-evening", homeScan = "home-scan"
        /// Home at its day card in the morning, the whole card in view.
        case homeDay = "home-day"
        /// Home on the ground of the hour (`LivingPage`): dawn, noon, early evening, night. `-FAPage 1` and on for the page further down.
        case homeDawn = "home-dawn", homeNoon = "home-noon", homeDusk = "home-dusk", homeNight = "home-night"
        /// The two other colours of the day, copper at eight and green in the afternoon: the bar's white names on them.
        case homeCopper = "home-copper", homeGreen = "home-green"
        /// Home's end before any answer: the squares wait in grey, by day and in the evening.
        case homeWaiting = "home-waiting", homeWaitingEvening = "home-waiting-evening"
        case feel, feelEvening = "feel-evening", workoutPage = "workout-page", workoutVideo = "workout-video"
        /// The workout page at its close-ups, and the page after a workout: the questions, then saved.
        case movementLab = "movement-lab", movementReview = "movement-review"
        case workoutAreas = "workout-areas", workoutDone = "workout-done", workoutSaved = "workout-saved"
        /// The workout library: its page, the same scrolled to the cards below, and its place in the Library tab.
        case workouts, workoutsMore = "workouts-more", libraryWorkouts = "library-workouts"
        case focusHomeMissed = "focus-home-missed", focusHomeLate = "focus-home-late", focusTrackHome = "focus-track-home"
        // The food pages in Home's language (2026-12-22): the tab's three sections, "Tell me what you ate", the macro, micro and target pages, the coach.
        case foodToday = "food-today", foodBottom = "food-bottom", foodRecent = "food-recent", foodRecentOpen = "food-recent-open", foodSupplements = "food-supplements", foodDrinks = "food-drinks", foodPlan = "food-plan", foodGroceries = "food-groceries", foodDescribe = "food-describe"
        case macros, macrosCurve = "macros-curve", macrosQuality = "macros-quality", macrosBottom = "macros-bottom", macrosNutrients = "macros-nutrients", macroProtein = "macro-protein", macroProteinBottom = "macro-protein-bottom", nutritionTargets = "nutrition-targets", nutritionTargetsBottom = "nutrition-targets-bottom"
        case micros, microsBottom = "micros-bottom", microVitamins = "micro-vitamins", microMinerals = "micro-minerals", microVitaminD = "micro-vitamin-d", microMagnesium = "micro-magnesium", microOmega = "micro-omega"
        case coach
        /// Orbi everywhere (docs/orbi.md): the opening, a meal, a change of the day, the ache form, what he offers, the choice about Claude.
        case orbiEmpty = "orbi-empty", orbiCards = "orbi-cards", orbiPlan = "orbi-plan", orbiAche = "orbi-ache", orbiOffers = "orbi-offers", orbiChoice = "orbi-choice"
        /// The words as they come, the recap of a stretch, a photo and what he sees, a menu, recipes from the kitchen, the shorter workout, an answer.
        case orbiListening = "orbi-listening", orbiRecap = "orbi-recap", orbiPhoto = "orbi-photo", orbiMenu = "orbi-menu", orbiKitchen = "orbi-kitchen"
        case orbiWorkout = "orbi-workout", orbiAnswer = "orbi-answer"
        /// Cards while they talk; a workout told, with its exercises; what he knows; a letter; days, money, pantry and list; the last 24 hours.
        case orbiCheckin = "orbi-checkin", orbiTold = "orbi-told", orbiKnows = "orbi-knows", orbiMessage = "orbi-message", orbiDays = "orbi-days", orbiHistory = "orbi-history"
        /// A shopping list to look over, and what is left to buy.
        case orbiShopping = "orbi-shopping", orbiShoppingLeft = "orbi-shopping-left"
        /// He asks before he proposes; the one thing; it is open and he waits beside it; an article read here.
        case orbiQuestion = "orbi-question", orbiPlay = "orbi-play", orbiInside = "orbi-inside", orbiCooking = "orbi-cooking", orbiReading = "orbi-reading"
        /// He listens inside the conversation; and they scrolled away meanwhile.
        case orbiVoice = "orbi-voice", orbiAway = "orbi-away"
        /// The question he opens with, coming back to what was begun, the next one of three, and the end of it.
        case orbiCoach = "orbi-coach", orbiCoachFollow = "orbi-coach-follow", orbiCoachNext = "orbi-coach-next", orbiCoachEnd = "orbi-coach-end"
        /// Orbi's globe in its four modes, by day and in the evening.
        case orbiGlobe = "orbi-globe"
        /// The app's opening stopped at a second (`-FAOpenAt 3.2`), its kind by `-FAPage light|back|crossing`, its hour by `-FAHour 8`; the sign-in
        /// page (`-FAPage login|signup`); and a change of tab half-way.
        case opening, signIn = "sign-in", tabChange = "tab-change"
        /// The entrance of the private beta: `-FAPage door|code|demo0…demo3`, and the discovery: `-FAPage 0…7`.
        case entrance, discovery
        /// "Food that fits your life" (2026-12-22): one scene, the page named by `-FAPage <page>` (`life/day`, `micros`, `recipe/<id>` …), its end with `-FABottom 1`.
        case nutritionPage = "nutrition-page"
        /// A film of the food pages, standing still on its middle beat, over its page: `-FAPage protein` (an `ExplainFilm`).
        case foodFilm = "food-film"
        /// The end of Trends, where its ground is at its lightest under the devices; "Your meals", then a score's page and its science over it; the score by `-FAPage plants|fat|carbs`, the page's end with `-FABottom 1`.
        case trendsEnd = "trends-end"
        case trendsMeals = "trends-meals", scorePage = "score-page", scoreScience = "score-science"
        /// A meal logged with words, drawn; its "How did it go?" with its cards open; its digestion; its nutrients (2026-12-23).
        case mealDrawn = "meal-drawn", mealQuality = "meal-quality", mealFelt = "meal-felt", mealDigestion = "meal-digestion", mealNutrients = "meal-nutrients"
    }

    static var entrancePlace: EntranceView.Place {
        switch nutritionPage {
        case "code": .code
        case let page? where page.hasPrefix("demo"): .demo(Int(page.dropFirst(4)) ?? 0)
        default: .door
        }
    }

    /// The screen asked for on the command line, nil in every normal launch.
    static let screen: Screen? = {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-FAShowcase"), i + 1 < args.count else { return nil }
        return Screen(rawValue: args[i + 1])
    }()

    static var isOn: Bool { screen != nil }

    private static func argument(_ name: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: name), i + 1 < args.count else { return nil }
        return args[i + 1]
    }

    static let nutritionPage: String? = argument("-FAPage")
    static let openingMoment: Double? = argument("-FAOpenAt").flatMap(Double.init)
    /// `signal-about-energy-middle` with `-FAPage mood`: that signal's influences; `mood-3`: from its fourth card; `mood-feels`: what it feels like.
    static var aboutPage: (signal: String, card: Int, feels: Bool) {
        let parts = (nutritionPage ?? "energy").split(separator: "-").map(String.init)
        return (parts.first ?? "energy", parts.count > 1 ? Int(parts[1]) ?? 0 : 0, parts.last == "feels")
    }

    /// A plain page shown from further down, for `-FABottom 1`.
    static func anchor(_ y: CGFloat) -> UnitPoint? { screen == .nutritionPage && argument("-FABottom") != nil ? UnitPoint(x: 0.5, y: y) : nil }

    /// Home scrolled to its check-in card.
    static var showsHomeCheckin: Bool { homeClock != nil && argument("-FABottom") != nil }

    /// The family that opens by itself in the nutrients card (`-FAPage amino_acid`), on the pages whose scene does not name a page of its own.
    static var nutrientFamily: NutrientFamily? {
        guard screen == .mealNutrients || screen == .macrosNutrients else { return nil }
        return nutritionPage.flatMap(NutrientFamily.init(pageKey:))
    }

    /// The minute of the day the widgets pretend it is, for the shots of the simulator's own Home Screen.
    static let widgetMinute: Int? = argument("-FAWidgetMinute").flatMap(Int.init)

    static var film: ExplainFilm? { screen == .foodFilm ? ExplainFilm(rawValue: nutritionPage ?? "protein") : nil }

    /// The food score whose page opens by itself, for its two scenes.
    static var scoreKind: MealScoreKind? {
        guard screen == .scorePage || screen == .scoreScience else { return nil }
        switch nutritionPage {
        case "fat": return .inflammation
        case "carbs": return .glycemic
        default: return .digestion
        }
    }

    /// The lower half of a `FuelScene` page, for `-FABottom 1`.
    @MainActor
    static func scrollScene(_ proxy: ScrollViewProxy) async {
        guard screen == .nutritionPage || screen == .scorePage, argument("-FABottom") != nil else { return }
        try? await Task.sleep(for: .seconds(2))
        proxy.scrollTo(FuelSceneAnchor.bottom, anchor: .bottom)
    }

    /// The hour Home and the Food tab are drawn for; nil = the phone's.
    static var homeHour: Int? {
        switch screen {
        case .checkinDawn: 6
        case .homeDay: 8
        case .opening, .signIn, .tabChange: homeClock.map { clock in Int(clock) }
        case .supplementWheel: 14
        case .actionToday, .actionOpen, .actionDoing, .actionDone: 13
        case .checkinNoon, .homeMidday, .homeRecipe, .homeScan, .homeSupplements, .food, .foodToday, .foodBottom, .foodRecent, .foodRecentOpen: 12
        case .homeTraining, .macrosCurve: 17
        case .homeDawn, .homeCopper, .homeNoon, .homeGreen, .homeDusk, .homeNight: homeClock.map { clock in Int(clock) }
        case .homeEvening, .homeEveningBottom, .homeRecipeEvening, .homeWaitingEvening, .feelEvening: 20
        case .checkinNight: 22
        // Orbi on Home's ground: light by day, the evening, the stars.
        case .orbiCheckin, .orbiRecap: 9
        case .orbiEmpty, .orbiListening, .orbiCards: 11
        case .orbiAnswer, .orbiWorkout, .orbiOffers, .orbiDays, .orbiReading, .orbiVoice, .orbiCoach, .orbiCoachNext: 15
        case .orbiPhoto, .orbiMenu, .orbiKitchen, .orbiAche, .orbiPlan, .orbiShopping, .orbiCooking: 19
        case .orbiTold, .orbiKnows, .orbiMessage, .orbiHistory, .orbiShoppingLeft, .orbiQuestion, .orbiPlay, .orbiInside, .orbiAway, .orbiCoachFollow, .orbiCoachEnd: 21
        default: nil
        }
    }

    /// The same with its minutes, for what follows the light: 24 hours in decimals.
    static var homeClock: Double? {
        switch screen {
        case .homeDawn: 6.5
        case .homeCopper: 8
        case .homeNoon: 12.5
        case .homeGreen: 16
        case .homeDusk: 18.6
        case .homeNight: 21.6
        case .opening, .signIn, .tabChange: argument("-FAHour").flatMap(Double.init) ?? 8
        default: homeHour.map { hour in Double(hour) }
        }
    }

    /// The scenes that show a day with the feeling answered.
    static var hasFeeling: Bool {
        if nutritionPage == "due" { return false }   // a morning nobody has told yet
        return switch screen {
        case .homeMidday, .homeTraining, .homeEvening, .homeEveningBottom, .homeRecipe, .homeRecipeEvening, .homeScan, .homeDay, .homeSupplements, .feel, .feelEvening, .todayBottom,
             .homeDawn, .homeCopper, .homeNoon, .homeGreen, .homeDusk, .homeNight,
             .actionToday, .actionOpen, .actionDoing, .actionDone: true
        default: false
        }
    }

    /// The two "check-in in progress" shots (Energy & focus, then the whole Mood card): the same filled-in evening.
    static var isCheckinInProgress: Bool {
        switch screen {
        case .checkin, .checkinMood, .checkinSleep, .checkinWearable, .checkinStool, .checkinNote, .bristolChart, .checkinNight: true
        default: false
        }
    }

    /// The recent meals, small and with the first one unfolded.
    static var isRecentMeals: Bool { screen == .foodRecent || screen == .foodRecentOpen }
    static var opensMeal: Bool { screen == .foodRecentOpen }

    static var isOrbiShot: Bool {
        switch screen {
        case .orbiEmpty, .orbiCards, .orbiPlan, .orbiAche, .orbiOffers, .orbiChoice, .orbiListening, .orbiRecap, .orbiPhoto, .orbiMenu, .orbiKitchen, .orbiWorkout, .orbiAnswer,
             .orbiCheckin, .orbiTold, .orbiKnows, .orbiMessage, .orbiDays, .orbiHistory, .orbiShopping, .orbiShoppingLeft,
             .orbiQuestion, .orbiPlay, .orbiInside, .orbiCooking, .orbiReading, .orbiVoice, .orbiAway, .orbiCoach, .orbiCoachFollow, .orbiCoachNext, .orbiCoachEnd: true
        default: false
        }
    }

    static var isTalkShot: Bool { screen == .talkOffer || screen == .talkLive || screen == .talkOver }

    /// The three morning check-in shots (a first morning, answers in progress).
    static var isMorningShot: Bool {
        switch screen {
        case .morningTop, .morningBottom, .morningYesterday, .checkinDawn, .checkinNoon: true
        default: false
        }
    }

    /// The old end-screen shots (`MorningEndView`, no longer shown after the check-in since 2026-11-13) draw it over the app (`FunctionAlpsApp`).
    static var morningEndRule: MorningRule? {
        switch screen {
        case .morningEndGreen: MorningRules.rule(mood: 82, energy: 74, motivation: 76)
        case .morningEndLowEnergy: MorningRules.rule(mood: 82, energy: 28, motivation: 76)
        default: nil
        }
    }

    /// The Trends screenshots: the sample member also has an Oura ring, 35 days of check-ins and two validated patterns.
    static var isTrends: Bool {
        switch screen {
        case .trends, .trendsMiddle, .trendsBottom, .trendsEnergyOpen, .trendsStressOpen, .trendsStress, .trendsStressDays, .trendsSupplements, .trendsSleep, .trendsDigestion, .trendsDevice, .trendsPatterns, .trendsEnd,
             .trendsMeals, .scorePage, .scoreScience,
             .signalAboutEnergy, .signalAboutEnergyBottom, .signalAboutSleep, .signalAboutDigestion,
             .signalAboutEnergyMiddle, .signalAboutStress, .signalAboutStressMiddle, .signalAboutScore,
             .signalAboutScoreSix, .signalAboutReading: true
        default: false
        }
    }

    /// The daily check-in shots whose digestion is filled in (the stool card, the note, the chart).
    static var isDigestionShot: Bool { screen == .checkinStool || screen == .checkinNote || screen == .bristolChart }

    /// Scrolls a screen to the part the screenshot frames (there is no finger in the simulator): only for `on`.
    @MainActor
    static func scroll(_ proxy: ScrollViewProxy, to id: String, on target: Screen, anchor: UnitPoint = .top) async {
        // Today's meals and the food scores stand just above the plates, so they borrow their scroll.
        let toMeals = screen == .trendsMeals && target == .trendsBottom
        guard screen == target || toMeals else { return }
        try? await Task.sleep(for: .seconds(1.5))
        proxy.scrollTo(toMeals ? "trends.meals" : id, anchor: anchor)
    }

    /// Where the app opens — the same `functionalps://` links notifications use.
    static var route: URL? {
        guard let screen else { return nil }
        let link: String = switch screen {
        case .track where nutritionPage == "day" || nutritionPage == "path": "functionalps://foundation/\(nutritionPage ?? "")"
        case .today, .todayBottom, .checkinDone, .onboarding, .track, .trackQuestionnaire, .bonAppetit,
             .morningEndGreen, .morningEndLowEnergy, .homeMidday, .homeTraining, .homeEvening, .homeEveningBottom, .homeRecipe, .homeRecipeEvening, .homeScan, .homeDay, .homeDawn, .homeCopper, .homeNoon, .homeGreen, .homeDusk, .homeNight, .homeWaiting, .homeWaitingEvening, .entrance, .discovery, .homeSupplements, .supplementWheel, .widgets, .orbiGlobe, .opening, .signIn, .tabChange, .actionSigns: "functionalps://home"
        case .orbiAsk, .orbiEmpty, .orbiCards, .orbiPlan, .orbiAche, .orbiOffers, .orbiChoice, .orbiListening, .orbiRecap, .orbiPhoto, .orbiMenu, .orbiKitchen, .orbiWorkout,
             .orbiAnswer, .orbiCheckin, .orbiTold, .orbiKnows, .orbiMessage, .orbiDays, .orbiHistory, .orbiShopping, .orbiShoppingLeft,
             .orbiQuestion, .orbiPlay, .orbiInside, .orbiCooking, .orbiReading, .orbiVoice, .orbiAway, .orbiCoach, .orbiCoachFollow, .orbiCoachNext, .orbiCoachEnd: "functionalps://orbi"
        case .orbiSupplements: "functionalps://orbi/supplements/morning"
        case .focusAction: "functionalps://focus/card/\(ShowcaseFocus.actionCardId)"
        case .focusKickoff, .focusKickoffDone: "functionalps://focus/kickoff"
        // Today's focus lives on its own page now (Home no longer carries the card): the page, and the habit-choice sheet over it.
        case .focusPageP1, .focusPageP5, .focusP1, .focusP5, .focusG1, .focusSheet: "functionalps://focus/today"
        case .focusEvening: "functionalps://checkin/evening"
        case .morningTop, .morningBottom, .morningYesterday, .checkinDawn, .checkinNoon, .talkOffer, .talkLive, .talkOver: "functionalps://checkin/morning"
        case .habitPage, .habitFirst: "functionalps://habit/\(ShowcaseHabits.pageKey)"
        case .trackCard: "functionalps://foundation/card/\(ShowcaseTrack.cardId)/\(ShowcaseTrack.face)"
        case .trackRead: "functionalps://foundation/read/\(ShowcaseTrack.slug)"
        case .trackSummary: "functionalps://foundation/summary"
        case .profile: "functionalps://profile"
        case .checkin, .checkinMood, .checkinSleep, .checkinWearable, .checkinStool, .checkinNote, .bristolChart, .checkinNight: "functionalps://checkin/evening"
        case .meal: "functionalps://meal/\(ShowcaseData.heroMealId)"
        case .food, .foodToday, .foodBottom, .foodRecent, .foodRecentOpen, .foodSupplements, .foodDrinks, .foodPlan, .foodGroceries, .foodDescribe: "functionalps://food"
        case .mealDrawn, .mealQuality, .mealDigestion, .mealNutrients: "functionalps://meal/\(ShowcaseData.drawnMealId)"
        case .mealFelt: "functionalps://meal/\(ShowcaseData.drawnMealId)?rate=1"
        case .macros, .macrosCurve, .macrosQuality, .macrosBottom, .macrosNutrients: "functionalps://nutrition/macros"
        case .macroProtein, .macroProteinBottom: "functionalps://nutrition/macro/protein"
        case .nutritionTargets, .nutritionTargetsBottom: "functionalps://nutrition/targets"
        case .micros, .microsBottom: "functionalps://nutrition/micros"
        case .microVitamins: "functionalps://nutrition/group/vitamins"
        case .microMinerals: "functionalps://nutrition/group/minerals"
        case .microVitaminD: "functionalps://nutrition/nutrient/vitamin_d3"
        case .microMagnesium: "functionalps://nutrition/nutrient/magnesium"
        case .microOmega: "functionalps://nutrition/nutrient/dha"
        case .coach: "functionalps://nutrition/coach/protein"
        case .nutritionPage: nutritionPage?.hasPrefix("supplements") == true || nutritionPage == "guide" || ["profile", "help", "documents", "notifications", "messages"].contains(nutritionPage) ? "functionalps://\(nutritionPage ?? "")" : "functionalps://nutrition/\(nutritionPage ?? "life")"
        case .foodFilm:
            switch film {
            case .foodDay: "functionalps://food"
            case .carbs: "functionalps://nutrition/macro/carbs"
            case .fats: "functionalps://nutrition/macro/fat"
            case .fibre: "functionalps://nutrition/macro/fibre"
            case .micros: "functionalps://nutrition/micros"
            case .today: "functionalps://nutrition/macros"
            default: "functionalps://nutrition/macro/protein"
            }
        case .trends, .trendsMiddle, .trendsBottom, .trendsEnergyOpen, .trendsStressOpen, .trendsSupplements, .trendsMeals, .trendsEnd, .scorePage, .scoreScience: "functionalps://trends"
        case .actionLevel: "functionalps://action/\(ShowcaseActions.levelHabitId)"
        case .actionPick: "functionalps://bank"
        case .supplementsHome, .actionToday, .actionOpen, .actionDoing, .actionDone, .habits, .focusHome, .focusHomeDone, .focusHomeMissed, .focusHomeLate, .focusTrackHome: "functionalps://actions"
        case .feel, .feelEvening: "functionalps://checkin/feel"
        case .movementLab, .movementReview: "functionalps://movement"
        case .workoutPage: "functionalps://training/\(ShowcaseTraining.sessionId)"
        case .workoutVideo, .workoutAreas, .workoutDone, .workoutSaved: "functionalps://training/\(ShowcaseTraining.videoId)"
        case .supplementPage: "functionalps://supplement/\(ShowcaseData.supplementPageId)"
        case .trendsStress, .trendsStressDays: "functionalps://trends/signal/stress"
        case .trendsSleep: "functionalps://trends/signal/sleep"
        case .trendsDigestion: "functionalps://trends/signal/digestion"
        case .trendsDevice: "functionalps://trends/device/\(ShowcaseData.trendsDeviceKey)"
        case .trendsPatterns: "functionalps://trends/patterns"
        case .signalAboutEnergyMiddle: "functionalps://trends/about/\(aboutPage.signal)"
        case .signalAboutEnergy, .signalAboutEnergyBottom: "functionalps://trends/about/energy"
        case .signalAboutSleep: "functionalps://trends/about/sleep"
        case .signalAboutDigestion: "functionalps://trends/about/digestion"
        case .signalAboutStress, .signalAboutStressMiddle: "functionalps://trends/about/stress"
        case .signalAboutScore, .signalAboutScoreSix: "functionalps://trends/about/score"
        case .signalAboutReading: "functionalps://trends/about/energy"
        case .careplan, .careplanMiddle, .careplanBottom: "functionalps://careplan"
        case .action: "functionalps://action/\(ShowcaseData.actionHabitId)"
        case .card, .cardMiddle, .cardBottom: "functionalps://action/\(ShowcaseData.anatomyHabitId)"
        case .cardBreath: "functionalps://bank/\(ShowcaseData.breathCardId)"
        case .bank: "functionalps://bank"
        case .library, .libraryLocked, .librarySearch, .libraryWorkouts: "functionalps://library"
        case .workouts, .workoutsMore: "functionalps://library/workouts"
        case .libraryRead: "functionalps://library/\(ShowcaseLibrary.readSlug)"
        case .libraryWatch: "functionalps://library/watch"
        case .libraryTrack: "functionalps://library/\(ShowcaseLibrary.trackSlug)"
        case .messages: "functionalps://messages"
        case .sentTrack: "functionalps://library/sent"
        case .personalTrack: "functionalps://library/track/\(ShowcaseData.personalTrackId)"
        case .episode: "functionalps://library/show/\(ShowcaseData.showEpisodeSlug)"
        case .symptoms: "functionalps://checkin/gut"
        case .article: "functionalps://library/\(ShowcaseData.articleSlug)"
        }
        return URL(string: link)
    }
}
#endif
