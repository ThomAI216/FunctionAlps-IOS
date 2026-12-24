import Foundation

/// What the phone keeps about a card to complete it, try it again or take it back.
struct OrbiMemory {
    struct DayWrite {
        let date: String
        /// Today's own change before this card wrote.
        let before: DayChange?
        let written: LifeDay
        let entry: OrbiDayEntry
    }

    var work: OrbiWork?
    /// Changed with a finger, not written yet (`OrbiModel+Touch`).
    var touched: OrbiAct?
    var settling: Task<Void, Never>?
    var mealId: String?
    var drinks: [Drink] = []
    var day: DayWrite?
    var fills: [OrbiFill] = []
    /// The night they told, and what the check-in had before the first of it.
    var night: (told: OrbiNight, before: SleepSpecials)?
    var ticks: [(id: String, moment: SupplementMoment)] = []
    var habits: [String] = []
    var note: String?
    /// The habits this card created, by the offered item's id.
    var created: [String: String] = [:]
    // The kitchen (OrbiModel+Kitchen)
    var stock: [OrbiStock] = []
    /// The lines this card put on the shopping list.
    var lines: [String] = []
    /// What it did to the groceries (OrbiModel+ShopList).
    var shop: [OrbiShopStep] = []
    /// As it was before the correction, and the week before what they told about their home.
    var mealBefore: MealLog?
    var lifeBefore: FoodLife?
    /// The dish that was planned before this one.
    var planned: OrbiPlanOffer?
    /// The workout as it is kept (OrbiModel+Workout), and the notes about them as they were (OrbiModel+Known).
    var workout: String?
    var notes: [OrbiKnown.Kept] = []
    /// Each date as it was before the change.
    var dates: [(day: String, change: DayChange?)] = []
    /// The photo this card is about, and the words that came with it: in memory only, gone once they are used.
    var photo: Data?
    var photoWords = ""
    /// A written recipe, not a kitchen: what goes on after their yes to such photos.
    var photoIsRecipe = false
}

/// What a card did to the pantry, to take it back.
enum OrbiStock: Equatable {
    case new(id: String)
    case more(id: String, grams: Double)
    case finished(PantryItem)
}
