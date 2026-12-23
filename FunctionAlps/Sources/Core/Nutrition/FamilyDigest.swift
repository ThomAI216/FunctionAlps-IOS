import Foundation

/// What the micronutrients page and a family's page count and list, read off one family of the day. Pure.
struct FamilyDigest: Sendable {
    /// The families of the micronutrients page, in the page's own order. Carbohydrates, fats and fibre are reached from its end.
    static let pageFamilies: [NutrientFamily] = [.vitamins, .minerals, .fattyAcids, .aminoAcids, .carotenoids, .compounds]
    static let alsoFamilies: [NutrientFamily] = [.carbs, .fats, .fibre]

    /// The nutrients the page lists first: lowest share first where the family has references.
    let main: [NutrientPayload.Line]
    /// What else the food data holds of a family that is read against references: amounts, no share.
    let others: [NutrientPayload.Line]
    /// True: the family is read against the official references ("on target"). False: only what was measured.
    let againstReferences: Bool
    let reached: Int
    /// How many of `main` have an amount.
    let measured: Int

    var total: Int { main.count }
    /// The card's figure.
    var count: Int { againstReferences ? reached : measured }
    /// Nothing of it was measured: the page then says "No data" and no figure.
    var isEmpty: Bool { measured == 0 && others.allSatisfy { $0.amount == nil } }

    /// One reference alone (choline among the other compounds) does not make a family "on target".
    init(_ lines: [NutrientPayload.Line]) {
        let referenced = lines.filter { $0.reference != nil }
        againstReferences = referenced.count >= 2
        main = FamilyDigest.lowestFirst(againstReferences ? referenced : lines)
        others = againstReferences ? lines.filter { $0.reference == nil } : []
        reached = main.filter { ($0.percent ?? 0) >= 100 }.count
        measured = main.filter { $0.amount != nil }.count
    }

    /// Shares from the lowest up, then what was measured without a share, then what has no data; the payload's order among equals.
    static func lowestFirst(_ lines: [NutrientPayload.Line]) -> [NutrientPayload.Line] {
        func rank(_ line: NutrientPayload.Line) -> (Int, Int) {
            guard line.amount != nil else { return (2, 0) }
            guard let percent = line.percent else { return (1, 0) }
            return (0, percent)
        }
        let sorted = lines.enumerated().sorted { a, b in
            let left = rank(a.element), right = rank(b.element)
            if left != right { return left < right }
            return a.offset < b.offset
        }
        return sorted.map(\.element)
    }
}
