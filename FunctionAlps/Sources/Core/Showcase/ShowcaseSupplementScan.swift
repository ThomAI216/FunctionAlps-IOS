#if DEBUG
import Foundation

/// Sample scan and own supplements for the screenshots. Invented brands and figures.
enum ShowcaseSupplementScan {
    static let magnesium = SupplementProduct(
        ref: "sample-magnesium", name: "Magnesium Bisglycinate", brand: "Example Nutrition", form: "capsules", unit: "capsule", per: .unit,
        facts: [
            SupplementFact(name: "Magnesium", form: "bisglycinate", amount: 100, unit: "mg", nutrientKey: "magnesium"),
            SupplementFact(name: "Vitamin B6", form: "pyridoxal phosphate", amount: 0.7, unit: "mg"),
            SupplementFact(name: "Zinc", form: "picolinate", amount: 2.5, unit: "mg", nutrientKey: "zinc"),
        ],
        otherIngredients: "Rice flour, vegetable capsule", source: .label, sure: .likely)

    static let citrate = SupplementProduct(
        ref: "sample-citrate", name: "Magnesium Citrate", brand: "Sample Labs", form: "powder", unit: "scoop", per: .serving, unitsPerServing: 1,
        facts: [SupplementFact(name: "Magnesium", form: "citrate", amount: 200, unit: "mg", nutrientKey: "magnesium")], source: .openFoodFacts, sure: .check)

    static let omega = SupplementProduct(
        ref: "sample-omega", name: "Omega-3 Fish Oil", brand: "Example Nutrition", form: "capsules", unit: "capsule", per: .serving, unitsPerServing: 2,
        facts: [
            SupplementFact(name: "EPA", amount: 500, unit: "mg", nutrientKey: "epa"),
            SupplementFact(name: "DHA", amount: 250, unit: "mg", nutrientKey: "dha"),
        ], source: .catalogue, sure: .yes)

    static let drops = SupplementProduct(
        ref: "sample-d3k2", name: "Vitamin D3 K2 drops", brand: "Sample Labs", form: "drops", unit: "drop", per: .unit,
        facts: [
            SupplementFact(name: "Vitamin D3", form: "cholecalciferol", amount: 5, unit: "µg", nutrientKey: "vitamin_d3"),
            SupplementFact(name: "Vitamin K2", form: "MK-7", amount: 10, unit: "µg", nutrientKey: "vitamin_k2"),
        ], source: .label, sure: .yes)

    /// The bank's, checked by a person, then one nobody has looked at yet.
    static var checked: SupplementProduct {
        var product = magnesium
        product.source = .catalogue
        product.reviewed = true
        product.use = SupplementUse(form: .capsule, takenAs: .swallow, temperature: .any, rhythm: .daily)
        return product
    }

    static var unchecked: SupplementProduct {
        var product = citrate
        product.reviewed = false
        product.use = SupplementUse(form: .powder, takenAs: .water, temperature: .cold, rhythm: .daily)
        return product
    }

    static var finding: SupplementFinding { SupplementFinding(products: [checked, unchecked], labelRead: true, canSearch: true) }
    static var lookup: SupplementLookup { SupplementLookup(id: "sample-lookup", status: .searching) }

    static let tips: [String: [SupplementTip]] = [
        "own:showcase-d3k2": [SupplementTip(kind: .food, text: "Sample sentence, approved by the practice: it goes well with a meal.",
                                            sources: [.init(title: "Sample source", url: "https://example.org")])],
        "own:showcase-omega": [SupplementTip(kind: .caution, text: "Sample sentence of care, approved by the practice.")],
    ]

    static var own: [Supplement] { [item("own:showcase-d3k2", drops, units: 4, moment: "morning", taken: true), item("own:showcase-omega", omega, units: nil, moment: "noon", taken: false)] }

    static var nutrients: SupplementNutrients {
        SupplementNutrients(day: ShowcaseData.day(0), nutrients: [
            .init(key: "vitamin_d3", amount: 20, unit: "µg", from: [drops.name]),
            .init(key: "vitamin_k2", amount: 40, unit: "µg", from: [drops.name]),
        ])
    }

    private static func item(_ id: String, _ product: SupplementProduct, units: Double?, moment: String, taken: Bool) -> Supplement {
        let strip: [Supplement.StripDay] = (0..<7).map { i in
            Supplement.StripDay(date: ShowcaseData.day(i - 6), due: true, today: i == 6, moments: [.init(moment: moment, taken: i == 6 ? taken : i != 2)])
        }
        let done = strip.filter { $0.moments.first?.taken == true }.count
        let due = taken ? 7 : 6
        var s = Supplement(id: id, name: product.name, unitsPerMoment: units, unit: product.unit, moments: [moment], since: ShowcaseData.day(-6),
                           today: [.init(moment: moment, taken: taken, takenAt: taken ? ShowcaseData.at(0, 8, 12) : nil)],
                           observance: .init(days: 7, due: due, taken: done, pct: Double(done) / Double(due), band: nil, strip: strip))
        s.product = product
        s.remind = true
        return s
    }
}

extension ShowcaseBackend {
    func identifySupplement(_ question: SupplementQuestion) async throws -> SupplementFinding { ShowcaseSupplementScan.finding }
    func researchSupplement(_ question: SupplementResearchQuestion) async throws -> SupplementLookup { ShowcaseSupplementScan.lookup }
    func supplementLookup(id: String) async throws -> SupplementLookup { ShowcaseSupplementScan.lookup }
    func supplementTips(id: String) async throws -> [SupplementTip] { ShowcaseSupplementScan.tips[id] ?? [] }
    func ownSupplements() async throws -> [Supplement] { ShowcaseTrack.isOn ? [] : ShowcaseSupplementScan.own }
    @discardableResult
    func putOwnSupplement(id: String?, draft: OwnSupplementDraft) async throws -> String { id.map { SupplementID.ownPrefix + $0 } ?? "own:showcase-new" }
    func setOwnSupplementStatus(id: String, status: OwnSupplementStatus) async throws {}
    func logOwnSupplement(id: String, moment: SupplementMoment, taken: Bool, day: String?) async throws {}
    func supplementNutrients(from: String, to: String) async throws -> [SupplementNutrients] { ShowcaseTrack.isOn ? [] : [ShowcaseSupplementScan.nutrients] }
}
#endif
