import Foundation

/// The words around a topic: the link on a food page and the questions the coach offers to start with.
enum CoachTopics {
    /// A nutrient's name as it reads inside a sentence: "Magnesium" → "magnesium", "ALA" stays.
    static func nutrientName(_ key: String) -> String? {
        guard let name = NutrientCatalog.nutrient(key)?.name, let first = name.first else { return nil }
        guard name.dropFirst().first?.isLowercase == true else { return name }
        return first.lowercased() + String(name.dropFirst())
    }

    static func linkTitle(_ topic: String?) -> String {
        switch topic {
        case "protein": return String(localized: "coach.link.protein", defaultValue: "Ask Orbi about your protein")
        case "carbs": return String(localized: "coach.link.carbs", defaultValue: "Ask Orbi about your carbs")
        case "fat": return String(localized: "coach.link.fat", defaultValue: "Ask Orbi about your fat")
        case "kcal": return String(localized: "coach.link.kcal", defaultValue: "Ask Orbi about your energy")
        default:
            guard let name = topic.flatMap(nutrientName) else {
                return String(localized: "coach.link.day", defaultValue: "Ask Orbi about your day")
            }
            return String(localized: "coach.link.nutrient", defaultValue: "Ask Orbi about your \(name)")
        }
    }

    static func starters(_ topic: String?) -> [String] {
        switch topic {
        case "protein":
            return [
                String(localized: "coach.start.protein.today", defaultValue: "How am I doing on protein today?"),
                String(localized: "coach.start.protein.foods", defaultValue: "Which foods would add protein?"),
                String(localized: "coach.start.protein.meal", defaultValue: "A simple breakfast with more protein?"),
            ]
        case "carbs":
            return [
                String(localized: "coach.start.carbs.today", defaultValue: "How are my carbs today?"),
                String(localized: "coach.start.carbs.foods", defaultValue: "Which carbs bring more fibre?"),
                String(localized: "coach.start.carbs.swap", defaultValue: "A simple swap for white bread?"),
            ]
        case "fat":
            return [
                String(localized: "coach.start.fat.today", defaultValue: "How much fat did I log today?"),
                String(localized: "coach.start.fat.foods", defaultValue: "Where do I find unsaturated fats?"),
                String(localized: "coach.start.fat.swap", defaultValue: "A simple swap for a richer sauce?"),
            ]
        case "kcal":
            return [
                String(localized: "coach.start.kcal.today", defaultValue: "How close am I to my energy target today?"),
                String(localized: "coach.start.kcal.meal", defaultValue: "Which meal gave me the most energy?"),
                String(localized: "coach.start.kcal.snack", defaultValue: "A filling, simple snack idea?"),
            ]
        default:
            guard let name = topic.flatMap(nutrientName) else {
                return [
                    String(localized: "coach.start.day.look", defaultValue: "How does my day look so far?"),
                    String(localized: "coach.start.day.next", defaultValue: "What could I add to my next meal?"),
                    String(localized: "coach.start.day.cook", defaultValue: "What can I cook with what I have?"),
                    String(localized: "coach.start.day.week", defaultValue: "How was my week?"),
                ]
            }
            return [
                String(localized: "coach.start.nutrient.logged", defaultValue: "How much \(name) have I logged?"),
                String(localized: "coach.start.nutrient.foods", defaultValue: "Which foods bring \(name)?"),
                String(localized: "coach.start.nutrient.meal", defaultValue: "A meal idea with \(name)?"),
            ]
        }
    }
}
