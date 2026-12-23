import Foundation

/// What the Home screen needs for one calendar day. Server-computed values only;
/// the app sums and formats, it does not score (PRD §41, see IOS_MIGRATION_MAP §scores).
struct TodaySnapshot: Sendable, Equatable {
    let day: String              // YYYY-MM-DD in the member's local calendar
    let meals: [MealLog]
    let checkin: DailyCheckin?
    let unreadClinicianMessages: Int
    /// Today's saved check-in moments (morning / midday / evening), oldest first.
    var moments: [CheckinMoment] = []
    /// The last 14 day rows (oldest first, today included when it exists) — the Home history bars.
    var history: [DailyCheckin] = []
    /// Server-computed scores; nil when the engine could not be reached (Home still renders).
    var scores: MemberScores? = nil
    /// A "Feeling for the day" was saved for today (`patient_day_feelings`). A member who answered only that has done the
    /// morning check-in. False when none was saved or the read failed.
    var dayFeelingSaved: Bool { dayFeeling != nil }
    /// Today's "Feeling for the day", which Home's feeling ring reads for the morning's mood and energy.
    var dayFeeling: DayFeeling? = nil

    /// A slot is done when its moment is saved; the MORNING also counts a saved day feeling.
    func isDone(_ slot: MomentSlot) -> Bool {
        CheckinEngine.slotIsDone(moments, slot) || (slot == .morning && dayFeelingSaved)
    }

    var totalCalories: Double { meals.compactMap(\.totalCalories).reduce(0, +) }
    var totalProteinG: Double { meals.compactMap(\.totalProteinG).reduce(0, +) }
    var totalCarbsG: Double { meals.compactMap(\.totalCarbsG).reduce(0, +) }
    var totalFatG: Double { meals.compactMap(\.totalFatG).reduce(0, +) }
}

/// One `nb_meal_logs` row as the member-facing app understands it.
struct MealLog: Identifiable, Sendable, Equatable {
    enum MealType: String, Sendable, CaseIterable { case breakfast, lunch, dinner, snack, other }
    /// `plan` is a meal the server logged from the clinician's plan ("I ate this"); it has no photo and no analysis.
    enum Source: String, Sendable { case photo, text, voice, plan }

    /// Mirrors the live `nb_meal_logs_analysis_status_check` constraint:
    /// queued → identifying → pricing → complete | needs_input | failed.
    /// The column DEFAULT is `complete`, so an absent/unknown value means "old row, nothing owed".
    enum AnalysisStatus: String, Sendable {
        case queued, identifying, pricing, complete, failed
        case needsInput = "needs_input"

        /// Nothing further happens automatically from these states — a watcher stops here.
        var isTerminal: Bool { self == .complete || self == .needsInput || self == .failed }
        var isWorking: Bool { !isTerminal }
    }

    let id: String
    let loggedAt: Date
    let mealType: MealType?
    let name: String?
    let source: Source?
    let analysisStatus: AnalysisStatus?
    let totalCalories: Double?
    let totalProteinG: Double?
    let totalCarbsG: Double?
    let totalFatG: Double?
    /// Storage PATHS in the private `meal-images` bucket, ordered (signed URL needed to display).
    let photoPaths: [String]
    let analysisError: String?
    let totalFiberG: Double?
    /// Per-ingredient breakdown (`ai_identified_foods`) — the model's, never the member's words.
    let items: [MealItem]
    /// Present only when all three food scores exist; never synthesised from zeros.
    let scores: MealScores?
    /// The member's OWN words (`patient_note`). Never merged with model text.
    let patientNote: String?
    /// `micronutrient_totals` — per-meal micro sums keyed like the edge functions write them (`vitamin_c_mg`…).
    let micros: [String: Double]
    /// `resolution_meta.micro_coverage` — how many nutrients this meal measured; nil on meals analysed before it existed.
    let microCoverage: MealMicroCoverage?
    /// `analysis_coverage` — the model's verdict on the photos: "full", "partial", or nil when never judged.
    let analysisCoverage: String?
    /// `protocol_flags` — the Protocol Lens matches `analyze-meal` stored; nil = never computed (no active protocol / legacy row).
    let protocolFlags: [ProtocolLens.Flag]?
    /// `resolution_meta.nutrient_metrics` — omega-6 : omega-3, EPA + DHA… with their completeness; nil on meals analysed before it existed.
    let nutrientMetrics: [String: MealNutrientMetric]?

