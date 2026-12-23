import Foundation

/// The member's own word for how a meal sat, with its tone: the first of the words, which is how it went all in all when they said so.
struct MealFeltWord: Equatable, Sendable {
    let word: String
    let tone: ReactionTone

    /// Nil = nothing noted.
    init?(words: [String], tones: [ReactionTone]) {
        guard let first = words.first, let letter = first.first else { return nil }
        word = String(letter).uppercased() + first.dropFirst()
        tone = tones.first ?? .neutral
    }

    init?(_ reaction: MealReaction?) {
        let items = TrendsEngine.reactionItems(reaction)
        self.init(words: items.map(\.word), tones: items.map(\.tone))
    }
}

/// What a meal card says, worked out once from the meal row the page already holds. Food and Trends make the same one.
struct MealCardContent: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    /// "Today, 16:10"
    let when: String
    let status: MealLog.AnalysisStatus
    let ground: MealGround
    let signs: [MealSign]
    /// The five instruments against the member's day.
    let shares: [FuelShare]
    let scores: MealScores?
    let felt: MealFeltWord?

    /// Only a meal that was read has something to unfold.
    var unfolds: Bool { status == .complete }

    init(meal: MealLog, felt: MealFeltWord?, profile: MemberProfile?, today: String, calendar: Calendar = .current) {
        id = meal.id
        name = meal.displayName
        let day = TrendsFormat.relativeDay(ISO8601.dayString(meal.loggedAt, calendar: calendar), today: today)
        let hour = "\(day), \(HealthFormat.clock(meal.loggedAt, calendar: calendar))"
        when = meal.source == .plan ? hour + " · " + String(localized: "food.meal.fromPlan", defaultValue: "from your plan") : hour
        status = meal.status
        ground = MealGround.at(meal.loggedAt, calendar: calendar)
        signs = MealSignPicker.signs(for: meal, profile: profile)
        shares = FuelShare.all(meals: [meal], profile: profile)
        scores = meal.scores
        self.felt = felt
    }
}

// MARK: What VoiceOver hears

extension MealCardContent {
    /// The name, the hour, what it brings, how it sat.
    var spoken: String {
        var parts = [name, when]
        if let line = MealCardCopy.status(status) { parts.append(line.text) }
        parts += signs.map(\.name)
        parts.append(felt?.word ?? String(localized: "trends.meal.noReaction", defaultValue: "no reaction logged"))
        return parts.joined(separator: ", ")
    }

    /// What unfolding adds, in the same order as on the card.
    func spokenDetails(_ digestion: MealDigestionProfile?) -> String {
        var parts = shares.map(\.spoken)
        if let scores { parts += MealScoreKind.allCases.map { $0.title + ", " + ScoreBands.word($0.value(in: scores)) } }
        if felt == nil, let digestion { parts.append(MealCardCopy.digestion(digestion)) }
        return parts.joined(separator: ". ")
    }
}

enum MealCardCopy {
    static var ask: String { String(localized: "meal.card.ask", defaultValue: "How was it?") }
    static var see: String { String(localized: "meal.card.see", defaultValue: "See the meal") }
    static var unfold: String { String(localized: "meal.card.unfold", defaultValue: "Show more") }
    static var fold: String { String(localized: "meal.card.fold", defaultValue: "Show less") }

    /// The words of a meal without numbers yet; nil once it was read.
    static func status(_ status: MealLog.AnalysisStatus) -> (text: String, symbol: String)? {
        switch status {
        case .queued, .identifying, .pricing: (String(localized: "meal.status.analyzing", defaultValue: "Analysing…"), "sparkles")
        case .needsInput: (String(localized: "meal.status.needsInput", defaultValue: "Needs your input"), "questionmark.circle")
        case .failed: (String(localized: "meal.status.failed", defaultValue: "Analysis failed"), "exclamationmark.circle")
        case .complete: nil
        }
    }

    /// "Estimated digestion: 2 to 3 h". An estimate about the food, said as one.
    static func digestion(_ profile: MealDigestionProfile) -> String {
        func said(_ hours: Double) -> String { hours.formatted(.number.precision(.fractionLength(0...1))) }
        let from = said(profile.from), to = said(profile.to)
        return String(localized: "meal.card.digestion", defaultValue: "Estimated digestion: \(from) to \(to) h")
    }
}
