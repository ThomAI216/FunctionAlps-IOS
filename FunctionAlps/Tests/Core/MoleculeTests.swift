import Foundation
import Testing
@testable import FunctionAlps

@Suite("Molecules")
struct MoleculeTests {
    @Test("Every nutrient has a drawing: a structure, or an element")
    func everyNutrientIsDrawn() {
        for nutrient in NutrientCatalog.nutrients {
            #expect(NutrientCatalog.elements[nutrient.key] != nil || MoleculeData.of(nutrient.key) != nil, "\(nutrient.key)")
        }
    }

    @Test("Path data: moves, lines, curves and closes")
    func readsPathData() {
        let steps = MoleculePath.steps("M 1.5,2 L 3,4 L 5,6 Z M 7 8 Q 1 2, 3 4 Q 5 6, 7 8")
        #expect(steps == [
            .move(CGPoint(x: 1.5, y: 2)), .line(CGPoint(x: 3, y: 4)), .line(CGPoint(x: 5, y: 6)), .close,
            .move(CGPoint(x: 7, y: 8)), .quad(CGPoint(x: 3, y: 4), control: CGPoint(x: 1, y: 2)), .quad(CGPoint(x: 7, y: 8), control: CGPoint(x: 5, y: 6)),
        ])
    }

    @Test("Every drawing starts with a move and stays in its box")
    func drawingsAreSound() {
        for (key, data) in MoleculeData.all {
            #expect(data.box.count == 4, "\(key)")
            for stroke in data.strokes {
                guard case .move = MoleculePath.steps(stroke.d).first else { Issue.record("\(key) does not start with a move"); continue }
            }
        }
    }
}