    init(
        id: String,
        loggedAt: Date,
        mealType: MealType? = nil,
        name: String? = nil,
        source: Source? = nil,
        analysisStatus: AnalysisStatus? = nil,
        totalCalories: Double? = nil,
        totalProteinG: Double? = nil,
        totalCarbsG: Double? = nil,
        totalFatG: Double? = nil,
        photoPath: String? = nil,
        photoPaths: [String]? = nil,
        analysisError: String? = nil,
        totalFiberG: Double? = nil,
        items: [MealItem] = [],
        scores: MealScores? = nil,
        patientNote: String? = nil,
        micros: [String: Double] = [:],
        analysisCoverage: String? = nil,
        protocolFlags: [ProtocolLens.Flag]? = nil,
        microCoverage: MealMicroCoverage? = nil,
        nutrientMetrics: [String: MealNutrientMetric]? = nil
    ) {
        self.id = id
        self.loggedAt = loggedAt
        self.mealType = mealType
        self.name = name
        self.source = source
        self.analysisStatus = analysisStatus
        self.totalCalories = totalCalories
        self.totalProteinG = totalProteinG
        self.totalCarbsG = totalCarbsG
        self.totalFatG = totalFatG
        self.photoPaths = photoPaths ?? photoPath.map { [$0] } ?? []
        self.analysisError = analysisError
        self.totalFiberG = totalFiberG
        self.items = items
        self.scores = scores
        self.patientNote = patientNote
        self.micros = micros
        self.microCoverage = microCoverage
        self.analysisCoverage = analysisCoverage
        self.protocolFlags = protocolFlags
        self.nutrientMetrics = nutrientMetrics
    }

    var photoPath: String? { photoPaths.first }
    var status: AnalysisStatus { analysisStatus ?? .complete }
    var isAnalysed: Bool { status == .complete }
    /// The model's dish name, else the slot, else a neutral word.
    var displayName: String {
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return name }
        return mealType?.localizedName ?? String(localized: "meal.type.other", defaultValue: "Meal")
    }
}

/// One identified food on a meal (`ai_identified_foods[]`). Numbers are estimates. Editable: the member
/// corrects names and portions on the meal page (the Expo `AnalyzedItem`).
struct MealItem: Sendable, Equatable, Codable {
    var name: String
    var estimatedGrams: Double?
    var kcal: Double?
    var proteinG: Double?
    var carbsG: Double?
    var fatG: Double?
    var fiberG: Double?
    var flags: [String]
    /// The resolver could not identify this food and answered with ZERO macros — a zero is not a price, so the
    /// row renders "not counted" instead of a number.
    var needsReview: Bool
    /// The household reference the member picked on the photo review ("1 tbsp", "a handful"); absent for a hand-set number.
    var portionLabel: String?
    /// `nb_food_items.category` when the item resolved to a reference row — the scorer's primary signal.
    var category: String?
    /// How the resolver priced it (exact / learned / matched / decomposed / estimated / unknown) — confidence only.
    var basis: String?
    /// Per-item micros from the resolver (`saturated_fat_g`, `sugar_g`, `omega3_g` feed the scorer).
    var micros: [String: Double]
    /// The server added or changed this item from the member's learned habits (`from_habit: true`); absent on old rows and most items.
    var fromHabit: Bool?
    /// Where the model saw this food in the photo (`box`, with `box_photo`). Absent for a food it could not see — an
    /// oil, the salt, a stated-only food — and on every meal analysed before boxes existed. Used for the cut-out only.
    var box: FoodBox?

    init(name: String, estimatedGrams: Double? = nil, kcal: Double? = nil, proteinG: Double? = nil, carbsG: Double? = nil, fatG: Double? = nil, fiberG: Double? = nil, flags: [String] = [],
         needsReview: Bool = false, portionLabel: String? = nil, category: String? = nil, basis: String? = nil, micros: [String: Double] = [:], fromHabit: Bool? = nil, box: FoodBox? = nil) {
        self.name = name
        self.estimatedGrams = estimatedGrams
        self.kcal = kcal
        self.proteinG = proteinG
        self.carbsG = carbsG
        self.fatG = fatG
        self.fiberG = fiberG
        self.flags = flags
        self.needsReview = needsReview
        self.portionLabel = portionLabel
        self.category = category
        self.basis = basis
        self.micros = micros
        self.fromHabit = fromHabit
        self.box = box
    }

    private enum CodingKeys: String, CodingKey { case name, estimatedGrams, kcal, proteinG, carbsG, fatG, fiberG, flags, needsReview, portionLabel, category, basis, micros, fromHabit, box, boxPhoto }

