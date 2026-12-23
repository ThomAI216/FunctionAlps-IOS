import Foundation

/// The fifth macro-page entry: fibre, in the shape of the generated ones so its page reads like protein's (owner, 2026-12-22).
/// Every sentence is copy the app already had (the "Plants & Fibre" score, the carbs and calories entries), so nothing here is a
/// new claim. A text of fibre's own is for the practice to write.
extension MacroEducation {
    static var fibre: Entry {
        Entry(
            key: "fibre",
            title: String(localized: "ob.nutrition.i2", defaultValue: "Fibre"),
            tagline: String(localized: "macroEdu.fibre.tagline", defaultValue: "Variety counts alongside the total"),
            why: String(localized: "macroEdu.fibre.why", defaultValue: "Vegetables, fruit, legumes, whole grains, nuts and seeds each bring different fibres, so variety counts alongside the total. Most meals draw their fibre from one or two foods. Adding a third or fourth plant is usually the easiest change to make. Fibre intake across populations is consistently associated with better long-term outcomes; the WHO-commissioned Reynolds 2019 review of 185 studies found the clearest benefits at 25-29 g a day."),
            bestSources: [
                String(localized: "scoreX.digestion.up0", defaultValue: "Legumes & pulses"),
                String(localized: "scoreX.digestion.up1", defaultValue: "Several different vegetables"),
                String(localized: "scoreX.digestion.up2", defaultValue: "Whole grains"),
                String(localized: "scoreX.digestion.up3", defaultValue: "Nuts & seeds"),
                String(localized: "scoreX.glycemic.down2", defaultValue: "Whole fruit"),
            ],
            timing: String(localized: "macroEdu.fibre.timing", defaultValue: "Keep fibre high throughout the day."),
            myths: [
                String(localized: "macroEdu.kcal.myth.1", defaultValue: "Myth: a calorie is a calorie (the same energy from protein, fibre-rich carbs or sugar does not have the same effect on hunger, blood sugar or body composition)"),
            ]
        )
    }

    /// "Understanding your macros": protein, carbs, fats, then fibre.
    static var guide: [Entry] { entries + [fibre] }
}
