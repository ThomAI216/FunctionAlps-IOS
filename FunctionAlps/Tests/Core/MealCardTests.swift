import Foundation
import Testing
@testable import FunctionAlps

/// The meal cards (owner, 2026-12-23): which signs a meal shows, their inks on the ground of the hour, and the words on the card.
@Suite("Meal signs: what a meal brings enough of")
struct MealSignPickerTests {
    private func profile(sex: MemberProfile.Sex = .female) -> MemberProfile {
        MemberProfile(sex: sex, age: 40, heightCm: 170, weightKg: 75, activityLevel: nil, healthGoals: [], currentComplaints: [], dietaryPattern: nil,
                      targetCalories: 2000, targetProteinG: 100, targetCarbsG: 220, targetFatG: 70, goalMode: nil, onboardingCompletedAt: nil, locale: nil)
    }

    private func meal(protein: Double? = nil, carbs: Double? = nil, fat: Double? = nil, fibre: Double? = nil, items: [MealItem] = [], scores: MealScores? = nil,
                      micros: [String: Double] = [:], status: MealLog.AnalysisStatus = .complete) -> MealLog {
        MealLog(id: "m", loggedAt: Date(timeIntervalSince1970: 0), analysisStatus: status, totalProteinG: protein, totalCarbsG: carbs, totalFatG: fat,
                totalFiberG: fibre, items: items, scores: scores, micros: micros)
    }

    @Test("Protein and fibre need a quarter of the member's own target")
    func targets() {
        #expect(MealSignPicker.signs(for: meal(protein: 25), profile: profile()) == [.protein])
        #expect(MealSignPicker.signs(for: meal(protein: 24.9), profile: profile()).isEmpty)
        // 75 kg: 30 g of fibre a day.
        #expect(MealSignPicker.signs(for: meal(fibre: 7.5), profile: profile()) == [.fibre])
        #expect(MealSignPicker.signs(for: meal(fibre: 7.4), profile: profile()).isEmpty)
        #expect(MealSignPicker.signs(for: meal(protein: 60, fibre: 20), profile: nil).isEmpty)
    }

    @Test("Omega-3 from half a gram on, plants from three different ones")
    func amounts() {
        #expect(MealSignPicker.signs(for: meal(micros: ["omega3_g": 0.5]), profile: nil) == [.omega3])
        #expect(MealSignPicker.signs(for: meal(micros: ["omega3_g": 0.49]), profile: nil).isEmpty)
        let two = [MealItem(name: "spinach"), MealItem(name: "chickpeas"), MealItem(name: "spinach")]
        #expect(MealSignPicker.signs(for: meal(items: two), profile: nil).isEmpty)
        #expect(MealSignPicker.signs(for: meal(items: two + [MealItem(name: "carrot")]), profile: nil) == [.plants])
    }

    @Test("Carbs and fats from Good baseline on, and only with something to judge")
    func quality() {
        let good = MealScores(inflammation: 60, glycemic: 60, digestion: 10)
        #expect(MealSignPicker.signs(for: meal(carbs: 40, fat: 12, scores: good), profile: nil) == [.carbs, .fats])
        #expect(MealSignPicker.signs(for: meal(carbs: 40, fat: 12, scores: MealScores(inflammation: 59, glycemic: 59, digestion: 90)), profile: nil).isEmpty)
        // The scoring answers 60 for a meal with next to no fat or carbs: that is no sign.
        #expect(MealSignPicker.signs(for: meal(carbs: 2, fat: 1, scores: good), profile: nil).isEmpty)
        #expect(MealSignPicker.signs(for: meal(scores: good), profile: nil).isEmpty)
    }

