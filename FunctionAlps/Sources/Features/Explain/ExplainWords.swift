import Foundation

/// Every word of the films. Plain textbook facts: no promise, no illness, no amounts. The source of each sentence is in
/// `docs/FOOD_EXPLAINERS.md`; a change here goes there too, for the clinician's check.
extension ExplainFilm {
    var title: String {
        switch self {
        case .foodDay: String(localized: "explain.foodDay.title", defaultValue: "How your food page works")
        case .today: String(localized: "explain.today.title", defaultValue: "How to read your day")
        case .protein: String(localized: "explain.protein.title", defaultValue: "What is protein?")
        case .carbs: String(localized: "explain.carbs.title", defaultValue: "What are carbohydrates?")
        case .fats: String(localized: "explain.fats.title", defaultValue: "What are fats?")
        case .fibre: String(localized: "explain.fibre.title", defaultValue: "What is fibre?")
        case .plantsScore: String(localized: "explain.plantsScore.title", defaultValue: "How the Plants & Fibre score works")
        case .fatScore: String(localized: "explain.fatScore.title", defaultValue: "How the Fat Quality score works")
        case .carbScore: String(localized: "explain.carbScore.title", defaultValue: "How the Carb Quality score works")
        case .micros: String(localized: "explain.micros.title", defaultValue: "What are vitamins and minerals?")
        }
    }

    /// What VoiceOver says of the card and of the line that stays once it has gone.
    var watch: String {
        switch self {
        case .foodDay: String(localized: "explain.foodDay.watch", defaultValue: "Watch: how this page works")
        case .today: String(localized: "explain.today.watch", defaultValue: "Watch: how to read your day")
        case .protein: String(localized: "explain.protein.watch", defaultValue: "Watch: what is protein?")
        case .carbs: String(localized: "explain.carbs.watch", defaultValue: "Watch: what are carbohydrates?")
        case .fats: String(localized: "explain.fats.watch", defaultValue: "Watch: what are fats?")
        case .fibre: String(localized: "explain.fibre.watch", defaultValue: "Watch: what is fibre?")
        case .plantsScore: String(localized: "explain.plantsScore.watch", defaultValue: "Watch: the Plants & Fibre score")
        case .fatScore: String(localized: "explain.fatScore.watch", defaultValue: "Watch: the Fat Quality score")
        case .carbScore: String(localized: "explain.carbScore.watch", defaultValue: "Watch: the Carb Quality score")
        case .micros: String(localized: "explain.micros.watch", defaultValue: "Watch: what are vitamins and minerals?")
        }
    }

