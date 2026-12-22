import Foundation
import Testing
@testable import FunctionAlps

/// Walks the whole catalogue: every nutrient page must have something to draw, to say and to count.
@Suite("Micronutrient pages")
struct MicroPagesTests {
    private func meal(_ id: String, micros: [String: Double], items: [MealItem] = [], status: MealLog.AnalysisStatus = .complete) -> MealLog {
        MealLog(id: id, loggedAt: Date(), mealType: .lunch, name: id, analysisStatus: status, items: items, micros: micros)
    }

    // MARK: The catalogue

    @Test("Every nutrient has a drawing: a molecule or an element")
    func drawings() {
        for n in NutrientCatalog.nutrients {
            let element = NutrientCatalog.elements[n.key]
            if n.groupKey == .minerals {
                #expect(element != nil, "\(n.key) has no element tile")
            } else {
                #expect(MoleculeData.of(n.key)?.strokes.isEmpty == false, "\(n.key) has no molecule")
            }
        }
    }

    @Test("Every food source reads as an amount in the nutrient's own unit")
    func sources() {
        for n in NutrientCatalog.nutrients {
            #expect(!n.foodSources.isEmpty, "\(n.key) has no food source")
            for source in n.foodSources {
                let amount = MicroPortion.amount(source.amount, in: n.unit)
                #expect((amount ?? 0) > 0, "\(n.key): \(source.amount) cannot be read as \(n.unit)")
            }
            let portions = MicroPortion.list(n, target: n.target(sex: .female))
            #expect(portions.count == n.foodSources.count)
            #expect(portions.allSatisfy { ($0.share != nil) == (n.rdaFemale != nil) }, "\(n.key): a share needs a target")
        }
    }

    @Test("Every unit is one the app can convert, and the food data carries the nutrient in it")
    func units() {
        for n in NutrientCatalog.nutrients {
            let field = MicroCoverage.field(for: n.key)
            #expect(["g", "mg", "mcg"].contains(n.shortUnit), "\(n.key): \(n.unit)")
            #expect(MicroPresence.catalogueKeys.contains(field), "\(n.key): \(field) is not in the food data")
            #expect(MealNutrients.unit(fromKey: field) == n.shortUnit, "\(n.key): \(field) is not in \(n.shortUnit)")
        }
    }

    @Test("Every nutrient has its words in English and in French")
    func names() throws {
        let path = try #require(Bundle.main.path(forResource: "fr", ofType: "lproj"))
        let french = try #require(Bundle(path: path))
        for n in NutrientCatalog.nutrients {
            #expect(!n.name.isEmpty && !n.shortName.isEmpty && !n.tagline.isEmpty && !n.description.isEmpty, "\(n.key)")
            var keys = ["name", "tagline", "description"].map { "nutrient.\(n.key).\($0)" }
            for i in n.foodSources.indices { keys += ["nutrient.\(n.key).food.\(i)", "nutrient.\(n.key).amount.\(i)"] }
            for key in keys {
                #expect(!["", "?"].contains(french.localizedString(forKey: key, value: "?", table: nil)), "\(key) has no French")
            }
            for i in n.foodSources.indices {
                let amount = french.localizedString(forKey: "nutrient.\(n.key).amount.\(i)", value: "?", table: nil)
                #expect((MicroPortion.amount(amount, in: n.unit) ?? 0) > 0, "\(n.key): \(amount) cannot be read in French")
            }
        }
    }

    @Test("Every nutrient opens from its group and from a meal's breakdown")
    func reachable() {
        let day = MicroDay(meals: [], sex: nil)
        let listed = NutrientCatalog.GroupKey.allCases.flatMap { day.readings(in: $0).map(\.nutrient.key) }
        #expect(Set(listed) == Set(NutrientCatalog.nutrients.map(\.key)) && listed.count == NutrientCatalog.nutrients.count)
        for n in NutrientCatalog.nutrients {
            #expect(MicroKeys.nutrientKey(field: MicroCoverage.field(for: n.key)) == n.key)
        }
        // The dictionary's own names for the omegas.
        #expect(MicroKeys.nutrientKey(field: "epa_g") == "epa" && MicroKeys.nutrientKey(field: "omega3_total_g") == "omega3")
        #expect(MicroKeys.nutrientKey(field: "copper_mg") == nil)
    }

    // MARK: Reading the day

