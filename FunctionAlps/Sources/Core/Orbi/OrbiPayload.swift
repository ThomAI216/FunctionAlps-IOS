import Foundation

// What the newer acts carry (docs/orbi.md, "The acts"). Everything on them was found by the server in the member's own data, under their session; the phone
// shows it and does what they tap. A payload that cannot be read makes its act skipped, never the reply.

/// A food named by the member, or seen on their photo.
struct OrbiFood: Codable, Sendable, Equatable, Hashable, Identifiable {
    let name: String
    /// "6", "2 packs".
    var qty: String?
    var grams: Double?
    /// fridge · freezer · cupboard; nil = the server chooses by the food.
    var place: String?
    /// Our food, when the kitchen service recognised it.
    var foodItemId: String?
    /// False = the photo does not show clearly what it is: the member is asked, it is never kept by itself.
    var sure: Bool?
    var id: String { name }

    /// `source`: the pantry knows groceries, hand and voice.
    func draft(source: String) -> PantryDraft {
        PantryDraft(name: name, grams: grams, qtyText: qty, place: place.flatMap(PantryItem.Place.init(rawValue:)), foodItemId: foodItemId, source: source)
    }
}

/// The planned meal a recipe may take the place of: the plan's own swap list allows it.
struct OrbiPlanOffer: Decodable, Sendable, Equatable {
    let slotId: String
    let date: String
    /// What is planned now: the way back.
    let recipeId: String
    let title: String
}

struct OrbiRecipe: Decodable, Sendable, Equatable, Identifiable {
    let card: RecipeSuggestion
    /// What they have that goes in it, in their words.
    let uses: [String]
    /// planned · at_home · budget · after_training · before_training · protein · light · quick. A code this build does not know is ignored.
    let reasons: [String]
    /// Why it suits them, in one or two plain sentences.
    let why: String
    /// Nil = it is planned already, there is no such meal in the plan, or the plan does not allow it: no "put it in my plan".
    let plan: OrbiPlanOffer?

    var id: String { card.id }
    var missing: [String] { card.missing ?? [] }

    init(card: RecipeSuggestion, uses: [String] = [], reasons: [String] = [], why: String = "", plan: OrbiPlanOffer? = nil) {
        self.card = card; self.uses = uses; self.reasons = reasons; self.why = why; self.plan = plan
    }

    private enum CodingKeys: String, CodingKey { case uses, reasons, why, plan }

    init(from decoder: any Decoder) throws {
        card = try RecipeSuggestion(from: decoder)
        let c = try decoder.container(keyedBy: CodingKeys.self)
        uses = try c.decodeIfPresent([String].self, forKey: .uses) ?? []
        reasons = try c.decodeIfPresent([String].self, forKey: .reasons) ?? []
        why = try c.decodeIfPresent(String.self, forKey: .why) ?? ""
        plan = try c.decodeIfPresent(OrbiPlanOffer.self, forKey: .plan)
    }
}

/// `kitchen`: one to three recipes from what is at home, the plan, the money and the time.
struct OrbiKitchen: Decodable, Sendable, Equatable {
    struct Budget: Decodable, Sendable, Equatable {
        let weeklyChf: Double
        let estimateChf: Double?
        let spentChf: Double
    }
    /// breakfast · lunch · snack · dinner
    let slot: String
    let date: String
    let portions: Double?
    /// Nil = they have not set an amount for the week.
    let budget: Budget?
    let recipes: [OrbiRecipe]
}

/// `pantry`: what comes in, and what is finished (found by the server among what they have).
struct OrbiPantryChange: Decodable, Sendable, Equatable {
    struct Gone: Decodable, Sendable, Equatable, Identifiable { let id: String; let name: String }
    let add: [OrbiFood]
    let remove: [Gone]

    init(add: [OrbiFood] = [], remove: [Gone] = []) { self.add = add; self.remove = remove }
    private enum CodingKeys: String, CodingKey { case add, remove }
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        add = try c.decodeIfPresent([OrbiFood].self, forKey: .add) ?? []
        remove = try c.decodeIfPresent([Gone].self, forKey: .remove) ?? []
    }
}

/// `groceries`
struct OrbiGroceries: Decodable, Sendable, Equatable { let add: [OrbiFood] }

/// `spent`
struct OrbiSpent: Decodable, Sendable, Equatable {
    let chf: Double
    var label: String?
}

/// `day_change`: one or several dates that leave the usual week.
struct OrbiDays: Decodable, Sendable, Equatable {
    let kind: DayChange.Kind
    let from: String
    let to: String
    var at: String?
    var people: Int?

    static let most = 14

    /// Every date from the first to the last, two weeks at most.
    var dates: [String] {
        var out: [String] = [], day = from
        while day <= to, out.count < Self.most {
            out.append(day)
            guard let next = PlanDates.adding(1, to: day) else { break }
            day = next
        }
        return out
    }

    var change: DayChange { DayChange(kind: kind, at: at, people: people, day: nil) }
}

/// `workout_short`: today's session in fewer minutes, from its own exercises.
struct OrbiShortSession: Decodable, Sendable, Equatable {
    struct Block: Decodable, Sendable, Equatable, Identifiable {
        /// The block's id in the session.
        let id: String
        let name: String
        let nameFr: String?
        /// time · reps
        let mode: String
        let reps: Int?
        let workSec: Int?
        let sets: Int
        let fullSets: Int
    }
    /// What they asked for.
    let wanted: Int
    let sessionId: String
    let entryId: String
    let title: String
    let at: String?
    /// About, as the practice counts its sessions.
    let minutes: Int
    let fullMinutes: Int
    let blocks: [Block]