    @Test("Vitamins and minerals by their mean, antioxidants by the best of three, a missing value left out")
    func references() {
        // Folate alone at 24 %: not enough. With a full vitamin A the mean passes.
        #expect(MealSignPicker.signs(for: meal(micros: ["folate_mcg": 96]), profile: profile()).isEmpty)
        #expect(MealSignPicker.signs(for: meal(micros: ["folate_mcg": 96, "vitamin_a_mcg": 700]), profile: profile()) == [.vitamins])
        #expect(MealSignPicker.signs(for: meal(micros: ["magnesium_mg": 80]), profile: profile()) == [.minerals])
        #expect(MealSignPicker.signs(for: meal(micros: ["magnesium_mg": 80]), profile: profile(sex: .male)).isEmpty)
        // Selenium at a quarter, with the other minerals low: only the antioxidants.
        #expect(MealSignPicker.signs(for: meal(micros: ["selenium_mcg": 13.75, "calcium_mg": 10]), profile: profile()) == [.antioxidants])
    }

    @Test("The group means are the micronutrient pages' own")
    func sameAsThePages() {
        let micros: [String: Double] = ["vitamin_c_mg": 40, "folate_mcg": 90, "vitamin_e_mg": 30, "iron_mg": 4, "zinc_mg": 2, "potassium_mg": 900]
        let one = meal(micros: micros)
        let available = Set(MicroCoverage.nutrients.filter { micros[$0.field] != nil }.map(\.key))
        let groups: [(NutrientCatalog.GroupKey, MealSign)] = [(.vitamins, .vitamins), (.minerals, .minerals)]
        for (group, sign) in groups {
            let page = NutritionMath.groupCoverage(group, sex: .female, consumed: MicroCoverage.consumed(from: [one]), available: available)
            let strength = MealSignPicker.strength(of: sign, in: one, profile: profile()) ?? 0
            #expect(page == Int((strength * 25).rounded()))
        }
        let known = Set(NutrientCatalog.nutrients(in: .vitamins).filter { $0.target(sex: .female) != nil }.map(\.key))
        #expect(known == Set(MealSignPicker.vitamins))
        #expect(Set(NutrientCatalog.nutrients(in: .minerals).map(\.key)) == Set(MealSignPicker.minerals))
    }

    @Test("Four at most, the strongest first, equal ones in the family's order")
    func order() {
        let rich = meal(protein: 50, carbs: 40, fat: 12, fibre: 9, scores: MealScores(inflammation: 90, glycemic: 66, digestion: 70), micros: ["omega3_g": 2])
        // Omega-3 4×, protein 2×, fats 1.5×, fibre 1.2×; carbs 1.1× has no room left.
        #expect(MealSignPicker.signs(for: rich, profile: profile()) == [.omega3, .protein, .fats, .fibre])
        #expect(MealSignPicker.signs(for: meal(protein: 50, micros: ["omega3_g": 1]), profile: profile()) == [.protein, .omega3])
    }

    @Test("A meal that is not read, or carries nothing, shows no sign")
    func nothing() {
        #expect(MealSignPicker.signs(for: meal(), profile: profile()).isEmpty)
        #expect(MealSignPicker.signs(for: meal(protein: 60, status: .pricing), profile: profile()).isEmpty)
        #expect(MealSignPicker.signs(for: meal(protein: 60, status: .failed), profile: profile()).isEmpty)
    }
}

@Suite("Meal inks: a colour of its own, or white")
struct MealInkTests {
    private func whites(_ ground: MealGround) -> Set<MealSign> {
        Set(MealSign.allCases.filter { MealInk.on(MealInk.tint($0), ground) == MealInk.white })
    }

    @Test("The approved picture: which signs turn white on each ground")
    func approved() {
        #expect(whites(.breakfast) == [.antioxidants, .fats])
        #expect(whites(.lunch) == [.fibre, .omega3, .minerals])
        #expect(whites(.snack) == [.omega3, .carbs, .minerals])
        #expect(whites(.dinner) == [.carbs, .vitamins])
    }

    @Test("White under 3:1, white within 45 degrees, else the ink itself")
    func rule() {
        #expect(MealInk.on(SignalRGB(hex: 0x804040), .dinner) == MealInk.white)   // far in hue, too dark
        #expect(MealInk.on(SignalRGB(hex: 0xC0C0FF), .dinner) == MealInk.white)   // bright, same hue
        #expect(MealInk.on(SignalRGB(hex: 0xFFE25C), .dinner) == SignalRGB(hex: 0xFFE25C))
        #expect(abs(MealInk.contrast(MealInk.white, SignalRGB(hex: 0x000000)) - 21) < 0.001)
        #expect(abs(MealInk.hueGap(SignalRGB(hex: 0xFF0000), SignalRGB(hex: 0xFF00FF)) - 60) < 0.001)
    }