    @Test("No data is never a zero, and a real zero is not no data")
    func noData() {
        let day = MicroDay(meals: [meal("a", micros: ["magnesium_mg": 160, "iron_mg": 0])], sex: .female)
        #expect(day.reading("magnesium")?.percent == 50)
        #expect(day.reading("iron")?.percent == 0)
        #expect(day.reading("zinc")?.amount == nil && day.reading("zinc")?.percent == nil)
        #expect(day.reading("zinc")?.emptyWord == MicroWords.noData)
        #expect(day.measuredCount(.minerals) == 2)
        #expect(day.average(.vitamins) == nil)
        #expect(day.worthALook.map(\.nutrient.key) == ["iron", "magnesium"])
    }

    @Test("A nutrient without a reference keeps its amount and gets no share")
    func noReference() {
        let day = MicroDay(meals: [meal("a", micros: ["vitamin_k2_mcg": 12])], sex: nil)
        let k2 = day.reading("vitamin_k2")
        #expect(k2?.amount == 12 && k2?.percent == nil && k2?.emptyWord == MicroWords.noReference)
        #expect(day.worthALook.isEmpty)
        #expect(day.readings(in: .vitamins).last?.nutrient.key == "vitamin_k2")
    }

    @Test("The lowest measured comes first, the unmeasured last")
    func lowFirst() {
        let day = MicroDay(meals: [meal("a", micros: ["calcium_mg": 900, "zinc_mg": 1, "potassium_mg": 1300])], sex: .female)
        let keys = MicroDay.lowFirst(day.readings(in: .minerals)).map(\.nutrient.key)
        #expect(Array(keys.prefix(3)) == ["zinc", "potassium", "calcium"])
        #expect(keys.count == 8)
    }

    @Test("What brought it: the richest meal first, its richest foods named, an unfinished meal left out")
    func contributions() {
        let items = [MealItem(name: "Rice", micros: ["magnesium_mg": 20]), MealItem(name: "Spinach", micros: ["magnesium_mg": 90]), MealItem(name: "Oil")]
        let meals = [
            meal("small", micros: ["magnesium_mg": 30]), meal("big", micros: ["magnesium_mg": 110], items: items),
            meal("none", micros: ["iron_mg": 2]), meal("pricing", micros: ["magnesium_mg": 500], status: .pricing),
        ]
        let list = MicroContribution.list(nutrientKey: "magnesium", meals: meals)
        #expect(list.map(\.id) == ["big", "small"])
        #expect(list.first?.foods == ["Spinach", "Rice"])
    }

    // MARK: Amounts and words

    @Test("Amounts written in either language become the nutrient's unit")
    func amounts() {
        #expect(MicroPortion.amount("1800mg", in: "g") == 1.8)
        #expect(MicroPortion.amount("1\u{202F}096 mcg", in: "mcg RAE") == 1096)
        #expect(MicroPortion.amount("5,8 mg", in: "mg") == 5.8)
        #expect(MicroPortion.amount("a handful", in: "mg") == nil)
    }

    @Test("Small amounts keep their digits")
    func smallAmounts() {
        #expect(MicroAmount.number(0) == "0")
        #expect(MicroAmount.number(0.004).hasPrefix("<"))
        #expect(MicroAmount.number(0.15) == 0.15.formatted(.number.precision(.fractionLength(2))))
        #expect(MicroAmount.number(12.6) == "13")
    }

    @Test("A description splits after its first sentence")
    func lead() {
        let three = MicroWords.lead("One. Two. Three.")
        #expect(three.first == "One.")
        #expect(three.rest == "Two. Three.")
        #expect(MicroWords.lead("Only one.").first == "Only one.")
        #expect(MicroWords.lead("Only one.").rest.isEmpty)
    }

    @Test("The back label names the page behind, and stays quiet when it is not one of ours")
    func backLabel() {
        #expect(MicroBack.label(path: [.micronutrients, .microGroup("minerals"), .microNutrient("iron")], nutrientKey: "iron") == NutrientCatalog.GroupKey.minerals.title)
        #expect(MicroBack.label(path: [.micronutrients, .microNutrient("iron")], nutrientKey: "iron") == MicroWords.hubTitle)
        #expect(MicroBack.label(path: [.meal("m"), .microNutrient("iron")], nutrientKey: "iron") == nil)
    }
}