    /// Only the affirmative / present cases are written, so a row never carries a `needs_review: false` that reads as checked.
    func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(estimatedGrams, forKey: .estimatedGrams)
        try c.encodeIfPresent(kcal, forKey: .kcal)
        try c.encodeIfPresent(proteinG, forKey: .proteinG)
        try c.encodeIfPresent(carbsG, forKey: .carbsG)
        try c.encodeIfPresent(fatG, forKey: .fatG)
        try c.encodeIfPresent(fiberG, forKey: .fiberG)
        if !flags.isEmpty { try c.encode(flags, forKey: .flags) }
        if needsReview { try c.encode(true, forKey: .needsReview) }
        try c.encodeIfPresent(portionLabel, forKey: .portionLabel)
        try c.encodeIfPresent(category, forKey: .category)
        try c.encodeIfPresent(basis, forKey: .basis)
        if !micros.isEmpty { try c.encode(micros, forKey: .micros) }
        if fromHabit == true { try c.encode(true, forKey: .fromHabit) }
        // Written back so a member's edit does not erase the cut-outs. The index rides beside the four
        // numbers, as the edge function writes it, and only when it is not the first photo.
        try c.encodeIfPresent(box, forKey: .box)
        if let box, box.photoIndex > 0 { try c.encode(box.photoIndex, forKey: .boxPhoto) }
    }

    /// Lenient on purpose: model output occasionally carries numbers as strings or omits fields,
    /// and one odd item must not blank the whole meal.
    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? String(localized: "meal.item.unknown", defaultValue: "Food")
        estimatedGrams = Self.number(c, .estimatedGrams)
        kcal = Self.number(c, .kcal)
        proteinG = Self.number(c, .proteinG)
        carbsG = Self.number(c, .carbsG)
        fatG = Self.number(c, .fatG)
        fiberG = Self.number(c, .fiberG)
        flags = (try? c.decodeIfPresent([String].self, forKey: .flags)) ?? []
        needsReview = (try? c.decodeIfPresent(Bool.self, forKey: .needsReview)) ?? false
        portionLabel = (try? c.decodeIfPresent(String.self, forKey: .portionLabel)).flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 }
        category = try? c.decodeIfPresent(String.self, forKey: .category)
        basis = try? c.decodeIfPresent(String.self, forKey: .basis)
        fromHabit = try? c.decodeIfPresent(Bool.self, forKey: .fromHabit)
        let photoIndex = (try? c.decodeIfPresent(Int.self, forKey: .boxPhoto)) ?? nil
        // A box that does not survive its own gate is simply not there: the row falls back a step.
        box = ((try? c.decodeIfPresent([Double].self, forKey: .box)) ?? nil).flatMap { FoodBox(values: $0, photoIndex: photoIndex ?? 0) }
        micros = SnakeKeys.normalise(((try? c.decodeIfPresent([String: Double?].self, forKey: .micros)) ?? nil)?.compactMapValues { $0 } ?? [:])
    }

    private static func number(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Double? {
        if let d = try? c.decodeIfPresent(Double.self, forKey: key) { return d }
        if let s = try? c.decodeIfPresent(String.self, forKey: key) { return Double(s) }
        return nil
    }
}

/// Per-meal food scores, 0–100, higher = better. They describe the FOOD, not the person.
struct MealScores: Sendable, Equatable {
    let inflammation: Int
    let glycemic: Int
    let digestion: Int
}

/// `nb_meal_logs.photo_url` holds a storage PATH on new rows but a full public URL on
/// legacy rows (bucket was public before 2026-07-07). Both must keep resolving.
enum MealPhotoRef {
    static let bucket = "meal-images"

    static func storagePath(_ ref: String?) -> String? {
        guard let ref else { return nil }
        let trimmed = ref.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        let marker = "/\(bucket)/"
        if let range = trimmed.range(of: marker) {
            let rest = trimmed[range.upperBound...]
            let path = rest.split(separator: "?", maxSplits: 1).first.map(String.init) ?? ""
            return path.isEmpty ? nil : path
        }
        if trimmed.lowercased().hasPrefix("http://") || trimmed.lowercased().hasPrefix("https://") { return nil }
        let path = trimmed.drop { $0 == "/" }
        return path.isEmpty ? nil : String(path)
    }

    /// Same rule as the edge functions' `photoPathsFor`: `photo_urls` is the whole ordered set
    /// when present (it INCLUDES element 0); otherwise `photo_url` alone. Never concatenate the two.
    static func paths(photoUrl: String?, photoUrls: [String]?) -> [String] {
        let many = (photoUrls ?? []).compactMap { storagePath($0) }
        if !many.isEmpty { return Array(many.prefix(4)) }
        return storagePath(photoUrl).map { [$0] } ?? []
    }
}