    @Test("Every ink that is left on a ground, and white itself, stands out")
    func readable() {
        for ground in MealGround.allCases {
            #expect(MealInk.contrast(MealInk.white, ground.base) >= 4.5)
            for sign in MealSign.allCases {
                #expect(MealInk.contrast(MealInk.on(MealInk.tint(sign), ground), ground.base) >= MealInk.leastContrast)
            }
        }
        for tone in [ReactionTone.positive, .mild, .strong, .neutral] {
            #expect(MealInk.contrast(MealInk.white, SignalRGB(hex: MealFeltButton.ink(tone))) >= 4.5)
        }
    }
}

@Suite("Meal card: its ground, its words, how it sat")
struct MealCardContentTests {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private func at(_ hour: Int, _ minute: Int = 0) -> Date {
        utc.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: hour, minute: minute)) ?? Date(timeIntervalSince1970: 0)
    }

    private func card(_ meal: MealLog, felt: MealFeltWord? = nil) -> MealCardContent {
        MealCardContent(meal: meal, felt: felt, profile: nil, today: "2026-12-23", calendar: utc)
    }

    @Test("The ground is the hour it was eaten")
    func ground() {
        #expect([7, 12, 16, 19, 23].map { MealGround.at(at($0), calendar: utc) } == [.breakfast, .lunch, .snack, .dinner, .dinner])
    }

    @Test("Its hour, its name; nothing to unfold before it is read")
    func words() {
        let one = card(MealLog(id: "a", loggedAt: at(16, 10), name: "Yoghurt and walnuts", totalProteinG: 14))
        #expect(one.when.hasSuffix("16:10") && one.name == "Yoghurt and walnuts" && one.ground == .snack && one.unfolds)
        #expect(one.shares.map(\.value) == [14, nil, nil, nil, nil])
        #expect(one.spoken.hasPrefix("Yoghurt and walnuts, "))
        for status in [MealLog.AnalysisStatus.queued, .identifying, .pricing, .needsInput, .failed] {
            #expect(!card(MealLog(id: "b", loggedAt: at(12), analysisStatus: status)).unfolds)
            #expect(MealCardCopy.status(status) != nil)
        }
        #expect(MealCardCopy.status(.complete) == nil)
    }

    @Test("The word is the member's first one, and its colour is that word's")
    func felt() {
        #expect(MealFeltWord(nil) == nil)
        #expect(MealFeltWord(MealReaction(overall: 8, flags: []))?.tone == .positive)
        #expect(MealFeltWord(MealReaction(overall: 5, flags: ["bloating"]))?.tone == .mild)
        #expect(MealFeltWord(MealReaction(overall: 2, flags: []))?.tone == .strong)
        let flag = MealFeltWord(MealReaction(overall: nil, flags: ["bloating"]))
        #expect(flag?.word == "Bloating" && flag?.tone == .strong)
        #expect(MealFeltButton.drawing(.positive) == .calm && MealFeltButton.drawing(.mild) == .sagging && MealFeltButton.drawing(.strong) == .tight)
    }

    @Test("Trends keeps the row behind each meal, so its card is the same")
    func trends() {
        let row = MealLog(id: "a", loggedAt: at(12), name: "Soup", micros: ["omega3_g": 1])
        let plate = TrendsEngine.foodMeal(row, reactions: ["a": MealReaction(overall: 8, flags: [])])
        #expect(plate.log == row)
        #expect(MealFeltWord(words: plate.words, tones: plate.tones)?.tone == .positive)
    }

    @Test("The five bands, by their edges")
    func bands() {
        let labels = ScoreBands.all.map(\.label)
        #expect([100, 80, 79, 60, 59, 40, 39, 20, 19, 0].map(ScoreBands.word) == [0, 0, 1, 1, 2, 2, 3, 3, 4, 4].map { labels[$0] })
    }
}
