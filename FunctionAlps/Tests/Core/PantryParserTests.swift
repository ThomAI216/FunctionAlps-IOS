import Testing
@testable import FunctionAlps

@Suite("Pantry parser")
struct PantryParserTests {
    private func read(_ text: String, place: PantryItem.Place? = nil) -> [PantryDraft] {
        PantryParser.drafts(from: text, place: place, source: "hand")
    }

    @Test func aCountStaysInWordsAndAWeightBecomesGrams() {
        let drafts = read("2 yogurts, 500 g spinach")
        #expect(drafts.count == 2)
        #expect(drafts.first?.qtyText == "2")
        #expect(drafts.first?.grams == nil)
        #expect(drafts.last?.grams == 500)
        #expect(drafts.last?.name.lowercased() == "spinach")
    }

    @Test func frenchAmountsAndPlacesAreUnderstood() {
        let milk = read("un litre et demi de lait au frigo").first
        #expect(milk?.grams == 1500)
        #expect(milk?.place == .fridge)
        #expect(milk?.name.lowercased() == "lait")
    }

    @Test func aPlaceSaidFirstGoesOnUntilAnotherOne() {
        let places = read("In the freezer: peas, salmon 600 g, bread in the cupboard").map(\.place)
        #expect(places == [.freezer, .freezer, .cupboard])
    }

    @Test func packsAreMultiplied() {
        #expect(read("2 x 400 g chickpeas").first?.grams == 800)
    }

    @Test func anAmountWithoutAFoodIsNothing() {
        #expect(read("500").isEmpty)
        #expect(read("").isEmpty)
        #expect(read(", ,").isEmpty)
    }

    @Test func theChosenPlaceWins() {
        #expect(read("milk in the fridge", place: .freezer).first?.place == .freezer)
    }
}
