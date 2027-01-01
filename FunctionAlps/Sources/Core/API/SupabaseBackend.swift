import Foundation

/// The one place that knows CM OS table, column, RPC and edge-function names.
/// Every query is the member's OWN rows under RLS (patient_id = their patients.id).
/// Column lists mirror the Expo app's selects (docs/audit/app-auth-data.md §3).
struct SupabaseBackend: FunctionAlpsBackend {
    // Not private: `SupabaseBackend+FoodLife.swift` is this type's second file.
    let rest: PostgRESTClient
    let functions: EdgeFunctionClient
    let storage: StorageClient
    /// Nil = no live channel (previews, tests): watchers poll.
    private let realtime: RealtimeClient?
    /// The CLINICAL library API (the show); nil = not configured (`FA_CLINICAL_API_URL` empty) → no show data.
    private let clinical: ClinicalAPIClient?

    init(rest: PostgRESTClient, functions: EdgeFunctionClient, storage: StorageClient, realtime: RealtimeClient? = nil, clinical: ClinicalAPIClient? = nil) {
        self.rest = rest
        self.functions = functions
        self.storage = storage
        self.realtime = realtime
        self.clinical = clinical
    }

    // MARK: Identity

    func currentPatientId() async throws -> String? {
        try await rest.rpcScalar("current_member_patient_id", body: EmptyBody())
    }

    // MARK: Profile (nb_patient_app_profiles)

    private struct ProfileRow: Decodable, Sendable {
        let appSex: String?
        let appAge: Int?
        let appHeightCm: Double?
        let appWeightKg: Double?
        let activityLevel: String?
        let healthGoals: [String]?
        let currentComplaints: [String]?
        let dietaryPattern: String?
        let targetCalories: Int?
        let targetProteinG: Int?
        let targetCarbsG: Int?
        let targetFatG: Int?
        let goalMode: String?
        let onboardingCompletedAt: Date?
        let adultConfirmedAt: Date?
        let locale: String?
        let tdeeKcal: Double?
        let estimatedBodyFatPercent: Double?
        let customCalorieOffsetKcal: Int?
        let mealsPerDay: Int?
        let snacksPerDay: Int?
        let macrosCustomized: Bool?
        let createdAt: Date?
    }

    private static let profileColumns = [
        "app_sex", "app_age", "app_height_cm", "app_weight_kg", "activity_level",
        "health_goals", "current_complaints", "dietary_pattern",
        "target_calories", "target_protein_g", "target_carbs_g", "target_fat_g",
        "goal_mode", "onboarding_completed_at", "adult_confirmed_at", "locale", "tdee_kcal",
        "estimated_body_fat_percent", "custom_calorie_offset_kcal", "meals_per_day", "snacks_per_day", "macros_customized", "created_at",
    ].joined(separator: ",")

    func memberProfile(patientId: String) async throws -> MemberProfile? {
        let row: ProfileRow? = try await rest.selectOne("nb_patient_app_profiles", query: [
            PG.select(Self.profileColumns),
            PG.eq("patient_id", patientId),
        ])
        guard let row else { return nil }
        return MemberProfile(
            sex: row.appSex.flatMap(MemberProfile.Sex.init(rawValue:)),
            age: row.appAge,
            heightCm: row.appHeightCm,
            weightKg: row.appWeightKg,
            activityLevel: row.activityLevel,
            healthGoals: row.healthGoals ?? [],
            currentComplaints: row.currentComplaints ?? [],
            dietaryPattern: row.dietaryPattern,
            targetCalories: row.targetCalories,
            targetProteinG: row.targetProteinG,
            targetCarbsG: row.targetCarbsG,
            targetFatG: row.targetFatG,
            goalMode: row.goalMode.flatMap(MemberProfile.GoalMode.init(rawValue:)),
            onboardingCompletedAt: row.onboardingCompletedAt,
            adultConfirmedAt: row.adultConfirmedAt,
            locale: row.locale,
            tdeeKcal: row.tdeeKcal,
            estimatedBodyFatPercent: row.estimatedBodyFatPercent,
            customCalorieOffsetKcal: row.customCalorieOffsetKcal,
            mealsPerDay: row.mealsPerDay,
            snacksPerDay: row.snacksPerDay,
            macrosCustomized: row.macrosCustomized ?? false,
            createdAt: row.createdAt
        )
    }

    // MARK: Meals (nb_meal_logs)

    /// Columns BY NAME, never `*`. `ai_coaching_response` is deliberately not read: it is model
    /// prose and must never sit next to `patient_note` under one label.
    private static let baseMealColumns = [
        "id", "logged_at", "meal_type", "name", "source", "analysis_status", "analysis_last_error",
        "total_calories", "total_protein_g", "total_carbs_g", "total_fat_g", "total_fiber_g",
        "photo_url", "photo_urls", "ai_identified_foods",
        "inflammation_score", "glycemic_score", "gut_score", "patient_note", "micronutrient_totals",
        "analysis_coverage", "protocol_flags",
    ]

    /// Plus one key out of the `resolution_meta` jsonb, not the whole record (it also holds the model's food list and timings).
    private static let mealColumns = (baseMealColumns + [
        "micro_coverage:resolution_meta->micro_coverage", "nutrient_metrics:resolution_meta->nutrient_metrics",
    ]).joined(separator: ",")

    /// Runs the meal read with the coverage key; a database without `resolution_meta` fails the select, so the plain
    /// columns are the fallback (the meals still load, just without the coverage note).
    private func withCoverageFallback<T>(_ read: (String) async throws -> T) async throws -> T {
        do { return try await read(Self.mealColumns) } catch AppError.validation { return try await read(Self.baseMealColumns.joined(separator: ",")) }
    }

    /// `resolution_meta.micro_coverage` as `analyze-meal` writes it. Any other shape reads as "not recorded".
    /// The full-catalogue fields (`by_key`, `below_limit`, `catalogue_*`) are additive: absent or odd → nil.
    private struct MicroCoverageRow: Decodable, Sendable {
        let tracked: Int
        let measured: Int
        let items: Int
        let itemsFromCatalogue: Int
        let partial: [String]
        let byKey: [String: Double]?
        let belowLimit: [String: Double]?
        let catalogueTracked: Int?
        let catalogueMeasured: Int?

        private enum CodingKeys: String, CodingKey {
            case tracked, measured, items, itemsFromCatalogue, partial, byKey, belowLimit, catalogueTracked, catalogueMeasured
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            tracked = try c.decode(Int.self, forKey: .tracked)
            measured = try c.decode(Int.self, forKey: .measured)
            items = try c.decode(Int.self, forKey: .items)
            itemsFromCatalogue = try c.decode(Int.self, forKey: .itemsFromCatalogue)
            partial = try c.decode([String].self, forKey: .partial)
            // Share maps keyed like `micronutrient_totals`: the decoder camel-cases their keys, so normalise them back.
            byKey = ((try? c.decodeIfPresent([String: Double?].self, forKey: .byKey)) ?? nil).map { SnakeKeys.normalise($0.compactMapValues { $0 }) }
            belowLimit = ((try? c.decodeIfPresent([String: Double?].self, forKey: .belowLimit)) ?? nil).map { SnakeKeys.normalise($0.compactMapValues { $0 }) }
            catalogueTracked = (try? c.decodeIfPresent(Int.self, forKey: .catalogueTracked)) ?? nil
            catalogueMeasured = (try? c.decodeIfPresent(Int.self, forKey: .catalogueMeasured)) ?? nil
        }

        var model: MealMicroCoverage {
            MealMicroCoverage(
                tracked: tracked, measured: measured, items: items, itemsFromCatalogue: itemsFromCatalogue, partial: partial,
                byKey: byKey, belowLimit: belowLimit, catalogueTracked: catalogueTracked, catalogueMeasured: catalogueMeasured
            )
        }
    }

    /// One `resolution_meta.nutrient_metrics` entry. A missing status reads as partial, never as complete.
    private struct NutrientMetricRow: Decodable, Sendable {
        let value: Double?
        let status: String?
        let coverage: Double?

        private enum CodingKeys: String, CodingKey { case value, status, coverage }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            value = (try? c.decodeIfPresent(Double.self, forKey: .value)) ?? nil
            status = (try? c.decodeIfPresent(String.self, forKey: .status)) ?? nil
            coverage = (try? c.decodeIfPresent(Double.self, forKey: .coverage)) ?? nil
        }

