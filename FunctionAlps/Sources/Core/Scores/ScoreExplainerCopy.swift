import Foundation

/// The words of a score's two pages, one template for the three scores. ⚠ LEGAL SURFACE: every line describes the MEAL and its
/// nutritional characteristics, never the member's body (score-rename-brief). The keys stay `inflammation` / `glycemic` /
/// `digestion` because they are the DB columns; nothing here prints a key.
struct ScoreExplainerCopy: Sendable {
    /// The "why it matters" shown while the member has no goal this score speaks to.
    let whyForYou: String
    let congrats: String
    let lifts: [String]
    let limits: [String]
    let science: Science

    /// The science in display pieces, cut from the approved explanation: the finding, its study, what counts, what it is not.
    struct Science: Sendable {
        let teaser: String
        /// Grams, when the study gives a figure; without one the headline stands alone.
        var number: String? = nil
        let headline: String
        var body: String? = nil
        let source: String
        let countsTitle: String
        let counts: [String]
        let countsNote: String
        /// What the score is about and what it is not. Always shown whole.
        let describes: String
    }

    static func copy(for kind: MealScoreKind) -> ScoreExplainerCopy {
        switch kind {
        case .digestion:
            return ScoreExplainerCopy(
                whyForYou: String(localized: "scoreX.digestion.why", defaultValue: "Most meals draw their fibre from one or two foods. Adding a third or fourth plant is usually the easiest change to make."),
                congrats: String(localized: "scoreX.digestion.congrats", defaultValue: "A fibre-rich plate drawing on several different plants."),
                lifts: [
                    String(localized: "scoreX.digestion.up0", defaultValue: "Legumes & pulses"),
                    String(localized: "scoreX.digestion.up1", defaultValue: "Several different vegetables"),
                    String(localized: "scoreX.digestion.up2", defaultValue: "Whole grains"),
                    String(localized: "scoreX.digestion.up3", defaultValue: "Nuts & seeds"),
                ],
                limits: [
                    String(localized: "scoreX.digestion.down0", defaultValue: "One plant food only"),
                    String(localized: "scoreX.digestion.down1", defaultValue: "Refined grains"),
                    String(localized: "scoreX.digestion.down2", defaultValue: "No vegetables recorded"),
                    String(localized: "scoreX.digestion.down3", defaultValue: "Plants as a garnish"),
                ],
                science: Science(
                    teaser: String(localized: "scoreS.digestion.teaser", defaultValue: "25 to 29 g a day, and why variety counts"),
                    number: String(localized: "scoreS.digestion.number", defaultValue: "25 to 29"),
                    headline: String(localized: "scoreS.digestion.headline", defaultValue: "of fibre a day: where the clearest benefits were found."),
                    body: String(localized: "scoreS.digestion.body", defaultValue: "Fibre intake across populations is consistently associated with better long-term outcomes."),
                    source: String(localized: "scoreS.digestion.source", defaultValue: "185 studies reviewed for the WHO. Reynolds, 2019"),
                    countsTitle: String(localized: "scoreS.counts.two", defaultValue: "Two things count"),
                    counts: [
                        String(localized: "scoreS.digestion.count0", defaultValue: "How much fibre the meal contains"),
                        String(localized: "scoreS.digestion.count1", defaultValue: "How many different plant foods contributed"),
                    ],
                    countsNote: String(localized: "scoreS.digestion.countsNote", defaultValue: "Vegetables, fruit, legumes, whole grains, nuts and seeds each bring different fibres, so variety counts alongside the total."),
                    describes: String(localized: "scoreS.digestion.describes", defaultValue: "This score describes the food, not your digestion or gut health.")
                )
            )
        case .inflammation:
            return ScoreExplainerCopy(
                whyForYou: String(localized: "scoreX.inflammation.why", defaultValue: "Fat quality moves with the sources on the plate rather than the total. Meals built around olive oil, nuts and oily fish sit at the top of this range."),
                congrats: String(localized: "scoreX.inflammation.congrats", defaultValue: "The fat in this meal comes mostly from whole-food sources."),
                lifts: [
                    String(localized: "scoreX.inflammation.down0", defaultValue: "Olive & rapeseed oil"),
                    String(localized: "scoreX.inflammation.down1", defaultValue: "Nuts, seeds & avocado"),
                    String(localized: "scoreX.inflammation.down2", defaultValue: "Oily fish"),
                    String(localized: "scoreX.inflammation.down3", defaultValue: "Fresh whole foods"),
                ],
                limits: [
                    String(localized: "scoreX.inflammation.up0", defaultValue: "Deep-fried foods"),
                    String(localized: "scoreX.inflammation.up1", defaultValue: "Cured & processed meats"),
                    String(localized: "scoreX.inflammation.up2", defaultValue: "Confectionery"),
                    String(localized: "scoreX.inflammation.up3", defaultValue: "Hard cooking fats"),
                ],
                science: Science(
                    teaser: String(localized: "scoreS.inflammation.teaser", defaultValue: "What kind of fat, not how much"),
                    headline: String(localized: "scoreS.inflammation.headline", defaultValue: "Fat source matters more than fat quantity."),
                    body: String(localized: "scoreS.inflammation.body", defaultValue: "Participants were randomised to a Mediterranean diet with extra olive oil or nuts, or to a low-fat control. The higher-fat arms fared better."),
                    source: String(localized: "scoreS.inflammation.source", defaultValue: "Evidence from the PREDIMED study"),
                    countsTitle: String(localized: "scoreS.counts.two", defaultValue: "Two things count"),
                    counts: [
                        String(localized: "scoreS.inflammation.count0", defaultValue: "Which foods the fat came from"),
                        String(localized: "scoreS.inflammation.count1", defaultValue: "What kind of fat they carry"),
                    ],
                    countsNote: String(localized: "scoreS.inflammation.countsNote", defaultValue: "Total fat is deliberately excluded: a handful of walnuts is almost entirely fat and scores well, while a low-fat biscuit does not."),
                    describes: String(localized: "scoreS.inflammation.describes", defaultValue: "This score describes the meal, not your cholesterol or cardiovascular risk.")
                )
            )
        case .glycemic:
            return ScoreExplainerCopy(
                whyForYou: String(localized: "scoreX.glycemic.why", defaultValue: "Intact carbohydrate sources · whole grains, legumes, whole fruit · carry their fibre with them. Refined flour and sweetened drinks largely do not."),
                congrats: String(localized: "scoreX.glycemic.congrats", defaultValue: "The carbohydrate here arrives largely with its fibre intact."),
                lifts: [
                    String(localized: "scoreX.glycemic.down0", defaultValue: "Whole grains"),
                    String(localized: "scoreX.glycemic.down1", defaultValue: "Legumes & pulses"),
                    String(localized: "scoreX.glycemic.down2", defaultValue: "Whole fruit"),
                    String(localized: "scoreX.glycemic.down3", defaultValue: "Vegetables alongside a starch"),
                ],
                limits: [
                    String(localized: "scoreX.glycemic.up0", defaultValue: "White bread & rice"),
                    String(localized: "scoreX.glycemic.up1", defaultValue: "Sweetened drinks & juice"),
                    String(localized: "scoreX.glycemic.up2", defaultValue: "Confectionery"),
                    String(localized: "scoreX.glycemic.up3", defaultValue: "Refined, low-fibre foods"),
                ],
                science: Science(
                    teaser: String(localized: "scoreS.glycemic.teaser", defaultValue: "1 g of fibre per 10 g of carbohydrate"),
                    number: "1",
                    headline: String(localized: "scoreS.glycemic.headline", defaultValue: "of fibre at least, per 10 g of carbohydrate: a food like that is behaving like an intact whole food."),
                    source: String(localized: "scoreS.glycemic.source", defaultValue: "The widely used 10:1 rule"),
                    countsTitle: String(localized: "scoreS.counts.three", defaultValue: "Three things count"),
                    counts: [
                        String(localized: "scoreS.glycemic.count0", defaultValue: "The ratio of fibre to carbohydrate"),
                        String(localized: "scoreS.glycemic.count1", defaultValue: "How much came from intact sources"),
                        String(localized: "scoreS.glycemic.count2", defaultValue: "An estimate of sugar from sweetened foods"),
                    ],
                    countsNote: String(localized: "scoreS.glycemic.countsNote", defaultValue: "Sugar inside whole fruit, vegetables and plain dairy is not counted against the meal."),
                    describes: String(localized: "scoreS.glycemic.describes", defaultValue: "This is a food-composition estimate, not a measurement or prediction of your individual blood glucose response.")
                )
            )
        }
    }
}

/// The mandatory wording. Verbatim from the legal pack (07_SAFETY_ACCURACY_DISCLAIMERS.md) — do not paraphrase,
/// shorten or reword. `aboutBody` must appear on EVERY surface that shows a score, not only in Terms.
/// On a card that opens the score's page it is in VoiceOver's hint and stands on that page (owner's decision, 2026-12-24).
enum ScoreLegal {
    static var aboutTitle: String { String(localized: "score.about.title", defaultValue: "About this score") }
    static var aboutBody: String {
        String(localized: "score.about.body", defaultValue: "This score describes selected characteristics of the recorded meal. It does not measure or diagnose your body's inflammation, blood glucose, gut health or another medical condition.")
    }
    /// Attached wherever Carb Quality appears.
    static var carbNote: String {
        String(localized: "score.carbNote", defaultValue: "This is a food-composition estimate based on the carbohydrate and fibre recorded in the meal. It is not a measurement or prediction of your individual blood glucose response.")
    }
    /// Wherever a score carries low data confidence.
    static var lowConfidenceNote: String {
        String(localized: "score.lowConfidence", defaultValue: "Some foods in this meal could not be matched precisely to our reference data, so this score is an approximation. Correcting the ingredients will sharpen it.")
    }
}
