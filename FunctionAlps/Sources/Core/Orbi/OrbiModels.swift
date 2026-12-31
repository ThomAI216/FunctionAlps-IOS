import Foundation

// The `orbi` function's request and reply (docs/orbi.md): whatever the member says → the acts to do, one card each.

struct OrbiNamed: Encodable, Sendable, Equatable { let id: String; let name: String }
struct OrbiTurn: Encodable, Sendable, Equatable { let role: String; let text: String }
/// A food the kitchen's service read on a photo.
struct OrbiKitchenFood: Encodable, Sendable, Equatable { let name: String; let foodItemId: String? }
/// An act already done in this conversation, under the phone's own ref.
struct OrbiRecent: Encodable, Sendable, Equatable { let ref: String; let type: String; let about: String }

struct OrbiRequest: Encodable, Sendable, Equatable {
    let text: String
    let locale: String
    let timeZone: String
    let page: String
    let menu: NoteExtraction.Menu?
    let history: [OrbiTurn]
    let drinks: [OrbiNamed]
    let actions: [OrbiNamed]
    let supplements: [OrbiNamed]
    /// What exists today in the app, read under the member's own session: Orbi offers nothing else.
    var workouts: [OrbiNamed] = []
    var exercises: [OrbiNamed] = []
    var articles: [OrbiNamed] = []
    var bank: [OrbiNamed] = []
    let recent: [OrbiRecent]
    /// A JPEG in base64: looked at once by the server, never kept. `photoOf` "menu" = the member said so, and it is read; nil = Orbi says what it is.
    var image: String?
    var photoOf: String?
    /// The foods of a kitchen photo, read by the kitchen's own service: they count as being at home for this question.
    var kitchenSeen: [OrbiKitchenFood]?
    /// The acts this build knows (docs/orbi.md). 3 = also a question with answers to tap, and `play`. 4 = also a workout with its exercises, what he knows, the recap.
    /// 5 = also cards while they talk, habits in the gaps, `looking`.
    /// 6 = also the hours of a night (`OrbiNight`).
    /// 7 = also his own question when he opens (`mode: "coach"`).
    let actsVersion = 7
    /// What can start inside the conversation.
    var play: [OrbiPlayItem]?
    /// The exploration under way, and their sentences of the last 24 hours.
    var thread: OrbiThread?
    var daySaid: [String]?
    /// The shopping list that waits for a yes, and whether it only has to be worked out again (a change by touch: no model is asked).
    var proposal: OrbiProposal?
    var recount: Bool?
    /// The language the ear heard: fr, en, de or it.
    var heard: String?
    /// The last workout told, as its card stands.
    var workout: OrbiWorkoutDraft?
    /// The cards a recap has shown, and what he was curious about in the last 24 hours: neither comes twice.
    var recapped: [String]?
    var asked: [String]?
    /// A paragraph told aloud (docs/orbi.md, "While they talk, and when they have finished"): "live" at a breath, "end" once; nil = typed, or tapped.
    var mode: String?
    var talk: String?
    var part: Int?
    var cardsSoFar: [OrbiLiveCard]?
    /// What he wanted to look at, sent back as it came.
    var look: [OrbiLook]?
    /// `mode: "coach"`: the questions he opened with lately, and how much he may.
    var coach: OrbiCoachSent?
}

extension OrbiRequest {
    /// Without a word of the conversation: for what is no question.
    var unspoken: OrbiRequest {
        var out = OrbiRequest(text: "", locale: locale, timeZone: timeZone, page: page, menu: nil, history: [], drinks: [], actions: [], supplements: [], recent: [])
        out.mode = mode
        out.coach = coach
        return out
    }
}

/// One thing to do. A field the member did not say is nil. The decoder has converted the wire's snake_case.
struct OrbiAct: Decodable, Sendable, Equatable {
    enum Kind: String, Decodable, Sendable {
        case meal, drink, workout, moment, checkin, supplement, action, plan, question, open, message, note
        case showWorkouts = "show_workouts", showExercises = "show_exercises", showArticles = "show_articles", suggestActions = "suggest_actions"
        case recipes, tips, photo, discomfort
        case kitchen, pantry, groceries, spent, answer, seen, menu
        case dayChange = "day_change", workoutShort = "workout_short"
        case shopping, household, cook, play, mealFix = "meal_fix"
        case workoutLog = "workout_log", exerciseHistory = "exercise_history", memory, recap
    }