    /// The practice's session with only these blocks and sets: for the player. Nil when it is another session, or has changed since.
    func session(from full: TrainingSession) -> TrainingSession? {
        guard full.id.lowercased() == sessionId.lowercased() else { return nil }
        let kept: [TrainingBlock] = blocks.compactMap { short in
            guard let block = full.block(id: short.id) else { return nil }
            return TrainingBlock(id: block.id, position: block.position, level: block.level, mode: block.mode, workSec: block.workSec, reps: block.reps,
                                 sets: min(block.sets, max(1, short.sets)), restSec: block.restSec, note: block.note, exercise: block.exercise, variation: block.variation)
        }
        guard kept.count == blocks.count, !kept.isEmpty else { return nil }
        return TrainingSession(id: full.id, title: full.title, goal: full.goal, estMinutes: minutes, carePlanItemId: full.carePlanItemId, blocks: kept,
                               youtubeUrl: nil, descriptionMd: full.descriptionMd, takeaways: full.takeaways, inLibrary: full.inLibrary, level: full.level,
                               audience: full.audience, focus: full.focus, primaryMuscles: full.primaryMuscles, secondaryMuscles: full.secondaryMuscles, equipment: full.equipment)
    }
}

/// `answer`: Orbi's own answer to a general question. `OrbiReply.say` is its first sentence.
struct OrbiAnswer: Decodable, Sendable, Equatable {
    /// An hour of today behind the answer: wake · meal · caffeine · training.
    struct Moment: Decodable, Sendable, Equatable {
        let kind: String
        let at: String
        var name: String?
        var minutes: Int?
    }
    let words: String
    /// Library slugs to read on.
    let articles: [String]
    let moments: [Moment]

    init(words: String, articles: [String] = [], moments: [Moment] = []) { self.words = words; self.articles = articles; self.moments = moments }
    private enum CodingKeys: String, CodingKey { case words, articles, moments }
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        words = try c.decode(String.self, forKey: .words)
        articles = try c.decodeIfPresent([String].self, forKey: .articles) ?? []
        moments = try c.decodeIfPresent([Moment].self, forKey: .moments) ?? []
    }
}

/// `seen`: what a photo shows, and nothing more. Nothing is done with it before the member says it is right.
struct OrbiSeen: Decodable, Sendable, Equatable {
    /// `fridge` = any food that is stored or was just bought. `recipe` = a written one.
    enum Subject: String, Decodable, Sendable, CaseIterable { case meal, menu, supplement, fridge, recipe, other }
    let of: Subject

    init(of: Subject) { self.of = of }
    private enum CodingKeys: String, CodingKey { case of }
    init(from decoder: any Decoder) throws {
        of = Subject(rawValue: try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .of)) ?? .other
    }
}

/// `menu`: the two or three dishes that suit the day, and the whole card behind them.
struct OrbiMenu: Decodable, Sendable, Equatable {
    struct Pick: Decodable, Sendable, Equatable, Identifiable {
        let dish: MenuScan.Dish
        let why: String
        var id: String { dish.id }

        init(dish: MenuScan.Dish, why: String) { self.dish = dish; self.why = why }
        private enum CodingKeys: String, CodingKey { case why }
        init(from decoder: any Decoder) throws {
            dish = try MenuScan.Dish(from: decoder)
            why = try decoder.container(keyedBy: CodingKeys.self).decodeIfPresent(String.self, forKey: .why) ?? ""
        }
    }
    let picks: [Pick]
    let dishes: [MenuScan.Dish]
    /// We know of no food this member avoids: the card says to tell the restaurant about any allergy.
    let nothingNoted: Bool?
}

enum OrbiPayload: Sendable, Equatable {
    case none
    case kitchen(OrbiKitchen)
    case pantry(OrbiPantryChange)
    case groceries(OrbiGroceries)
    case spent(OrbiSpent)
    case days(OrbiDays)
    case short(OrbiShortSession)
    case answer(OrbiAnswer)
    case seen(OrbiSeen)
    case menu(OrbiMenu)
    case shopping(OrbiShop)
    case household(OrbiHousehold)
    case cook(OrbiCook)
    case mealFix(OrbiMealFix)
    case play(OrbiPlay)
    case workoutLog(OrbiWorkoutLog)
    case history(OrbiExerciseHistory)
    case memory(OrbiRecall)
    case recap(OrbiRecap)

    init(_ type: OrbiAct.Kind, from decoder: any Decoder) throws {
        switch type {
        case .kitchen: self = .kitchen(try OrbiKitchen(from: decoder))
        case .pantry: self = .pantry(try OrbiPantryChange(from: decoder))
        case .groceries: self = .groceries(try OrbiGroceries(from: decoder))
        case .spent: self = .spent(try OrbiSpent(from: decoder))
        case .dayChange: self = .days(try OrbiDays(from: decoder))
        case .workoutShort: self = .short(try OrbiShortSession(from: decoder))
        case .answer: self = .answer(try OrbiAnswer(from: decoder))
        case .seen: self = .seen(try OrbiSeen(from: decoder))
        case .menu: self = .menu(try OrbiMenu(from: decoder))
        case .shopping: self = .shopping(try OrbiShop(from: decoder))
        case .household: self = .household(try OrbiHousehold(from: decoder))
        case .cook: self = .cook(try OrbiCook(from: decoder))
        case .mealFix: self = .mealFix(try OrbiMealFix(from: decoder))
        case .play: self = .play(try OrbiPlay(from: decoder))
        case .workoutLog: self = .workoutLog(try OrbiWorkoutLog(from: decoder))
        case .exerciseHistory: self = .history(try OrbiExerciseHistory(from: decoder))
        case .memory: self = .memory(try OrbiRecall(from: decoder))
        case .recap: self = .recap(try OrbiRecap(from: decoder))
        default: self = .none
        }
    }
}
