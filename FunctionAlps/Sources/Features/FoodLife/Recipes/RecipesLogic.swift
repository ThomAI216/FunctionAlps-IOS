import Foundation

/// What the member looks for in the recipe book.
struct RecipeFilter: Equatable, Sendable {
    static let page = 30
    static let quickMinutes = 20

    var text = ""
    var meal: LifeMeal.Slot?
    var quick = false
    var homeFirst = false
    var vegetarian = false
    var children = false
    var ahead = false
    /// A key of the catalogue, from `RecipesLogic.nutrients`.
    var nutrient: String?
    var limit = RecipeFilter.page

    /// Nothing asked for: the page then opens on the favourites.
    var isOpen: Bool {
        var plain = self
        plain.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        plain.limit = Self.page
        return plain == RecipeFilter()
    }

    var query: RecipeQuery {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // The clinic library's own tags.
        var tags: [String] = []
        if vegetarian { tags.append("vegetarian") }
        if children { tags.append("child-friendly") }
        if ahead { tags.append("batch-friendly") }
        return RecipeQuery(text: words.isEmpty ? nil : words, meal: meal?.rawValue, tags: tags, maxMinutes: quick ? Self.quickMinutes : nil,
                           nutrient: nutrient.map(MicroCoverage.field(for:)), pantryFirst: homeFirst, limit: limit)
    }
}

enum RecipesLogic {
    struct Nutrient: Identifiable, Equatable, Sendable {
        /// The catalogue's key.
        let key: String
        /// The name the server's `micros` use.
        var field: String { MicroCoverage.field(for: key) }
        var id: String { key }
        /// "Omega-3 (EPA + DHA)" → "Omega-3": the figure also counts the plant one.
        var name: String {
            let full = NutrientCatalog.nutrient(key)?.name ?? key
            return full.components(separatedBy: " (").first ?? full
        }
    }

    /// "Rich in": what one asks a recipe book for.
    static let nutrients: [Nutrient] = ["magnesium", "iron", "omega3", "calcium", "zinc", "folate", "vitamin_b12", "vitamin_d3"].map(Nutrient.init(key:))

    static func unit(of field: String) -> String {
        if field.hasSuffix("_mcg") { return "µg" }
        return field.hasSuffix("_mg") ? "mg" : "g"
    }

    /// The portions to cook at home for a meal the plan wrote for `people`.
    static func servings(planned: Int, people: Double?, household: Double?) -> Int {
        guard let household, household > 0 else { return planned }
        let base: Double = max(1, people ?? 1)
        return clamp(Double(planned) * household / base)
    }

    /// The portions a recipe of the book opens on: the household's, else the recipe's own.
    static func servings(household: Double?, recipe: RecipeCard?) -> Int {
        guard let household, household > 0 else { return RecipeLogic.defaultServings(meal: nil, recipe: recipe) }
        return clamp(household)
    }

    /// Two and a half portions are cooked as three.
    private static func clamp(_ portions: Double) -> Int {
        let whole = Int((portions - 0.01).rounded(.up))
        return min(RecipeLogic.servingsRange.upperBound, max(RecipeLogic.servingsRange.lowerBound, whole))
    }

    /// What is left for later when the household has eaten.
    static func kept(cooked: Int, household: Double?) -> Int { max(0, cooked - servings(planned: 1, people: 1, household: household)) }
}