    let type: Kind
    var ref: String?
    var slot: String?
    /// "HH:mm".
    var at: String?
    var words: String?
    var id: String?
    var ml: Int?
    var count: Int?
    /// A workout's or a moment's kind.
    var kind: String?
    var name: String?
    var minutes: Int?
    var effort: String?
    /// A check-in's day: today or yesterday.
    var day: String?
    /// A check-in's answers, by path.
    var answers = NoteExtraction.Proposal()
    var ids: [String] = []
    var scope: String?
    var page: String?
    /// Recipes: what to search, the longest time, several days ahead.
    var query: String?
    var maxMinutes: Int?
    var prep: Bool?
    /// A photo of: meal, menu, supplement, fridge, recipe.
    var of: String?
    /// Where it is, for the app's own form (`OrbiAche`).
    var area: String?
    /// A check-in's one subject, the figure they said for it, and a few lines in their own words.
    var about: String?
    var score: Int?
    var ticks: [String] = []
    /// When they went to bed and got up, as they said it.
    var night: OrbiNight?
    /// The fields filled from their habits.
    var asUsual: [String] = []
    /// What the newer acts carry (`OrbiPayload`).
    var payload: OrbiPayload = .none

    private enum CodingKeys: String, CodingKey { case type, ref, slot, at, words, id, ml, count, kind, name, minutes, effort, day, ids, scope, page, query, maxMinutes, prep, of, area, about, sliders, ticks, night, asUsual }
    private struct Scored: Decodable { let score: Int? }

    init(type: Kind, ref: String? = nil, slot: String? = nil, at: String? = nil, words: String? = nil, id: String? = nil, ml: Int? = nil, count: Int? = nil,
         kind: String? = nil, name: String? = nil, minutes: Int? = nil, effort: String? = nil, day: String? = nil,
         answers: NoteExtraction.Proposal = NoteExtraction.Proposal(), ids: [String] = [], scope: String? = nil, page: String? = nil,
         query: String? = nil, maxMinutes: Int? = nil, prep: Bool? = nil, of: String? = nil, area: String? = nil, payload: OrbiPayload = .none) {
        self.type = type; self.ref = ref; self.slot = slot; self.at = at; self.words = words; self.id = id; self.ml = ml; self.count = count
        self.kind = kind; self.name = name; self.minutes = minutes; self.effort = effort; self.day = day
        self.answers = answers; self.ids = ids; self.scope = scope; self.page = page
        self.query = query; self.maxMinutes = maxMinutes; self.prep = prep; self.of = of; self.area = area
        self.payload = payload
    }

    /// Only the type has to be there, and be one this build knows. A field of the wrong shape reads as not said; a payload of the wrong shape is no act.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try c.decode(Kind.self, forKey: .type)
        func text(_ key: CodingKeys) -> String? { (try? c.decodeIfPresent(String.self, forKey: key)) ?? nil }
        func number(_ key: CodingKeys) -> Int? { (try? c.decodeIfPresent(Int.self, forKey: key)) ?? nil }
        ref = text(.ref); slot = text(.slot); at = text(.at); words = text(.words); id = text(.id); kind = text(.kind); name = text(.name)
        effort = text(.effort); day = text(.day); scope = text(.scope); page = text(.page)
        ml = number(.ml); count = number(.count); minutes = number(.minutes)
        ids = ((try? c.decodeIfPresent([String].self, forKey: .ids)) ?? nil) ?? []
        answers = (try? NoteExtraction.Proposal(from: decoder)) ?? NoteExtraction.Proposal()
        query = text(.query); of = text(.of); area = text(.area); maxMinutes = number(.maxMinutes)
        prep = (try? c.decodeIfPresent(Bool.self, forKey: .prep)) ?? nil
        about = text(.about)
        ticks = ((try? c.decodeIfPresent([String].self, forKey: .ticks)) ?? nil) ?? []
        night = (try? c.decodeIfPresent(OrbiNight.self, forKey: .night)) ?? nil
        asUsual = ((try? c.decodeIfPresent([String].self, forKey: .asUsual)) ?? nil) ?? []
        score = ((try? c.decodeIfPresent([Scored].self, forKey: .sliders)) ?? nil)?.compactMap(\.score).first
        payload = try OrbiPayload(type, from: decoder)
    }

    /// This act completed by what was said later: a value the new one brings replaces the old.
    func merging(_ later: OrbiAct) -> OrbiAct {
        var out = self
        out.ref = later.ref ?? ref
        out.slot = later.slot ?? slot
        out.at = later.at ?? at
        out.words = later.words ?? words
        out.id = later.id ?? id
        out.ml = later.ml ?? ml
        out.count = later.count ?? count
        out.kind = later.kind ?? kind
        out.name = later.name ?? name
        out.minutes = later.minutes ?? minutes
        out.effort = later.effort ?? effort
        out.day = later.day ?? day
        out.answers.sliders.merge(later.answers.sliders) { _, new in new }
        out.answers.pills.merge(later.answers.pills) { _, new in new }
        out.ids = ids + later.ids.filter { !ids.contains($0) }
        out.scope = later.scope ?? scope
        out.page = later.page ?? page
        out.query = later.query ?? query
        out.maxMinutes = later.maxMinutes ?? maxMinutes
        out.prep = later.prep ?? prep
        out.of = later.of ?? of
        out.area = later.area ?? area
        out.about = later.about ?? about
        out.score = later.score ?? (later.answers.sliders.isEmpty ? score : nil)
        out.ticks = ticks + later.ticks.filter { !ticks.contains($0) }
        out.night = night?.merging(later.night) ?? later.night
        if !later.asUsual.isEmpty { out.asUsual = later.asUsual }
        // A yes adds nothing to the list it is said to.
        if case .shopping(let shop) = later.payload, shop.step == .yes { return out }
        if later.payload != .none { out.payload = later.payload }
        return out
    }
}

