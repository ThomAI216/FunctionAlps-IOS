import Foundation
import Testing
@testable import FunctionAlps

/// The structures are drawn from their atoms and bonds, so they can be counted: every one against the formula of its molecule.
@Suite("Nutrient structures")
struct NutrientSkeletonTests {
    @Test("Every row is read whole")
    func readable() throws {
        for (key, row) in NutrientSkeletonData.rows {
            let skeleton = try #require(NutrientSkeleton(row: row), "\(key)")
            let parts = row.split(separator: "|")
            #expect(skeleton.atoms.count == parts[0].split(separator: " ").count, "\(key)")
            #expect(skeleton.bonds.count == parts[1].split(separator: " ").count, "\(key)")
        }
    }

    @Test("Atoms: each structure counts to its molecular formula, and no atom has a bond too many")
    func atoms() {
        for (key, skeleton) in NutrientStructures.skeletons {
            #expect(skeleton.counted == NutrientSkeleton.atoms(in: skeleton.formula), "\(key) \(skeleton.formula)")
        }
    }

    /// Rings and double bonds follow from the formula: (2C + 2 + N − H + charge) / 2.
    @Test("Bonds: rings and double bonds are as many as the formula asks for, and the drawing is in one piece")
    func bonds() {
        // B12's cobalt has no fixed number of bonds, so this count says nothing about it.
        for (key, skeleton) in NutrientStructures.skeletons where key != "b12_mcg" {
            let count = NutrientSkeleton.atoms(in: skeleton.formula)
            let ends = skeleton.atoms.filter { $0.element == "*" }.count
            let charge = skeleton.atoms.map(\.charge).reduce(0, +)
            let asked = (2 * (count["C"] ?? 0) + 2 + (count["N"] ?? 0) - (count["H"] ?? 0) - ends + charge) / 2
            let rings = skeleton.bonds.count - skeleton.atoms.count + 1
            #expect(rings + skeleton.bonds.filter { $0.order == 2 }.count == asked, "\(key)")
            var reached: Set<Int> = [0], edge = [0]
            while let here = edge.popLast() {
                for bond in skeleton.bonds where bond.from == here || bond.to == here {
                    let next = bond.from == here ? bond.to : bond.from
                    if reached.insert(next).inserted { edge.append(next) }
                }
            }
            #expect(reached.count == skeleton.atoms.count, "\(key)")
        }
    }

    @Test("The formulas are the published ones")
    func formulas() {
        let known = [
            "glycine_g": "C2H5NO2", "tryptophan_g": "C11H12N2O2", "arginine_g": "C6H14N4O2", "cystine_g": "C6H12N2O4S2", "beta_carotene_mcg": "C40H56", "lycopene_mcg": "C40H56",
            "lutein_mcg": "C40H56O2", "beta_cryptoxanthin_mcg": "C40H56O", "caffeine_mg": "C8H10N4O2", "theobromine_mg": "C7H8N4O2", "betaine_mg": "C5H11NO2", "cholesterol_mg": "C27H46O",
            "riboflavin_mg": "C17H20N4O6", "vitamin_k_mcg": "C31H46O2", "vitamin_d2_mcg": "C28H44O", "dha_g": "C22H32O2", "la_g": "C18H32O2", "sucrose_g": "C12H22O11", "retinol_mcg": "C20H30O",
            "vitamin_c_mg": "C6H8O6", "vitamin_d3_mcg": "C27H44O", "vitamin_e_mg": "C29H50O2", "vitamin_k2_mcg": "C31H40O2", "biotin_mcg": "C10H16N2O3S", "folic_acid_mcg": "C19H19N7O6",
            "b12_mcg": "C63H88CoN14O14P", "choline_mg": "C5H14NO", "sorbitol": "C6H14O6", "sitosterol": "C29H50O", "citric_acid": "C6H8O7", "elaidic_acid": "C18H34O2", "rumenic_acid": "C18H32O2",
        ]
        for (key, formula) in known { #expect(NutrientStructures.skeletons[key]?.formula == formula, "\(key)") }
    }

    @Test("Each drawing lies inside its box, letters included")
    func boxes() {
        for (key, skeleton) in NutrientStructures.skeletons {
            let points = skeleton.lines(letters: true).flatMap { [$0.from, $0.to] } + skeleton.wedges(letters: true).flatMap { $0 } + skeleton.signs.map(\.point)
            #expect(points.allSatisfy { skeleton.box.contains($0) }, "\(key)")
        }
    }

    @Test("Energy, a ratio or a whole macro is never drawn as a molecule")
    func marks() {
        for key in NutrientStructures.marks.keys {
            #expect(NutrientStructures.skeletons[key] == nil, "\(key)")
            #expect(NutrientStructures.standsFor[key] == nil, "\(key)")
            #expect(!NutrientStructures.elements.keys.contains(key), "\(key)")
        }
        #expect(NutrientStructures.drawing(for: "not_a_nutrient") == .mark(.notDrawn))
    }

    @Test("Every nutrient of the showcase, which has the database's keys, has a drawing or an honest mark")
    func everyKey() {
        let keys = ShowcaseNutrients.payload(meal: nil).groups.flatMap(\.nutrients).map(\.key)
        #expect(keys.count == 141)
        #expect(keys.filter { !NutrientStructures.isDrawn($0) }.isEmpty)
    }
}

/// The families of the big card.
@Suite("Nutrient families")
struct NutrientFamilyTests {
    private func line(_ key: String, _ amount: Double?, _ percent: Int? = nil) -> NutrientPayload.Line {
        NutrientPayload.Line(key: key, name: key, unit: "g", order: 0, computed: false, amount: amount, noData: amount == nil, from: nil, percent: percent, reference: nil, presence: "measured", mealsWithValue: nil, hasText: false)
    }

