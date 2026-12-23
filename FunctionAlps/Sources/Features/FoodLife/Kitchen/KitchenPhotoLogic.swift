import Foundation

/// A food read from the photo, as the member checks it: ticked, its amount, where it is.
struct FridgeRow: Identifiable, Equatable, Sendable {
    let id: Int
    var name: String {
        // Another word is another food: the kitchen looks it up again.
        didSet { if name != oldValue { foodItemId = nil } }
    }
    private(set) var foodItemId: String?
    var place: PantryItem.Place
    var grams: Double?
    var count: Int?
    let unit: FridgeFind.Unit?
    let sure: Bool
    var on: Bool

    init(id: Int, find: FridgeFind) {
        self.id = id
        name = find.name
        foodItemId = find.foodItemId
        place = find.place
        grams = find.grams
        count = find.grams == nil ? find.count : nil
        unit = find.unit
        sure = find.sure
        // What the photo does not show clearly is asked, not assumed.
        on = find.sure
    }
}

/// An ingredient on the review page of a photographed recipe.
struct RecipeRow: Identifiable, Equatable, Sendable {
    let id: Int
    var name: String {
        didSet { if name != oldValue { foodItemId = nil } }
    }
    private(set) var foodItemId: String?
    /// For the whole dish; nil = to taste.
    var grams: Double?

    init(id: Int, line: OwnRecipeLine) {
        self.id = id
        name = line.name
        foodItemId = line.foodItemId
        grams = line.grams
    }
}

struct RecipeStepRow: Identifiable, Equatable, Sendable {
    let id: Int
    var text: String
}

/// The page of a photographed recipe while the member checks it.
struct RecipeForm: Equatable, Sendable {
    static let portionsRange = 1...24
    static let minutesRange = 5...600

    var title: String
    /// Nil = the page does not say: the member is asked before it is saved.
    var portions: Int?
    var minutes: Int?
    var lines: [RecipeRow]
    var steps: [RecipeStepRow]
    private var next: Int

    init(_ read: RecipeRead) {
        title = read.title
        portions = read.portions
        minutes = read.minutes
        lines = read.ingredients.enumerated().map { RecipeRow(id: $0.offset, line: $0.element) }
        steps = read.steps.enumerated().map { RecipeStepRow(id: $0.offset, text: $0.element) }
        next = max(read.ingredients.count, read.steps.count)
    }

    /// Adds an empty ingredient and answers its id.
    mutating func addLine() -> Int {
        next += 1
        lines.append(RecipeRow(id: next, line: OwnRecipeLine(name: "", grams: nil, foodItemId: nil)))
        return next
    }

    mutating func movePortions(up: Bool) {
        guard let portions else { self.portions = 2; return }
        self.portions = min(Self.portionsRange.upperBound, max(Self.portionsRange.lowerBound, portions + (up ? 1 : -1)))
    }

    mutating func moveMinutes(up: Bool) {
        let from = minutes ?? 0
        let place = Double(from) / 5
        let next = up ? place.rounded(.down) + 1 : place.rounded(.up) - 1
        minutes = min(Self.minutesRange.upperBound, max(Self.minutesRange.lowerBound, Int(next) * 5))
    }

    /// What is stored; nil while the name, the portions or every ingredient is missing.
    var draft: OwnRecipeDraft? {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let ingredients: [OwnRecipeLine] = lines.compactMap { row in
            let food = row.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return food.isEmpty ? nil : OwnRecipeLine(name: food, grams: row.grams, foodItemId: row.foodItemId)
        }
        guard !name.isEmpty, let portions, !ingredients.isEmpty else { return nil }
        let method = steps.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return OwnRecipeDraft(title: name, portions: portions, minutes: minutes, ingredients: ingredients, steps: method)
    }
}

enum KitchenPhotoLogic {
    static let maxPhotos = 3

    static func rows(_ read: FridgeRead) -> [FridgeRow] {
        read.items.enumerated().map { FridgeRow(id: $0.offset, find: $0.element) }
    }

    /// Only what is ticked goes into the kitchen. A count stays in words, as when it is typed: nobody weighed it.
    static func drafts(_ rows: [FridgeRow], words: (Int, FridgeFind.Unit) -> String = KitchenPhotoWords.count) -> [PantryDraft] {
        let kept: [PantryDraft] = rows.compactMap { row in
            let name = row.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard row.on, !name.isEmpty else { return nil }
            let text: String? = row.grams == nil ? row.count.map { words($0, row.unit ?? .piece) } : nil
            return PantryDraft(name: name, grams: row.grams, qtyText: text, place: row.place, foodItemId: row.foodItemId, source: "hand")
        }
        return Array(kept.prefix(PantryParser.maxItems))
    }

    static func step(_ grams: Double) -> Double {
        if grams >= 1500 { return 100 }
        if grams >= 300 { return 50 }
        return grams >= 100 ? 10 : 5
    }

    /// The next round weight, never under one step.
    static func moved(_ grams: Double, up: Bool) -> Double {
        // Going down from a border, the finer step of what is under it.
        let size = step(up ? grams : grams - 1)
        return min(PantryParser.maxGrams, max(5, PantryLogic.moved(grams, by: size, up: up)))
    }
}

enum KitchenPhotoWords {
    static func amount(_ row: FridgeRow) -> String? {
        if let grams = row.grams { return GroceryLogic.amount(grams.rounded(), unit: "g") }
        return row.count.map { count($0, row.unit ?? .piece) }
    }

    /// "6", "2 jars"
    static func count(_ count: Int, _ unit: FridgeFind.Unit) -> String {
        let one = count == 1
        switch unit {
        case .piece: return "\(count)"
        case .pack: return one ? String(localized: "kitchen.unit.pack", defaultValue: "1 pack") : String(localized: "kitchen.unit.packs", defaultValue: "\(count) packs")
        case .jar: return one ? String(localized: "kitchen.unit.jar", defaultValue: "1 jar") : String(localized: "kitchen.unit.jars", defaultValue: "\(count) jars")
        case .bottle: return one ? String(localized: "kitchen.unit.bottle", defaultValue: "1 bottle") : String(localized: "kitchen.unit.bottles", defaultValue: "\(count) bottles")
        case .tin: return one ? String(localized: "kitchen.unit.tin", defaultValue: "1 tin") : String(localized: "kitchen.unit.tins", defaultValue: "\(count) tins")
        case .bunch: return one ? String(localized: "kitchen.unit.bunch", defaultValue: "1 bunch") : String(localized: "kitchen.unit.bunches", defaultValue: "\(count) bunches")
        }
    }

    static func grams(_ row: RecipeRow) -> String {
        guard let grams = row.grams else { return String(localized: "grocery.toTaste", defaultValue: "to taste") }
        return GroceryLogic.amount(grams.rounded(), unit: "g")
    }
}