        var model: MealNutrientMetric { MealNutrientMetric(value: value, status: status ?? "partial", coverage: coverage) }
    }

    /// The metrics map with the backend's own keys (the decoder camel-cases them); nil when not recorded.
    private static func nutrientMetrics(_ rows: [String: NutrientMetricRow?]?) -> [String: MealNutrientMetric]? {
        guard let rows else { return nil }
        var out: [String: MealNutrientMetric] = [:]
        for (key, row) in rows { if let row { out[SnakeKeys.snake(key)] = row.model } }
        return out
    }

    /// A realtime payload carries the whole `resolution_meta`, a REST read only the aliased keys.
    private struct ResolutionMetaRow: Decodable, Sendable {
        let microCoverage: MicroCoverageRow?
        let nutrientMetrics: [String: NutrientMetricRow?]?

        private enum CodingKeys: String, CodingKey { case microCoverage, nutrientMetrics }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            microCoverage = (try? c.decodeIfPresent(MicroCoverageRow.self, forKey: .microCoverage)) ?? nil
            nutrientMetrics = (try? c.decodeIfPresent([String: NutrientMetricRow?].self, forKey: .nutrientMetrics)) ?? nil
        }
    }

    private struct MealRow: Decodable, Sendable {
        let id: String
        let loggedAt: Date
        let mealType: String?
        let name: String?
        let source: String?
        let analysisStatus: String?
        let analysisLastError: String?
        let totalCalories: Double?
        let totalProteinG: Double?
        let totalCarbsG: Double?
        let totalFatG: Double?
        let totalFiberG: Double?
        let photoUrl: String?
        let photoUrls: [String]?
        let aiIdentifiedFoods: [MealItem]?
        let inflammationScore: Double?
        let glycemicScore: Double?
        let gutScore: Double?
        let patientNote: String?
        let micronutrientTotals: [String: Double]
        let analysisCoverage: String?
        let protocolFlags: [ProtocolLens.Flag]?
        let microCoverage: MealMicroCoverage?
        let nutrientMetrics: [String: MealNutrientMetric]?

        private enum CodingKeys: String, CodingKey {
            case id, loggedAt, mealType, name, source, analysisStatus, analysisLastError
            case totalCalories, totalProteinG, totalCarbsG, totalFatG, totalFiberG
            case photoUrl, photoUrls, aiIdentifiedFoods, inflammationScore, glycemicScore, gutScore, patientNote, micronutrientTotals
            case analysisCoverage, protocolFlags, microCoverage, nutrientMetrics, resolutionMeta
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            loggedAt = try c.decode(Date.self, forKey: .loggedAt)
            mealType = try c.decodeIfPresent(String.self, forKey: .mealType)
            name = try c.decodeIfPresent(String.self, forKey: .name)
            source = try c.decodeIfPresent(String.self, forKey: .source)
            analysisStatus = try c.decodeIfPresent(String.self, forKey: .analysisStatus)
            analysisLastError = try c.decodeIfPresent(String.self, forKey: .analysisLastError)
            totalCalories = try c.decodeIfPresent(Double.self, forKey: .totalCalories)
            totalProteinG = try c.decodeIfPresent(Double.self, forKey: .totalProteinG)
            totalCarbsG = try c.decodeIfPresent(Double.self, forKey: .totalCarbsG)
            totalFatG = try c.decodeIfPresent(Double.self, forKey: .totalFatG)
            totalFiberG = try c.decodeIfPresent(Double.self, forKey: .totalFiberG)
            photoUrl = try c.decodeIfPresent(String.self, forKey: .photoUrl)
            photoUrls = try? c.decodeIfPresent([String].self, forKey: .photoUrls)
            // jsonb the model wrote: an unexpected shape degrades to "no breakdown", never to a lost meal.
            aiIdentifiedFoods = try? c.decodeIfPresent([MealItem].self, forKey: .aiIdentifiedFoods)
            inflammationScore = try c.decodeIfPresent(Double.self, forKey: .inflammationScore)
            glycemicScore = try c.decodeIfPresent(Double.self, forKey: .glycemicScore)
            gutScore = try c.decodeIfPresent(Double.self, forKey: .gutScore)
            patientNote = try c.decodeIfPresent(String.self, forKey: .patientNote)
            // jsonb the model wrote; a null value or an odd shape degrades to "no micros", never to a lost meal.
            micronutrientTotals = SnakeKeys.normalise(((try? c.decodeIfPresent([String: Double?].self, forKey: .micronutrientTotals)) ?? nil)?.compactMapValues { $0 } ?? [:])
            analysisCoverage = try? c.decodeIfPresent(String.self, forKey: .analysisCoverage)
            // A jsonb array of matches, or null; an odd shape reads as "not computed", never as a wrong flag.
            protocolFlags = (try? c.decodeIfPresent([ProtocolLens.Flag].self, forKey: .protocolFlags)) ?? nil
            // Additive jsonb: absent, null or an odd shape all read as "not recorded", never as a lost meal.
            let direct = (try? c.decodeIfPresent(MicroCoverageRow.self, forKey: .microCoverage)) ?? nil
            let viaMeta = (try? c.decodeIfPresent(ResolutionMetaRow.self, forKey: .resolutionMeta)) ?? nil
            microCoverage = (direct ?? viaMeta?.microCoverage)?.model
            let directMetrics = (try? c.decodeIfPresent([String: NutrientMetricRow?].self, forKey: .nutrientMetrics)) ?? nil
            nutrientMetrics = SupabaseBackend.nutrientMetrics(directMetrics ?? viaMeta?.nutrientMetrics)
        }

        var model: MealLog {
            var scores: MealScores?
            if let i = inflammationScore, let g = glycemicScore, let d = gutScore {
                scores = MealScores(inflammation: Int(i.rounded()), glycemic: Int(g.rounded()), digestion: Int(d.rounded()))
            }
            return MealLog(
                id: id,
                loggedAt: loggedAt,
                mealType: mealType.flatMap(MealLog.MealType.init(rawValue:)),
                name: name,
                source: source.flatMap(MealLog.Source.init(rawValue:)),
                analysisStatus: analysisStatus.flatMap(MealLog.AnalysisStatus.init(rawValue:)),
                totalCalories: totalCalories,
                totalProteinG: totalProteinG,
                totalCarbsG: totalCarbsG,
                totalFatG: totalFatG,
                photoPaths: MealPhotoRef.paths(photoUrl: photoUrl, photoUrls: photoUrls),
                analysisError: analysisLastError,
                totalFiberG: totalFiberG,
                items: aiIdentifiedFoods ?? [],
                scores: scores,
                patientNote: patientNote,
                micros: micronutrientTotals,
                analysisCoverage: analysisCoverage == "full" || analysisCoverage == "partial" ? analysisCoverage : nil,
                protocolFlags: protocolFlags,
                microCoverage: microCoverage,
                nutrientMetrics: nutrientMetrics
            )
        }
    }

    func meals(patientId: String, since: Date) async throws -> [MealLog] {
        let rows: [MealRow] = try await withCoverageFallback { columns in
            try await rest.select("nb_meal_logs", query: [
                PG.select(columns),
                PG.eq("patient_id", patientId),
                PG.gte("logged_at", ISO8601.string(since)),
                PG.order("logged_at", descending: true),
                PG.limit(100),
            ])
        }
        return rows.map(\.model)
    }

    func meal(id: String) async throws -> MealLog? {
        let row: MealRow? = try await withCoverageFallback { columns in
            try await rest.selectOne("nb_meal_logs", query: [PG.select(columns), PG.eq("id", id)])
        }
        return row?.model
    }

    // MARK: Nutrient dictionary (nb_nutrients · nutrient_reference_intakes_daily)

    private struct NutrientRow: Decodable, Sendable {
        let key: String
        let name: String?
        let groupCode: String?
        let unit: String?
        let sortOrder: Int?
        let holdReason: String?
    }

    /// The catalogue's dictionary, by name. Members read it under `nb_nutrients_authenticated_read`.
    func nutrientDictionary() async throws -> [NutrientDefinition] {
        let rows: [NutrientRow] = try await rest.select("nb_nutrients", query: [
            PG.select("key,name,group_code,unit,sort_order,hold_reason"),
            PG.order("sort_order"),
        ])
        return rows.compactMap { r in
            guard let name = r.name, let group = r.groupCode, let unit = r.unit else { return nil }
            return NutrientDefinition(key: r.key, name: name, groupCode: group, unit: unit, sortOrder: r.sortOrder ?? Int.max, holdReason: r.holdReason)
        }
    }

    private struct ReferenceRow: Decodable, Sendable {
        let nutrientKey: String?
        let setCode: String?
        let sex: String?
        let lifeStage: String?
        let kind: String?
        let amount: Double?
        let unit: String?
    }

    /// Adult reference intakes (the view already keeps only the rows meant for patients). A row missing a field is dropped.
    func nutrientReferenceIntakes() async throws -> [NutrientReference] {
        let rows: [ReferenceRow] = try await rest.select("nutrient_reference_intakes_daily", query: [
            PG.select("nutrient_key,set_code,sex,life_stage,kind,amount,unit"),
            PG.eq("life_stage", "adult"),
        ])
        return rows.compactMap { r in
            guard let key = r.nutrientKey, let code = r.setCode, let sex = r.sex, let stage = r.lifeStage, let kind = r.kind,
                  let amount = r.amount, let unit = r.unit else { return nil }
            return NutrientReference(nutrientKey: key, setCode: code, sex: sex, lifeStage: stage, kind: kind, amount: amount, unit: unit)
        }
    }

    private struct ProtocolRow: Decodable, Sendable { let protocolKey: String?; let strictness: String?; let patientVisibility: String? }
    private struct OverrideRow: Decodable, Sendable { let protocolKey: String?; let foodTerm: String?; let action: String?; let severity: String? }

    /// The member's ACTIVE protocols + their overrides (own rows under RLS). A failed override read leaves the
    /// protocols; a failed protocol read is the caller's to swallow — the lens must never block a meal.
    func activeProtocols(patientId: String) async throws -> ProtocolData {
        let rows: [ProtocolRow] = try await rest.select("nb_patient_protocols", query: [
            PG.select("protocol_key,strictness,patient_visibility"), PG.eq("patient_id", patientId), PG.eq("active", "true"),
        ])
        let overrideRows: [OverrideRow] = (try? await rest.select("nb_protocol_overrides", query: [
            PG.select("protocol_key,food_term,action,severity"), PG.eq("patient_id", patientId),
        ])) ?? []
        let protocols = rows.compactMap { r -> ProtocolLens.PatientProtocol? in
            guard let key = r.protocolKey else { return nil }
            return ProtocolLens.PatientProtocol(
                protocolKey: key,
                strictness: ProtocolLens.Strictness(rawValue: r.strictness ?? "") ?? .relaxed,
                visibility: ProtocolLens.Visibility(rawValue: r.patientVisibility ?? "") ?? .silent
            )
        }
        let overrides = overrideRows.compactMap { r -> ProtocolLens.Override? in
            guard let key = r.protocolKey, let term = r.foodTerm, let action = ProtocolLens.Override.Action(rawValue: r.action ?? "") else { return nil }
            return ProtocolLens.Override(protocolKey: key, foodTerm: term, action: action, severity: r.severity.flatMap(ProtocolLens.Severity.init(rawValue:)))
        }
        return ProtocolData(protocols: protocols, overrides: overrides)
    }

    private struct PatternRow: Decodable, Sendable {
        let kind: String?; let subject: String?; let reaction: String?; let direction: String?
        let effect: Double?; let nObs: Int?; let consistency: Double?; let tier: String?
        let clinicianReviewedAt: Date?
    }

    private struct SignalGoalRow: Decodable, Sendable {
        let signal: String?
        let targetValue: Double?
        let targetUnit: String?
    }

    func signalGoals(patientId: String) async throws -> [SignalGoal] {
        let rows: [SignalGoalRow] = try await rest.select("care_plan_goals", query: [
            PG.select("signal,target_value,target_unit"), PG.eq("patient_id", patientId), PG.eq("status", "active"),
            URLQueryItem(name: "signal", value: "not.is.null"), URLQueryItem(name: "target_value", value: "not.is.null"),
            PG.order("updated_at", descending: true), PG.limit(24),
        ])
        return rows.compactMap { SignalGoal(signal: $0.signal, target: $0.targetValue, unit: $0.targetUnit) }
    }

    /// Only clinician-validated rows come back (RLS). `clinician_reviewed_at` dates "Shared 8 Nov"; a database
    /// that does not carry the column yet fails the whole select, so the plain list is the fallback.
    func userPatterns(patientId: String) async throws -> [UserPattern] {
        let base = [PG.eq("patient_id", patientId), PG.order("computed_at", descending: true), PG.limit(24)]
        let rows: [PatternRow]
        do {
            rows = try await rest.select("nb_user_patterns", query: [PG.select("kind,subject,reaction,direction,effect,n_obs,consistency,tier,clinician_reviewed_at")] + base)
        } catch AppError.validation {
            rows = try await rest.select("nb_user_patterns", query: [PG.select("kind,subject,reaction,direction,effect,n_obs,consistency,tier")] + base)
        }
        return rows.map {
            UserPattern(kind: $0.kind ?? "pattern", subject: $0.subject ?? "", reaction: $0.reaction ?? "", direction: $0.direction ?? "worse",
                        effect: $0.effect, nObs: $0.nObs ?? 0, consistency: $0.consistency, tier: $0.tier ?? "hint",
                        reviewedAt: $0.clinicianReviewedAt)
        }
    }

    /// The `record` of a `postgres_changes` UPDATE is the whole new row in PostgREST's own JSON shape, so the
    /// same `MealRow` decoder reads it. Topic `meal-<id>`, filter `id=eq.<id>` — the Expo channel, verbatim.
    func subscribeMeal(id: String, onRow: @escaping @Sendable (MealLog) -> Void, onLifecycle: @escaping @Sendable (RealtimeLifecycle) -> Void) -> RealtimeSubscription {
        guard let realtime else { return .inert }
        let channel = realtime.channel(
            topic: "meal-\(id)",
            change: RealtimeChannel.PostgresChange(event: "UPDATE", schema: "public", table: "nb_meal_logs", filter: "id=eq.\(id)"),
            onRecord: { data in
                if let row = try? JSON.decode(MealRow.self, from: data) { onRow(row.model) }
            },
            onLifecycle: onLifecycle
        )
        channel.start()
        return RealtimeSubscription { channel.stop() }
    }

    /// ⚠ Keys must match live columns exactly: PostgREST rejects the WHOLE insert on an
    /// unknown column (PGRST204). Nothing analysis-derived goes in — a plausible zero would
    /// read as a fact in the clinical dashboards. Verified against CM OS 2026-09-03.
    private struct PendingMealBody: Encodable, Sendable {
        let patientId: String
        let loggedAt: String
        let mealType: String
        let source: String
        let name: String?
        let analysisStatus: String
    }

    private struct IdRow: Decodable, Sendable { let id: String }

    func createPendingMeal(_ input: PendingMealInput) async throws -> String {
        let words = input.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let row: IdRow = try await rest.insert("nb_meal_logs", body: PendingMealBody(
            patientId: input.patientId,
            loggedAt: ISO8601.string(input.loggedAt),
            mealType: input.mealType.rawValue,
            source: input.source.rawValue,
            name: words.isEmpty ? nil : String(words.prefix(300)),
            analysisStatus: MealLog.AnalysisStatus.queued.rawValue
        ))
        return row.id
    }

    /// `photo_url` keeps element 0 and `photo_urls` the whole ordered set INCLUDING it.
    private struct PhotosBody: Encodable, Sendable {
        let photoUrl: String
        let photoUrls: [String]
    }

    func attachMealPhotos(mealId: String, paths: [String]) async throws {
        let clean = paths.filter { !$0.isEmpty }
        guard let first = clean.first else { return }
        try await rest.update("nb_meal_logs", query: [PG.eq("id", mealId)], body: PhotosBody(photoUrl: first, photoUrls: clean))
    }

    /// Edge-function body is camelCase. One image is the byte-identical single-image body the
    /// shipped Expo app sends; N images use `imageBase64s`.
    private struct AnalyzeBody: Encodable, Sendable {
        let imageBase64: String?
        let imageBase64s: [String]?
        let description: String?
        let items: [StatedItem]?
        let mealLogId: String
        let reanalyze: Bool?
    }

    func analyzeMeal(_ request: AnalyzeMealRequest) async throws {
        let images = request.imageBase64s.filter { !$0.isEmpty }
        let body = AnalyzeBody(
            imageBase64: images.count == 1 ? images[0] : nil,
            imageBase64s: images.count > 1 ? images : nil,
            description: request.description,
            items: request.items.isEmpty ? nil : request.items,
            mealLogId: request.mealId,
            reanalyze: request.reanalyze ? true : nil
        )
        try await functions.invokeRaw("analyze-meal", body: body, snakeCase: false)
    }

    private struct PreprocessBody: Encodable, Sendable { let transcript: String; let mealType: String?; let locale: String }
    private struct PreprocessReply: Decodable, Sendable {
        struct Item: Decodable, Sendable { let name: String?; let quantity: String?; let estimatedG: Double?; let volumeMeasure: String?; let confidence: String? }
        struct Clarification: Decodable, Sendable { let itemIndex: Int?; let kind: String?; let question: String?; let options: [String]? }
        let language: String?
        let cleanedTranscript: String?
        let items: [Item]?
        let clarifications: [Clarification]?
    }

    func preprocessMeal(transcript: String, mealType: String?, locale: String) async throws -> MealPreprocess {
        let reply: PreprocessReply = try await functions.invoke("preprocess-meal", body: PreprocessBody(transcript: transcript, mealType: mealType, locale: locale), snakeCase: false)
        let items = (reply.items ?? []).prefix(8).compactMap { i -> MealPreprocess.Item? in
            guard let name = i.name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return nil }
            return MealPreprocess.Item(name: name, quantity: i.quantity, estimatedG: Int((i.estimatedG ?? 100).rounded()), volumeMeasure: i.volumeMeasure, confidence: i.confidence ?? "high")
        }
        // `kind` arrives unvalidated on purpose: the client classifies from the options whenever it is missing.
        let clarifications = (reply.clarifications ?? []).compactMap { c -> MealClarification? in
            guard let index = c.itemIndex, index >= 0, index < items.count, let question = c.question, !question.isEmpty else { return nil }
            let options = (c.options ?? []).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            return MealClarification(itemIndex: index, question: question, options: options, kind: ClarificationLogic.classify(kind: c.kind, options: options))
        }
        return MealPreprocess(language: reply.language, cleanedTranscript: reply.cleanedTranscript ?? transcript, items: Array(items), clarifications: clarifications)
    }

    // MARK: Meal corrections (resolve-foods · nb_meal_logs update · nb_patient_food_aliases)

    private struct ResolveBody: Encodable, Sendable { let items: [MealEdit.PricingRequest] }
    private struct ResolveReply: Decodable, Sendable { let items: [MealEdit.ResolvedPricing]? }

    func resolveFoods(_ requests: [MealEdit.PricingRequest]) async throws -> [MealEdit.ResolvedPricing]? {
        if requests.isEmpty { return [] }
        let reply: ResolveReply = try await functions.invoke("resolve-foods", body: ResolveBody(items: requests), snakeCase: false)
        guard let items = reply.items, items.count == requests.count else { return nil }
        return items
    }

    /// The Expo `updateSavedMeal` — the analysis columns only; `patient_note` and the photos are never touched here.
    private struct AnalysisBody: Encodable, Sendable {
        let name: String
        let aiIdentifiedFoods: [MealItem]
        let totalCalories: Double
        let totalProteinG: Double
        let totalCarbsG: Double
        let totalFatG: Double
        let totalFiberG: Double
        let micronutrientTotals: [String: Double]
        let inflammationScore: Int
        let glycemicScore: Int
        let gutScore: Int
    }

    func updateMealAnalysis(mealId: String, draft: MealDraft) async throws {
        try await rest.update("nb_meal_logs", query: [PG.eq("id", mealId)], body: AnalysisBody(
            name: draft.dishName, aiIdentifiedFoods: draft.items,
            totalCalories: draft.totals.kcal, totalProteinG: draft.totals.proteinG, totalCarbsG: draft.totals.carbsG, totalFatG: draft.totals.fatG, totalFiberG: draft.totals.fiberG,
            micronutrientTotals: draft.micros,
            inflammationScore: draft.scores.inflammation, glycemicScore: draft.scores.glycemic, gutScore: draft.scores.digestion
        ))
    }

    /// Generic first (the common case, the cheaper table), then the branded plane by its barcode.
    func foodAliasTarget(foodItemId id: String) async throws -> FoodAliasTarget? {
        struct ItemRow: Decodable, Sendable { let id: String; let name: String? }
        struct ProductRow: Decodable, Sendable { let offCode: String?; let name: String? }
        if let item: ItemRow = try? await rest.selectOne("nb_food_items", query: [PG.select("id,name"), PG.eq("id", id)]) {
            return .foodItem(id: item.id, name: item.name ?? "")
        }
        if let product: ProductRow = try? await rest.selectOne("nb_food_products", query: [PG.select("off_code,name"), PG.eq("id", id)]), let code = product.offCode, !code.isEmpty {
            return .product(offCode: code, name: product.name ?? "")
        }
        return nil
    }

    /// Exactly one of `food_item_id` / `off_code` (the CHECK constraint) — both keys are always written, one of them null.
    private struct AliasBody: Encodable, Sendable {
        let patientId: String?
        let aliasNorm: String?
        let foodItemId: String?
        let offCode: String?
        let gramsDefault: Int?
        let source: String
        let hitCount: Int?
        let updatedAt: String?
        private enum CodingKeys: String, CodingKey { case patientId, aliasNorm, foodItemId, offCode, gramsDefault, source, hitCount, updatedAt }
        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encodeIfPresent(patientId, forKey: .patientId)
            try c.encodeIfPresent(aliasNorm, forKey: .aliasNorm)
            try c.encode(foodItemId, forKey: .foodItemId)
            try c.encode(offCode, forKey: .offCode)
            try c.encode(gramsDefault, forKey: .gramsDefault)
            try c.encode(source, forKey: .source)
            try c.encodeIfPresent(hitCount, forKey: .hitCount)
            try c.encodeIfPresent(updatedAt, forKey: .updatedAt)
        }
    }

    func upsertFoodAlias(_ row: FoodAliasRow) async throws -> FoodAliasWrite {
        struct Existing: Decodable, Sendable { let id: String; let hitCount: Int?; let foodItemId: String?; let offCode: String? }
        let existing: Existing? = try await rest.selectOne("nb_patient_food_aliases", query: [
            PG.select("id,hit_count,food_item_id,off_code"), PG.eq("patient_id", row.patientId), PG.eq("alias_norm", row.aliasNorm),
        ])
        if let prev = existing {
            // Same target → corroboration, bump the ledger. Different target → the member changed their mind: the
            // NEW answer wins with the counter reset.
            let sameTarget = prev.foodItemId == row.foodItemId && prev.offCode == row.offCode
            try await rest.update("nb_patient_food_aliases", query: [PG.eq("id", prev.id)], body: AliasBody(
                patientId: nil, aliasNorm: nil, foodItemId: row.foodItemId, offCode: row.offCode, gramsDefault: row.gramsDefault,
                source: row.source, hitCount: sameTarget ? (prev.hitCount ?? 0) + 1 : 0, updatedAt: ISO8601.string(Date())
            ))
            return .corroborated
        }
        try await rest.insertRows("nb_patient_food_aliases", body: [AliasBody(
            patientId: row.patientId, aliasNorm: row.aliasNorm, foodItemId: row.foodItemId, offCode: row.offCode, gramsDefault: row.gramsDefault,
            source: row.source, hitCount: nil, updatedAt: nil
        )])
        return .inserted
    }

    private struct TranscribeBody: Encodable, Sendable { let audioBase64: String; let mimeType: String }
    private struct TranscribeReply: Decodable, Sendable { let transcript: String? }

    func transcribeAudio(base64: String, mimeType: String) async throws -> String {
        let reply: TranscribeReply = try await functions.invoke("transcribe-audio", body: TranscribeBody(audioBase64: base64, mimeType: mimeType), snakeCase: false)
        return reply.transcript?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }

    private struct CheckinExtractBody: Encodable, Sendable { let note: String; let locale: String; let menu: NoteExtraction.Menu }

    func checkinExtract(note: String, locale: String, menu: NoteExtraction.Menu) async throws -> NoteExtraction.Proposal {
        try await functions.invoke("checkin-extract", body: CheckinExtractBody(note: note, locale: locale, menu: menu), snakeCase: false)
    }

    private struct CoachProbe: Encodable, Sendable { let probe = true }
    func coachDoor() async throws -> CoachDoor {
        try await functions.invoke("nutrition-coach", body: CoachProbe(), snakeCase: false)
    }

    func askCoach(_ request: CoachRequest) async throws -> CoachReply {
        let reply = try await functions.invokeAccepting([403, 429], "nutrition-coach", body: request, snakeCase: false)
        if reply.status == 429 { throw CoachError.dailyLimit }
        if reply.status == 403 {
            switch ErrorBody.errorCode(from: reply.body) {
            case "consent_required": throw CoachError.consentRequired
            case "ai_off": throw CoachError.aiOff
            default: throw AppError.forbidden
            }
        }
        return try JSON.decode(CoachReply.self, from: reply.body)
    }

    /// Explicit null clears the note (a synthesized encoder would drop the key instead).
    private struct NoteBody: Encodable, Sendable {
        let patientNote: String?
        let patientNoteUpdatedAt: String
        private enum CodingKeys: String, CodingKey { case patientNote, patientNoteUpdatedAt }
        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(patientNote, forKey: .patientNote)
            try c.encode(patientNoteUpdatedAt, forKey: .patientNoteUpdatedAt)
        }
    }

    func updateMealNote(mealId: String, note: String?) async throws {
        try await rest.update("nb_meal_logs", query: [PG.eq("id", mealId)], body: NoteBody(patientNote: note, patientNoteUpdatedAt: ISO8601.string(Date())))
    }

    func deleteMeal(id: String) async throws {
        try await rest.delete("nb_meal_logs", query: [PG.eq("id", id)])
    }

    private struct MealTypeBody: Encodable, Sendable { let mealType: String }
    func updateMealType(mealId: String, mealType: MealLog.MealType) async throws {
        try await rest.update("nb_meal_logs", query: [PG.eq("id", mealId)], body: MealTypeBody(mealType: mealType.rawValue))
    }

    // MARK: Meal photos (storage bucket meal-images, folder = auth uid)

    func uploadMealPhoto(userId: String, jpeg: Data) async throws -> String {
        let path = "\(userId)/\(Int(Date().timeIntervalSince1970 * 1000)).jpg"
        try await storage.upload(bucket: MealPhotoRef.bucket, path: path, data: jpeg, contentType: "image/jpeg")
        return path
    }

    func mealPhotoURL(path: String) async throws -> URL {
        try await storage.signedURL(bucket: MealPhotoRef.bucket, path: path, expiresIn: 3600)
    }

    func removeMealPhotos(paths: [String]) async throws {
        try await storage.remove(bucket: MealPhotoRef.bucket, paths: paths)
    }

    // MARK: Check-in moments (patient_checkin_moments → patient_daily_checkins → nb_checkin_events)

    private static let momentColumns = "slot,submitted_at,energy_body,energy_mind,energy_stability,energy_overall,mood_score,stress_score,sleep_overall,sleep_refreshed,sleep_duration_min,sleep_latency_band,sleep_wake_count,sleep_bed_time,sleep_wake_time,pills,note"

    private struct MomentRow: Decodable, Sendable {
        let slot: String
        let submittedAt: Date
        let energyBody: Int?
        let energyMind: Int?
        let energyStability: Int?
        let energyOverall: Int?
        let moodScore: Int?
        let stressScore: Int?
        let sleepOverall: Int?
        let sleepRefreshed: Int?
        let sleepDurationMin: Int?
        let sleepLatencyBand: String?
        let sleepWakeCount: String?
        let sleepBedTime: String?
        let sleepWakeTime: String?
        let pills: [String: [String]]?
        let note: String?

        private enum CodingKeys: String, CodingKey {
            case slot, submittedAt, energyBody, energyMind, energyStability, energyOverall, moodScore, stressScore
            case sleepOverall, sleepRefreshed, sleepDurationMin, sleepLatencyBand, sleepWakeCount
            case sleepBedTime, sleepWakeTime, pills, note
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            slot = try c.decode(String.self, forKey: .slot)
            submittedAt = try c.decode(Date.self, forKey: .submittedAt)
            energyBody = try c.decodeIfPresent(Int.self, forKey: .energyBody)
            energyMind = try c.decodeIfPresent(Int.self, forKey: .energyMind)
            energyStability = try c.decodeIfPresent(Int.self, forKey: .energyStability)
            energyOverall = try c.decodeIfPresent(Int.self, forKey: .energyOverall)
            moodScore = try c.decodeIfPresent(Int.self, forKey: .moodScore)
            stressScore = try c.decodeIfPresent(Int.self, forKey: .stressScore)
            sleepOverall = try c.decodeIfPresent(Int.self, forKey: .sleepOverall)
            sleepRefreshed = try c.decodeIfPresent(Int.self, forKey: .sleepRefreshed)
            sleepDurationMin = try c.decodeIfPresent(Int.self, forKey: .sleepDurationMin)
            sleepLatencyBand = try c.decodeIfPresent(String.self, forKey: .sleepLatencyBand)
            sleepWakeCount = try c.decodeIfPresent(String.self, forKey: .sleepWakeCount)
            // a postgres `time` arrives as "22:15:00" on a select and as "22:15" from the RPC reply.
            sleepBedTime = SleepSpecials.clock(try c.decodeIfPresent(String.self, forKey: .sleepBedTime))
            sleepWakeTime = SleepSpecials.clock(try c.decodeIfPresent(String.self, forKey: .sleepWakeTime))
            // jsonb the client wrote: an odd shape degrades to "no pills", never to a lost moment.
            pills = try? c.decodeIfPresent([String: [String]].self, forKey: .pills)
            note = try c.decodeIfPresent(String.self, forKey: .note)
        }

        /// nil for a slot outside the vocabulary rather than letting it masquerade as a moment.
        var model: CheckinMoment? {
            guard let slot = MomentSlot(rawValue: slot) else { return nil }
            return CheckinMoment(
                slot: slot, submittedAt: submittedAt,
                energyBody: energyBody, energyMind: energyMind, energyStability: energyStability, energyOverall: energyOverall,
                moodScore: moodScore, stressScore: stressScore,
                sleepOverall: sleepOverall, sleepRefreshed: sleepRefreshed, sleepDurationMin: sleepDurationMin,
                sleepLatencyBand: sleepLatencyBand, sleepWakeCount: sleepWakeCount,
                sleepBedTime: sleepBedTime, sleepWakeTime: sleepWakeTime,
                pills: pills ?? [:], note: note
            )
        }
    }

    func checkinMoments(patientId: String, day: String) async throws -> [CheckinMoment] {
        let rows: [MomentRow] = try await rest.select("patient_checkin_moments", query: [
            PG.select(Self.momentColumns),
            PG.eq("patient_id", patientId),
            PG.eq("checkin_date", day),
            PG.order("submitted_at"),
        ])
        return rows.compactMap(\.model)
    }

    private struct MomentDayRow: Decodable, Sendable {
        let checkinDate: String
        let moment: MomentRow
        private enum CodingKeys: String, CodingKey { case checkinDate }
        init(from decoder: any Decoder) throws {
            moment = try MomentRow(from: decoder)
            checkinDate = try decoder.container(keyedBy: CodingKeys.self).decode(String.self, forKey: .checkinDate)
        }
    }

    func checkinMomentsRange(patientId: String, since: String) async throws -> [String: [CheckinMoment]] {
        let rows: [MomentDayRow] = try await rest.select("patient_checkin_moments", query: [
            PG.select(Self.momentColumns + ",checkin_date"),
            PG.eq("patient_id", patientId),
            PG.gte("checkin_date", since),
            PG.order("checkin_date"),
            PG.limit(400),
        ])
        var out: [String: [CheckinMoment]] = [:]
        for row in rows {
            guard let moment = row.moment.model else { continue }
            out[row.checkinDate, default: []].append(moment)
        }
        return out
    }

    private struct SubmitCheckinBody: Encodable, Sendable {
        let pDay: String
        let pSlot: String
        let pMoment: ColumnPatch
    }
    private struct RedFlagsRow: Decodable, Sendable {
        let bloodInStool: Bool?; let blackStool: Bool?; let persistentVomiting: Bool?
        let fever: Bool?; let unintentionalWeightLoss: Bool?; let severeWorseningPain: Bool?
        var model: RedFlags {
            RedFlags.from { flag in
                switch flag {
                case .bloodInStool: bloodInStool
                case .blackStool: blackStool
                case .persistentVomiting: persistentVomiting
                case .fever: fever
                case .unintentionalWeightLoss: unintentionalWeightLoss
                case .severeWorseningPain: severeWorseningPain
                }
            }
        }
    }
    /// The RPC reply: the saved row (same keys as a `patient_checkin_moments` select) + the extras.
    private struct SubmitCheckinReply: Decodable, Sendable {
        let moment: MomentRow
        let momentCount: Int?
        let scoredBy: String?
        let redFlags: RedFlagsRow?
        private enum CodingKeys: String, CodingKey { case momentCount, scoredBy, redFlags }
        init(from decoder: any Decoder) throws {
            moment = try MomentRow(from: decoder)
            let c = try decoder.container(keyedBy: CodingKeys.self)
            momentCount = try c.decodeIfPresent(Int.self, forKey: .momentCount)
            scoredBy = try c.decodeIfPresent(String.self, forKey: .scoredBy)
            redFlags = try? c.decodeIfPresent(RedFlagsRow.self, forKey: .redFlags)
        }
    }

    /// The RAW answers go up (`answers`), the server scores them and the scored row comes back.
    /// No marker column is written by the phone any more — one scorer for every client.
    func submitCheckin(day: String, slot: MomentSlot, submission s: CheckinSubmission) async throws -> CheckinSubmitResult {
        let payload: ColumnPatch = [
            "submitted_at": .string(ISO8601.string(s.submittedAt)),
            "answers": .json(CheckinEngine.answersJSON(s.answers)),
            "pills": .pills(s.pills), // NOT NULL (default '{}') — always an object
            "note": .string(s.note),
        ]
        let reply: SubmitCheckinReply = try await rest.rpc("member_submit_checkin", body: SubmitCheckinBody(pDay: day, pSlot: slot.rawValue, pMoment: payload))
        guard let moment = reply.moment.model else { throw AppError.decoding(detail: "member_submit_checkin: slot outside the vocabulary in the reply") }
        return CheckinSubmitResult(moment: moment, momentCount: reply.momentCount ?? 1, scoredBy: reply.scoredBy ?? "server", redFlags: reply.redFlags?.model ?? .none)
    }

    // MARK: Feeling for the day (patient_day_feelings)

    private struct DayFeelingRow: Decodable, Sendable {
        let day: String
        let mood: Int?
        let energy: Int?
        let motivation: Int?
        let pills: [String: [String]]?
        let endRule: String?

        private enum CodingKeys: String, CodingKey { case day, mood, energy, motivation, pills, endRule }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            day = try c.decode(String.self, forKey: .day)
            mood = try c.decodeIfPresent(Int.self, forKey: .mood)
            energy = try c.decodeIfPresent(Int.self, forKey: .energy)
            motivation = try c.decodeIfPresent(Int.self, forKey: .motivation)
            // jsonb the client wrote: an odd shape degrades to "no pills", never to a lost row.
            pills = try? c.decodeIfPresent([String: [String]].self, forKey: .pills)
            endRule = try c.decodeIfPresent(String.self, forKey: .endRule)
        }

        var model: DayFeeling {
            // The decoder may have camel-cased the group keys (`mood_why` -> `moodWhy`): hand them back as written.
            var groups: [String: [String]] = [:]
            for (key, picked) in pills ?? [:] { groups[SnakeKeys.snake(key)] = picked }
            return DayFeeling(day: day, mood: mood, energy: energy, motivation: motivation, pills: groups, endRule: endRule)
        }
    }

    func dayFeeling(patientId: String, day: String) async throws -> DayFeeling? {
        let row: DayFeelingRow? = try await rest.selectOne("patient_day_feelings", query: [
            PG.select("day,mood,energy,motivation,pills,end_rule"),
            PG.eq("patient_id", patientId),
            PG.eq("day", day),
        ])
        return row?.model
    }

    func dayFeelings(patientId: String, since: String) async throws -> [DayFeeling] {
        let rows: [DayFeelingRow] = try await rest.select("patient_day_feelings", query: [
            PG.select("day,mood,energy,motivation,pills,end_rule"),
            PG.eq("patient_id", patientId),
            PG.gte("day", since),
            PG.order("day"),
            PG.limit(60),
        ])
        return rows.map(\.model)
    }

    func saveDayFeeling(patientId: String, feeling f: DayFeeling) async throws {
        let row: ColumnPatch = [
            "patient_id": .string(patientId),
            "day": .string(f.day),
            "mood": .int(f.mood),
            "energy": .int(f.energy),
            "motivation": .int(f.motivation),
            "pills": .pills(f.pills), // NOT NULL (default '{}') — always an object
            "end_rule": .string(f.endRule),
        ]
        try await rest.upsert("patient_day_feelings", onConflict: "patient_id,day", body: row, snakeCase: false)
    }

    private struct EveningFollowupRow: Decodable, Sendable {
        let eveningFollowup: Int?
        let eveningPills: [String]?
        private enum CodingKeys: String, CodingKey { case eveningFollowup, eveningPills }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            eveningFollowup = try c.decodeIfPresent(Int.self, forKey: .eveningFollowup)
            // jsonb the client wrote: an odd shape degrades to "no pills", never to a lost answer.
            eveningPills = try? c.decodeIfPresent([String].self, forKey: .eveningPills)
        }
    }

    func eveningFollowup(patientId: String, day: String) async throws -> EveningFollowup? {
        let row: EveningFollowupRow? = try await rest.selectOne("patient_day_feelings", query: [
            PG.select("evening_followup,evening_pills"),
            PG.eq("patient_id", patientId),
            PG.eq("day", day),
        ])
        guard let row else { return nil }
        let followup = EveningFollowup(choice: row.eveningFollowup.flatMap(EveningFollowup.Choice.init(rawValue:)), pills: row.eveningPills ?? [])
        return followup.isEmpty ? nil : followup
    }

    func saveEveningFollowup(patientId: String, day: String, followup: EveningFollowup) async throws {
        try await rest.upsert("patient_day_feelings", onConflict: "patient_id,day",
                              body: EveningFollowupLogic.columns(followup, patientId: patientId, day: day), snakeCase: false)
    }

    // MARK: Routine runs (patient_routine_runs)

    private struct RoutineRunRow: Decodable, Sendable {
        let day: String
        let focusCell: String?
        let offeredAt: String?
        let dueAt: String?
        let completedAt: String?
        let stepsDone: Int?
        private enum CodingKeys: String, CodingKey { case day, focusCell, offeredAt, dueAt, completedAt, stepsDone }

        var model: KickoffRun {
            KickoffRun(day: day, focusCell: focusCell, offeredAt: offeredAt.flatMap(ISO8601.parse) ?? Date(),
                       dueAt: dueAt.flatMap(ISO8601.parse), completedAt: completedAt.flatMap(ISO8601.parse), stepsDone: stepsDone ?? 0)
        }
    }

    func kickoffRun(patientId: String, day: String) async throws -> KickoffRun? {
        let row: RoutineRunRow? = try await rest.selectOne("patient_routine_runs", query: [
            PG.select("day,focus_cell,offered_at,due_at,completed_at,steps_done"),
            PG.eq("patient_id", patientId),
            PG.eq("day", day),
            PG.eq("routine", KickoffRun.routine),
        ])
        return row?.model
    }

    func saveKickoffRun(patientId: String, columns: ColumnPatch) async throws {
        try await rest.upsert("patient_routine_runs", onConflict: "patient_id,day,routine", body: columns, snakeCase: false)
    }

    func upsertCheckinMoment(patientId: String, day: String, moment m: CheckinMoment) async throws {
        let row: ColumnPatch = [
            "patient_id": .string(patientId),
            "checkin_date": .string(day),
            "slot": .string(m.slot.rawValue),
            "submitted_at": .string(ISO8601.string(m.submittedAt)),
            "energy_body": .int(m.energyBody),
            "energy_mind": .int(m.energyMind),
            "energy_stability": .int(m.energyStability),
            "energy_overall": .int(m.energyOverall),
            "mood_score": .int(m.moodScore),
            "stress_score": .int(m.stressScore),
            "sleep_overall": .int(m.sleepOverall),
            "sleep_refreshed": .int(m.sleepRefreshed),
            "sleep_duration_min": .int(m.sleepDurationMin),
            "sleep_latency_band": .string(m.sleepLatencyBand),
            "sleep_wake_count": .string(m.sleepWakeCount),
            "sleep_bed_time": .string(m.sleepBedTime),
            "sleep_wake_time": .string(m.sleepWakeTime),
            "pills": .pills(m.pills), // NOT NULL (default '{}') — always an object
            "note": .string(m.note),
        ]
        try await rest.upsert("patient_checkin_moments", onConflict: "patient_id,checkin_date,slot", body: row, snakeCase: false)
    }

    private struct CarryRow: Decodable, Sendable {
        let recovery: Int?
        let soreness: Int?
        let recentLoad: Int?
        let recentMentalLoad: Int?
        let energyBody: Int?
        let energyMind: Int?
        let energyStability: Int?
        let energyOverall: Int?
        let moodScore: Int?
        let stressScore: Int?
        let sleepOverall: Int?
        let sleepRefreshed: Int?
        let sleepDurationMin: Int?
        let sleepLatencyBand: String?
        let sleepWakeCount: String?
        let sleepBedTime: String?
        let sleepWakeTime: String?
        let energy: Int?
        let mood: Int?
        let sleep: Int?
        let stress: Int?
    }

    private static let carryColumns = "recovery,soreness,recent_load,recent_mental_load,energy_body,energy_mind,energy_stability,energy_overall,mood_score,stress_score,sleep_overall,sleep_refreshed,sleep_duration_min,sleep_latency_band,sleep_wake_count,sleep_bed_time,sleep_wake_time,energy,mood,sleep,stress"

    func dailyCheckinCarry(patientId: String, day: String) async throws -> DailyCheckinCarry? {
        let row: CarryRow? = try await rest.selectOne("patient_daily_checkins", query: [
            PG.select(Self.carryColumns), PG.eq("patient_id", patientId), PG.eq("checkin_date", day),
        ])
        guard let r = row else { return nil }
        return DailyCheckinCarry(
            recovery: r.recovery, soreness: r.soreness, recentLoad: r.recentLoad, recentMentalLoad: r.recentMentalLoad,
            energyBody: r.energyBody, energyMind: r.energyMind, energyStability: r.energyStability, energyOverall: r.energyOverall,
            moodScore: r.moodScore, stressScore: r.stressScore,
            sleepOverall: r.sleepOverall, sleepRefreshed: r.sleepRefreshed, sleepDurationMin: r.sleepDurationMin,
            sleepLatencyBand: r.sleepLatencyBand, sleepWakeCount: r.sleepWakeCount,
            sleepBedTime: SleepSpecials.clock(r.sleepBedTime), sleepWakeTime: SleepSpecials.clock(r.sleepWakeTime),
            energy: r.energy, mood: r.mood, sleep: r.sleep, stress: r.stress
        )
    }

    /// `digestion` (gut territory) and `functional_detail` are never touched here.
    func upsertDailySummary(patientId: String, day: String, patch p: DaySummaryPatch) async throws {
        var row: ColumnPatch = [
            "patient_id": .string(patientId),
            "checkin_date": .string(day),
            "energy_body": .int(p.energyBody),
            "energy_mind": .int(p.energyMind),
            "energy_stability": .int(p.energyStability),
            "energy_overall": .int(p.energyOverall),
            "mood_score": .int(p.moodScore),
            "stress_score": .int(p.stressScore), // CALMNESS — never inverted
            "energy": .int(p.legacyEnergy),
            "mood": .int(p.legacyMood),
            "stress": .int(p.legacyStress),
            "recovery": .int(p.recovery),
            "soreness": .int(p.soreness),
            "recent_load": .int(p.recentLoad),
            "recent_mental_load": .int(p.recentMentalLoad),
            "functional_completed_at": .string(ISO8601.string(p.completedAt)),
            "completed_at": .string(ISO8601.string(p.completedAt)),
            "last_submission_form": .string("functional"),
        ]
        if let s = p.sleep {
            row["sleep_overall"] = .int(s.sleepOverall)
            row["sleep_refreshed"] = .int(s.sleepRefreshed)
            row["sleep_duration_min"] = .int(s.sleepDurationMin)
            row["sleep_latency_band"] = .string(s.sleepLatencyBand)
            row["sleep_wake_count"] = .string(s.sleepWakeCount)
            row["sleep_bed_time"] = .string(s.sleepBedTime)
            row["sleep_wake_time"] = .string(s.sleepWakeTime)
            row["sleep"] = .int(s.legacySleep)
        }
        try await rest.upsert("patient_daily_checkins", onConflict: "patient_id,checkin_date", body: row, snakeCase: false)
    }

    private struct EventRow: Encodable, Sendable {
        let patientId: String
        let dimension: String
        let value: Int
        let source: String
        let ts: String
    }

    func insertCheckinEvents(patientId: String, events: [CheckinEvent]) async throws {
        guard !events.isEmpty else { return }
        let rows = events.map { EventRow(patientId: patientId, dimension: $0.dimension, value: $0.value, source: "daily", ts: ISO8601.string($0.ts)) }
        try await rest.insertRows("nb_checkin_events", body: rows)
    }

    private struct EventRead: Decodable, Sendable { let dimension: String; let value: Int?; let ts: Date }

    func checkinEvents(patientId: String, dimensions: [String], since: Date) async throws -> [CheckinEvent] {
        let rows: [EventRead] = try await rest.select("nb_checkin_events", query: [
            PG.select("dimension,value,ts"),
            PG.eq("patient_id", patientId),
            PG.inList("dimension", dimensions),
            PG.gte("ts", ISO8601.string(since)),
            PG.order("ts"),
        ])
        return rows.compactMap { row in row.value.map { CheckinEvent(dimension: row.dimension, value: $0, ts: row.ts) } }
    }

    // MARK: Habit Loop (care_plans · care_plan_phases · habits · habit_completions · edge function evaluate-gates)

    func habitPlan(patientId: String, day: String, since: String) async throws -> HabitPlan {
        // The newest active plan is the one the headline and phases come from; habits are the member's own
        // regardless of plan (a self-initiated habit has no plan behind it).
        let headers: [HabitPlanHeader] = try await rest.select("care_plans", query: [
            PG.select("id,title,start_date,objective_line"), PG.eq("patient_id", patientId), PG.eq("status", "active"),
            PG.order("start_date", descending: true), PG.limit(1),
        ])
        let header = headers.first
        let habits: [HabitRow] = try await rest.select("habits", query: [
            PG.select("id,care_plan_item_id,title,description,frequency_rule,status,source,pillar,slot,appears_after_habit_id,easy_title,easy_description,rev_title,rev_description,created_at,habit_bank_id,level_since,level_locked,general_why,resources" + (HabitRow.trainingColumns.map { "," + $0 } ?? "")),
            PG.eq("patient_id", patientId), PG.neq("status", "cancelled"), PG.order("created_at"),
        ])
        let completions: [HabitCompletionRow] = try await rest.select("habit_completions", query: [
            PG.select("id,habit_id,completion_date,completed_at"), PG.eq("patient_id", patientId),
            PG.gte("completion_date", since), PG.lte("completion_date", day),
        ])
        // Patient-renderable columns only: `gate_criteria` is clinician prose and is never selected.
        var phases: [HabitPlanPhase] = []
        if let header {
            phases = try await rest.select("care_plan_phases", query: [
                PG.select("phase_key,week_start,week_end,title,summary"), PG.eq("care_plan_id", header.id), PG.order("week_start"),
            ])
        }
        var plan = HabitPlan(day: day, header: header, phases: phases, habits: habits, completions: completions)
        if let header {
            // "My health plan" on Home: goals and priorities are extras — each fails soft to empty so neither can
            // take the day's habits down with it. Read one after the other: two small reads, in a fixed order.
            let rest = self.rest
            let goals = await soft { () -> [GoalRow] in
                try await rest.select("care_plan_goals", query: [
                    PG.select("statement,sort_order"), PG.eq("care_plan_id", header.id),
                    URLQueryItem(name: "visibility_class", value: "in.(patient_visible,patient_visible_after_approval)"),
                    PG.order("sort_order"),
                ])
            }
            let focus = await soft { () -> [FocusItemRow] in
                try await rest.selectRPC(Self.carePlanItemsFunction, query: Self.focusItemsQuery(planId: header.id))
            }
            plan.goals = (goals ?? []).compactMap { $0.statement?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            plan.focusItemIds = Set((focus ?? []).compactMap(\.id))
            plan.priorities = (focus ?? []).compactMap { row in
                [row.title, row.objective].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
            }
        }
        // Action cards (CLINICAL → Action cards), read live: only published ones come back (RLS = active). An extra
        // like goals — a failed read leaves the habits on their own words.
        let cardIds = Array(Set(habits.compactMap(\.habitBankId))).sorted()
        if !cardIds.isEmpty {
            let rest = self.rest
            let cards = await soft { () -> [ActionCardRow] in
                try await rest.select("habit_bank", query: [PG.select(ActionCardRow.columns), PG.inList("id", cardIds)])
            }
            plan.cards = Dictionary((cards ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        }
        return plan
    }

    private struct CompletionInsert: Encodable, Sendable {
        let habitId: String
        let patientId: String
        let completedAt: String
        let completionDate: String
        /// The RLS insert policy requires it; the reports read it.
        let loggedBy: String
    }
    private struct InsertedRow: Decodable, Sendable { let id: String }

    func completeHabit(patientId: String, habitId: String, day: String, at: Date) async throws -> String {
        let row: InsertedRow = try await rest.insert("habit_completions", body: CompletionInsert(
            habitId: habitId, patientId: patientId, completedAt: ISO8601.string(at), completionDate: day, loggedBy: "patient"
        ))
        return row.id
    }

    func deleteHabitCompletion(id: String) async throws {
        try await rest.delete("habit_completions", query: [PG.eq("id", id)])
    }

    func actionBank() async throws -> [ActionCardRow] {
        try await rest.select("habit_bank", query: [
            PG.select(ActionCardRow.columns), PG.eq("active", "true"), PG.eq("member_can_add", "true"),
            URLQueryItem(name: "order", value: "pillar.asc,sort_order.asc"),
        ])
    }

    func addOwnHabit(_ habit: OwnHabitInsert) async throws -> String {
        let row: InsertedRow = try await rest.insert("habits", body: habit)
        return row.id
    }

    func removeOwnHabit(id: String) async throws {
        try await rest.delete("habits", query: [PG.eq("id", id), PG.eq("source", "self_initiated")])
    }

    func ladderCards() async throws -> [ActionCardRow] {
        try await rest.select("habit_bank", query: [PG.select(ActionCardRow.columns), PG.eq("active", "true")])
    }

    private struct LevelUpBody: Encodable, Sendable { let pHabit: String }
    private struct LevelUpReply: Decodable, Sendable { let id: String }

    func levelUp(habitId: String) async throws {
        let _: LevelUpReply = try await rest.rpc("member_level_up", body: LevelUpBody(pHabit: habitId))
    }

    // MARK: Training sessions (member_training_session · member_log_training_run)

    private struct TrainingSessionBody: Encodable, Sendable { let pSessionId: String }
    private struct TrainingRunBody: Encodable, Sendable {
        let pSessionId: String
        let pStartedAt: String
        let pCompletedAt: String?
        let pBlocksDone: Int
        let pRpe: Int?
        let pEnjoyment: Int?
        let pComment: String
    }

    func trainingSession(id: String) async throws -> TrainingSession? {
        // The function answers jsonb: the session object, or `null` for anything the member may not see.
        let data = try await rest.rpcRaw("member_training_session", body: TrainingSessionBody(pSessionId: id))
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == "null" { return nil }
        return try JSON.decode(TrainingSession.self, from: data)
    }

    func workoutLibrary() async throws -> [WorkoutLibraryItem] {
        // jsonb array (or null when empty): read raw so `null` is an empty library, not a decoding error.
        let data = try await rest.rpcRaw("member_workout_library", body: EmptyBody())
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == "null" { return [] }
        return try JSON.decode([WorkoutLibraryItem].self, from: data)
    }

    private struct ScheduledWorkoutsBody: Encodable, Sendable { let pFrom: String; let pTo: String }
    private struct CompleteEntryBody: Encodable, Sendable { let pEntryId: String; let pRunId: String }
    /// Decodes one row or none, so a malformed row never drops the others.
    private struct LossyScheduled: Decodable, Sendable {
        let value: ScheduledWorkout?
        init(from decoder: Decoder) throws { value = try? ScheduledWorkout(from: decoder) }
    }

    func scheduledWorkouts(from: String, to: String) async throws -> [ScheduledWorkout] {
        // jsonb array (or null when empty): raw, so `null` is an empty calendar, not a decoding error.
        let data = try await rest.rpcRaw("member_scheduled_workouts", body: ScheduledWorkoutsBody(pFrom: from, pTo: to))
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == "null" { return [] }
        return try JSON.decode([LossyScheduled].self, from: data).compactMap(\.value)
    }

    func completeCalendarEntry(entryId: String, runId: String) async throws -> Bool {
        try await rest.rpcScalar("member_complete_calendar_entry", body: CompleteEntryBody(pEntryId: entryId, pRunId: runId)) == "true"
    }

    func logTrainingRun(_ run: TrainingRunWrite) async throws -> String {
        let body = TrainingRunBody(
            pSessionId: run.sessionId, pStartedAt: ISO8601.string(run.startedAt), pCompletedAt: run.completedAt.map(ISO8601.string),
            pBlocksDone: run.blocksDone, pRpe: run.rpe, pEnjoyment: run.enjoyment, pComment: run.comment)
        guard let id = try await rest.rpcScalar("member_log_training_run", body: body) else {
            throw AppError.decoding(detail: "member_log_training_run: no run id")
        }
        return id
    }

    func nextAppointment(after: Date) async throws -> AppointmentRow? {
        let rows: [AppointmentRow] = try await rest.select("appointments", query: [
            PG.select("id,title,starts_at,ends_at,location,meeting_link,status"),
            PG.gte("starts_at", ISO8601.string(after)), PG.neq("status", "cancelled"),
            PG.order("starts_at"), PG.limit(1),
        ])
        return rows.first
    }

    func lastAppointment(before: Date) async throws -> AppointmentRow? {
        let rows: [AppointmentRow] = try await rest.select("appointments", query: [
            PG.select("id,title,starts_at,ends_at,location,meeting_link,status"),
            PG.lt("starts_at", ISO8601.string(before)), PG.neq("status", "cancelled"),
            PG.order("starts_at", descending: true), PG.limit(1),
        ])
        return rows.first
    }

    func activePlanObjective(patientId: String) async throws -> String? {
        let rows: [HabitPlanHeader] = try await rest.select("care_plans", query: [
            PG.select("id,title,start_date,objective_line"), PG.eq("patient_id", patientId), PG.eq("status", "active"),
            PG.order("start_date", descending: true), PG.limit(1),
        ])
        return rows.first?.objectiveLine
    }

    private struct GatesBody: Encodable, Sendable { let today: String }

    func evaluateHabitGates(day: String) async throws {
        _ = try await functions.invokeRaw("evaluate-gates", body: GatesBody(today: day), snakeCase: false)
    }

    // MARK: Today's focus (edge function member-daily-focus · habit_offers)

    private struct FocusBody: Encodable, Sendable { let recompute: Bool; let locale: String }

    func dailyFocus(recompute: Bool, locale: String) async throws -> TodayFocus {
        try await functions.invoke("member-daily-focus", body: FocusBody(recompute: recompute, locale: locale), snakeCase: false)
    }

    /// Done implies yes: completing an offer also accepts it. Undoing it leaves the acceptance alone.
    private struct FocusCompletion: Encodable, Sendable { let completed: Bool; let accepted: Bool? }

    func setFocusOfferCompleted(id: String, completed: Bool) async throws {
        try await rest.update("habit_offers", query: [PG.eq("id", id)],
                              body: FocusCompletion(completed: completed, accepted: completed ? true : nil))
    }

    // MARK: Scores (edge function member-scores)

    private struct ScoresBody: Encodable, Sendable { let tzOffsetMinutes: Int }

    func memberScores(tzOffsetMinutes: Int) async throws -> MemberScores {
        try await functions.invoke("member-scores", body: ScoresBody(tzOffsetMinutes: tzOffsetMinutes), snakeCase: false)
    }

    // MARK: Daily check-in (patient_daily_checkins)

    private struct CheckinRow: Decodable, Sendable {
        let checkinDate: String
        let functionalCompletedAt: Date?
        let intelligenceCompletedAt: Date?
        // v2 0–100 markers (migration 070/071); legacy 1–10 columns as fallback
        let energyOverall: Int?
        let moodScore: Int?
        let sleepOverall: Int?
        let stressScore: Int?
        let gutOverall: Int?
        let energy: Int?
        let mood: Int?
        let sleep: Int?
        let stress: Int?
        // the red-flag signpost source (v2 select only; absent on the legacy list)
        let redFlagBloodInStool: Bool?; let redFlagBlackStool: Bool?; let redFlagPersistentVomiting: Bool?
        let redFlagFever: Bool?; let redFlagUnintentionalWeightLoss: Bool?; let redFlagSevereWorseningPain: Bool?
        var redFlags: RedFlags {
            RedFlags.from { flag in
                switch flag {
                case .bloodInStool: redFlagBloodInStool
                case .blackStool: redFlagBlackStool
                case .persistentVomiting: redFlagPersistentVomiting
                case .fever: redFlagFever
                case .unintentionalWeightLoss: redFlagUnintentionalWeightLoss
                case .severeWorseningPain: redFlagSevereWorseningPain
                }
            }
        }
    }

    private static let checkinV2Columns = "checkin_date,functional_completed_at,intelligence_completed_at,energy_overall,mood_score,sleep_overall,stress_score,gut_overall,energy,mood,sleep,stress,red_flag_blood_in_stool,red_flag_black_stool,red_flag_persistent_vomiting,red_flag_fever,red_flag_unintentional_weight_loss,red_flag_severe_worsening_pain"
    private static let checkinLegacyColumns = "checkin_date,functional_completed_at,intelligence_completed_at,energy,mood,sleep,stress"

    func dailyCheckin(patientId: String, day: String) async throws -> DailyCheckin? {
        let base = [PG.eq("patient_id", patientId), PG.eq("checkin_date", day)]
        let row: CheckinRow?
        do {
            row = try await rest.selectOne("patient_daily_checkins", query: [PG.select(Self.checkinV2Columns)] + base)
        } catch AppError.validation {
            // PostgREST fails the whole select on an unknown column (pre-070 schema): retry legacy list.
            row = try await rest.selectOne("patient_daily_checkins", query: [PG.select(Self.checkinLegacyColumns)] + base)
        }
        return row.map(Self.checkin)
    }

    func dailyCheckins(patientId: String, since: String) async throws -> [DailyCheckin] {
        let base = [PG.eq("patient_id", patientId), PG.gte("checkin_date", since), PG.order("checkin_date"), PG.limit(60)]
        let rows: [CheckinRow]
        do {
            rows = try await rest.select("patient_daily_checkins", query: [PG.select(Self.checkinV2Columns)] + base)
        } catch AppError.validation {
            rows = try await rest.select("patient_daily_checkins", query: [PG.select(Self.checkinLegacyColumns)] + base)
        }
        return rows.map(Self.checkin)
    }

    /// Legacy 1–10 → 0–100 only when v2 is absent; stress legacy is "stress", v2 is calmness.
    private static func checkin(_ row: CheckinRow) -> DailyCheckin {
        func scaled(_ legacy: Int?) -> Int? { legacy.map { ($0 - 1) * 100 / 9 } }
        return DailyCheckin(
            day: row.checkinDate,
            functionalCompletedAt: row.functionalCompletedAt,
            gutCompletedAt: row.intelligenceCompletedAt,
            energy: row.energyOverall ?? scaled(row.energy),
            mood: row.moodScore ?? scaled(row.mood),
            sleep: row.sleepOverall ?? scaled(row.sleep),
            calmness: row.stressScore ?? row.stress.map { 100 - (($0 - 1) * 100 / 9) },
            gutOverall: row.gutOverall,
            redFlags: row.redFlags
        )
    }

    // MARK: Messages (patient_messages)

    func unreadClinicianMessageCount(patientId: String) async throws -> Int {
        try await rest.count("patient_messages", query: [
            PG.eq("patient_id", patientId),
            PG.eq("sender_type", "clinician"),
            URLQueryItem(name: "read_by_patient_at", value: "is.null"),
        ])
    }

    // MARK: Library (library_tracks / library_track_lessons / member_lesson_progress / RPCs)

    struct EmptyBody: Encodable, Sendable {}
    private struct SlugBody: Encodable, Sendable { let pSlug: String }
    private struct AccessRow: Decodable, Sendable { let tracksEnabled: Bool?; let foundationsEnabled: Bool?; let supplementsEnabled: Bool? }
    private struct PriorityRow: Decodable, Sendable { let trackId: String }
    private struct GoalRow: Decodable, Sendable { let statement: String? }
    private struct FocusItemRow: Decodable, Sendable { var id: String? = nil; let title: String?; let objective: String? }
    private struct ProgressBody: Encodable, Sendable { let patientId: String; let trackId: String?; let contentSlug: String }

    func libraryStage() async throws -> RelationshipStage {
        let raw = try await rest.rpcScalar("member_library_stage", body: EmptyBody())
        return raw.flatMap(RelationshipStage.init(rawValue:)) ?? .lead
    }

    /// A read that may fail without taking the library down.
    private func soft<T: Sendable>(_ op: @Sendable () async throws -> T) async -> T? {
        try? await op()
    }

    func libraryRaw(patientId: String) async throws -> LibraryRaw {
        let rest = self.rest
        async let tracks: [LibraryRawTrack] = rest.select("library_tracks", query: [
            PG.select("id,slug,title,description,pillar,cover_style,position,requires_stage,requires_track_id,cover_image_url"), PG.order("position"),
        ])
        async let lessons = soft { () -> [LibraryRawLesson] in
            try await rest.select("library_track_lessons", query: [PG.select("track_id,position,content_slug"), PG.order("position")])
        }
        async let progress = soft { () -> [LibraryRawProgress] in
            try await rest.select("member_lesson_progress", query: [PG.select("track_id,content_slug"), PG.eq("patient_id", patientId)])
        }
        async let list = soft { () -> [LibraryListRow] in
            try await rest.rpc("member_library_list", body: EmptyBody())
        }
        async let access = soft { () -> AccessRow? in
            try await rest.selectOne("member_library_access", query: [PG.select("tracks_enabled,foundations_enabled,supplements_enabled"), PG.eq("patient_id", patientId)])
        }
        async let priority = soft { () -> [PriorityRow] in
            try await rest.select("patient_track_priority", query: [PG.select("track_id,position"), PG.eq("patient_id", patientId), PG.order("position")])
        }
        async let plan = soft { () -> LibraryRawPlan? in
            try await rest.selectOne("care_plans", query: [
                PG.select("id,title,start_date"), PG.eq("patient_id", patientId), PG.eq("status", "active"), PG.order("created_at", descending: true), PG.limit(1),
            ])
        }

        var raw = LibraryRaw()
        raw.tracks = try await tracks
        raw.lessons = await lessons ?? []
        raw.progress = await progress ?? []
        raw.list = await list ?? []
        if let row = await access ?? nil {
            raw.access = LibraryAccess(tracks: row.tracksEnabled == true, foundations: row.foundationsEnabled == true, supplements: row.supplementsEnabled == true)
        }
        raw.priorityTrackIds = (await priority ?? []).map(\.trackId)
        if let planRow = await plan ?? nil {
            raw.plan = planRow
            // Objectives arrive in a second read so a goals failure cannot take the plan title down with it.
            let goals = await soft { () -> [GoalRow] in
                try await rest.select("care_plan_goals", query: [
                    PG.select("statement,sort_order"), PG.eq("care_plan_id", planRow.id),
                    URLQueryItem(name: "visibility_class", value: "in.(patient_visible,patient_visible_after_approval)"),
                    PG.order("sort_order"),
                ])
            }
            raw.planObjectives = (goals ?? []).compactMap(\.statement).filter { !$0.isEmpty }
        }
        return raw
    }

    func libraryTopicCovers() async throws -> [LibraryTopicCoverRow] {
        try await rest.select("library_topic_covers", query: [PG.select("topic,image_url")])
    }

    func signalExplanations(locale: String) async throws -> [SignalExplanation] {
        try await rest.select("signal_explanations", query: [
            PG.select(SignalExplanation.columns), PG.eq("locale", locale), PG.eq("review_status", "approved"),
            PG.order("version", descending: true),
        ])
    }

    func libraryItem(slug: String) async throws -> LibraryGetRow? {
        let rows: [LibraryGetRow] = try await rest.rpc("member_library_get", body: SlugBody(pSlug: slug))
        return rows.first
    }

    func insertLessonProgress(patientId: String, trackId: String?, contentSlug: String) async throws {
        try await rest.insertRows("member_lesson_progress", body: [ProgressBody(patientId: patientId, trackId: trackId, contentSlug: contentSlug)])
    }

    // MARK: The show (CLINICAL `/api/webinars/library`; experiment marks in member_lesson_progress)

    private struct ShowProgressWire: Decodable, Sendable { let contentSlug: String; let completedAt: String? }

    func showLibrary() async throws -> ShowLibrary {
        guard let clinical else { throw AppError.configuration(detail: "FA_CLINICAL_API_URL") }
        let response = try await clinical.get("api/webinars/library")
        guard response.isSuccess else { throw AppError.fromStatus(response.status, body: response.body) }
        guard let library = ShowLibrary.decodeList(response.body) else { throw AppError.decoding(detail: "show library") }
        return library
    }

    func showEpisode(slug: String) async throws -> ShowEpisode? {
        guard let clinical else { throw AppError.configuration(detail: "FA_CLINICAL_API_URL") }
        guard ShowLogic.isSlug(slug) else { return nil }
        let response = try await clinical.get("api/webinars/library/\(slug)")
        if response.status == 404 { return nil }
        guard response.isSuccess else { throw AppError.fromStatus(response.status, body: response.body) }
        guard let episode = ShowEpisode.decode(response.body) else { throw AppError.decoding(detail: "show episode") }
        return episode
    }

    /// Same table, same RLS as the track progress — the members web reads it the same way (track_id null, `show:*`).
    func showProgress(patientId: String) async throws -> [ShowProgressRow] {
        let rows: [ShowProgressWire] = try await rest.select("member_lesson_progress", query: [
            PG.select("content_slug,completed_at"), PG.eq("patient_id", patientId), PG.isNull("track_id"),
            URLQueryItem(name: "content_slug", value: "like.\(ShowLogic.experimentPrefix)*"),
        ])
        return rows.map { ShowProgressRow(contentSlug: $0.contentSlug, completedAt: $0.completedAt.flatMap(ISO8601.parse)) }
    }

    // MARK: Meal reactions (nb_meal_reactions)

    private struct ReactionRow: Decodable, Sendable { let overall: Double?; let reactionFlags: [String]?; let bloating: Double?; let fullness: Double?; let gasBurden: Double? }

    /// One meal's row, with the reads its cards show again. `responses` is free JSON: whatever is not a number reads as not answered.
    private struct ReactionReads: Decodable, Sendable {
        let row: ReactionRow
        let digestion: Double?
        let energy: Double?
        let focus: Double?
        let felt: Double?
        private enum Keys: String, CodingKey { case digestion, energy, focus, overall, responses }

        init(from decoder: any Decoder) throws {
            row = try ReactionRow(from: decoder)
            let columns = try decoder.container(keyedBy: Keys.self)
            digestion = try columns.decodeIfPresent(Double.self, forKey: .digestion)
            energy = try columns.decodeIfPresent(Double.self, forKey: .energy)
            let told = try? columns.nestedContainer(keyedBy: Keys.self, forKey: .responses)
            focus = told.flatMap { try? $0.decodeIfPresent(Double.self, forKey: .focus) }
            felt = told.flatMap { try? $0.decodeIfPresent(Double.self, forKey: .overall) }
        }
    }

    func mealReaction(mealId: String) async throws -> MealReaction? {
        let read: ReactionReads? = try await rest.selectOne("nb_meal_reactions", query: [
            PG.select("overall,reaction_flags,bloating,fullness,gas_burden,digestion,energy,responses"), PG.eq("meal_log_id", mealId), PG.order("reaction_time", descending: true), PG.limit(1),
        ])
        return read.map {
            MealReaction(overall: $0.row.overall, flags: $0.row.reactionFlags ?? [], bloating: $0.row.bloating, fullness: $0.row.fullness, gas: $0.row.gasBurden,
                         felt: $0.felt, digestion: $0.digestion, energy: $0.energy, focus: $0.focus)
        }
    }

    private struct MealDigestionBody: Encodable, Sendable { let pMealId: String }

    func mealDigestion(mealId: String) async throws -> MealDigestionProfile? {
        // jsonb, or `null` for a meal without usable totals.
        let data = try await rest.rpcRaw("member_meal_digestion", body: MealDigestionBody(pMealId: mealId))
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == "null" { return nil }
        return try JSON.decode(MealDigestionProfile.self, from: data)
    }


    // MARK: Favorites (nb_favorite_meals) + re-log — the Expo `favorites.ts` / `buildRelogRow` shapes

    private static let favoriteColumns = "id,name,meal_type,source,items,total_calories,total_protein_g,total_carbs_g,total_fat_g,total_fiber_g,micronutrient_totals,inflammation_score,glycemic_score,gut_score,photo_url,source_meal_log_id,created_at,last_used_at"

    private struct FavoriteRow: Decodable, Sendable {
        let id: String
        let name: String?
        let mealType: String?
        let source: String?
        let items: [MealItem]?
        let totalCalories: Double?
        let totalProteinG: Double?
        let totalCarbsG: Double?
        let totalFatG: Double?
        let totalFiberG: Double?
        let micronutrientTotals: [String: Double?]?
        let inflammationScore: Double?
        let glycemicScore: Double?
        let gutScore: Double?
        let photoUrl: String?
        let sourceMealLogId: String?
        let createdAt: Date?
        let lastUsedAt: Date?

        private enum CodingKeys: String, CodingKey {
            case id, name, mealType, source, items, totalCalories, totalProteinG, totalCarbsG, totalFatG, totalFiberG
            case micronutrientTotals, inflammationScore, glycemicScore, gutScore, photoUrl, sourceMealLogId, createdAt, lastUsedAt
        }

        init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            id = try c.decode(String.self, forKey: .id)
            name = try? c.decodeIfPresent(String.self, forKey: .name)
            mealType = try? c.decodeIfPresent(String.self, forKey: .mealType)
            source = try? c.decodeIfPresent(String.self, forKey: .source)
            items = try? c.decodeIfPresent([MealItem].self, forKey: .items)
            totalCalories = try? c.decodeIfPresent(Double.self, forKey: .totalCalories)
            totalProteinG = try? c.decodeIfPresent(Double.self, forKey: .totalProteinG)
            totalCarbsG = try? c.decodeIfPresent(Double.self, forKey: .totalCarbsG)
            totalFatG = try? c.decodeIfPresent(Double.self, forKey: .totalFatG)
            totalFiberG = try? c.decodeIfPresent(Double.self, forKey: .totalFiberG)
            micronutrientTotals = try? c.decodeIfPresent([String: Double?].self, forKey: .micronutrientTotals)
            inflammationScore = try? c.decodeIfPresent(Double.self, forKey: .inflammationScore)
            glycemicScore = try? c.decodeIfPresent(Double.self, forKey: .glycemicScore)
            gutScore = try? c.decodeIfPresent(Double.self, forKey: .gutScore)
            photoUrl = try? c.decodeIfPresent(String.self, forKey: .photoUrl)
            sourceMealLogId = try? c.decodeIfPresent(String.self, forKey: .sourceMealLogId)
            createdAt = try? c.decodeIfPresent(Date.self, forKey: .createdAt)
            lastUsedAt = try? c.decodeIfPresent(Date.self, forKey: .lastUsedAt)
        }

        var model: FavoriteMeal {
            var scores: MealScores?
            if inflammationScore != nil || glycemicScore != nil || gutScore != nil {
                scores = MealScores(inflammation: Int((inflammationScore ?? 0).rounded()), glycemic: Int((glycemicScore ?? 0).rounded()), digestion: Int((gutScore ?? 0).rounded()))
            }
            return FavoriteMeal(
                id: id, name: name ?? "Meal",
                mealType: mealType.flatMap(MealLog.MealType.init(rawValue:)) ?? .snack,
                source: source.flatMap(MealLog.Source.init(rawValue:)) ?? .photo,
                items: items ?? [], kcal: totalCalories, proteinG: totalProteinG, carbsG: totalCarbsG, fatG: totalFatG, fiberG: totalFiberG,
                micros: SnakeKeys.normalise(micronutrientTotals?.compactMapValues { $0 } ?? [:]), scores: scores,
                photoPath: photoUrl.flatMap { MealPhotoRef.storagePath($0) }, sourceMealLogId: sourceMealLogId,
                lastUsedAt: lastUsedAt ?? createdAt ?? Date()
            )
        }
    }

    /// ⚠ Keys must match live `nb_favorite_meals` columns exactly (PGRST204 rejects the whole insert).
    private struct FavoriteBody: Encodable, Sendable {
        let patientId: String
        let name: String
        let mealType: String
        let source: String
        let items: [MealItemBody]
        let totalCalories: Double?
        let totalProteinG: Double?
        let totalCarbsG: Double?
        let totalFatG: Double?
        let totalFiberG: Double?
        let micronutrientTotals: [String: Double]
        let inflammationScore: Int?
        let glycemicScore: Int?
        let gutScore: Int?
        let photoUrl: String?
        let sourceMealLogId: String?
    }

    /// The item shape the edge functions write (`ai_identified_foods[]`), re-emitted as-is.
    struct MealItemBody: Encodable, Sendable {
        let name: String
        let estimatedGrams: Double?
        let kcal: Double?
        let proteinG: Double?
        let carbsG: Double?
        let fatG: Double?
        let fiberG: Double?
        let flags: [String]
        init(_ i: MealItem) {
            name = i.name; estimatedGrams = i.estimatedGrams; kcal = i.kcal; proteinG = i.proteinG; carbsG = i.carbsG; fatG = i.fatG; fiberG = i.fiberG; flags = i.flags
        }
    }

    private struct TouchBody: Encodable, Sendable { let lastUsedAt: String }

    /// `buildRelogRow`: a priced clone logged NOW; `analysis_status` is omitted so the `complete` default applies.
    private struct RelogBody: Encodable, Sendable {
        let patientId: String
        let name: String
        let mealType: String
        let source: String
        let loggedAt: String
        let photoUrl: String?
        let aiIdentifiedFoods: [MealItemBody]
        let totalCalories: Double?
        let totalProteinG: Double?
        let totalCarbsG: Double?
        let totalFatG: Double?
        let totalFiberG: Double?
        let micronutrientTotals: [String: Double]
        let inflammationScore: Int?
        let glycemicScore: Int?
        let gutScore: Int?
    }

    func favorites(patientId: String) async throws -> [FavoriteMeal] {
        let rows: [FavoriteRow] = try await rest.select("nb_favorite_meals", query: [
            PG.select(Self.favoriteColumns), PG.eq("patient_id", patientId), PG.order("last_used_at", descending: true), PG.limit(50),
        ])
        return rows.map(\.model)
    }

    func addFavorite(_ meal: MealLog, patientId: String) async throws -> FavoriteMeal {
        let row: FavoriteRow = try await rest.insert("nb_favorite_meals", body: FavoriteBody(
            patientId: patientId, name: meal.displayName, mealType: (meal.mealType ?? .snack).rawValue, source: "photo",
            items: meal.items.map(MealItemBody.init), totalCalories: meal.totalCalories, totalProteinG: meal.totalProteinG,
            totalCarbsG: meal.totalCarbsG, totalFatG: meal.totalFatG, totalFiberG: meal.totalFiberG, micronutrientTotals: meal.micros,
            inflammationScore: meal.scores?.inflammation, glycemicScore: meal.scores?.glycemic, gutScore: meal.scores?.digestion,
            photoUrl: meal.photoPath, sourceMealLogId: meal.id
        ))
        return row.model
    }

    func removeFavorite(id: String) async throws {
        try await rest.delete("nb_favorite_meals", query: [PG.eq("id", id)])
    }

    func touchFavorite(id: String) async throws {
        try await rest.update("nb_favorite_meals", query: [PG.eq("id", id)], body: TouchBody(lastUsedAt: ISO8601.string(Date())))
    }

    func relogMeal(_ source: RelogSource, patientId: String) async throws -> String {
        let row: IdRow = try await rest.insert("nb_meal_logs", body: RelogBody(
            patientId: patientId, name: source.name, mealType: source.mealType.rawValue, source: source.source.rawValue,
            loggedAt: ISO8601.string(Date()), photoUrl: nil, aiIdentifiedFoods: source.items.map(MealItemBody.init),
            totalCalories: source.kcal, totalProteinG: source.proteinG, totalCarbsG: source.carbsG, totalFatG: source.fatG,
            totalFiberG: source.fiberG, micronutrientTotals: source.micros,
            inflammationScore: source.scores?.inflammation, glycemicScore: source.scores?.glycemic, gutScore: source.scores?.digestion
        ))
        return row.id
    }

    private struct ReactionListRow: Decodable, Sendable { let mealLogId: String; let overall: Double?; let reactionFlags: [String]?; let bloating: Double?; let fullness: Double?; let gasBurden: Double? }

    func mealReactions(patientId: String, since: Date) async throws -> [String: MealReaction] {
        let rows: [ReactionListRow] = try await rest.select("nb_meal_reactions", query: [
            PG.select("meal_log_id,overall,reaction_flags,bloating,fullness,gas_burden"), PG.eq("patient_id", patientId), PG.gte("reaction_time", ISO8601.string(since)), PG.order("reaction_time", descending: false),
        ])
        var out: [String: MealReaction] = [:]
        for r in rows { out[r.mealLogId] = MealReaction(overall: r.overall, flags: r.reactionFlags ?? [], bloating: r.bloating, fullness: r.fullness, gas: r.gasBurden) }
        return out
    }

    func saveMealReaction(_ write: MealReactionWrite) async throws {
        try await rest.insertRows("nb_meal_reactions", body: [write])
    }

    // MARK: Sign-up + onboarding

    func registerPatient(firstName: String, lastName: String, email: String) async throws -> RegisterOutcome {
        struct Body: Encodable { let firstName: String; let lastName: String; let email: String }
        struct Reply: Decodable { let patientId: String }
        struct Refusal: Decodable { let error: String?; let providers: [String]? }
        let (status, data) = try await functions.invokeAccepting([409], "patient-register", body: Body(firstName: firstName, lastName: lastName, email: email), snakeCase: false)
        if status == 409 {
            // Only the refusal the app models is an answer; any other 409 stays an error.
            guard let refusal = try? JSON.decode(Refusal.self, from: data), refusal.error == "existing-identity" else {
                throw AppError.fromStatus(status, body: data)
            }
            return .existingIdentity(providers: refusal.providers ?? [])
        }
        return .patient(id: try JSON.decode(Reply.self, from: data).patientId)
    }

    func stampOnboardingComplete(patientId: String) async throws -> Date {
        struct Stamp: Decodable { let onboardingCompletedAt: Date? }
        // The column means "when this member FIRST finished" — never moved once set.
        if let existing: Stamp = try? await rest.selectOne("nb_patient_app_profiles", query: [PG.select("onboarding_completed_at"), PG.eq("patient_id", patientId), PG.limit(1)]), let at = existing.onboardingCompletedAt { return at }
        let now = Date()
        do {
            try await writeOnboardingStamp(patientId: patientId, at: now, source: "app_baseline")
        } catch AppError.forbidden {
            // `onboarding_source` is descriptive only — a column grant missing for it (live 2026-10-16) must
            // never keep a member in onboarding. The stamp alone is what the gate reads.
            try await writeOnboardingStamp(patientId: patientId, at: now, source: nil)
        }
        return now
    }

    private func writeOnboardingStamp(patientId: String, at date: Date, source: String?) async throws {
        // Optionals encode as absent keys, so `source: nil` writes `onboarding_completed_at` alone.
        struct Body: Encodable { let onboardingCompletedAt: String; let onboardingSource: String? }
        struct InsertBody: Encodable { let patientId: String; let onboardingCompletedAt: String; let onboardingSource: String? }
        let body = Body(onboardingCompletedAt: ISO8601.string(date), onboardingSource: source)
        let touched: [PatientIdRow] = try await rest.updateReturning("nb_patient_app_profiles", query: [PG.eq("patient_id", patientId), PG.select("patient_id")], body: body)
        if touched.isEmpty {
            do { try await rest.insertRows("nb_patient_app_profiles", body: [InsertBody(patientId: patientId, onboardingCompletedAt: body.onboardingCompletedAt, onboardingSource: source)]) }
            catch { _ = try await rest.updateReturning("nb_patient_app_profiles", query: [PG.eq("patient_id", patientId), PG.select("patient_id")], body: body) as [PatientIdRow] }
        }
    }

    func confirmAdult(dateOfBirth: String) async throws -> Bool {
        struct Body: Encodable { let pDateOfBirth: String }
        let raw = try await rest.rpcScalar("confirm_member_adult", body: Body(pDateOfBirth: dateOfBirth))
        return raw?.trimmingCharacters(in: .whitespacesAndNewlines) == "true"
    }
    func confirmAdultFromRecord() async throws -> Bool? {
        // null is a real answer here ("nothing on file"), NOT a failure — it is what sends the member
        // to the screen. Only a true/false comes back as a verdict.
        guard let raw = try await rest.rpcScalar("confirm_member_adult_from_record", body: EmptyBody()) else { return nil }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines) == "true"
    }

    /// The Expo `readIntakeBaseline`: only the four baseline answers, the submission date and the DOB leave the
    /// row — data minimisation at the boundary, because the ~81-key `answers` blob is Art. 9 health data that must
    /// never reach a model, a log or a prompt. Both reads are the member's own session under RLS; either failing
    /// alone still returns what the other found, both failing returns nil ("ask them").
    func intakeBaseline(patientId: String) async throws -> IntakeBaselineRead? {
        /// The questionnaire stores free text against a picker; a number typed as a number must not break the read.
        struct Loose: Decodable, Sendable {
            let value: String?
            init(from decoder: any Decoder) throws {
                let c = try decoder.singleValueContainer()
                if let s = try? c.decode(String.self) { value = s }
                else if let i = try? c.decode(Int.self) { value = String(i) }
                else if let d = try? c.decode(Double.self) { value = String(d) }
                else { value = nil }
            }
        }
        struct Answers: Decodable, Sendable { let gender: Loose?; let heightCm: Loose?; let weightNow: Loose?; let activity: Loose? }
        struct IntakeRow: Decodable, Sendable { let answers: Answers?; let submittedAt: String?; let updatedAt: String? }
        struct PatientRow: Decodable, Sendable { let dateOfBirth: String? }
        async let intake: IntakeRow? = rest.selectOne("patient_intake_questionnaire", query: [
            PG.select("answers,submitted_at,updated_at"),
            PG.eq("patient_id", patientId),
            URLQueryItem(name: "order", value: "submitted_at.desc.nullslast"),
        ])
        async let patient: PatientRow? = rest.selectOne("patients", query: [PG.select("date_of_birth"), PG.eq("id", patientId)])
        let row = try? await intake
        let dob = (try? await patient)?.dateOfBirth
        guard row != nil || dob != nil else { return nil }
        return IntakeBaselineRead(
            gender: row?.answers?.gender?.value,
            heightCm: row?.answers?.heightCm?.value,
            weightNow: row?.answers?.weightNow?.value,
            activity: row?.answers?.activity?.value,
            capturedOn: row?.submittedAt ?? row?.updatedAt,
            dateOfBirth: dob
        )
    }

    // MARK: Gut check-in (patient_daily_checkins gut_* · nb_checkin_events)

    private struct GutDayRow: Decodable, Sendable {
        let checkinDate: String; let gutComfort: Int?; let gutStool: Int?; let gutReactions: Int?; let gutOverall: Int?
        let stoolQuality: Int?; let stoolFrequency: Int?; let intelligenceCompletedAt: Date?
        var day: GutDay { GutDay(day: checkinDate, comfort: gutComfort, stool: gutStool, reactions: gutReactions, overall: gutOverall, stoolQuality: stoolQuality, stoolFrequency: stoolFrequency, completedAt: intelligenceCompletedAt) }
    }
    private static let gutColumns = "checkin_date,gut_comfort,gut_stool,gut_reactions,gut_overall,stool_quality,stool_frequency,intelligence_completed_at"

    func gutToday(patientId: String, day: String) async throws -> GutTodayRead? {
        // Raw JSON on purpose: `gut_detail` mixes camelCase (`reactionsScore`) and snake_case (`stool_off`) keys,
        // and the shared decoder would rewrite the latter.
        let data = try await rest.selectRaw("patient_daily_checkins", query: [PG.select(Self.gutColumns + ",gut_detail," + RedFlag.allCases.map(\.column).joined(separator: ",")), PG.eq("patient_id", patientId), PG.eq("checkin_date", day), PG.limit(1)])
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]], let row = rows.first,
              let completedRaw = row["intelligence_completed_at"] as? String, let completedAt = ISO8601.parse(completedRaw) else { return nil }
        let decoded = GutDetailCodec.decode(row["gut_detail"])
        let int = { (k: String) -> Int? in (row[k] as? NSNumber)?.intValue }
        let dayRow = GutDay(day: day, comfort: int("gut_comfort"), stool: int("gut_stool"), reactions: int("gut_reactions"), overall: int("gut_overall"), stoolQuality: int("stool_quality"), stoolFrequency: int("stool_frequency"), completedAt: completedAt)
        let redFlags = RedFlags.from { row[$0.column] as? Bool }
        return GutTodayRead(answers: decoded?.answers ?? .blank, notes: decoded?.notes, completedAt: completedAt, day: dayRow, redFlags: redFlags)
    }

    func gutHistory(patientId: String, since: String, before: String) async throws -> [GutDay] {
        let rows: [GutDayRow] = try await rest.select("patient_daily_checkins", query: [
            PG.select(Self.gutColumns), PG.eq("patient_id", patientId), PG.gte("checkin_date", since), PG.lt("checkin_date", before),
            URLQueryItem(name: "intelligence_completed_at", value: "not.is.null"), PG.order("checkin_date", descending: false), PG.limit(31),
        ])
        return rows.map(\.day)
    }

    func gutDays(patientId: String, since: String) async throws -> [GutDay] {
        // Raw JSON for the same reason as `gutToday`: `gut_detail` keeps its keys verbatim.
        let data = try await rest.selectRaw("patient_daily_checkins", query: [
            PG.select(Self.gutColumns + ",stool_type,gut_detail"), PG.eq("patient_id", patientId), PG.gte("checkin_date", since),
            URLQueryItem(name: "intelligence_completed_at", value: "not.is.null"), PG.order("checkin_date", descending: false), PG.limit(60),
        ])
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return rows.compactMap { row -> GutDay? in
            guard let day = row["checkin_date"] as? String else { return nil }
            let int = { (k: String) -> Int? in (row[k] as? NSNumber)?.intValue }
            let decoded = GutDetailCodec.decode(row["gut_detail"])
            return GutDay(
                day: day, comfort: int("gut_comfort"), stool: int("gut_stool"), reactions: int("gut_reactions"), overall: int("gut_overall"),
                stoolQuality: int("stool_quality"), stoolFrequency: int("stool_frequency"),
                completedAt: (row["intelligence_completed_at"] as? String).flatMap(ISO8601.parse),
                bristol: int("stool_type") ?? decoded?.answers[.stool]?.specials.bristol,
                symptoms: decoded?.answers[.comfort]?.pills["symptoms"] ?? []
            )
        }
    }

    func upsertGutCheckin(patientId: String, day: String, write w: GutCheckinWrite) async throws {
        let stamp = ISO8601.string(w.completedAt)
        var row: ColumnPatch = [
            "patient_id": .string(patientId), "checkin_date": .string(day),
            "gut_comfort": .int(w.comfort), "gut_stool": .int(w.stool), "gut_reactions": .int(w.reactions), "gut_overall": .int(w.overall),
            "gut_detail": .json(GutDetailCodec.encode(answers: w.answers, notes: w.notes)),
            "stool_type": .int(w.stoolType), "stool_quality": .int(w.stoolQuality), "stool_frequency": .int(w.stoolFrequency),
            "intelligence_completed_at": .string(stamp), "completed_at": .string(stamp), "last_submission_form": .string("intelligence"),
        ]
        // The six red flags, every one explicit: an edit that unticks a flag must clear it, and a newly raised
        // one fires the `red_flag` event server-side (trg_checkin_red_flag_event).
        for flag in RedFlag.allCases { row[flag.column] = .bool(w.redFlags.contains(flag)) }
        try await rest.upsert("patient_daily_checkins", onConflict: "patient_id,checkin_date", body: row, snakeCase: false)
    }

    // MARK: Supplements (member_supplements · member_log_supplement)

    private struct LogSupplementBody: Encodable, Sendable {
        let pPlan: String
        let pMoment: String
        let pTaken: Bool
        /// `YYYY-MM-DD`; nil is omitted, and the function's default (today) applies.
        let pDay: String?
    }

    func supplements() async throws -> [Supplement] {
        try await rest.rpc("member_supplements", body: EmptyBody())
    }

    func logSupplement(planId: String, moment: SupplementMoment, taken: Bool, day: String?) async throws {
        _ = try await rest.rpcRaw("member_log_supplement", body: LogSupplementBody(pPlan: planId, pMoment: moment.rawValue, pTaken: taken, pDay: day))
    }

    // MARK: Notifications (patient_notification_preferences)

    func notificationPrefs(patientId: String) async throws -> NotificationPrefsRow? {
        try await rest.selectOne("patient_notification_preferences", query: [PG.select(NotificationPrefsRow.columns), PG.eq("patient_id", patientId), PG.limit(1)])
    }

    func saveNotificationPrefs(_ row: NotificationPrefsRow) async throws {
        try await rest.upsert("patient_notification_preferences", onConflict: "patient_id", body: [row])
    }

    func savePushToken(_ write: PushTokenWrite) async throws {
        try await rest.upsert("patient_notification_preferences", onConflict: "patient_id", body: [write])
    }

    // MARK: Profile tab (care_plans · member_entitlements · baseline)

    /// A member's session can read every column of its own visible `care_plan_items` rows (clinician rationale,
    /// refinement transcripts, dismissal reasons), so the app never reads the table: it reads the SECURITY DEFINER
    /// function `member_care_plan_items()` (CLINICAL migration 350), which returns only patient-safe columns of the
    /// member's own patient-visible, approved or pushed rows. `visibility_class` is not a returned column; the
    /// function enforces it, so no such filter is sent.
    nonisolated static let carePlanItemsFunction = "member_care_plan_items"

    /// Plan items as the "My health plan" page reads them. Curriculum rows are the personalised space's
    /// sub-courses, not instructions; `or`, not `neq`: SQL `<>` would also drop rows whose item_kind is null.
    nonisolated static func planItemsQuery(planId: String) -> [URLQueryItem] {
        [
            PG.select("id,domain,title,objective,instruction_text,patient_safe_explanation,status,sort_order,item_kind,cadence,frequency_text,dose_value,dose_unit"),
            PG.eq("care_plan_id", planId),
            URLQueryItem(name: "status", value: "in.(pushed_to_app,approved)"),
            PG.or("item_kind.is.null,item_kind.neq.curriculum"),
            PG.order("sort_order"),
        ]
    }

    /// The weekly-focus items behind Home's priorities (same function, narrower columns).
    nonisolated static func focusItemsQuery(planId: String) -> [URLQueryItem] {
        [
            PG.select("id,title,objective,sort_order"), PG.eq("care_plan_id", planId), PG.eq("is_weekly_focus", "true"),
            PG.or("item_kind.is.null,item_kind.neq.curriculum"), PG.order("sort_order"),
        ]
    }

    /// The member's plan as the clinician's Plan page lays it out, member-safe — the members web `getMemberCarePlan`
    /// read for read: the plan, its patient-visible approved items, the active patient-visible goals, the supplement
    /// plans behind the supplement items, and the tests actually ordered. Every clinical filter is applied twice (RLS
    /// and here). Only patient-safe columns: never `rationale`, `gate_criteria`, test `notes`. Each extra fails soft.
    func carePlan(patientId: String) async throws -> CarePlan? {
        // RLS scopes care_plans to `patient_id = current_member_patient_id()` (with no status gate — hence the filter);
        // the newest active plan wins.
        let plans: [CarePlanRow] = try await rest.select("care_plans", query: [
            PG.select("id,title,start_date,status,objective_line,approach_md,review_date"), PG.eq("patient_id", patientId), PG.eq("status", "active"),
            PG.order("start_date", descending: true), PG.limit(1),
        ])
        guard let plan = plans.first else { return nil }
        let visible = "in.(patient_visible,patient_visible_after_approval)"
        // Curriculum rows pass the RLS gate but are the personalised space's sub-courses, not
        // instructions. `or`, not `neq`: SQL `<>` would also drop rows whose item_kind is null.
        let items: [CarePlanItemRow] = try await rest.selectRPC(Self.carePlanItemsFunction, query: Self.planItemsQuery(planId: plan.id))
        let rest = self.rest
        let goals = await soft { () -> [CarePlanGoalRow] in
            try await rest.select("care_plan_goals", query: [
                PG.select("id,statement,phase_key,baseline_value,target_value,target_unit,cadence_text,sort_order"),
                PG.eq("care_plan_id", plan.id), PG.eq("status", "active"),
                URLQueryItem(name: "visibility_class", value: visible), PG.order("sort_order"),
            ])
        } ?? []
        let supplementIds = items.filter(\.isSupplement).map(\.id)
        var supplementPlans: [SupplementPlanRow] = []
        if !supplementIds.isEmpty {
            let ids = supplementIds.joined(separator: ",")
            supplementPlans = await soft { () -> [SupplementPlanRow] in
                try await rest.select("supplement_plans", query: [
                    PG.select("care_plan_item_id,dosage_text,frequency_text,status"),
                    URLQueryItem(name: "care_plan_item_id", value: "in.(\(ids))"),
                ])
            } ?? []
        }
        // `test_orders` RLS scopes rows to the member but does not gate on status: this filter is what keeps a
        // `proposed` (never ordered) test from being announced. Asserted in `CarePlanLogic.testState`'s tests.
        let tests = await soft { () -> [TestOrderRow] in
            try await rest.select("test_orders", query: [
                PG.select("id,test_type,status,ordered_at,diagnostic_tests(name,short_name)"), PG.eq("patient_id", patientId),
                URLQueryItem(name: "status", value: "in.(ordered,pending,received,reviewed)"),
                PG.order("ordered_at", descending: true),
            ])
        } ?? []
        let expectations = await soft { () -> [CarePlanExpectationsRow] in
            try await rest.select("care_plans", query: [PG.select("expectations_md"), PG.eq("id", plan.id), PG.limit(1)])
        }?.first?.expectationsMd
        return CarePlanLogic.assemble(plan: plan, items: items, goals: goals, supplementPlans: supplementPlans, tests: tests, expectations: expectations)
    }

    // MARK: Lab results (get_member_lab_results)

    /// SECURITY DEFINER function, `authenticated` may execute it, the patient comes from the JWT. Members
    /// have no SELECT on `lab_result_releases` / `biomarker_*` at all — this call IS the member contract.
    func labResults() async throws -> [LabResultRow] {
        try await rest.rpc("get_member_lab_results", body: EmptyBody(), query: [PG.select(LabResultRow.columns.joined(separator: ","))])
    }

    // MARK: Documents (member_documents, member_document_file, member_mark_document_seen, member_has_draft_plan)

    /// All four are SECURITY DEFINER and read the patient from the JWT; a member has no table access to releases.
    func memberDocuments() async throws -> [MemberDocument] {
        try await rest.rpc("member_documents", body: EmptyBody())
    }

    private struct ReleaseBody: Encodable, Sendable { let pReleaseId: String }

    func memberConsultationReports() async throws -> [ConsultationReport] {
        try await rest.rpc("member_consultation_reports", body: EmptyBody())
    }

    private struct ReportIdBody: Encodable, Sendable { let pReportId: String }

    /// SECURITY DEFINER, patient from the JWT; answers jsonb or `null`. Decoded verbatim (no snake-case conversion: table
    /// cells are keyed by the document's own keys), see `ReportDocPayload`.
    func memberReportDoc(reportId: String) async throws -> ReportDocPayload? {
        let data = try await rest.rpcRaw("member_report_doc", body: ReportIdBody(pReportId: reportId))
        return try ReportDocPayload.decode(data)
    }

    func memberDocumentFile(releaseId: String) async throws -> DocumentFile? {
        let data = try await rest.rpcRaw("member_document_file", body: ReleaseBody(pReleaseId: releaseId))
        return try DocumentFile.decode(data)
    }

    func signedDocumentURL(bucket: String, path: String) async throws -> URL {
        guard DocumentsLogic.allowedBuckets.contains(bucket) else { throw AppError.notFound }
        return try await storage.signedURL(bucket: bucket, path: path, expiresIn: DocumentsLogic.signedURLSeconds)
    }

    private struct ResourceFileRow: Decodable, Sendable { let storagePath: String? }

    func memberResourceHTML(resourceId: String) async throws -> String? {
        let rows: [ResourceFileRow] = try await rest.select("clinic_resources", query: [
            PG.select("storage_path"), PG.eq("id", resourceId), PG.eq("status", "published"),
        ])
        guard let path = rows.first?.storagePath, path.lowercased().hasSuffix(".html") else { return nil }
        let data = try await storage.download(bucket: "member-resources", path: path)
        return String(data: data, encoding: .utf8)
    }

    func markDocumentSeen(releaseId: String) async throws {
        _ = try await rest.rpcRaw("member_mark_document_seen", body: ReleaseBody(pReleaseId: releaseId))
    }

    func hasDraftPlan() async throws -> Bool {
        try await rest.rpcScalar("member_has_draft_plan", body: EmptyBody()) == "true"
    }

    func entitlements(patientId: String) async throws -> [EntitlementRow] {
        try await rest.select("member_entitlements", query: [
            PG.select("access_type,status,starts_at,expires_at"), PG.eq("patient_id", patientId),
        ])
    }

    private struct BaselineBody: Encodable, Sendable {
        let appSex: String
        let appAge: Int
        let appHeightCm: Double
        let appWeightKg: Double
        let activityLevel: String
    }
    private struct BaselineInsertBody: Encodable, Sendable {
        let patientId: String
        let appSex: String
        let appAge: Int
        let appHeightCm: Double
        let appWeightKg: Double
        let activityLevel: String
    }
    private struct PatientIdRow: Decodable, Sendable { let patientId: String }

    /// The Expo `writeProfileRow`: UPDATE first (patient_id only in the WHERE), INSERT when no row was
    /// touched, and a 23505 on that INSERT means the row appeared meanwhile — update again.
    func saveBaseline(patientId: String, values v: BaselineValues) async throws {
        let body = BaselineBody(appSex: v.sex.rawValue, appAge: v.age, appHeightCm: v.heightCm, appWeightKg: v.weightKg, activityLevel: v.activity.rawValue)
        let touched: [PatientIdRow] = try await rest.updateReturning("nb_patient_app_profiles", query: [PG.eq("patient_id", patientId), PG.select("patient_id")], body: body)
        if !touched.isEmpty { return }
        do {
            try await rest.insertRows("nb_patient_app_profiles", body: [BaselineInsertBody(patientId: patientId, appSex: v.sex.rawValue, appAge: v.age, appHeightCm: v.heightCm, appWeightKg: v.weightKg, activityLevel: v.activity.rawValue)])
        } catch {
            // 23505: the row appeared between our UPDATE and our INSERT (patient-register, a second
            // device). It exists now, so the update that just missed it lands; any other failure
            // fails here too and is what the member sees.
            try await rest.update("nb_patient_app_profiles", query: [PG.eq("patient_id", patientId)], body: body)
        }
    }

    private struct NutritionInsertBody: Encodable, Sendable {
        let patientId: String
        let profile: NutritionProfileWrite
        private enum Key: String, CodingKey { case patientId }
        func encode(to encoder: Encoder) throws {
            try profile.encode(to: encoder)
            var c = encoder.container(keyedBy: Key.self)
            try c.encode(patientId, forKey: .patientId)
        }
    }

    /// The targets page's Validate — the same UPDATE-then-INSERT shape as `saveBaseline` (column-scoped grants).
    func saveNutritionProfile(patientId: String, profile: NutritionProfileWrite) async throws {
        let touched: [PatientIdRow] = try await rest.updateReturning("nb_patient_app_profiles", query: [PG.eq("patient_id", patientId), PG.select("patient_id")], body: profile)
        if !touched.isEmpty { return }
        do {
            try await rest.insertRows("nb_patient_app_profiles", body: [NutritionInsertBody(patientId: patientId, profile: profile)])
        } catch {
            try await rest.update("nb_patient_app_profiles", query: [PG.eq("patient_id", patientId)], body: profile)
        }
    }

    private struct MealCountsBody: Encodable, Sendable { let mealsPerDay: Int; let snacksPerDay: Int }

    /// Two columns the macro trigger does not read, so the targets stay as they are. No row yet = nothing to keep in step.
    func saveMealCounts(patientId: String, meals: Int, snacks: Int) async throws {
        try await rest.update("nb_patient_app_profiles", query: [PG.eq("patient_id", patientId)], body: MealCountsBody(mealsPerDay: meals, snacksPerDay: snacks))
    }

    // MARK: Messaging (patient_messages)

    private struct ClinicRow: Decodable, Sendable { let id: String; let clinicId: String? }

    func memberClinicId(userId: String) async throws -> String? {
        let row: ClinicRow? = try await rest.selectOne("patients", query: [PG.select("id,clinic_id"), PG.eq("auth_user_id", userId)])
        return row?.clinicId
    }

    /// The PATIENT-readable columns, listed explicitly — never `*` (the same row carries the clinician's
    /// unsent `ai_draft_*` columns, and RLS here is row-scoped, not column-scoped).
    private static let messageColumns = "id,sender_type,body,created_at,read_by_patient_at,visibility_class,context_kind,context_meal_id,context_day"

    func messages() async throws -> [PatientMessage] {
        let rows: [PatientMessageRow] = try await rest.select("patient_messages", query: [
            PG.select(Self.messageColumns),
            PG.inList("visibility_class", ["patient_visible", "patient_visible_after_approval"]),
            PG.order("created_at"), PG.limit(200),
        ])
        return rows.map(\.message)
    }

    private struct MessageBody: Encodable, Sendable {
        let patientId: String
        let clinicId: String
        let senderType: String
        let senderUserId: String?
        let body: String
        let visibilityClass: String
        let contextKind: String?
        let contextMealId: String?
        let contextDay: String?
    }
    private struct MessageIdRow: Decodable, Sendable { let id: String }

    func sendMessage(patientId: String, clinicId: String, body: String, context: MessageContext?) async throws -> String {
        let cols: (kind: String?, mealId: String?, day: String?) = context?.columns ?? (kind: nil, mealId: nil, day: nil)
        let row: MessageIdRow = try await rest.insert("patient_messages", body: MessageBody(
            patientId: patientId, clinicId: clinicId, senderType: "patient", senderUserId: nil,
            body: body.trimmingCharacters(in: .whitespacesAndNewlines), visibilityClass: "patient_visible",
            contextKind: cols.kind, contextMealId: cols.mealId, contextDay: cols.day
        ))
        return row.id
    }

    func markMessagesRead() async throws {
        let _: Int = try await rest.rpc("member_mark_messages_read", body: EmptyBody())
    }

    // MARK: The client's care plan (member_care_plan_* RPCs — SECURITY DEFINER, keyed on the signed-in member)

    func clientCarePlan() async throws -> ClientCarePlanRaw {
        let rest = self.rest
        async let programmes: [ClientProgramme] = rest.rpc("member_care_plan_programmes", body: EmptyBody())
        async let objectives: [ClientObjective] = rest.rpc("member_care_plan_objectives", body: EmptyBody())
        async let wins = soft { () -> [ClientWin] in try await rest.rpc("member_care_plan_wins", body: EmptyBody()) }
        async let complaints = soft { () -> [ClientComplaint] in try await rest.rpc("member_care_plan_complaints", body: EmptyBody()) }
        async let hypotheses = soft { () -> [ClientHypothesis] in try await rest.rpc("member_care_plan_hypotheses", body: EmptyBody()) }
        async let evolution = soft { () -> [ClientEvolution] in try await rest.rpc("member_care_plan_evolution", body: EmptyBody()) }
        async let situation = soft { () -> [ClientSituation] in try await rest.rpc("member_care_plan_situation", body: EmptyBody()) }
        return try await ClientCarePlanRaw(
            programmes: programmes, objectives: objectives, wins: wins ?? [], complaints: complaints ?? [],
            hypotheses: hypotheses ?? [], evolution: evolution ?? [], situation: situation ?? [])
    }

    func careTeam() async throws -> [CareMember] {
        try await rest.rpc("member_care_team", body: EmptyBody())
    }

    /// The member-readable columns only (the row also carries `sent_by`, `clinic_id`, `approval_status`;
    /// RLS already keeps withdrawn rows out).
    private static let messageResourceColumns = "id,message_id,library_slug,title,kind,created_at,opened_at"

    func messageResources() async throws -> [MessageResource] {
        let rows: [MessageResourceRow] = try await rest.select("patient_message_resources", query: [
            PG.select(Self.messageResourceColumns), PG.order("created_at"), PG.limit(200),
        ])
        return rows.map(\.resource)
    }

    func personalTracks() async throws -> [PersonalTrack] {
        let tracks: [PersonalTrackRow] = try await rest.select("patient_tracks", query: [
            PG.select("id,title,intro_md,created_at,origin_message_id"),
            PG.isNull("source_track_id"), PG.eq("is_active", "true"), PG.eq("approval_status", "approved"),
            PG.order("created_at", descending: true), PG.limit(50),
        ])
        guard !tracks.isEmpty else { return [] }
        let lessons: [PersonalTrackLessonRow] = try await rest.select("patient_track_lessons", query: [
            PG.select("patient_track_id,position,content_slug,habit_bank_id"),
            PG.inList("patient_track_id", tracks.map(\.id)), PG.order("position"), PG.limit(1000),
        ])
        return PersonalTrackLogic.assemble(tracks: tracks, lessons: lessons)
    }

    private struct ProgressSlugRow: Decodable, Sendable { let contentSlug: String? }

    func openedLibrarySlugs(patientId: String) async throws -> Set<String> {
        let rows: [ProgressSlugRow] = try await rest.select("member_lesson_progress", query: [
            PG.select("content_slug"), PG.eq("patient_id", patientId), PG.limit(5000),
        ])
        return Set(rows.compactMap(\.contentSlug))
    }

    private struct ResourceOpenedBody: Encodable, Sendable { let pId: String }

    func markMessageResourceOpened(id: String) async throws -> Bool {
        try await rest.rpcScalar("member_mark_message_resource_opened", body: ResourceOpenedBody(pId: id)) == "true"
    }

    // MARK: Account

    private struct FeedbackBody: Encodable, Sendable { let message: String; let appVersion: String }
    private struct OkResult: Decodable, Sendable { let ok: Bool? }

    func sendFeedback(message: String, appVersion: String) async throws {
        let result: OkResult = try await functions.invoke("member-feedback", body: FeedbackBody(message: message, appVersion: appVersion), snakeCase: false)
        guard result.ok == true else { throw AppError.server(status: 500) }
    }

    private struct DeletedResult: Decodable, Sendable { let deleted: Bool?; let error: String? }

    func deleteAccount() async throws {
        let result: DeletedResult = try await functions.invoke("delete-account", body: EmptyBody())
        guard result.deleted == true else { throw AppError.validation(message: result.error ?? "Deletion did not complete.") }
    }

    private struct ConsentsBody: Encodable, Sendable { let pLocale: String; let pIncludeDrafts: Bool }

    func consents(locale: String) async throws -> [ConsentItem] {
        try await rest.rpc("member_pending_consents", body: ConsentsBody(pLocale: locale, pIncludeDrafts: false))
    }

    private struct DecisionBody: Encodable, Sendable { let key: String; let version: String; let granted: Bool; let defaultState: Bool }
    private struct RecordBatchBody: Encodable, Sendable {
        let pDecisions: [DecisionBody]
        let pLocale: String
        let pUserAgent: String
        let pAppVersion: String
        let pUiTemplateVersion: String
        let pPrivacyNoticeVersion: String
        let pPresentedKeys: [String]
        let pChannel: String
    }

    func recordConsents(_ decisions: [ConsentDecision], presentedKeys: [String], privacyNoticeVersion: String, locale: String, channel: String) async throws {
        let body = RecordBatchBody(
            pDecisions: decisions.map { DecisionBody(key: $0.key, version: $0.version, granted: $0.granted, defaultState: $0.defaultState) },
            pLocale: locale,
            pUserAgent: "FunctionAlps/\(AppInfo.version) (ios)",
            pAppVersion: AppInfo.version,
            pUiTemplateVersion: ConsentLogic.uiTemplateVersion,
            pPrivacyNoticeVersion: privacyNoticeVersion,
            pPresentedKeys: presentedKeys,
            pChannel: channel
        )
        let _: [String] = try await rest.rpc("record_consent_batch", body: body)
    }

    private struct RevokeBody: Encodable, Sendable { let pConsentKey: String; let pChannel: String }

    func revokeConsent(key: String) async throws {
        let _: Int = try await rest.rpc("revoke_consent", body: RevokeBody(pConsentKey: key, pChannel: "app_privacy"))
    }

    func legalDocuments(keys: [String], locale: String) async throws -> [LegalDocument] {
        try await rest.select("consent_definitions", query: [
            PG.select("consent_key,version,locale,title,summary,body_md,display_order"),
            PG.inList("consent_key", keys), PG.eq("locale", locale), PG.eq("review_status", "approved"),
            PG.isNull("superseded_at"), PG.order("display_order"),
        ])
    }

    func dataCount(table: String, patientId: String) async throws -> Int {
        try await rest.count(table, query: [PG.eq("patient_id", patientId)])
    }

    func dataRows(table: String, patientId: String) async throws -> Data {
        // The server hands out at most 1,000 rows per call: page on, or a long history is cut without a word.
        let key = ["member_food_life": "patient_id", "member_day_changes": "day", "member_ai_usage": "day,feature"][table] ?? "id"
        return try await ExportPages.joined { offset, limit in
            try await rest.selectRaw(table, query: [
                PG.select("*"), PG.eq("patient_id", patientId), PG.order(key), PG.limit(limit), URLQueryItem(name: "offset", value: String(offset)),
            ])
        }
    }

    // MARK: Wearables (wearable-ingest · wearable_daily_labeled · wearable_connections)

    func ingestWearable(_ batch: WearableBatch) async throws -> WearableIngestResult {
        try await functions.invoke("wearable-ingest", body: batch)
    }

    func wearableDaily(patientId: String, since: String) async throws -> [WearableLabeledRow] {
        try await rest.select("wearable_daily_labeled", query: [
            PG.select("day,metric,value,data_source_id,layer"), PG.eq("patient_id", patientId),
            PG.inList("layer", ["raw", "analytics"]), PG.gte("day", since), PG.order("day"),
        ])
    }

    /// `value` is the epoch instant and `timezone_offset` the minutes it was recorded at — `value_text`
    /// is deliberately NOT read: the shared writer overwrites it with a UTC ISO string, so it cannot
    /// give back the wall clock the member saw (`_shared/wearables/core.ts`, `dailyDate`).
    func wearableSleepRows(patientId: String, since: String) async throws -> [WearableNightRow] {
        try await rest.select("wearable_daily", query: [
            PG.select("day,data_type_id,data_source_id,value,timezone_offset"), PG.eq("patient_id", patientId),
            PG.inList("data_type_id", WearableNightAssembler.typeIds.map(String.init)), PG.gte("day", since),
            PG.order("day", descending: true),
        ])
    }

    func wearableActivities(patientId: String, since: String) async throws -> [WearableActivityRow] {
        try await rest.select("wearable_epoch", query: [
            PG.select("start_ts,end_ts,value_text"), PG.eq("patient_id", patientId),
            PG.eq("data_type_id", String(WearableActivityRow.typeId)), PG.gte("start_ts", since),
            PG.order("start_ts"),
        ])
    }

    func wearableConnections(patientId: String) async throws -> [WearableConnectionRow] {
        try await rest.select("wearable_connections", query: [
            PG.select("data_source_id,data_source_name,status,connected_at"), PG.eq("patient_id", patientId),
            PG.order("connected_at", descending: true),
        ])
    }

    private struct VendorBody: Encodable, Sendable { let vendor: String }
    private struct VendorDisconnectBody: Encodable, Sendable { let vendor: String; let erase: Bool }
    private struct OkBody: Decodable, Sendable { let ok: Bool? }

    func wearableVendors() async throws -> [WearableVendorRow] {
        try await rest.select("wearable_vendors", query: [PG.select("key,name,data_source_id,status"), PG.order("name")])
    }

    func vendorConnectStart(vendor: String) async throws -> VendorConnectStart {
        try await functions.invoke("wearable-oauth-start", body: VendorBody(vendor: vendor))
    }

    func wearableVendorAccounts(patientId: String) async throws -> [WearableVendorAccountRow] {
        try await rest.select("wearable_vendor_accounts", query: [
            PG.select("vendor,status,reconnect_required,last_successful_sync_at,last_error_code,connected_at"), PG.eq("patient_id", patientId),
        ])
    }

    func vendorDisconnect(vendor: String, erase: Bool) async throws {
        let _: OkBody = try await functions.invoke("wearable-vendor-disconnect", body: VendorDisconnectBody(vendor: vendor, erase: erase))
    }

    func vendorSyncNow() async throws {
        let _: OkBody = try await functions.invoke("wearable-vendor-sync", body: EmptyBody())
    }

    // MARK: Foundation Track (member_start_track · member_track_status · track_day · track_questionnaire ·
    // track_question · track_questionnaire_response · track_activity — migrations 20261006_foundation_track*.sql)
    //
    // Every track row is read RAW and decoded with its keys verbatim (`TrackRows.swift`): answers and the jsonb
    // shapes carry keys like `success_3_months` that the shared snake-case decoder would rewrite.

    private struct TrackCodeBody: Encodable, Sendable { let pTrackCode: String }
    private struct StartTrackBody: Encodable, Sendable { let pTrackCode: String; let pVia: String }

    func appEntry() async throws -> AppEntry {
        struct None: Encodable {}
        return try await rest.rpc("member_app_entry", body: None())
    }

    func redeemAccessCode(_ code: String) async throws -> AccessCodeAnswer {
        struct Body: Encodable { let pCode: String }
        return try await rest.rpc("member_redeem_code", body: Body(pCode: code))
    }

    func startTrack(code: String) async throws {
        _ = try await rest.rpcRaw("member_start_track", body: StartTrackBody(pTrackCode: code, pVia: "ios"))
    }

    func trackStatus(code: String) async throws -> TrackStatus? {
        let data = try await rest.rpcRaw("member_track_status", body: TrackCodeBody(pTrackCode: code))
        let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty || text == "null" { return nil }
        return try TrackJSON.decode(TrackStatusWire.self, from: data).status
    }

    func trackDays(code: String) async throws -> [TrackDay] {
        let data = try await rest.selectRaw("track_day", query: [PG.select(TrackDayWire.columns), PG.eq("track_code", code), PG.order("day")])
        return try TrackJSON.decode([TrackDayWire].self, from: data).map(\.day)
    }

    func trackQuestionnaires(code: String) async throws -> [TrackQuestionnaire] {
        let data = try await rest.selectRaw("track_questionnaire", query: [
            PG.select(TrackQuestionnaireWire.columns), PG.eq("track_code", code), PG.eq("active", "true"), PG.order("day"),
        ])
        var questionnaires = try TrackJSON.decode([TrackQuestionnaireWire].self, from: data).map(\.questionnaire)
        guard !questionnaires.isEmpty else { return [] }
        let rows = try await rest.selectRaw("track_question", query: [
            PG.select(TrackQuestionWire.columns), PG.inList("questionnaire_id", questionnaires.map(\.id)),
            URLQueryItem(name: "order", value: "screen.asc,position.asc"),
        ])
        let questions = try TrackJSON.decode([TrackQuestionWire].self, from: rows)
        for i in questionnaires.indices {
            questionnaires[i].questions = questions.filter { $0.questionnaireId == questionnaires[i].id }.map(\.question)
        }
        return questionnaires
    }

    func trackResponses(patientId: String) async throws -> [TrackResponse] {
        let data = try await rest.selectRaw("track_questionnaire_response", query: [
            PG.select(TrackResponseWire.columns), PG.eq("patient_id", patientId), PG.order("updated_at", descending: true),
        ])
        return try TrackJSON.decode([TrackResponseWire].self, from: data).map(\.response)
    }

    /// One row per member per module (UNIQUE patient · questionnaire): an upsert while in progress; the submit sets
    /// `status` and `submitted_at` in the same write (the table's check ties them). A submitted row is frozen by RLS.
    func saveTrackResponse(_ write: TrackResponseWrite) async throws -> TrackResponse {
        let row: ColumnPatch = [
            "patient_id": .string(write.patientId),
            "questionnaire_id": .string(write.questionnaireId),
            "version": .int(write.version),
            "answers": .json(.object(write.answers)),
            "status": .string(write.submit ? "submitted" : "in_progress"),
            "submitted_at": write.submit ? .string(ISO8601.string(write.at)) : .null,
            "logged_via": .string("ios"),
        ]
        let data = try await rest.upsertReturningRaw("track_questionnaire_response", onConflict: "patient_id,questionnaire_id", body: [row], snakeCase: false)
        guard let stored = try TrackJSON.decode([TrackResponseWire].self, from: data).first?.response else {
            throw AppError.decoding(detail: "track response upsert returned no row")
        }
        return stored
    }

    func trackActivity(patientId: String, code: String) async throws -> [TrackActivityItem] {
        let data = try await rest.selectRaw("track_activity", query: [
            PG.select(TrackActivityWire.columns), PG.eq("patient_id", patientId), PG.eq("track_code", code),
        ])
        return try TrackJSON.decode([TrackActivityWire].self, from: data).compactMap(\.item)
    }

    /// One row per (member, day, kind, item): a repeat is a no-op (`ON CONFLICT DO NOTHING`).
    func addTrackActivity(patientId: String, code: String, item: TrackActivityItem) async throws {
        let row: ColumnPatch = [
            "patient_id": .string(patientId), "track_code": .string(code), "day": .int(item.day),
            "kind": .string(item.kind.rawValue), "item_key": .string(item.itemKey),
        ]
        try await rest.insertIgnoringDuplicates("track_activity", onConflict: "patient_id,track_code,day,kind,item_key", body: [row], snakeCase: false)
    }

    func removeTrackActivity(patientId: String, code: String, item: TrackActivityItem) async throws {
        try await rest.delete("track_activity", query: [
            PG.eq("patient_id", patientId), PG.eq("track_code", code), PG.eq("day", String(item.day)),
            PG.eq("kind", item.kind.rawValue), PG.eq("item_key", item.itemKey),
        ])
    }

    func actionCards(ids: [String]) async throws -> [ActionCardRow] {
        guard !ids.isEmpty else { return [] }
        return try await rest.select("habit_bank", query: [PG.select(ActionCardRow.columns), PG.inList("id", ids)])
    }

    /// The member's approved summary for that day (RLS `member_read_approved_track_summary` returns approved rows only;
    /// the status filter says so explicitly). Only the columns the app renders — never `stats` or `model`.
    func trackSummary(code: String, day: Int) async throws -> TrackSummary? {
        let data = try await rest.selectRaw("track_summary", query: [
            PG.select(TrackSummaryWire.columns), PG.eq("track_code", code), PG.eq("day", String(day)), PG.eq("status", "approved"),
            PG.order("approved_at", descending: true), PG.limit(1),
        ])
        return try TrackJSON.decode([TrackSummaryWire].self, from: data).first?.summary
    }

    // MARK: Notification rows (patient_notifications — content-free pointers, the member's own rows)

    func notificationData(id: String) async throws -> JSONValue? {
        let data = try await rest.selectRaw("patient_notifications", query: [PG.select("data_json"), PG.eq("id", id), PG.limit(1)])
        return try TrackJSON.decode([NotificationDataWire].self, from: data).first?.data
    }
}