/// One `patient_daily_checkins` row. Markers are 0–100, higher = better;
/// `calmness` is the column named `stress_score` (it stores calmness — never invert).
struct DailyCheckin: Sendable, Equatable {
    let day: String
    let functionalCompletedAt: Date?
    let gutCompletedAt: Date?
    let energy: Int?
    let mood: Int?
    let sleep: Int?
    let calmness: Int?
    let gutOverall: Int?
    /// The signpost source — raised by the gut check-in (or the web daily form), never by a score.
    var redFlags: RedFlags = .none

    var isFunctionalDone: Bool { functionalCompletedAt != nil }
    var isGutDone: Bool { gutCompletedAt != nil }

    /// Today's functional read: the mean of the answered markers (0–100). NOT the web app's
    /// Functional Score (that composite is client-side TypeScript — PRD §41 debt); labelled "today".
    var functionalMean: Int? {
        let present = [energy, mood, sleep, calmness].compactMap { $0 }
        guard !present.isEmpty else { return nil }
        return Int((Double(present.reduce(0, +)) / Double(present.count)).rounded())
    }
}

/// A past-meal felt reaction (`nb_meal_reactions`): overall 0–10 + the flags the member ticked.
struct MealReaction: Sendable, Equatable {
    let overall: Double?
    let flags: [String]
    /// 0–10 symptom reads (the gut dashboard's reaction factor); nil on older rows.
    var bloating: Double? = nil
    var fullness: Double? = nil
    var gas: Double? = nil

    enum Sentiment: Sendable { case good, watch, bad }

    /// 7+ = sat well · 4–6 = a bit off · <4 = rough. Nil = not rated.
    var sentiment: Sentiment? {
        guard let overall else { return nil }
        if overall >= 7 { return .good }
        if overall >= 4 { return .watch }
        return .bad
    }

    /// Humanised flags for the card line; the sentiment flags are dropped, capped to `max`.
    func flagLabels(max: Int = 3) -> [String] {
        flags.filter { $0 != "overall_off" && $0 != "overall_rough" }
            .map { $0.replacingOccurrences(of: "_", with: " ") }
            .prefix(max).map { $0 }
    }
}

/// A favorite = a SNAPSHOT of a logged meal the member wants back with one tap (`nb_favorite_meals`).
/// Snapshot, not a pointer, so editing or deleting the original never breaks the chip.
struct FavoriteMeal: Sendable, Equatable, Identifiable {
    let id: String
    let name: String
    let mealType: MealLog.MealType
    let source: MealLog.Source
    let items: [MealItem]
    let kcal: Double?
    let proteinG: Double?
    let carbsG: Double?
    let fatG: Double?
    let fiberG: Double?
    let micros: [String: Double]
    let scores: MealScores?
    /// Storage PATH of the original meal's photo; may go stale, the chip then shows a placeholder.
    let photoPath: String?
    /// The `nb_meal_logs` row this was favorited from; lights the star on the card.
    let sourceMealLogId: String?
    let lastUsedAt: Date
}

/// What "Log again" copies into a NEW `nb_meal_logs` row — a fully priced clone, so `analysis_status`
/// stays at its `complete` default. Built from a past meal or a favorite (the Expo `RelogSource`).
struct RelogSource: Sendable, Equatable {
    let name: String
    let mealType: MealLog.MealType
    let source: MealLog.Source
    let items: [MealItem]
    let kcal: Double?
    let proteinG: Double?
    let carbsG: Double?
    let fatG: Double?
    let fiberG: Double?
    let micros: [String: Double]
    let scores: MealScores?

    init(meal m: MealLog) {
        // "Log again" on a planned meal has no plan slot to claim: it is a plain text log, never a second "from your plan".
        name = m.displayName; mealType = m.mealType ?? MealService.mealType(at: Date(), calendar: .current); source = m.source == .plan ? .text : (m.source ?? .photo)
        items = m.items; kcal = m.totalCalories; proteinG = m.totalProteinG; carbsG = m.totalCarbsG; fatG = m.totalFatG
        fiberG = m.totalFiberG; micros = m.micros; scores = m.scores
    }

    init(favorite f: FavoriteMeal) {
        name = f.name; mealType = f.mealType; source = f.source; items = f.items
        kcal = f.kcal; proteinG = f.proteinG; carbsG = f.carbsG; fatG = f.fatG; fiberG = f.fiberG; micros = f.micros; scores = f.scores
    }
}
