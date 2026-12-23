import Foundation
import Testing
@testable import FunctionAlps

@Suite("The page of a meal: shares, digestion, nutrients, answers")
struct MealPageTests {
    private let noon = Date(timeIntervalSince1970: 1_780_000_000)

    private func meal(_ id: String, daysAgo: Double = 0, protein: Double? = 30, carbs: Double? = 70, fat: Double? = 20, micros: [String: Double] = [:]) -> MealLog {
        MealLog(id: id, loggedAt: noon.addingTimeInterval(-daysAgo * 86400), analysisStatus: .complete, totalCalories: 580, totalProteinG: protein, totalCarbsG: carbs, totalFatG: fat,
                items: [MealItem(name: "Bowl", kcal: 580)], micros: micros)
    }

    private func profile(protein: Int?) -> MemberProfile {
        MemberProfile(sex: nil, age: nil, heightCm: nil, weightKg: nil, activityLevel: nil, healthGoals: [], currentComplaints: [], dietaryPattern: nil,
                      targetCalories: nil, targetProteinG: protein, targetCarbsG: nil, targetFatG: nil, goalMode: nil, onboardingCompletedAt: nil, locale: nil)
    }

    // MARK: Shares

    @Test("A share needs a value and a target: neither is ever drawn as zero")
    func shares() {
        let known = MealShare.of(meal("a"), profile: profile(protein: 120))
        #expect(known.map(\.part) == [.protein, .carbs, .fats, .fibre, .micros])
        #expect(known[0].value == 30 && known[0].share == 0.25)
        #expect(known[1].value == 70 && known[1].share == nil)
        let blank = MealShare.of(meal("b", protein: nil), profile: profile(protein: 120))
        #expect(blank[0].value == nil && blank[0].share == nil)
        #expect(MealShare.share(20, 0) == nil)
    }

    // MARK: Digestion

    private func digestion(_ change: (String, String)? = nil) throws -> MealDigestionProfile {
        var text = """
        {"estimated": true, "basis": "meal_totals", "hours": {"from": 2.5, "to": 4.5}, "drawn_minutes": 210, "step_minutes": 15,
         "digestion": [1, 0.5, 0], "curves": {"protein": [0, 0.2, 0.1], "carbs": [0, 1, 0.5], "fat": [0, 0.1, 0.05]},
         "grams": {"protein": 17, "carbs": 200, "fat": 28}, "reasons": [{"key": "large_meal", "value": 900, "unit": "kcal"}, {"key": "new_one", "value": 1, "unit": "g"}],
         "possible_dip": {"from_minutes": 30, "to_minutes": 180},
         "own": {"meals": 9, "energy": {"answered": 6, "steady": 5, "low": 1, "sleepy": 0}, "digestion": null}}
        """
        if let change { text = text.replacingOccurrences(of: change.0, with: change.1) }
        return try JSON.decode(MealDigestionProfile.self, from: Data(text.utf8))
    }

    @Test("The server's profile: the range to say, the lists to draw, own answers only where counted")
    func profileDecoding() throws {
        let profile = try digestion()
        #expect(profile.from == 2.5 && profile.to == 4.5 && profile.drawnMinutes == 210 && !profile.partial)
        #expect(profile.carbs == [0, 1, 0.5] && profile.digestion.count == 3 && profile.grams == .init(protein: 17, carbs: 200, fat: 28))
        #expect(profile.asksAboutDip && profile.own == [.init(part: .energy, times: 5, of: 6)])
        #expect(profile.reasons.map(MealDigestionCopy.reason).compactMap { $0 }.count == 1)
    }