// MARK: - Meal plan, recipes, groceries (menus programme, P6)
//
// Everything the plan shows is decided on the server: `member_meal_plan` returns each day with the member's own
// swaps applied and the meals that break their exclusions flagged; "I ate this" is one RPC that writes the
// meal log; the grocery list is derived. The app reads, taps and formats. Table and RPC names stay in this file.

extension SupabaseBackend {
    private struct PlanBody: Encodable, Sendable { let pFrom: String?; let pTo: String? }
    private struct SlotDateBody: Encodable, Sendable { let pSlot: String; let pPlanDate: String }
    private struct CandidatesBody: Encodable, Sendable { let pSlot: String; let pPlanDate: String; let pAnyMeal: Bool; let pLimit: Int }
    private struct SwapBody: Encodable, Sendable { let pSlot: String; let pRecipe: String; let pPlanDate: String }

    func mealPlan() async throws -> MealPlanRange {
        let wire: MealPlanWire.Plan = try await rest.rpc("member_meal_plan", body: PlanBody(pFrom: nil, pTo: nil))
        return wire.model
    }

    func logPlannedMeal(slotId: String, planDate: String) async throws -> PlannedMealLog {
        let reply: MealPlanWire.LogReply = try await rest.rpc("member_log_planned_meal", body: SlotDateBody(pSlot: slotId, pPlanDate: planDate))
        return reply.model
    }