    @Test("What has no value is left out of the share, never read as zero")
    func share() {
        let shelf = NutrientShelf(family: .vitamins, name: "", lines: [line("a", 1, 40), line("b", 2, 180), line("c", nil), line("d", 0, 0), line("e", 3)])
        #expect(shelf.share == 47)
        #expect(shelf.measured == 4)
        #expect(shelf.brought.map(\.key) == ["a", "b", "e"] && shelf.zero.map(\.key) == ["d"] && shelf.unknown.map(\.key) == ["c"])
        #expect(NutrientShelf(family: .aminoAcids, name: "", lines: [line("a", 1)]).share == nil)
    }

    @Test("Polyols and starch stand with the other compounds; the omegas and the macros stand elsewhere")
    func families() throws {
        let shelves = NutrientShelf.all(ShowcaseNutrients.payload(meal: "m"))
        #expect(shelves.map(\.family) == [.vitamins, .minerals, .aminoAcids, .fattyAcids, .carotenoids, .compounds, .carbs, .fats, .fibre])
        let compounds = try #require(shelves.first { $0.family == .compounds })
        #expect(Set(compounds.lines.map(\.key)) == ["choline_mg", "betaine_mg", "caffeine_mg", "theobromine_mg", "alcohol_g", "polyols_g", "starch_g"])
    }

    @Test("A nutrient of the catalogue opens the page it always had, the others their own")
    func pages() {
        #expect(NutrientFamily.nutrientPage("vitamin_c_mg") == "vitamin_c")
        #expect(NutrientFamily.nutrientPage("folate_dfe_mcg") == "folate")
        #expect(NutrientFamily.nutrientPage("epa_g") == "epa")
        #expect(NutrientFamily.nutrientPage("leucine_g") == "leucine_g")
        for family in NutrientFamily.allCases { #expect(NutrientFamily(pageKey: family.pageKey) == family) }
        #expect(NutrientFamily(pageKey: "fatty_acids") == .fattyAcids && NutrientFamily(pageKey: "nothing") == nil)
    }

    /// The clinician's foods are a list of objects: the whole catalogue must still be read.
    @Test("The catalogue and a line are read as the server sends them")
    func decoding() throws {
        let text = #"{"locale":"en","groups":[{"code":"vitamin","rank":1,"tint":"vitamins","name":"Vitamins","note":null}],"nutrients":[{"key":"thiamin_mg","group":"vitamin","unit":"mg","order":73,"computed":false,"name":"Thiamin (B1)","about":null,"about_source":"library","library":{"name":"Thiamin (B1)","why":"…","sources":[{"food":"Black beans, cooked","note":"…","amount":"0.2mg per 100g"}],"tips":["…"],"references":["…"]}}]}"#
        let catalogue = try JSON.decode(NutrientTextCatalogue.self, from: Data(text.utf8))
        #expect(catalogue.entry("thiamin_mg")?.library?.sources?.first?.food == "Black beans, cooked")
        let day = #"{"scope":"day","meal_id":null,"day":"2026-12-23","locale":"en","meals":1,"analysed_meals":1,"keys_with_data":1,"score":null,"measured":null,"omega":{"omega3_g":null,"omega6_g":null,"ratio":null,"epa_dha_mg":null},"groups":[{"code":"vitamin","rank":1,"tint":"vitamins","name":"Vitamins","coverage":{"with_data":1,"total":1,"percent":100,"scored":1,"reference_percent":51},"nutrients":[{"key":"vitamin_c_mg","name":"Vitamin C","unit":"mg","order":72,"computed":false,"amount":48.2,"no_data":false,"from":"stored","percent":51,"reference":{"amount":95,"amount_max":null,"unit":"mg","kind":"PRI","basis":"reference_intake","set":"efsa_drv_2017","sex":"female","life_stage":"adult","citation":"EFSA","note":null},"presence":"measured","meals_with_value":1,"has_text":true}]}],"generated_at":"2026-12-23T18:02:11Z"}"#
        let payload = try JSON.decode(NutrientPayload.self, from: Data(day.utf8))
        #expect(payload.line("vitamin_c_mg")?.reference?.setCode == "efsa_drv_2017")
        #expect(NutrientShelf.all(payload).first?.share == 51)
    }
}
