import Foundation
import Testing
@testable import FunctionAlps

@Suite("The drawn plate: the right drawing for a food, the same plate for the same meal")
struct MealArtPlanTests {
    private func motif(_ name: String, _ category: String? = nil) -> MealArtMotif { .of(MealArtInput.Food(name: name, category: category)) }

    private let bowl = MealArtInput(
        foods: [.init(name: "Quinoa", grams: 150), .init(name: "Chickpeas", grams: 90), .init(name: "Spinach", grams: 40), .init(name: "Olive oil", grams: 10)],
        protein: 24, carbs: 71, fat: 18)

    @Test("English and French names find the same drawing")
    func names() {
        let pairs: [(String, String, MealArtMotif)] = [
            ("Baked salmon", "Saumon", .fish), ("Spinach", "Épinards", .leaf), ("Wholegrain bread", "Pain complet", .bread),
            ("Rice", "Riz", .grain), ("Boiled egg", "Œuf dur", .egg), ("Spaghetti", "Spaghetti", .strands), ("Avocado", "Avocat", .avocado),
            ("Green beans", "Haricots verts", .pods), ("Blueberries", "Myrtilles", .berries), ("Olive oil", "Huile d'olive", .oil),
        ]
        for (english, french, expected) in pairs {
            #expect(motif(english) == expected, "\(english)")
            #expect(motif(french) == expected, "\(french)")
        }
    }

    @Test("What a dish is comes before what is in it; an unknown food is dots, never a wrong food")
    func order() {
        #expect(motif("Chicken soup") == .bowl)
        #expect(motif("Peanut butter") == .nuts)
        #expect(motif("Rice noodles") == .strands)
        #expect(motif("Zzyzx") == .dots)
    }

    @Test("The same meal gives the same plate, in any order of its foods")
    func stable() {
        let plan = MealArtPlan(bowl)
        #expect(plan == MealArtPlan(bowl))
        let turned = MealArtPlan(MealArtInput(foods: bowl.foods.reversed(), protein: 24, carbs: 71, fat: 18))
        #expect(plan == turned)
    }

    @Test("Foods stay on the plate and do not cover each other")
    func room() {
        let many = (0..<12).map { MealArtInput.Food(name: "Food \($0)", grams: Double(20 + $0 * 25)) }
        for input in [bowl, MealArtInput(foods: many)] {
            let spots = MealArtPlan(input).spots
            #expect(spots.count <= MealArtPlan.most && !spots.isEmpty)
            for (i, a) in spots.enumerated() {
                #expect(hypot(a.x, a.y) + a.radius < 1.01)
                for b in spots.prefix(i) { #expect(a.radius + b.radius - hypot(a.x - b.x, a.y - b.y) < 0.08) }
            }
        }
    }

    @Test("The rim holds the macros' shares; without macros, or for nothing at all, there is still a plate")
    func rim() {
        let plan = MealArtPlan(bowl)
        #expect(plan.tone == .carbs && abs(plan.rim.reduce(0, +) - 1) < 0.0001)
        let empty = MealArtPlan(MealArtInput(meal: nil))
        #expect(empty.spots.isEmpty && empty.rim.isEmpty && empty.tone == .unknown)
        let one = MealArtPlan(MealArtInput(foods: [.init(name: "Apple", grams: 150)], protein: 0.4, carbs: 20, fat: 0.3))
        #expect(one.spots.count == 1 && one.spots[0].x == 0 && one.spots[0].motif == .fruit)
    }

    @Test("From the member's words, only the foods that have a drawing")
    func words() {
        #expect(MealArtInput(words: "two eggs and toast with butter").foods.map { MealArtMotif.of($0) } == [.egg, .bread, .oil])
        #expect(MealArtInput(words: "I had some").foods.isEmpty)
    }
}