    func swapCandidates(slotId: String, planDate: String, anyMeal: Bool) async throws -> [SwapCandidate] {
        let rows: [MealPlanWire.CandidateRow] = try await rest.rpc(
            "member_swap_candidates", body: CandidatesBody(pSlot: slotId, pPlanDate: planDate, pAnyMeal: anyMeal, pLimit: 60))
        return rows.map(\.model)
    }

    func swapPlannedMeal(slotId: String, recipeId: String, planDate: String) async throws -> SwapOutcome {
        let reply: MealPlanWire.SwapReply = try await rest.rpc("member_swap_meal", body: SwapBody(pSlot: slotId, pRecipe: recipeId, pPlanDate: planDate))
        return reply.model
    }

    /// The recipe and its lines, both under the member's own RLS (approved, member-visible, never a book recipe).
    func recipeCard(id: String) async throws -> RecipeCard? {
        // `why_line` and `description` arrive in a later migration: ask for them, and fall back to the base columns
        // while the database does not have them yet (an unknown column fails the select with a validation error).
        let base = "id,title,body_md,steps,servings,prep_minutes,cook_minutes,yield_text,variant_kind,computed_nutrition"
        let recipe: MealPlanWire.Recipe?
        do {
            recipe = try await rest.selectOne("recipes", query: [PG.select(base + ",why_line,description"), PG.eq("id", id)])
        } catch AppError.validation {
            recipe = try await rest.selectOne("recipes", query: [PG.select(base), PG.eq("id", id)])
        }
        guard let recipe else { return nil }
        let lines: [MealPlanWire.Ingredient] = try await rest.select("recipe_ingredients", query: [
            PG.select("id,raw_text,qty,unit_code,is_to_taste,is_optional,prep_note"),
            PG.eq("recipe_id", id), PG.order("sort_order"),
        ])
        return recipe.model(ingredients: lines)
    }

