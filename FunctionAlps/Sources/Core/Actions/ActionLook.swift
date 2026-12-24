import Foundation

/// How an action looks: its drawing, and the signal whose colour it wears. Decided from what the practice wrote of it (what it "tends to
/// move", its title in both languages, its kind, its pillar), always the same for the same action. It says nothing new about health: it
/// only sorts the cards.
struct ActionLook: Hashable, Sendable {
    let sign: ActionSign
    let signal: ActionSignal

    var theme: CoverTheme { signal.theme }
    /// The colour of the drawing on the card.
    var ink: UInt32 { sign.ink(on: theme) }

    static let checkin = ActionLook(sign: .writing, signal: .mood)
    static let kickoff = ActionLook(sign: .light, signal: .sleep)

    static func of(_ card: ActionCardRow) -> ActionLook {
        of(titles: [card.title, card.titleFr ?? ""], kind: card.cardKind.flatMap(ActionCardKind.init(rawValue:)), pillar: card.pillar,
           moves: HabitResources.decode(card.resources).moves.map(\.label))
    }

    /// A member's action: its card when it has one, else its own title and pillar.
    static func of(_ habit: HabitRow, card: ActionCardRow?) -> ActionLook {
        guard habit.linkedTrainingSessionId == nil else {
            return ActionLook(sign: .strength, signal: .energy)
        }
        guard let card else { return of(titles: [habit.title], kind: nil, pillar: habit.pillar) }
        var known = card
        if known.pillar == nil { known.pillar = habit.pillar }
        return of(known)
    }

    /// The breath to draw as a curve: only a breathing action has one, and a short one without a timer may too ("the double-inhale sigh").
    func curve(_ content: ActionCardContent) -> BreathPace? {
        guard sign == .breath else { return nil }
        return BreathPace.guide(content) ?? BreathPace.written(title: content.title, steps: content.steps)
    }

    static func of(titles: [String], kind: ActionCardKind?, pillar: String?, moves: [String] = []) -> ActionLook {
        let words = LibraryCovers.Words(titles.joined(separator: " . "))
        let sign = ActionSigns.sign(words, kind: kind, pillar: pillar)
        let signal = ActionSigns.signal(moves: moves) ?? ActionSigns.signal(words, sign: sign, pillar: pillar)
        return ActionLook(sign: sign, signal: signal)
    }
}

/// The words that name a drawing, the narrow ones before the wide ones, English and French.
enum ActionSigns {
    typealias Words = LibraryCovers.Words

    static func sign(_ words: Words, kind: ActionCardKind?, pillar: String?) -> ActionSign {
        if kind == .breath { return .breath }
        if kind == .nutrition || pillar == "nutrition" { return food(words) }
        return named(words, pillar: pillar) ?? family(kind: kind, pillar: pillar)
    }

    private static func food(_ words: Words) -> ActionSign {
        if words.has("protein", "proteins", "proteines", "proteinee", "proteinees") { return .protein }
        if words.has("water", "hydration", "eau", "hydratation") { return .water }
        return .meal
    }