    /// One sentence for each beat.
    var lines: [String] {
        switch self {
        case .foodDay: [
            String(localized: "explain.foodDay.1", defaultValue: "One picture, and your numbers fill in."),
            String(localized: "explain.foodDay.2", defaultValue: "Each meal rises in orange. Digestion comes after it, in light green."),
            String(localized: "explain.foodDay.3", defaultValue: "Three lines go with it: protein in pink, carbs in blue, fats in yellow."),
            String(localized: "explain.foodDay.4", defaultValue: "When your practitioner shares a meal plan, its recipes and your grocery list are here too."),
        ]
        case .today: [
            String(localized: "explain.today.1", defaultValue: "Each meal adds to your day: energy, protein, carbs, fats and fibre."),
            String(localized: "explain.today.2", defaultValue: "The lines show how close you are to your targets."),
            String(localized: "explain.today.3", defaultValue: "Tap one to open it: your week, day by day, and the foods it comes from."),
        ]
        case .protein: [
            String(localized: "explain.protein.1", defaultValue: "Proteins are long chains of small parts: the amino acids."),
            String(localized: "explain.protein.2", defaultValue: "Each chain folds into its own shape, and the shape gives it its job."),
            String(localized: "explain.protein.3", defaultValue: "Your body takes the proteins you eat apart into amino acids, and builds its own with them."),
            String(localized: "explain.protein.4", defaultValue: "They repair and build muscle, and much more."),
            String(localized: "explain.protein.5", defaultValue: "You find them in eggs, fish, yoghurt, lentils and beans."),
        ]
        case .carbs: [
            String(localized: "explain.carbs.1", defaultValue: "Carbohydrates are sugars: some alone, some linked in long chains."),
            String(localized: "explain.carbs.2", defaultValue: "Sugar on its own passes into the blood quickly."),
            String(localized: "explain.carbs.3", defaultValue: "Starch still wrapped in its fibre is taken apart link by link, more slowly."),
            String(localized: "explain.carbs.4", defaultValue: "Your brain and your muscles run on them."),
            String(localized: "explain.carbs.5", defaultValue: "Whole grains, legumes and whole fruit carry their fibre with them."),
        ]
        case .fats: [
            String(localized: "explain.fats.1", defaultValue: "Fats are long chains too: the fatty acids, held three by three."),
            String(localized: "explain.fats.2", defaultValue: "Straight chains pack tight, like butter. Kinked ones stay loose, like olive oil."),
            String(localized: "explain.fats.3", defaultValue: "Every cell of your body is wrapped in a thin double layer of fats."),
            String(localized: "explain.fats.4", defaultValue: "Your body cannot make the omega-3 called ALA: food has to bring it. From ALA it makes only a little EPA and DHA, so oily fish counts."),
            String(localized: "explain.fats.5", defaultValue: "Olive oil, nuts, avocado and oily fish bring mostly kinked chains."),
        ]
        case .fibre: [
            String(localized: "explain.fibre.1", defaultValue: "Fibre is the part of plants your body cannot fully digest."),
            String(localized: "explain.fibre.2", defaultValue: "The rest of your meal is taken up on the way. Fibre travels on."),
            String(localized: "explain.fibre.3", defaultValue: "In the large intestine, it feeds the bacteria that live there."),
            String(localized: "explain.fibre.4", defaultValue: "They turn it into short chains, a fuel for the cells of your gut wall."),
            String(localized: "explain.fibre.5", defaultValue: "Vegetables, fruit, legumes, whole grains, nuts and seeds each bring different fibres."),
        ]
        case .plantsScore: [
            String(localized: "explain.plantsScore.1", defaultValue: "This score looks at the plants in a meal, from 0 to 100."),
            String(localized: "explain.plantsScore.2", defaultValue: "First, how much fibre the meal contains."),
            String(localized: "explain.plantsScore.3", defaultValue: "Then, how many different plants. The first ones add the most."),
            String(localized: "explain.plantsScore.4", defaultValue: "Last, how much of the plate is plants."),
            ScoreExplainerCopy.copy(for: .digestion).science.describes,
        ]
        case .fatScore: [
            String(localized: "explain.fatScore.1", defaultValue: "This score looks at where the fat comes from, not at how much there is."),
            String(localized: "explain.fatScore.2", defaultValue: "Nuts, olive oil and oily fish lift it most. Fried food and processed meat lift it least."),
            String(localized: "explain.fatScore.3", defaultValue: "Then, the share of unsaturated fat: the kinked chains."),
            String(localized: "explain.fatScore.4", defaultValue: "Omega-3 adds a little more."),
            ScoreExplainerCopy.copy(for: .inflammation).science.describes,
        ]
        case .carbScore: [
            String(localized: "explain.carbScore.1", defaultValue: "This score asks how much of the carbohydrate still comes with its fibre."),
            String(localized: "explain.carbScore.2", defaultValue: "First, how much fibre there is for the carbohydrate."),
            String(localized: "explain.carbScore.3", defaultValue: "Then, how much comes from whole foods: grains, legumes, vegetables, fruit."),
            String(localized: "explain.carbScore.4", defaultValue: "Last, an estimate of the sugar in sweetened foods. The sugar inside whole fruit does not count."),
            ScoreExplainerCopy.copy(for: .glycemic).science.describes,
        ]
        case .micros: [
            String(localized: "explain.micros.1", defaultValue: "Vitamins are small molecules. Minerals are elements, like iron and zinc."),
            String(localized: "explain.micros.2", defaultValue: "You need far less of them than of protein, carbs or fats."),
            String(localized: "explain.micros.3", defaultValue: "Many of them help enzymes, the small tools that run your body's reactions."),
            String(localized: "explain.micros.4", defaultValue: "Iron, for example, holds the oxygen your blood carries."),
            String(localized: "explain.micros.5", defaultValue: "Your body cannot make most of them: they come from food."),
        ]
        }
    }

    var length: String { String(localized: "explain.seconds", defaultValue: "\(timeline.seconds) seconds") }
}

/// The words of the player's own controls.
enum ExplainWords {
    static func step(_ beat: Int, of count: Int) -> String { String(localized: "explain.step", defaultValue: "Step \(beat + 1) of \(count)") }
    static var shelf: String { String(localized: "explain.shelf", defaultValue: "Short films") }
    static var dismiss: String { String(localized: "explain.dismiss", defaultValue: "Hide this film") }
    static var back: String { String(localized: "explain.back", defaultValue: "Previous") }
    static var next: String { String(localized: "explain.next", defaultValue: "Next") }
    static var pause: String { String(localized: "explain.pause", defaultValue: "Pause") }
    static var play: String { String(localized: "explain.play", defaultValue: "Play") }
    static var replay: String { String(localized: "explain.replay", defaultValue: "Watch again") }
}
