import CoreGraphics
import Foundation
import Testing
@testable import FunctionAlps

/// The ladder behind "lifted off your plate": the box, which level a row takes and why, which subject
/// is kept, and the drawing a food the photo never showed gets.
@Suite("Food cut-outs — the ladder")
struct FoodCutoutTests {
    private static func box(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> FoodBox {
        FoodBox(values: [x, y, w, h])!
    }

    // MARK: The box

    @Test("a box keeps its numbers, and nonsense never becomes a box")
    func boxGate() {
        let good = FoodBox(values: [0.1, 0.2, 0.3, 0.4])
        #expect(good?.width == 0.3)
        #expect(FoodBox(values: [0.1, 0.2, 0.3]) == nil)
        #expect(FoodBox(values: [0.1, 0.2, 0.001, 0.4]) == nil, "too small to cut anything out of")
        #expect(FoodBox(values: [0, 0, 1, 1]) == nil, "the whole photo is not a food")
        #expect(FoodBox(values: [-0.1, 0.2, 0.3, 0.4]) == nil)
    }

    @Test("a box is clipped to the photo rather than left hanging over its edge")
    func boxClipped() {
        let box = FoodBox(values: [0.8, 0.8, 0.5, 0.5])
        #expect(box?.width == 0.2)
        #expect(box?.height == 0.2)
    }

    @Test("the box in pixels has the photo's top-left as its origin")
    func boxRect() {
        let rect = Self.box(0.25, 0.5, 0.25, 0.25).rect(in: CGSize(width: 800, height: 400))
        #expect(rect == CGRect(x: 200, y: 200, width: 200, height: 100))
    }

    @Test("padding grows the box on every side and stops at the photo's edge")
    func boxPadded() {
        let padded = Self.box(0.4, 0.4, 0.2, 0.2).padded(by: 0.25)
        #expect(abs(padded.x - 0.35) < 0.0001)
        #expect(abs(padded.width - 0.3) < 0.0001)
        let atEdge = Self.box(0, 0.4, 0.2, 0.2).padded(by: 0.5)
        #expect(atEdge.x == 0, "never past the photo")
    }

    @Test("a food the photo cut is recognised from its box alone")
    func touchesFrame() {
        #expect(Self.box(0, 0.3, 0.3, 0.3).touchesFrame())
        #expect(Self.box(0.3, 0.3, 0.3, 0.695).touchesFrame())
        #expect(!Self.box(0.3, 0.3, 0.3, 0.3).touchesFrame())
    }

    // MARK: Which level, and why

    private static func lift(_ fill: Double, instances: Int = 1) -> FoodLift {
        FoodLift(instances: instances, subject: CGSize(width: 100 * fill, height: 100 * fill), crop: CGSize(width: 100, height: 100))
    }

    @Test("a good mask gives the cut-out")
    func levelCutout() {
        #expect(FoodCutout.level(hasPhoto: true, box: Self.box(0.3, 0.3, 0.2, 0.2), lift: Self.lift(0.8)) == .cutout)
    }

    @Test("no usable mask gives the round crop, not a worse cut-out")
    func levelRoundCrop() {
        let box = Self.box(0.3, 0.3, 0.2, 0.2)
        #expect(FoodCutout.level(hasPhoto: true, box: box, lift: Self.lift(1.0)) == .roundCrop, "it lifted the whole crop: the foods touch")
        #expect(FoodCutout.level(hasPhoto: true, box: box, lift: Self.lift(0.1)) == .roundCrop, "it caught a highlight, not the food")
        #expect(FoodCutout.level(hasPhoto: true, box: box, lift: FoodLift(instances: 0, subject: .zero, crop: CGSize(width: 100, height: 100))) == .roundCrop, "a sauce has no edge to find")
        #expect(FoodCutout.level(hasPhoto: true, box: box, lift: nil) == .roundCrop, "while the lift runs, and if it fails")
    }

    @Test("a food cut by the photo's border never goes to the lift")
    func levelClipped() {
        #expect(FoodCutout.level(hasPhoto: true, box: Self.box(0, 0.3, 0.3, 0.3), lift: Self.lift(0.8)) == .roundCrop)
    }

    @Test("no box gives the drawn mark, never a crop of the middle of the plate")
    func levelDrawn() {
        #expect(FoodCutout.level(hasPhoto: true, box: nil, lift: nil) == .drawn)
        #expect(FoodCutout.level(hasPhoto: true, box: nil, lift: Self.lift(0.8)) == .drawn)
    }

    @Test("no photo at all gives the bar in the food group's colour")
    func levelBar() {
        #expect(FoodCutout.level(hasPhoto: false, box: nil, lift: nil) == .bar)
        #expect(FoodCutout.level(hasPhoto: false, box: Self.box(0.3, 0.3, 0.2, 0.2), lift: Self.lift(0.8)) == .bar, "a box without its photo is nothing to cut")
    }

    // MARK: Which subject

    @Test("the subject closest to the food's own box wins, not the biggest")
    func bestSubject() {
        // Everything at once fills the crop (the neighbouring food came too); one subject fills the box.
        let lifts = [Self.lift(0.99, instances: 2), Self.lift(0.8), Self.lift(0.25)]
        #expect(FoodCutout.best(of: lifts) == 1)
    }

    @Test("nothing usable means nothing is picked")
    func bestNone() {
        #expect(FoodCutout.best(of: [Self.lift(0.99), Self.lift(0.05)]) == nil)
        #expect(FoodCutout.best(of: []) == nil)
    }

    // MARK: The drawn marks

    @Test("the mark comes from the food's own name, in English and in French")
    func markKinds() {
        #expect(FoodMarkKind.forName("Sea salt") == .salt)
        #expect(FoodMarkKind.forName("Fleur de sel") == .salt)
        #expect(FoodMarkKind.forName("Olive oil") == .oil)
        #expect(FoodMarkKind.forName("Huile d'olive") == .oil)
        #expect(FoodMarkKind.forName("Tahini dressing") == .dressing)
        #expect(FoodMarkKind.forName("Vinaigrette") == .dressing)
        #expect(FoodMarkKind.forName("Black pepper") == .spice)
        #expect(FoodMarkKind.forName("Curcuma") == .spice)
        #expect(FoodMarkKind.forName("Fresh basil") == .herb)
        #expect(FoodMarkKind.forName("Persil plat") == .herb)
        #expect(FoodMarkKind.forName("Sugar") == .sugar)
        #expect(FoodMarkKind.forName("Miel") == .sugar)
    }

    @Test("a name the list does not know gets the neutral mark, never a guess")
    func markOther() {
        #expect(FoodMarkKind.forName("Chickpeas") == .other)
        #expect(FoodMarkKind.forName("") == .other)
    }

    @Test("salted caramel is sugar and salted butter is the fat it is")
    func markOrder() {
        #expect(FoodMarkKind.forName("Salted caramel") == .sugar)
        #expect(FoodMarkKind.forName("Salted butter") == .oil)
    }

    // MARK: The row's own copy of the box

    @Test("an item decodes its box, and an item without one still decodes")
    func decoding() throws {
        let json = """
        [{"name":"chickpeas","estimated_grams":120,"box":[0.48,0.42,0.13,0.2],"box_photo":1},
         {"name":"olive oil","estimated_grams":10},
         {"name":"quinoa","estimated_grams":130,"box":[0,0,1,1]}]
        """
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let items = try decoder.decode([MealItem].self, from: Data(json.utf8))
        #expect(items[0].box?.photoIndex == 1)
        #expect(items[0].box?.width == 0.13)
        #expect(items[1].box == nil, "the oil was never seen")
        #expect(items[2].box == nil, "a box that fails the gate is no box")
        #expect(items[2].name == "quinoa", "and the food is kept all the same")
    }

    @Test("a member's edit writes the box back rather than erasing the cut-outs")
    func encoding() throws {
        let item = MealItem(name: "chickpeas", estimatedGrams: 120, box: FoodBox(values: [0.1, 0.2, 0.3, 0.4], photoIndex: 2))
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        let text = String(decoding: try encoder.encode(item), as: UTF8.self)
        #expect(text.contains("\"box\":[0.1,0.2,0.3,0.4]"))
        #expect(text.contains("\"box_photo\":2"))
    }
}
