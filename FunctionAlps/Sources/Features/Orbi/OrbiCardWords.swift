import Foundation

/// The words and the drawing of a card, worked out from what it holds.
enum OrbiCardWords {
    static func yes(_ card: OrbiCard) -> String {
        switch card.result {
        case .plan: String(localized: "orbi.plan.yes", defaultValue: "Yes, change it")
        case .days: String(localized: "orbi.days.yes", defaultValue: "Yes, change my days")
        case .spent: String(localized: "orbi.spent.yes", defaultValue: "Yes, note it")
        case .workoutLog: String(localized: "orbi.log.yes", defaultValue: "Yes, save it")
        case .recalled: String(localized: "orbi.known.forgetAll.yes", defaultValue: "Yes, forget everything")
        case .written: String(localized: "orbi.recipe.keep", defaultValue: "Keep it with my recipes")
        default: String(localized: "orbi.yes", defaultValue: "Yes")
        }
    }

    /// "08:30, 30 min, easy"
    static func entry(_ entry: OrbiDayEntry) -> String {
        [entry.at, DialWords.duration(entry.minutes), entry.effort.map(DayWords.effort)].compactMap { $0 }.joined(separator: ", ")
    }

    static func drink(_ name: String, _ count: Int) -> String { count > 1 ? "\(count) × \(name)" : name }

    /// "08:40, 200 ml"
    static func drinkDetail(ml: Int, count: Int, at: String?) -> String {
        [at, count > 1 ? "\(count) × \(ml) ml" : "\(ml) ml"].compactMap { $0 }.joined(separator: ", ")
    }

    static func figure(_ entry: OrbiDayEntry) -> OrbiFigure {
        switch entry {
        case .training(let session): session.kind == .walk ? .art(.mind) : .art(.move)
        case .moment(let moment):
            switch moment.kind {
            case .move: .art(.move)
            case .breath: .art(.breath)
            case .mindful: .art(.mind)
            case .journal: .art(.sheets)
            }
        }
    }

    static func tone(_ entry: OrbiDayEntry) -> OrbiTone {
        switch entry {
        case .training: .move
        case .moment(let moment): moment.kind == .move ? .move : .quiet
        }
    }

    static func figure(_ signal: SignalKind) -> OrbiFigure {
        switch signal {
        case .sleep: .art(.sleep)
        case .energy: .art(.charge)
        case .mood: .art(.mind)
        case .focus: .art(.deep)
        case .digestion: .art(.gut)
        case .stress: .art(.breath)
        case .motivation: .art(.sun)
        }
    }

    /// For the kinds that are only words.
    static func figure(_ act: OrbiAct.Kind) -> OrbiFigure {
        switch act {
        case .meal, .mealFix, .menu, .seen, .photo, .recipes: .art(.cloud)
        case .drink: .sketch(.cups(1))
        case .workout, .workoutShort, .workoutLog, .exerciseHistory, .showWorkouts, .showExercises, .discomfort: .art(.move)
        case .moment, .play: .art(.breath)
        case .checkin: .art(.sleep)
        case .supplement: .sketch(.pill)
        case .action, .suggestActions: .art(.bloom)
        case .plan, .dayChange, .open: .art(.contour)
        case .message, .note, .memory, .recap: .art(.talk)
        case .question, .answer, .showArticles, .tips: .art(.sun)
        case .kitchen, .pantry, .groceries, .spent, .shopping, .cook, .household: .art(.hob)
        }
    }

    /// "3 min", "3 × 8", "3 × 40 s"
    static func block(_ block: OrbiShortSession.Block) -> String {
        let work: String
        if block.mode == "reps", let reps = block.reps {
            work = String(reps)
        } else if let seconds = block.workSec {
            work = seconds >= 60 && seconds % 60 == 0 ? String(localized: "plan.minutes", defaultValue: "\(seconds / 60) min") : "\(seconds) s"
        } else {
            return "\(block.sets) ×"
        }
        return block.sets > 1 ? "\(block.sets) × \(work)" : work
    }

    /// The signs a dish earned on the menu. What says nothing about a nutrient has no sign.
    static func signs(_ marks: [String]) -> [MealSign] {
        var out: [MealSign] = []
        for mark in marks {
            let sign: MealSign? = switch mark {
            case "protein": .protein
            case "vegetables": .plants
            case "carbs_before", "carbs_after": .carbs
            default: nil
            }
            if let sign, !out.contains(sign) { out.append(sign) }
        }
        return out
    }

    /// The first of a menu, by the meal it is for.
    static func best(hour: Int) -> String {
        switch hour {
        case 11..<15: String(localized: "orbi.menu.best.noon", defaultValue: "The best choice for lunch")
        case 18...23: String(localized: "orbi.menu.best.evening", defaultValue: "The best choice tonight")
        default: String(localized: "menu.best", defaultValue: "Best for today")
        }
    }

    /// What Orbi sees, and what the button under it does.
    static func sees(_ subject: OrbiSeen.Subject) -> String {
        switch subject {
        case .meal: String(localized: "orbi.sees.meal", defaultValue: "I see a meal.")
        case .menu: String(localized: "orbi.sees.menu", defaultValue: "I see a menu.")
        case .supplement: String(localized: "orbi.sees.supplement", defaultValue: "I see a supplement.")
        case .fridge: String(localized: "orbi.sees.fridge", defaultValue: "I see your kitchen.")
        case .recipe: String(localized: "orbi.sees.recipe", defaultValue: "I see a recipe.")
        case .other: String(localized: "orbi.sees.other", defaultValue: "What is it?")
        }
    }

    static func go(_ subject: OrbiSeen.Subject) -> String {
        switch subject {
        case .meal: String(localized: "orbi.go.meal", defaultValue: "Log this meal")
        case .menu: String(localized: "orbi.go.menu", defaultValue: "Read this menu")
        case .supplement: String(localized: "orbi.go.supplement", defaultValue: "Go to its label")
        case .fridge: String(localized: "orbi.go.fridge", defaultValue: "See what there is")
        case .recipe: String(localized: "orbi.go.recipe", defaultValue: "Read this recipe")
        case .other: String(localized: "life.different.leave", defaultValue: "Leave it")
        }
    }
}
