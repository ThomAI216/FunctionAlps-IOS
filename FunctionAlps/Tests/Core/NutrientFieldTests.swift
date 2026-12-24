import CoreGraphics
import Foundation
import Testing
@testable import FunctionAlps

/// The floating fields: every member there, whole, inside, clear of the others and of the words, and the same each time.
@Suite("Nutrient fields")
struct NutrientFieldTests {
    private typealias Layout = NutrientFieldLayout

    private static let fields: [NutrientFieldCast] = [.everything] + NutrientFamily.allCases.filter { !NutrientFieldCast.members($0).isEmpty }.map { .family($0) }
    private static let cards: [NutrientFieldCast] = FamilyDigest.pageFamilies.map { .card($0) }

    /// A page's top with its way back and its title.
    private func top(_ width: Double, height: Double) -> Layout.Field {
        Layout.Field(width: width, height: height, words: [CGRect(x: 0, y: 0, width: width * 0.48, height: 48), CGRect(x: 0, y: 44, width: width * 0.8, height: 62)])
    }

    /// Every nutrient the server sends floats on its family's page, as itself or as the molecule that stands for it.
    @Test("A family's field holds all of its members, each once")
    func members() {
        for shelf in NutrientShelf.all(ShowcaseNutrients.payload(meal: nil), leaving: []) {
            let own = NutrientFieldCast.members(shelf.family)
            #expect(Set(own).count == own.count, "\(shelf.family)")
            guard !own.isEmpty else { continue }
            let drawn = Set(shelf.lines.map { NutrientStructures.drawnKey($0.key) }).filter { NutrientStructures.marks[$0] == nil }
            #expect(drawn.subtracting(own).isEmpty, "\(shelf.family) lacks \(drawn.subtracting(own))")
        }
        for family in FamilyDigest.pageFamilies { #expect(NutrientFieldCast.members(family).count >= 6) }
    }

    @Test("The first page floats every nutrient but the finer forms of one, each once")
    func everything() {
        let keys = NutrientFieldCast.everything.items.map(\.key)
        let all = Set(FamilyDigest.pageFamilies.flatMap(NutrientFieldCast.members))
        #expect(keys.count == 73 && Set(keys).count == keys.count)
        #expect(Set(keys) == all.subtracting(NutrientFieldCast.finerForms))
        #expect(NutrientFieldCast.finerForms.isSubset(of: all))
        // All 21 of the catalogue are among them.
        for nutrient in NutrientCatalog.nutrients { #expect(keys.contains(NutrientStructures.drawnKey(nutrient.key)), "\(nutrient.key)") }
    }

    @Test("Everybody has a place, whole, on nobody and under no word", arguments: [320.0, 375, 393, 440])
    func placed(width: Double) {
        for cast in Self.fields {
            let height: Double = cast == .everything ? 446 : (cast.items.count < 9 ? 338 : 418)
            let field = top(width, height: height)
            let spots = Layout.place(cast.items, in: field)
            #expect(Set(spots.map(\.key)) == Set(cast.items.map(\.key)), "\(cast) at \(width)")
            check(spots, in: field, name: "\(cast) at \(width)")
        }
    }

    @Test("A card holds its few beside the arrow; what is under the words is faint", arguments: [288.0, 343, 361, 408])
    func cards(width: Double) {
        for cast in Self.cards {
            let words = CGRect(x: 0, y: 10, width: width == 288 ? 176 : 196, height: 62)
            let field = Layout.Field(width: width, height: 104, words: [CGRect(x: width - 62, y: 27, width: 62, height: 50)], faint: [words])
            let spots = Layout.place(cast.items, in: field)
            #expect(spots.count == cast.items.count && spots.count >= 6, "\(cast)")
            check(spots, in: field, name: "\(cast)")
            for spot in spots { #expect((spot.opacity == Layout.faintest) == Layout.touches(spot, words), "\(cast) \(spot.key)") }
            #expect(spots.contains { $0.opacity > Layout.faintest }, "\(cast) at \(width) shows nobody")
        }
    }

    private func check(_ spots: [MoleculeDriftLayout.Spot], in field: Layout.Field, name: String) {
        let circles = spots.map { MoleculeDriftLayout.circles($0) }
        for (i, own) in circles.enumerated() {
            let reach = spots[i].depth.reach
            for circle in own {
                #expect(Double(circle.center.x) - circle.radius - reach >= 0 && Double(circle.center.x) + circle.radius + reach <= field.width, "\(name) \(spots[i].key)")
                #expect(Double(circle.center.y) - circle.radius - reach >= 0 && Double(circle.center.y) + circle.radius + reach <= field.height, "\(name) \(spots[i].key)")
                #expect(!field.words.contains { $0.contains(circle.center) }, "\(name) \(spots[i].key) runs under the words")
            }
            for (j, other) in circles.enumerated() where j > i {
                #expect(gap(own, other) >= reach + spots[j].depth.reach, "\(name) \(spots[i].key) and \(spots[j].key)")
            }
        }
    }

    private func gap(_ a: [(center: CGPoint, radius: Double)], _ b: [(center: CGPoint, radius: Double)]) -> Double {
        var least = Double.greatestFiniteMagnitude
        for p in a {
            for q in b {
                let dx = Double(p.center.x - q.center.x), dy = Double(p.center.y - q.center.y)
                least = min(least, (dx * dx + dy * dy).squareRoot() - p.radius - q.radius)
            }
        }
        return least
    }

    @Test("The same field gives the same places; no room or nobody gives none")
    func steady() {
        let field = top(393, height: 446), items = NutrientFieldCast.everything.items
        #expect(Layout.place(items, in: field) == Layout.place(items, in: field))
        #expect(Layout.place([], in: field).isEmpty)
        #expect(Layout.place(items, in: Layout.Field(width: 0, height: 0, words: [])).isEmpty)
    }

    /// The colours of `FuelGround` for the six families, second and third stop, and where the third one stands.
    @Test("White words on a card keep 4.5 to 1 over a faint molecule")
    func contrast() {
        let grounds: [(UInt32, UInt32, Double, Double)] = [
            (0x5B2BB0, 0x8648C8, 0.4, 0.76), (0x15627A, 0x1F8088, 0.42, 0.78), (0x8C3F10, 0xA65318, 0.42, 0.78),
            (0x0C5338, 0x156B42, 0.4, 0.76), (0x7C4508, 0x95560C, 0.42, 0.78), (0x362489, 0x4C339C, 0.4, 0.76),
        ]
        // The second line of a card ends at 68 of its 104 points.
        for (upper, lower, from, to) in grounds {
            #expect(ratio(upper, lower, part: (68.0 / 104 - from) / (to - from), under: Layout.faintest) >= 4.5, "\(upper)")
        }
    }

    private func ratio(_ upper: UInt32, _ lower: UInt32, part: Double, under white: Double) -> Double {
        func linear(_ shift: UInt32) -> Double {
            let a = Double((upper >> shift) & 0xFF) / 255, b = Double((lower >> shift) & 0xFF) / 255
            let own = a + (b - a) * part
            let c = own + (1 - own) * white
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 1.05 / (0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0) + 0.05)
    }
}

/// Every nutrient of the app has its true drawing.
@Suite("Nutrient drawings")
struct NutrientDrawingTests {
    @Test("Each nutrient of the six families is a structure or an element, never a mark")
    func everyOne() {
        let shelves = NutrientShelf.all(ShowcaseNutrients.payload(meal: nil), leaving: []).filter { ![.energy, .omegas].contains($0.family) }
        for line in shelves.flatMap(\.lines) {
            if case .mark(let mark) = NutrientStructures.drawing(for: line.key) { Issue.record("\(line.key) is only a mark: \(mark)") }
        }
        for nutrient in NutrientCatalog.nutrients {
            switch NutrientStructures.drawing(for: nutrient.key) {
            case .element(let element): #expect(nutrient.groupKey == .minerals && element.symbol == NutrientCatalog.elements[nutrient.key]?.symbol, "\(nutrient.key)")
            case .skeleton: #expect(nutrient.groupKey != .minerals, "\(nutrient.key)")
            case .mark: Issue.record("\(nutrient.key) has no drawing")
            }
        }
    }

    @Test("An element's shells hold as many electrons as its number says, none more than a shell can")
    func shells() {
        #expect(NutrientStructures.elements.count == 19)
        for (key, element) in NutrientStructures.elements {
            #expect(element.shells.reduce(0, +) == element.number, "\(key)")
            for (index, count) in element.shells.enumerated() { #expect(count > 0 && count <= 2 * (index + 1) * (index + 1), "\(key)") }
            #expect((element.shells.last ?? 9) <= 8, "\(key)")
        }
    }

    @Test("What stands for a sum is drawn, and its page says which one it is")
    func standIns() {
        for (key, molecule) in NutrientStructures.standsFor {
            #expect(NutrientStructures.skeletons[molecule] != nil, "\(key)")
            #expect(NutrientStandInNames.name(key)?.isEmpty == false, "\(key)")
        }
        #expect(NutrientStandInNames.name("leucine_g") == nil)
        #expect(NutrientStructures.drawnKey("omega3") == "epa_g" && NutrientStructures.drawnKey("vitamin_c") == "vitamin_c_mg" && NutrientStructures.drawnKey("dha") == "dha_g")
    }

    @Test("A model stays inside its frame, leaning or not, at the size of a row and of a page")
    func inside() {
        for (key, skeleton) in NutrientStructures.skeletons {
            for size in [CGSize(width: 64, height: 56), CGSize(width: 353, height: 250)] {
                let drawing = NutrientDrawing.skeleton(skeleton)
                let model = NutrientModel(drawing, in: size, longest: 52, lean: NutrientModel.lean(drawing, in: size))
                let frame = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height).insetBy(dx: -1.5, dy: -1.5)
                #expect(frame.contains(model.heads.boundingRect.union(model.balls.isEmpty ? model.heads.boundingRect : model.balls.boundingRect)) || model.heads.isEmpty, "\(key)")
                #expect(frame.contains(model.bars.boundingRect), "\(key)")
                for word in model.signs { #expect(frame.contains(word.point), "\(key)") }
            }
        }
    }
}