    @Test("Odd extras are left out; without its curves there is no profile")
    func profileTolerance() throws {
        let quiet = try digestion((#""possible_dip": {"from_minutes": 30, "to_minutes": 180}"#, #""possible_dip": null"#))
        #expect(!quiet.asksAboutDip)
        #expect(try digestion((#""reasons": ["#, #""reasons_later": ["#)).reasons.isEmpty)
        #expect(try digestion((#""answered": 6"#, #""answered": "six""#)).own.isEmpty)
        #expect(try digestion((#""basis": "meal_totals""#, #""basis": "meal_totals_partial""#)).partial)
        #expect(throws: (any Error).self) { try digestion((#""digestion": [1, 0.5, 0]"#, #""digestion": []"#)) }
        #expect(throws: (any Error).self) { try digestion((#""hours": {"from""#, #""hours": {"start""#)) }
    }

    // MARK: Nutrients

    private func row(_ key: String, _ state: MealNutrients.ValueState, _ percent: Int? = nil) -> MealNutrients.Row {
        MealNutrients.Row(key: key, name: key, unit: "mg", state: state, partial: false, percentOfReference: percent)
    }

    @Test("A family shows first what the meal is rich in, one tile per page, and names what is not known")
    func cards() {
        let rows = [row("a", .value(1), 10), row("b", .value(0), 0), row("c", .value(3), 60), row("c2", .value(3), 50), row("d", .noData), row("e", .traces), row("f", .value(2)), row("fine", .value(9), 90)]
        let pages = ["a": "a", "b": "b", "c": "c", "c2": "c", "d": "d", "e": "e", "f": "f"]
        let card = MealNutrientCard(MealNutrients.Section(group: .vitamins, rows: rows), page: { pages[$0] })
        #expect(card.lead.map(\.key) == ["c", "a", "f"])
        #expect(card.more.map(\.key) == ["b", "c2", "e", "fine"])
        #expect(card.missing == ["d"])
    }

    @Test("A family without any value is not a card")
    func quiet() {
        let split = MealNutrientCard.cards([.init(group: .minerals, rows: [row("a", .noData)]), .init(group: .vitamins, rows: [row("b", .value(1))])], page: { $0 })
        #expect(split.cards.map(\.group) == [.vitamins] && split.others.map(\.group) == [.minerals])
    }

    @Test("The food behind a nutrient: the largest part, across units, and silent when the foods explain too little")
    func source() {
        let items = [MealItem(name: "Salmon", micros: ["epa_mg": 700, "iron_mg": 1]), MealItem(name: "Beans", micros: ["iron_mg": 2, "folate_mcg": 40]), MealItem(name: "Oil")]
        #expect(MealNutrientSource.food("iron_mg", total: 3, items: items) == "Beans")
        #expect(MealNutrientSource.food("epa_g", total: 0.7, items: items) == "Salmon")
        #expect(MealNutrientSource.food("folate_dfe_mcg", total: 41, items: items) == "Beans")
        #expect(MealNutrientSource.food("iron_mg", total: 12, items: items) == nil)
        #expect(MealNutrientSource.food("zinc_mg", total: 1, items: items) == nil)
    }

    // MARK: Answers and scores

    @Test("All in all fills the headline only until digestion has its own answer")
    func overall() {
        var feedback = MealFeedback(overallRead: .good)
        #expect(feedback.hasAnswer && feedback.overall == 7 && feedback.responses == ["overall": 7])
        feedback.digestion = .off
        #expect(feedback.overall == 3 && feedback.responses == ["overall": 7, "digestion": 3])
    }

    @Test("What was saved comes back on the cards unchanged")
    func roundTrip() {
        let given = MealFeedback(energy: .good, focus: .off, digestion: .rough, energyPills: ["sleepy"], focusPills: ["foggy"], digestionPills: ["bloating", "overfull"], overallRead: .okay)
        #expect(MealFeedback(given.reaction) == given)
    }

    @Test("Every score has one short reason, the limit first when the score is low")
    func reasons() {
        let plate = MealScoring.composition(of: [
            MealItem(name: "White bread", estimatedGrams: 120, kcal: 318, proteinG: 10, carbsG: 60, fatG: 4, fiberG: 2.5), MealItem(name: "Butter", estimatedGrams: 30, kcal: 215, proteinG: 0.3, carbsG: 0, fatG: 24),
        ])
        for score in [plate.plantsFibre, plate.fatQuality, plate.carbQuality] {
            let reason = score.reason
            #expect(reason != nil && reason?.first?.isUppercase == true || reason?.first?.isNumber == true)
            if score.value < 60, let limit = score.limiting.first { #expect(reason?.lowercased() == limit.lowercased()) }
        }
    }
}