    func groceryList() async throws -> GroceryList {
        let wire: MealPlanWire.Grocery = try await rest.rpc("member_grocery_list", body: EmptyBody())
        return wire.model
    }

    /// One row per (plan week, food): the same ticks on the web and on the phone. A write with `checked_at` null
    /// is an untick; it keeps the row (and any "I have this") instead of deleting it.
    private struct FoodTickBody: Encodable, Sendable {
        let patientId: String
        let planId: String
        let periodStart: String
        let foodItemId: String
        let checkedAt: String?

        private enum CodingKeys: String, CodingKey { case patientId, planId, periodStart, foodItemId, customLabel, checkedAt }

        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(patientId, forKey: .patientId)
            try c.encode(planId, forKey: .planId)
            try c.encode(periodStart, forKey: .periodStart)
            try c.encode(foodItemId, forKey: .foodItemId)
            try c.encodeNil(forKey: .customLabel)
            try c.encode(checkedAt, forKey: .checkedAt)   // explicit null clears the tick
        }
    }

    private struct CustomTickBody: Encodable, Sendable {
        let checkedAt: String?
        private enum CodingKeys: String, CodingKey { case checkedAt }
        func encode(to encoder: any Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(checkedAt, forKey: .checkedAt)
        }
    }

    func setGroceryChecked(patientId: String, list: GroceryList, target: GroceryTarget, checked: Bool) async throws {
        let stamp = checked ? ISO8601.string(Date()) : nil
        switch target {
        case .food(let foodId):
            guard let planId = list.planId, let start = list.periodStart else { return try await tickGrocery(ref: foodId, on: checked) }
            try await rest.upsert(
                "member_grocery_state", onConflict: "patient_id,plan_id,period_start,food_item_id,custom_label",
                body: [FoodTickBody(patientId: patientId, planId: planId, periodStart: start, foodItemId: foodId, checkedAt: stamp)]
            )
        case .custom(let id):
            try await rest.update("member_grocery_state", query: [PG.eq("id", id)], body: CustomTickBody(checkedAt: stamp))
        case .loose(let id):
            try await tickGrocery(ref: id, on: checked)
        }
    }
}
