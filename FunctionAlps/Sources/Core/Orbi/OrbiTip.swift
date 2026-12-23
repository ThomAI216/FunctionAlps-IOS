import Foundation

/// The small things Orbi may suggest: a closed list (`TIPS` in `supabase/functions/orbi/orbi.ts`), each with words written here and
/// approved in advance. Plain lifestyle, no health claim. An id this build does not know is not shown.
enum OrbiTip: String, CaseIterable, Sendable, Equatable, Identifiable {
    case water
    case waterBetweenDrinks = "water_between_drinks"
    case eatBeforeGoingOut = "eat_before_going_out"
    case walkAfterMeal = "walk_after_meal"
    case walkNextDay = "walk_next_day"
    case proteinBreakfast = "protein_breakfast"
    case vegetablesNextDay = "vegetables_next_day"
    case lightDinner = "light_dinner"
    case earlyNight = "early_night"
    case daylight
    case easyDay = "easy_day"
    case breathe
    case breakFromSitting = "break_from_sitting"
    case lastCoffeeEarlier = "last_coffee_earlier"

    var id: String { rawValue }

    var line: String {
        switch self {
        case .water: String(localized: "orbi.tip.water", defaultValue: "A glass of water now.")
        case .waterBetweenDrinks: String(localized: "orbi.tip.waterBetween", defaultValue: "A glass of water between drinks.")
        case .eatBeforeGoingOut: String(localized: "orbi.tip.eatBefore", defaultValue: "A real meal before you go out.")
        case .walkAfterMeal: String(localized: "orbi.tip.walkAfter", defaultValue: "A short walk after the meal.")
        case .walkNextDay: String(localized: "orbi.tip.walkNext", defaultValue: "A walk outside tomorrow.")
        case .proteinBreakfast: String(localized: "orbi.tip.proteinBreakfast", defaultValue: "Some protein with breakfast.")
        case .vegetablesNextDay: String(localized: "orbi.tip.vegetablesNext", defaultValue: "Plenty of vegetables tomorrow.")
        case .lightDinner: String(localized: "orbi.tip.lightDinner", defaultValue: "A simple dinner tonight.")
        case .earlyNight: String(localized: "orbi.tip.earlyNight", defaultValue: "An early night.")
        case .daylight: String(localized: "orbi.tip.daylight", defaultValue: "A few minutes of daylight.")
        case .easyDay: String(localized: "orbi.tip.easyDay", defaultValue: "An easy day is fine.")
        case .breathe: String(localized: "orbi.tip.breathe", defaultValue: "A few slow breaths.")
        case .breakFromSitting: String(localized: "orbi.tip.breakSitting", defaultValue: "Stand up and move for a minute.")
        case .lastCoffeeEarlier: String(localized: "orbi.tip.lastCoffee", defaultValue: "Your last coffee a little earlier.")
        }
    }
}
