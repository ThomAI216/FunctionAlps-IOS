import Foundation
import Testing
@testable import FunctionAlps

@Suite("Nutrient families")
struct FamilyDigestTests {
    private func line(_ key: String, amount: Double?, reference: Double?) -> NutrientPayload.Line {
        let ref = reference.map {
            NutrientPayload.Reference(amount: $0, amountMax: nil, unit: "mg", kind: "PRI", basis: "reference_intake", setCode: "efsa", sex: "female",
                                      lifeStage: "adult", citation: nil, note: nil)
        }
        var percent: Int?
        if let amount, let reference { percent = Int((amount / reference * 100).rounded()) }
        return NutrientPayload.Line(key: key, name: key, unit: "mg", order: 0, computed: false, amount: amount, noData: amount == nil, from: nil,
                                    percent: percent, reference: ref, presence: amount == nil ? "no_data" : "measured", mealsWithValue: nil, hasText: false)
    }

    @Test("The page's families, in order, are those of the design")
    func order() {
        #expect(FamilyDigest.pageFamilies == [.vitamins, .minerals, .fattyAcids, .aminoAcids, .carotenoids, .compounds])
        #expect(Set(FamilyDigest.pageFamilies).isDisjoint(with: FamilyDigest.alsoFamilies))
    }

    @Test("A family with references counts what is on target and lists the rest apart")
    func referenced() {
        let digest = FamilyDigest([line("a", amount: 12, reference: 10), line("b", amount: 1, reference: 10),
                                   line("c", amount: nil, reference: 10), line("d", amount: 3, reference: nil)])
        #expect(digest.againstReferences)
        #expect(digest.count == 1 && digest.total == 3)
        #expect(digest.main.map(\.key) == ["b", "a", "c"])
        #expect(digest.others.map(\.key) == ["d"])
    }

    @Test("Without references, or with one alone, it counts what was measured")
    func measured() {
        let digest = FamilyDigest([line("a", amount: nil, reference: nil), line("b", amount: 2, reference: nil),
                                   line("choline", amount: 1, reference: 400), line("d", amount: 0, reference: nil)])
        #expect(!digest.againstReferences)
        #expect(digest.count == 3 && digest.total == 4)
        #expect(digest.main.map(\.key) == ["choline", "b", "d", "a"])
        #expect(digest.others.isEmpty)
    }

    @Test("A day without data is empty, never zero on target")
    func empty() {
        #expect(FamilyDigest([line("a", amount: nil, reference: 10), line("b", amount: nil, reference: 10)]).isEmpty)
        #expect(!FamilyDigest([line("a", amount: 0, reference: 10), line("b", amount: nil, reference: 10)]).isEmpty)
    }

    @Test("Every family of the page has a line and a drawing")
    func words() {
        for family in FamilyDigest.pageFamilies {
            #expect(FamilyWords.line(family) != nil && FamilyWords.about(family) != nil)
            #expect(family == .minerals || !FamilyArt.keys(family).isEmpty)
            for key in FamilyArt.keys(family) { #expect(NutrientStructures.isDrawn(key), "\(key)") }
        }
    }
}