    private static func named(_ words: Words, pillar: String?) -> ActionSign? {
        // A walk in the mind, or slow eyes, at lights-out: a way to sleep.
        let asleep = pillar == "sleep" && (words.together("lights out") || words.has("mental", "imaginaire"))
        if asleep { return .bedtime }
        if words.has("breath", "breaths", "breathe", "breathing", "sigh", "sighs", "sighing", "souffle", "soupir", "soupirs", "respiration", "respirations", "respirer") { return .breath }
        if words.has("walk", "walks", "walking", "run", "stairs", "marche", "marcher", "balade", "course", "escaliers") { return .walk }
        if words.has("journal", "journaling", "write", "writing", "list", "columns", "paper", "gratitude", "ecrit", "ecrire", "ecrivez", "liste", "colonnes")
            || words.together("good things") || words.together("bonnes choses") { return .writing }
        if words.has("cold", "cool", "froid", "froide", "fraiche") { return .cold }
        if words.has("hot", "warm", "sauna", "bath", "chaud", "chaude", "bain") { return .heat }
        if words.has("daylight", "sunlight", "sun", "light", "soleil", "lumiere", "circadian", "circadienne") { return .light }
        if words.has("focus", "focused", "concentration", "concentrer", "concentre", "concentrees") { return .focus }
        if words.has("screen", "screens", "phone", "scrolling", "social", "ecran", "ecrans", "telephone", "sociaux") { return .screen }
        if words.has("stretch", "stretching", "mobility", "yoga", "shoulders", "legs", "etirement", "etirements", "mobilite", "epaules"), !words.has("strength", "force") { return .stretch }
        if words.has("strength", "push", "squat", "squats", "workout", "workouts", "session", "cardio", "intervals", "snack", "effort", "force", "pompes", "seance", "renforcement") { return .strength }
        if words.has("bedtime", "bed", "sleep", "nap", "rest", "lights", "coucher", "dormir", "sieste", "repos", "tamisees", "nsdr") { return .bedtime }
        if words.has("someone", "message", "friend", "people", "quelqu", "ami", "amie") { return .bond }
        if words.has("water", "eau") { return .water }
        if words.has("protein", "proteines") { return .protein }
        if words.has("coffee", "caffeine", "meal", "eating", "lunch", "kitchen", "carbs", "cafe", "cafeine", "repas", "dejeuner", "cuisine", "manger") { return .meal }
        return nil
    }

    /// An action whose words name no drawing takes its family's.
    private static func family(kind: ActionCardKind?, pillar: String?) -> ActionSign {
        switch pillar {
        case "sleep": return .bedtime
        case "exercise": return .strength
        case "emotion": return .bond
        case "recovery": return .stretch
        case "mind": return .focus
        default: break
        }
        switch kind {
        case .breath: return .breath
        case .movement: return .strength
        case .nutrition: return .meal
        case .mind, .learn: return .focus
        case .routine, nil: return .light
        }
    }

    // MARK: The signal

    /// The first signal among the things the practice says it moves.
    static func signal(moves: [String]) -> ActionSignal? {
        for label in moves {
            let words = Words(label)
            if words.has("sleep", "sommeil") { return .sleep }
            if words.has("energy", "energie") { return .energy }
            if words.has("focus", "concentration") { return .focus }
            if words.has("stress") { return .stress }
            if words.has("mood", "humeur") { return .mood }
            if words.has("digestion") { return .digestion }
        }
        return nil
    }

    static func signal(_ words: Words, sign: ActionSign, pillar: String?) -> ActionSignal {
        switch pillar {
        case "sleep": return .sleep
        case "emotion": return .mood
        case "recovery": return .stress
        case "nutrition":
            let gut = words.has("fermented", "vegetables", "fibre", "bites", "kitchen", "mindful", "fermentes", "legumes", "fibres", "bouchees", "cuisine")
            return gut && !words.has("cook", "cuisiner") ? .digestion : .energy
        case "exercise":
            return words.has("lunch", "meal", "meals", "eating", "dejeuner", "repas") ? .digestion : .energy
        case "mind":
            if words.has("focused", "concentre"), words.has("work", "travail") { return .focus }
            let calm = sign == .breath || sign == .cold || (sign != .focus && words.has("calm", "pause", "calme"))
            return calm ? .stress : .focus
        default: return own(sign)
        }
    }

    /// Without a pillar, the signal the drawing stands for on the approved board.
    private static func own(_ sign: ActionSign) -> ActionSignal {
        switch sign {
        case .light, .screen, .bedtime, .cold, .heat: .sleep
        case .walk, .water, .strength, .protein: .energy
        case .stretch, .breath: .stress
        case .meal: .digestion
        case .writing, .bond: .mood
        case .focus: .focus
        }
    }
}