struct OrbiReply: Decodable, Sendable, Equatable {
    struct Fixed: Decodable, Sendable, Equatable { let kind: String; let answer: String }

    let say: String?
    let asks: OrbiAsk?
    /// His question's words.
    var ask: String? { asks?.text }
    let acts: [OrbiAct]
    let fixed: Fixed?
    /// They asked what only a practitioner may answer: `say` is the fixed sentence, with the way to write.
    let referral: Bool
    /// What the app read for this answer (pantry, budget, meals…), by the server's names.
    let looked: [String]
    /// The exploration goes on (`OrbiThread`); nil = over, or none.
    let topic: String?
    /// "end" = the answer to a whole paragraph: the cards made on the way are written now, and by nothing else.
    var mode: String?
    /// "end": the cards made on the way that were a mistake.
    var gone: [String] = []
    /// He looks further before he answers: the words to show, and what to send back.
    var looking: OrbiLooking?
    /// `mode: "coach"`: his question, and the next day he will have one.
    var coach: OrbiCoachAsk?
    var later: String?
    /// These words (or this tap) answered his question.
    var answered = false

    init(say: String? = nil, ask: String? = nil, asks: OrbiAsk? = nil, acts: [OrbiAct] = [], fixed: Fixed? = nil, referral: Bool = false, looked: [String] = [], topic: String? = nil) {
        self.topic = topic
        self.say = say; self.asks = asks ?? ask.map { OrbiAsk($0) }; self.acts = acts; self.fixed = fixed; self.referral = referral; self.looked = looked
    }

    private enum CodingKeys: String, CodingKey { case say, ask, acts, fixed, referral, looked, topic, mode, gone, looking, coach, later, answered }
    /// An act this build does not know is skipped, never a failed reply.
    private struct Lossy: Decodable {
        let act: OrbiAct?
        init(from decoder: any Decoder) throws { act = try? OrbiAct(from: decoder) }
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        say = try c.decodeIfPresent(String.self, forKey: .say)
        asks = try c.decodeIfPresent(OrbiAsk.self, forKey: .ask)
        topic = (try? c.decodeIfPresent(String.self, forKey: .topic)) ?? nil
        acts = (try c.decodeIfPresent([Lossy].self, forKey: .acts) ?? []).compactMap(\.act)
        fixed = try c.decodeIfPresent(Fixed.self, forKey: .fixed)
        referral = try c.decodeIfPresent(Bool.self, forKey: .referral) ?? false
        looked = (try? c.decodeIfPresent([String].self, forKey: .looked)) ?? []
        gone = ((try? c.decodeIfPresent([String].self, forKey: .gone)) ?? nil) ?? []
        mode = (try? c.decodeIfPresent(String.self, forKey: .mode)) ?? nil
        looking = try c.decodeIfPresent(OrbiLooking.self, forKey: .looking)
        coach = (try? c.decodeIfPresent(OrbiCoachAsk.self, forKey: .coach)) ?? nil
        later = (try? c.decodeIfPresent(String.self, forKey: .later)) ?? nil
        answered = ((try? c.decodeIfPresent(Bool.self, forKey: .answered)) ?? nil) ?? false
    }
}

enum OrbiError: Error, Sendable, Equatable { case consentRequired, choiceRequired, aiOff, unreadable, unavailable }
