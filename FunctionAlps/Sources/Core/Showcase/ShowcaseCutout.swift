#if DEBUG
import Foundation

/// The foods behind `-FAShowcase food-cutouts`, with their boxes measured off the plate bundled with
/// the app (`plate-demo.jpg`, 760 x 507). Nothing here is a real person's meal.
enum ShowcaseCutout {
    struct Row: Identifiable, Sendable {
        let id: String
        let item: MealItem
        /// "120 g", "1 tablespoon" — the words on the right of the row.
        let portion: String
    }

    private static func row(
        _ id: String,
        _ name: String,
        kcal: Double, protein: Double, carbs: Double, fat: Double,
        portion: String,
        box: [Double]? = nil
    ) -> Row {
        Row(
            id: "showcase-cutout-\(id)",
            item: MealItem(name: name, kcal: kcal, proteinG: protein, carbsG: carbs, fatG: fat,
                           box: box.flatMap { FoodBox(values: $0) }),
            portion: portion
        )
    }

    /// The photographed bowl. Five foods the model placed, one the photo cut at the top (the round
    /// crop), and two it could never see (the drawn marks).
    static let photographed: [Row] = [
        row("chickpeas", "Chickpeas", kcal: 176, protein: 13, carbs: 22, fat: 4, portion: "120 g",
            box: [0.484, 0.418, 0.134, 0.197]),
        row("avocado", "Avocado", kcal: 98, protein: 1, carbs: 1, fat: 10, portion: "70 g",
            box: [0.326, 0.562, 0.250, 0.300]),
        row("sweetpotato", "Sweet potato", kcal: 80, protein: 2, carbs: 18, fat: 0, portion: "110 g",
            box: [0.599, 0.454, 0.224, 0.300]),
        row("cabbage", "Red cabbage, carrot, radish", kcal: 16, protein: 2, carbs: 2, fat: 0, portion: "80 g",
            box: [0.632, 0.296, 0.197, 0.168]),
        // Runs off the top of the frame: the photo already cut it, so it takes the round crop.
        row("lettuce", "Lettuce", kcal: 9, protein: 1, carbs: 1, fat: 0, portion: "45 g",
            box: [0.533, 0.004, 0.230, 0.286]),
        row("tahini", "Tahini dressing", kcal: 88, protein: 3, carbs: 1, fat: 8, portion: "1 tablespoon"),
        row("salt", "Sea salt", kcal: 0, protein: 0, carbs: 0, fat: 0, portion: "a pinch"),
    ]

    /// A meal with no photo at all: the bar in the food group's colour, and larger words.
    static let spoken: [Row] = [
        row("coffee", "Flat white", kcal: 120, protein: 7, carbs: 10, fat: 6, portion: "250 ml"),
        row("sugar", "Sugar", kcal: 20, protein: 0, carbs: 5, fat: 0, portion: "1 teaspoon"),
        row("croissant", "Croissant", kcal: 272, protein: 6, carbs: 31, fat: 14, portion: "60 g"),
    ]
}
#endif
