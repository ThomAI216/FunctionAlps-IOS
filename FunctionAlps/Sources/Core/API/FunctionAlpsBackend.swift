import Foundation

/// Domain operations the app needs. Implementations own the transport.
/// Today: `SupabaseBackend` (PostgREST + Edge Functions + Storage on CM OS).
/// Later: `GatewayBackend` for `api.functionalps.ch` — same protocol, no feature changes.
protocol FunctionAlpsBackend: FoodLifeBackend, KitchenBackend, SupplementScanBackend, SupplementDayBackend, DrinksBackend, Sendable {
    /// `patients.id` for the signed-in account, or nil when the account has no patient row yet.
    func currentPatientId() async throws -> String?
    func memberProfile(patientId: String) async throws -> MemberProfile?
    func meals(patientId: String, since: Date) async throws -> [MealLog]
    func dailyCheckin(patientId: String, day: String) async throws -> DailyCheckin?
    /// Day rows from `since` (YYYY-MM-DD) onward, oldest first — the Home history bars.
    func dailyCheckins(patientId: String, since: String) async throws -> [DailyCheckin]
    func unreadClinicianMessageCount(patientId: String) async throws -> Int

    // MARK: Meals (Phase D)

    func meal(id: String) async throws -> MealLog?
    /// `nb_nutrients`: the food catalogue's dictionary (key, English name, group, unit, order, hold).
    func nutrientDictionary() async throws -> [NutrientDefinition]
    /// `nutrient_reference_intakes_daily`, adult rows: the reference a meal's % is read against.
    func nutrientReferenceIntakes() async throws -> [NutrientReference]
    /// How one meal is expected to move through digestion (`member_meal_digestion`). Nil = nothing to say about it.
    func mealDigestion(mealId: String) async throws -> MealDigestionProfile?
    /// `member_nutrients(p_meal, p_day, p_locale)`: all 141 nutrients of one meal or one day, grouped, each with its
    /// reference where a published one exists. Nil when the meal is not the member's own (docs/NUTRIENTS.md).
    func nutrients(mealId: String?, day: String?, locale: String?) async throws -> NutrientPayload?
    /// `member_nutrient_catalogue(p_locale)`: the names, the one plain sentence and the clinician text. Static per locale.
    func nutrientText(locale: String?) async throws -> NutrientTextCatalogue?
    /// Inserts the minimal `queued` row and returns its id. The meal is real from this moment;
    /// nothing analysis-derived is written by the client (the server owns every later status).
    func createPendingMeal(_ input: PendingMealInput) async throws -> String
    func attachMealPhotos(mealId: String, paths: [String]) async throws
    /// Asks the server to identify + price the meal and write the result onto the row.
    func analyzeMeal(_ request: AnalyzeMealRequest) async throws
    /// `transcribe-audio` (Infomaniak Whisper, sovereign): base64 audio → the transcript ("" when nothing was heard).
    /// No language hint: Whisper detects it, so a member may speak French one day and English the next.
    func transcribeAudio(base64: String, mimeType: String) async throws -> String
    /// `preprocess-meal` (Infomaniak text model): the words → food items with grams; fillers dropped,
    /// names kept in the spoken language, questions in the app language.
    func preprocessMeal(transcript: String, mealType: String?, locale: String) async throws -> MealPreprocess
    /// `checkin-extract` (Infomaniak text model, sovereign): the member's words about their day + the check-in's menu →
    /// the answers those words give. Default (test doubles): nothing proposed.
    func checkinExtract(note: String, locale: String, menu: NoteExtraction.Menu) async throws -> NoteExtraction.Proposal
    func updateMealNote(mealId: String, note: String?) async throws
    func deleteMeal(id: String) async throws
    /// The day review re-slots a photo after its row was minted with the slot the order guessed.
    func updateMealType(mealId: String, mealType: MealLog.MealType) async throws
    /// Uploads a JPEG to the private bucket under the AUTH user's folder; returns the storage path.
    func uploadMealPhoto(userId: String, jpeg: Data) async throws -> String
    func mealPhotoURL(path: String) async throws -> URL
    func removeMealPhotos(paths: [String]) async throws

    // MARK: Check-in moments (Phase B)

    /// Today's saved moments, oldest first.
    func checkinMoments(patientId: String, day: String) async throws -> [CheckinMoment]
    /// The member's moments from `since` (YYYY-MM-DD) to today, by day — Trends reads focus, the pills and the
    /// check-in's own sleep clock from them. Default: none (test stubs that do not model Trends).
    func checkinMomentsRange(patientId: String, since: String) async throws -> [String: [CheckinMoment]]
    /// One row per (patient, day, slot); re-saving a slot edits it.
    func upsertCheckinMoment(patientId: String, day: String, moment: CheckinMoment) async throws
    /// What the day row already holds (read before the summary write — no-wipe).
    func dailyCheckinCarry(patientId: String, day: String) async throws -> DailyCheckinCarry?
    func upsertDailySummary(patientId: String, day: String, patch: DaySummaryPatch) async throws
    func insertCheckinEvents(patientId: String, events: [CheckinEvent]) async throws
    /// The member's check-in events of these dimensions from `since` on, oldest first.
    func checkinEvents(patientId: String, dimensions: [String], since: Date) async throws -> [CheckinEvent]
    /// PRD §41 — ONE writer: RPC `member_submit_checkin` upserts the moment, recomputes the day summary from every
    /// moment of the day and appends the events in one transaction; the patient is resolved from the JWT.
    /// RAW answers up, the SERVER-scored row back (`member_submit_checkin` v2) — one scorer for every client.
    func submitCheckin(day: String, slot: MomentSlot, submission: CheckinSubmission) async throws -> CheckinSubmitResult

    // MARK: Feeling for the day (patient_day_feelings, 2026-11-12)

    /// How the member said they feel as this day starts; nil when none was saved. Not a check-in moment.
    func dayFeeling(patientId: String, day: String) async throws -> DayFeeling?
    func dayFeelings(patientId: String, since: String) async throws -> [DayFeeling]
    /// One row per (patient, day); saving again edits it.
    func saveDayFeeling(patientId: String, feeling: DayFeeling) async throws
    /// After a hard morning, the daily check-in's "how was the rest of your day?" — the two `evening_*` columns of the day's
    /// feelings row, read apart from the morning's answers (a database without the columns reads as "none saved").
    func eveningFollowup(patientId: String, day: String) async throws -> EveningFollowup?
    /// Today's kickoff morning routine run (`patient_routine_runs`, `routine = 'kickoff_morning'`); nil when the day has none (or the
    /// database has no such table yet).
    func kickoffRun(patientId: String, day: String) async throws -> KickoffRun?
    /// One row per (patient, day, routine): the columns sent are the ones that change (`KickoffRunLogic`).
    func saveKickoffRun(patientId: String, columns: ColumnPatch) async throws
    /// Writes ONLY the follow-up columns; the morning's answers on the same row are never touched.
    func saveEveningFollowup(patientId: String, day: String, followup: EveningFollowup) async throws

    // MARK: Scores (server-side engine)

    /// `member-scores` for the signed-in member; `tzOffsetMinutes` = minutes east of UTC on this device.
    func memberScores(tzOffsetMinutes: Int) async throws -> MemberScores

    // MARK: Library (the members catalog, read under the member's own session)

    /// `member_library_stage()` — fail closed to `.lead` is the SERVICE's job; the backend reports what CM OS said.
    func libraryStage() async throws -> RelationshipStage
    /// Catalog + progress + list + access + priority + plan in one go; only the catalog read may throw.
    func libraryRaw(patientId: String) async throws -> LibraryRaw
    /// `member_library_get(p_slug)`; nil when the slug is unknown.
    func libraryItem(slug: String) async throws -> LibraryGetRow?
    /// `library_topic_covers` — one cover per topic, shared with the members web (anon/authenticated select).
    func libraryTopicCovers() async throws -> [LibraryTopicCoverRow]

    // MARK: Signal explanations (practice-curated content; the app renders it, never invents it)

    /// `signal_explanations` for the app's language: approved rows only (RLS says so too), newest version first. The service
    /// keeps the newest per signal. Default: none (test stubs that do not model it).
    func signalExplanations(locale: String) async throws -> [SignalExplanation]
    /// `member_lesson_progress` insert (a nil track = a standalone-resource open).
    func insertLessonProgress(patientId: String, trackId: String?, contentSlug: String) async throws

    // MARK: The show (CLINICAL library API; experiment progress in member_lesson_progress)

    /// `GET /api/webinars/library` on CLINICAL — the validated list. Throws on any failure (the caller reads that as
    /// "no show data").
    func showLibrary() async throws -> ShowLibrary
    /// `GET /api/webinars/library/<slug>`; nil when CLINICAL answers 404.
    func showEpisode(slug: String) async throws -> ShowEpisode?
    /// The member's experiment marks: `member_lesson_progress` rows with no track whose slug starts `show:`.
    /// Marks are WRITTEN with `insertLessonProgress(trackId: nil, contentSlug: "show:<slug>:day:<n>")`.
    func showProgress(patientId: String) async throws -> [ShowProgressRow]

    // MARK: Meal reactions

    /// The latest felt reaction for a meal (`nb_meal_reactions`), or nil when never rated.
    func mealReaction(mealId: String) async throws -> MealReaction?
    /// Reactions for every meal since `since`, keyed by meal id — the Food tab's "how it felt" lines.
    func mealReactions(patientId: String, since: Date) async throws -> [String: MealReaction]
    /// One `nb_meal_reactions` row — the Expo `saveMealReaction` shape (a row IS the "they answered" signal).
    func saveMealReaction(_ write: MealReactionWrite) async throws

    // MARK: The entrance of the private beta (`member_app_entry`, `member_redeem_code`)

    func appEntry() async throws -> AppEntry
    func redeemAccessCode(_ code: String) async throws -> AccessCodeAnswer

    // MARK: Sign-up + onboarding (patient-register · nb_patient_app_profiles · confirm_member_adult)

    /// Edge fn `patient-register` — creates or links the patient row (and stamps `user_metadata.patient_id`) → `.patient(id:)`;
    /// 409 `existing-identity` (the mailbox already owns a patient under another auth user) → `.existingIdentity(providers:)`.
    func registerPatient(firstName: String, lastName: String, email: String) async throws -> RegisterOutcome
    /// `onboarding_completed_at` (only when still null — the first finish is the date) + `onboarding_source = 'app_baseline'`.
    func stampOnboardingComplete(patientId: String) async throws -> Date
    /// RPC `confirm_member_adult(p_date_of_birth)` — true when 18+ (and the row is stamped); under-age is refused locally first.
    func confirmAdult(dateOfBirth: String) async throws -> Bool
    /// RPC `confirm_member_adult_from_record()` — answers 18+ from the CLINICAL record's date of birth,
    /// so a patient the dashboard already knows is never asked to retype it.
    /// true = confirmed and stamped · false = under age per the record · nil = no usable date on file.
    func confirmAdultFromRecord() async throws -> Bool?

    // MARK: Meal corrections (resolve-foods · nb_meal_logs update · nb_patient_food_aliases)

    /// Edge fn `resolve-foods` — the SAME pricing ladder `analyze-meal` uses, one row at a time, no language model.
    /// Nil on a transport failure or a shorter-than-asked answer (guessing the alignment would price rows off the wrong reference).
    func resolveFoods(_ requests: [MealEdit.PricingRequest]) async throws -> [MealEdit.ResolvedPricing]?
    /// The edited meal back onto its row: name, `ai_identified_foods`, totals, micros, the three scores (the Expo `updateSavedMeal`).
    func updateMealAnalysis(mealId: String, draft: MealDraft) async throws
    /// Which reference plane a resolved id lives in — generic `nb_food_items` or branded `nb_food_products`; nil = not storable.
    func foodAliasTarget(foodItemId: String) async throws -> FoodAliasTarget?
    /// Write or corroborate one learned food (read-then-write on the unique (patient, alias_norm) key).
    func upsertFoodAlias(_ row: FoodAliasRow) async throws -> FoodAliasWrite
    /// Live updates to ONE meal row (Supabase Realtime, `postgres_changes` UPDATE on `nb_meal_logs`, the member's
    /// own row under RLS). `onRow` gets each new snapshot; `onLifecycle` the channel's state. Never throws: a
    /// transport that cannot subscribe reports `.channelError` / `.closed` and the caller polls instead.
    func subscribeMeal(id: String, onRow: @escaping @Sendable (MealLog) -> Void, onLifecycle: @escaping @Sendable (RealtimeLifecycle) -> Void) -> RealtimeSubscription
    /// The member's own `nb_user_patterns` rows (the frx engine's nightly food × reaction patterns), newest first.
    func userPatterns(patientId: String) async throws -> [UserPattern]
    /// The care plan's goals that name a signal and carry a figure (`care_plan_goals`: active, approved, patient-visible under RLS), newest first.
    func signalGoals(patientId: String) async throws -> [SignalGoal]
    /// The member's active elimination protocols + per-member overrides (`nb_patient_protocols`, `nb_protocol_overrides`).
    func activeProtocols(patientId: String) async throws -> ProtocolData
    /// The practice's record for the baseline prefill: the four intake answers (`patient_intake_questionnaire.answers`
    /// gender / height_cm / weight_now / activity), when it was submitted, and `patients.date_of_birth` — the member's
    /// own session under RLS `intake_self_read` / `patients_self_select`. Nothing else leaves the questionnaire.
    func intakeBaseline(patientId: String) async throws -> IntakeBaselineRead?

    // MARK: Gut check-in (patient_daily_checkins gut_* + nb_checkin_events)

    /// Today's saved gut check-in (`gut_detail` + `intelligence_completed_at`), nil when not done today.
    func gutToday(patientId: String, day: String) async throws -> GutTodayRead?
    /// Days with a gut check-in in [since, before) (YYYY-MM-DD), oldest first — the 14-day dashboard.
    func gutHistory(patientId: String, since: String, before: String) async throws -> [GutDay]
    /// Days with a gut check-in from `since` to today, WITH the Bristol type and the symptoms ticked — Trends'
    /// Digestion page. Default: none.
    func gutDays(patientId: String, since: String) async throws -> [GutDay]
    /// The Expo `saveGutCheckinV2` upsert on (patient_id, checkin_date); every listed column explicit.
    func upsertGutCheckin(patientId: String, day: String, write: GutCheckinWrite) async throws

    // MARK: Notifications (patient_notification_preferences — one row per member)

    func notificationPrefs(patientId: String) async throws -> NotificationPrefsRow?
    /// Upsert on `patient_id`; every preference column is written.
    func saveNotificationPrefs(_ row: NotificationPrefsRow) async throws
    /// The APNs token + device facts, upserted on `patient_id` (the preferences columns are untouched).
    func savePushToken(_ write: PushTokenWrite) async throws

    // MARK: Favorites + re-log (Food tab)

    func favorites(patientId: String) async throws -> [FavoriteMeal]
    func addFavorite(_ meal: MealLog, patientId: String) async throws -> FavoriteMeal
    func removeFavorite(id: String) async throws
    func touchFavorite(id: String) async throws
    /// Inserts a priced clone of `source` as a new meal logged now; returns its id.
    func relogMeal(_ source: RelogSource, patientId: String) async throws -> String

    // MARK: Profile tab

    /// The active `care_plans` row + its member-visible `care_plan_items` (RLS does the filtering);
    /// nil when nothing is published yet.
    func carePlan(patientId: String) async throws -> CarePlan?
    /// `member_entitlements` rows for the access-window strip (fail-open is the SERVICE's job).
    func entitlements(patientId: String) async throws -> [EntitlementRow]
    /// The five baseline inputs: UPDATE by `patient_id`, INSERT only when there is no row yet — never an
    /// upsert (the conflict column is not UPDATE-able for members). The DB trigger recomputes the targets.
    func saveBaseline(patientId: String, values: BaselineValues) async throws
    /// The targets page (nutrition-macros) — see `NutritionProfileWrite`.
    func saveNutritionProfile(patientId: String, profile: NutritionProfileWrite) async throws
    /// The meals and snacks a day and nothing else: no target and no input of a target is written.
    func saveMealCounts(patientId: String, meals: Int, snacks: Int) async throws

    // MARK: Lab results (get_member_lab_results — CLINICAL migration 223)

    /// One row per marker line of the member's APPROVED lab releases, from the frozen release content.
    /// The patient is resolved from the JWT inside the function; nothing else about labs is readable.
    func labResults() async throws -> [LabResultRow]

    // MARK: Documents (member_documents — Documents tab programme)

    /// The member's LIVE document releases (sent, not revoked), via `member_documents()`.
    func memberDocuments() async throws -> [MemberDocument]
    /// Where one release's frozen copy lives (`member_document_file`); nil when the release is not the caller's or not live.
    func memberDocumentFile(releaseId: String) async throws -> DocumentFile?
    /// `member_consultation_reports()`: the member's sent + approved consultation reports with their consultation's facts (no text).
    func memberConsultationReports() async throws -> [ConsultationReport]
    /// `member_report_doc(p_report_id)`: the report's frozen, client-safe document (`ReportDoc` v2) with its resource links.
    /// nil when the report is not the member's, not sent or not approved (the function answers `null`).
    func memberReportDoc(reportId: String) async throws -> ReportDocPayload?
    /// A short-lived signed URL for an object of a document bucket (`document-releases`, `invoices`); other buckets throw.
    func signedDocumentURL(bucket: String, path: String) async throws -> URL
    /// The HTML of a bank resource granted to the member (`clinic_resources` → bucket `member-resources`, both under
    /// her own RLS). nil when there is no readable row or the file is not HTML.
    func memberResourceHTML(resourceId: String) async throws -> String?
    /// `member_mark_document_seen(p_release_id)` — stamps the first and last open.
    func markDocumentSeen(releaseId: String) async throws
    /// `member_has_draft_plan()` — a plan exists but is still a draft (shown blurred, never its content).
    func hasDraftPlan() async throws -> Bool

    // MARK: Messaging (patient_messages)

    /// `patients.clinic_id` for the signed-in account (own-row RLS) — every sent message carries it.
    func memberClinicId(userId: String) async throws -> String?
    /// The member's whole thread, oldest first (RLS scopes it; the patient-readable columns only).
    func messages() async throws -> [PatientMessage]
    /// Inserts a patient-authored message and returns its id.
    func sendMessage(patientId: String, clinicId: String, body: String, context: MessageContext?) async throws -> String
    /// `member_mark_messages_read()` — stamps every unread clinician message.
    func markMessagesRead() async throws
    /// `member_care_team()` (CM OS migration 288): the member's own team, first row first. Throws until 288 is applied;
    /// the service fails soft to an empty team.
    func careTeam() async throws -> [CareMember]
    /// The library items the practice sent with messages (`patient_message_resources`, approved rows under RLS).
    func messageResources() async throws -> [MessageResource]
    /// `member_mark_message_resource_opened(p_id)` — true when this call stamped `opened_at`.
    func markMessageResourceOpened(id: String) async throws -> Bool
    /// The personal mini tracks the practice built for this member (`patient_tracks` with no source track, and their
    /// `patient_track_lessons`), newest first, items by position. RLS keeps to own, active, approved rows.
    func personalTracks() async throws -> [PersonalTrack]
    /// Slugs the member has a `member_lesson_progress` row for (a library open leaves one): what is "opened".
    func openedLibrarySlugs(patientId: String) async throws -> Set<String>

    // MARK: Nutrition coach

    /// `nutrition-coach`: one bounded answer about the member's own food log, read server-side under their session.
    /// Throws `CoachError` for the refusals it names. Default: not available.
    func askCoach(_ request: CoachRequest) async throws -> CoachReply
    /// Whether the coach is open for the member signed in. Nothing is read or counted for it.
    func coachDoor() async throws -> CoachDoor

    /// Whatever the member says → the acts to do (`orbi`, docs/orbi.md).
    func orbi(_ request: OrbiRequest) async throws -> OrbiReply
    /// `member_orbi_consent`: the wording of "Orbi with Claude" and the member's choice. Nil = not open yet. Default: nil.
    func orbiConsent(locale: String) async throws -> OrbiConsent?
    /// The published exercises of the member's clinic (`exercises`, RLS), for Orbi's cards. Default: none.
    func exerciseLibrary() async throws -> [TrainingExercise]

    /// What Orbi knows of the member, theirs to see, correct and forget (`OrbiKnowledge`). Default: nothing.
    func orbiKnown(locale: String, timeZone: String) async throws -> [OrbiKnown.Part]
    func orbiNote(id: String) async throws -> OrbiKnown.Kept?
    func forgetOrbiNote(id: String) async throws -> OrbiKnown.Kept?
    /// New, corrected (the same id), or put back.
    func keepOrbiNote(_ kept: OrbiKnown.Kept) async throws
    func forgetAllOrbiKnows() async throws
    /// The way back of a forgotten habit.
    func countOrbiHabitAgain(id: String) async throws

    /// The workouts they told or entered themselves, with the exercises. `id` = one of theirs, as it is now. Default: none.
    func saveWorkout(_ log: OrbiWorkoutLog, id: String?) async throws -> MemberWorkout
    func deleteWorkout(id: String) async throws
    func memberWorkouts() async throws -> [MemberWorkout]
    func exerciseHistory(id: String?, name: String) async throws -> OrbiExerciseHistory

    // MARK: Account (feedback · consents · legal · data · deletion)

    /// `member-feedback` — the PRODUCT channel; the tier is stamped server-side.
    func sendFeedback(message: String, appVersion: String) async throws
    /// `delete-account` — immediate hard delete; the auth user is gone when this returns.
    func deleteAccount() async throws
    /// `member_pending_consents(p_locale, false)` — what to show and what is already accepted.
    func consents(locale: String) async throws -> [ConsentItem]
    /// `record_consent_batch` — one transaction for the sitting.
    func recordConsents(_ decisions: [ConsentDecision], presentedKeys: [String], privacyNoticeVersion: String, locale: String, channel: String) async throws
    /// `revoke_consent(p_consent_key, 'app_privacy')` — refuses contract_core by design.
    func revokeConsent(key: String) async throws
    /// The current approved `consent_definitions` rows for these keys in this locale (notices + documents).
    func legalDocuments(keys: [String], locale: String) async throws -> [LegalDocument]
    /// `count(*)` of the member's rows in one table.
    func dataCount(table: String, patientId: String) async throws -> Int
    /// Every column of the member's rows in one table, as the raw JSON array (the export).
    func dataRows(table: String, patientId: String) async throws -> Data

    // MARK: Wearables (Apple Health on this phone → wearable-ingest)

    /// `wearable-ingest`: the raw submission is stored verbatim, the rows upserted on their natural keys.
    func ingestWearable(_ batch: WearableBatch) async throws -> WearableIngestResult
    /// The member's own `wearable_daily_labeled` rows from `since` (YYYY-MM-DD), any source.
    func wearableDaily(patientId: String, since: String) async throws -> [WearableLabeledRow]

    /// The sleep rows of the last couple of days, whatever wrote them — the morning check-in's prefill
    /// for a member whose wearable syncs server-side rather than through Apple Health on this phone.
    func wearableSleepRows(patientId: String, since: String) async throws -> [WearableNightRow]

    /// The activities a wearable filed server-side since this moment (ISO 8601).
    func wearableActivities(patientId: String, since: String) async throws -> [WearableActivityRow]

    /// Today's focus (`member-daily-focus`). The day is computed once and then read back; `recompute`
    /// (sent after the morning check-in is saved or edited) recomputes it and retires what changed.
    /// `locale` (`en` · `fr`) picks the language the practice's texts come back in — English where no French is written.
    func dailyFocus(recompute: Bool, locale: String) async throws -> TodayFocus

    /// The member marked an offer done, or undid it. Today's rows only (the `habit_offers` update policy).
    func setFocusOfferCompleted(id: String, completed: Bool) async throws

    /// The Habit Loop's day: the active care plan (header + phases), the member's habits (RLS: own, not
    /// cancelled, and — when prescribed — the care-plan item approved and patient-visible) and the completions
    /// from `since` to `day` inclusive.
    func habitPlan(patientId: String, day: String, since: String) async throws -> HabitPlan
    /// Check a habit off for `day` — today or yesterday, patient-local, the RLS write window. Returns the row id.
    func completeHabit(patientId: String, habitId: String, day: String, at: Date) async throws -> String
    /// Undo a check-off (same window).
    func deleteHabitCompletion(id: String) async throws
    /// Poke the server's gate evaluator after a check-off (`evaluate-gates`): completion arithmetic only,
    /// clinician-pre-authorised releases only. Best effort — the nightly sweep does the same.
    func evaluateHabitGates(day: String) async throws
    /// The action bank: published cards the practice lets members add themselves (`habit_bank`, active and
    /// `member_can_add`), by pillar.
    func actionBank() async throws -> [ActionCardRow]
    /// Add a bank card to the member's own plan: a `self_initiated` habit pointing at the card (RLS
    /// `habits_member_self_insert`). Returns the habit id.
    func addOwnHabit(_ habit: OwnHabitInsert) async throws -> String
    /// Remove one of the member's OWN habits (RLS allows self_initiated only; a prescribed one never goes).
    func removeOwnHabit(id: String) async throws
    /// Every published card the member may read (`habit_bank`, RLS = active) — the evolution ladders are walked
    /// from these (`next_level_id`).
    func ladderCards() async throws -> [ActionCardRow]
    /// Move one of the member's habits to its card's next level (`member_level_up`). The server checks the rules
    /// (3 times in 7 days, one change per routine per week, not locked, own habits never onto prescription cards)
    /// and refuses with a validation error naming the rule.
    func levelUp(habitId: String) async throws

    // MARK: Training sessions (the sports module: CLINICAL migration 377)

    /// `member_training_session(p_session_id)`: the member's own prescribed session with its blocks, exercise words and
    /// media. Nil when the server answers null (not theirs, not ready, or its care-plan item not visible). Default: none.
    func trainingSession(id: String) async throws -> TrainingSession?
    /// `member_log_training_run(...)`: one run of the member's own session (rpe 1–10 and enjoyment 1–5 optional). Returns
    /// the run's id. The server takes the patient and the clinic from the session, never from the caller.
    func logTrainingRun(_ run: TrainingRunWrite) async throws -> String
    /// `member_workout_library()`: the clinic's library workouts (video, built or both), for every member (migration 383).
    func workoutLibrary() async throws -> [WorkoutLibraryItem]
    /// `member_scheduled_workouts(p_from, p_to)` (CLINICAL migration 385): the workouts the practice put on the member's calendar,
    /// by day then time (no time last). `from`/`to` are `YYYY-MM-DD`; the server caps the range at 62 days. Default: none.
    func scheduledWorkouts(from: String, to: String) async throws -> [ScheduledWorkout]
    /// `member_complete_calendar_entry(p_entry_id, p_run_id)`: marks the entry done with the run the member just logged (the run must
    /// be theirs, on the same session). Returns whether the server marked it. Default: false.
    func completeCalendarEntry(entryId: String, runId: String) async throws -> Bool
    /// The member's next call with the practice — a patient-visible, not-cancelled appointment from `after` on
    /// (RLS `appointments_member_self_select`); nil when none is booked.
    func nextAppointment(after: Date) async throws -> AppointmentRow?
    /// The member's most recent appointment before `before`, not cancelled ("Your Pathway": "based on your consultation of …").
    func lastAppointment(before: Date) async throws -> AppointmentRow?
    /// The client's care plan as the practice shared it (CLINICAL migrations 325 + 331): the seven member RPCs
    /// `member_care_plan_programmes · _objectives · _wins · _complaints · _hypotheses · _evolution · _situation`.
    /// Programmes and objectives may throw; the other five fail soft to empty so one missing function never hides the plan.
    func clientCarePlan() async throws -> ClientCarePlanRaw
    /// `care_plans.objective_line` of the active plan — the clinician's own words, "Your focus" on the Pathway.
    func activePlanObjective(patientId: String) async throws -> String?
    /// Devices linked through Thryve on the web app (`wearable_connections`, member-read RLS).
    func wearableConnections(patientId: String) async throws -> [WearableConnectionRow]
    // Direct vendors (wearable_vendors · wearable-oauth-start · wearable-vendor-disconnect · wearable-vendor-sync)
    func wearableVendors() async throws -> [WearableVendorRow]
    /// The member's own vendor accounts (status columns only; platform v2 nine states).
    func wearableVendorAccounts(patientId: String) async throws -> [WearableVendorAccountRow]
    func vendorConnectStart(vendor: String) async throws -> VendorConnectStart
    /// `erase` = the delete-my-data flow: the stored readings of that vendor are deleted as well.
    func vendorDisconnect(vendor: String, erase: Bool) async throws
    func vendorSyncNow() async throws

    // MARK: Foundation Track (the 14-day start; everything computed server-side)

    /// Idempotent, once per foreground: starts the clock at the first open (or the next open after a staff launch).
    func startTrack(code: String) async throws
    /// The server's whole answer for the track — nil when the member is not enrolled.
    func trackStatus(code: String) async throws -> TrackStatus?
    /// Every day of the track, in order (its video, actions and reminder texts).
    func trackDays(code: String) async throws -> [TrackDay]
    /// The active questionnaires, each with its questions in screen / position order.
    func trackQuestionnaires(code: String) async throws -> [TrackQuestionnaire]
    /// The member's own answers, newest first.
    func trackResponses(patientId: String) async throws -> [TrackResponse]
    /// Saves the answers (in progress) or submits them; returns the row as stored.
    func saveTrackResponse(_ write: TrackResponseWrite) async throws -> TrackResponse
    /// What the member did on the track (actions checked, videos played, reads opened).
    func trackActivity(patientId: String, code: String) async throws -> [TrackActivityItem]
    /// Records one item (a repeat is a no-op). Today's or yesterday's track day only (RLS).
    func addTrackActivity(patientId: String, code: String, item: TrackActivityItem) async throws
    /// Un-checks an action.
    func removeTrackActivity(patientId: String, code: String, item: TrackActivityItem) async throws
    /// Published action cards by id — the track's actions point at them for their titles and how-to.
    func actionCards(ids: [String]) async throws -> [ActionCardRow]
    /// The member's approved summary for a track day (day 7); nil when none is approved yet, or its content is a
    /// version this build does not read.
    func trackSummary(code: String, day: Int) async throws -> TrackSummary?

    /// One notification row's content-free pointers (`data_json`) — where a tap on a push without a route belongs.
    func notificationData(id: String) async throws -> JSONValue?

    // MARK: Supplements (CM OS migration 333; every figure computed server-side)

    /// `member_supplements()`: the member's supplements — what the practice prescribed (patient-visible, approved),
    /// today's ticks and the observance (days, taken, percent, band, 14-day strip). Default: none.
    func supplements() async throws -> [Supplement]
    /// `member_log_supplement(p_plan, p_moment, p_taken, p_day)`: ticks (or un-ticks) one moment. Idempotent. `day` nil =
    /// today; the server accepts only today or yesterday (`22023` otherwise). `planId` is the supplement's `id`.
    func logSupplement(planId: String, moment: SupplementMoment, taken: Bool, day: String?) async throws

    // MARK: Meal plan, recipes, groceries (menus programme)
    /// `member_meal_plan`: the days from the member's today, the plan's meals after their own swaps.
    func mealPlan() async throws -> MealPlanRange
    /// `member_log_planned_meal`: the server writes the meal log ("I ate this"); idempotent per meal and day.
    func logPlannedMeal(slotId: String, planDate: String) async throws -> PlannedMealLog
    /// `member_swap_candidates`: recipes that fit this member, same meal type first unless `anyMeal`.
    func swapCandidates(slotId: String, planDate: String, anyMeal: Bool) async throws -> [SwapCandidate]
    /// `member_swap_meal` for one day.
    func swapPlannedMeal(slotId: String, recipeId: String, planDate: String) async throws -> SwapOutcome
    /// A readable recipe with its lines; nil when the member may not read it.
    func recipeCard(id: String) async throws -> RecipeCard?
    /// `member_grocery_list` for the plan week in force.
    func groceryList() async throws -> GroceryList
    /// A tick on the member's grocery state (`member_grocery_state`), shared with the web.
    func setGroceryChecked(patientId: String, list: GroceryList, target: GroceryTarget, checked: Bool) async throws
}

/// The `nb_meal_reactions` insert. Symptoms are 0–10 (a "fine" meal saves zeros); `overall` nil = unknown.
struct MealReactionWrite: Encodable, Sendable, Equatable {
    let patientId: String
    let mealLogId: String
    /// The headline: how the meal SAT (the digestion read). Everything downstream reads this column.
    let overall: Double?
    let bloating: Int
    let fullness: Int
    let gasBurden: Int
    /// Reflux, from the digestion pills.
    var burning: Int? = nil
    /// Crashed or sleepy, from the energy pills.
    var fatigue: Int? = nil
    /// The two reads that have their own column; focus has none and rides in `responses`.
    var digestion: Int? = nil
    var energy: Int? = nil
    let responses: [String: Double]?
    let reactionFlags: [String]?
    /// ISO 8601 (the encoder has no date strategy — `ISO8601.string`).
    let reactionTime: String
}

/// One consent decision in a sitting (`record_consent_batch.p_decisions[]`).
struct ConsentDecision: Encodable, Sendable, Equatable {
    let key: String
    let version: String
    let granted: Bool
    let defaultState: Bool
}

struct PendingMealInput: Sendable, Equatable {
    let patientId: String
    let mealType: MealLog.MealType
    let source: MealLog.Source
    /// The member's words for a text/voice meal (lands transiently in `name` so the server can retry).
    let description: String?
    let loggedAt: Date
}

struct AnalyzeMealRequest: Sendable, Equatable {
    let mealId: String
    /// Photo 1 first. One image is sent as the single-image body, N as `imageBase64s`.
    var imageBase64s: [String] = []
    var description: String? = nil
    /// The structured list from `preprocess-meal` — grams as a field, not a substring (`_shared/stated-items.ts`).
    var items: [StatedItem] = []
    /// Member-initiated do-over: the server re-reads stored photos and resets the attempt budget.
    var reanalyze: Bool = false
}

/// One food the member stated, as `analyze-meal` wants it.
struct StatedItem: Encodable, Sendable, Equatable {
    let name: String
    let grams: Int
    var volumeMeasure: String? = nil
    private enum CodingKeys: String, CodingKey { case name, grams, volumeMeasure = "volume_measure" }
}

/// What `preprocess-meal` extracted from the spoken or typed words.
struct MealPreprocess: Sendable, Equatable {
    struct Item: Sendable, Equatable, Identifiable {
        var name: String
        var quantity: String?
        var estimatedG: Int
        var volumeMeasure: String?
        var confidence: String
        var id: String { name + "|" + (quantity ?? "") }
        var stated: StatedItem? {
            let n = name.trimmingCharacters(in: .whitespaces)
            guard !n.isEmpty, estimatedG > 0 else { return nil }
            let v = volumeMeasure?.trimmingCharacters(in: .whitespaces) ?? ""
            return StatedItem(name: n, grams: estimatedG, volumeMeasure: v.isEmpty ? nil : v)
        }
    }
    let language: String?
    let cleanedTranscript: String
    let items: [Item]
    /// The model's follow-up questions, typed (identity / quantity) — see `ClarificationLogic`.
    var clarifications: [MealClarification] = []
}

/// What the Protocol Lens needs from the backend, in one read.
struct ProtocolData: Sendable, Equatable {
    let protocols: [ProtocolLens.PatientProtocol]
    let overrides: [ProtocolLens.Override]
    static let none = ProtocolData(protocols: [], overrides: [])
}

/// Which reference plane a corrected food lives in. `ResolvedItem.food_item_id` carries an `nb_food_items` id for the
/// generic tiers and an `nb_food_products` id for branded rows; the alias table needs them stored differently.
enum FoodAliasTarget: Sendable, Equatable {
    case foodItem(id: String, name: String)
    case product(offCode: String, name: String)

    var name: String {
        switch self {
        case .foodItem(_, let n), .product(_, let n): n
        }
    }
}

/// One `nb_patient_food_aliases` row — the pipeline's name (normalised) → the food the member said it was.
struct FoodAliasRow: Sendable, Equatable {
    let patientId: String
    let aliasNorm: String
    let foodItemId: String?
    let offCode: String?
    let gramsDefault: Int?
    /// 'correction' (they changed it) | 'confirmation' (they kept it).
    let source: String
}

enum FoodAliasWrite: Sendable, Equatable { case inserted, corroborated }

/// Reads only Trends needs: a backend that does not model them answers "nothing logged", never an error.
extension FunctionAlpsBackend {
    // The door stands open in the samples and in the tests that do not speak of it.
    func appEntry() async throws -> AppEntry { AppEntry(state: "open") }
    func redeemAccessCode(_ code: String) async throws -> AccessCodeAnswer { AccessCodeAnswer(ok: true, group: "beta") }
    func saveMealCounts(patientId: String, meals: Int, snacks: Int) async throws {}
    func memberReportDoc(reportId: String) async throws -> ReportDocPayload? { nil }
    func memberResourceHTML(resourceId: String) async throws -> String? { nil }
    func checkinExtract(note: String, locale: String, menu: NoteExtraction.Menu) async throws -> NoteExtraction.Proposal { NoteExtraction.Proposal() }
    func checkinMomentsRange(patientId: String, since: String) async throws -> [String: [CheckinMoment]] { [:] }
    func checkinEvents(patientId: String, dimensions: [String], since: Date) async throws -> [CheckinEvent] { [] }
    // Sports module: defaults so test doubles need no edits.
    func trainingSession(id: String) async throws -> TrainingSession? { nil }
    func logTrainingRun(_ run: TrainingRunWrite) async throws -> String { throw AppError.unknown(detail: "training not supported") }
    func workoutLibrary() async throws -> [WorkoutLibraryItem] { [] }
    func scheduledWorkouts(from: String, to: String) async throws -> [ScheduledWorkout] { [] }
    func completeCalendarEntry(entryId: String, runId: String) async throws -> Bool { false }
    func dayFeeling(patientId: String, day: String) async throws -> DayFeeling? { nil }
    func dayFeelings(patientId: String, since: String) async throws -> [DayFeeling] { [] }
    func saveDayFeeling(patientId: String, feeling: DayFeeling) async throws {}
    func eveningFollowup(patientId: String, day: String) async throws -> EveningFollowup? { nil }
    func kickoffRun(patientId: String, day: String) async throws -> KickoffRun? { nil }
    func saveKickoffRun(patientId: String, columns: ColumnPatch) async throws {}
    func saveEveningFollowup(patientId: String, day: String, followup: EveningFollowup) async throws {}
    func gutDays(patientId: String, since: String) async throws -> [GutDay] { [] }
    func signalExplanations(locale: String) async throws -> [SignalExplanation] { [] }
    func supplements() async throws -> [Supplement] { [] }
    func logSupplement(planId: String, moment: SupplementMoment, taken: Bool, day: String?) async throws {}

    // Menus programme (P6): defaults so test doubles and the showcase backend need no edits.
    func mealPlan() async throws -> MealPlanRange { .empty }
    func logPlannedMeal(slotId: String, planDate: String) async throws -> PlannedMealLog { throw AppError.unknown(detail: "meal plan not supported") }
    func swapCandidates(slotId: String, planDate: String, anyMeal: Bool) async throws -> [SwapCandidate] { [] }
    func swapPlannedMeal(slotId: String, recipeId: String, planDate: String) async throws -> SwapOutcome { throw AppError.unknown(detail: "meal plan not supported") }
    func recipeCard(id: String) async throws -> RecipeCard? { nil }
    func groceryList() async throws -> GroceryList { .empty }

    // Nutrition coach: absent from a backend that does not model it.
    func askCoach(_ request: CoachRequest) async throws -> CoachReply { throw AppError.unknown(detail: "coach not supported") }

    // Full nutrient catalogue: a backend that does not model it reads as "no dictionary" (legacy names, no %).
    func nutrientDictionary() async throws -> [NutrientDefinition] { [] }
    func nutrientReferenceIntakes() async throws -> [NutrientReference] { [] }

    func mealDigestion(mealId: String) async throws -> MealDigestionProfile? { nil }
    func nutrients(mealId: String?, day: String?, locale: String?) async throws -> NutrientPayload? { nil }
    func nutrientText(locale: String?) async throws -> NutrientTextCatalogue? { nil }
    func setGroceryChecked(patientId: String, list: GroceryList, target: GroceryTarget, checked: Bool) async throws { throw AppError.unknown(detail: "meal plan not supported") }
}

extension FunctionAlpsBackend {
    /// None, for the samples and the tests that do not speak of them.
    func wearableActivities(patientId: String, since: String) async throws -> [WearableActivityRow] { [] }
    func signalGoals(patientId: String) async throws -> [SignalGoal] { [] }
    func coachDoor() async throws -> CoachDoor { CoachDoor(open: false) }
    func orbi(_ request: OrbiRequest) async throws -> OrbiReply { throw AppError.unknown(detail: "orbi not supported") }
    func exerciseLibrary() async throws -> [TrainingExercise] { [] }
    func orbiKnown(locale: String, timeZone: String) async throws -> [OrbiKnown.Part] { [] }
    func orbiNote(id: String) async throws -> OrbiKnown.Kept? { nil }
    func forgetOrbiNote(id: String) async throws -> OrbiKnown.Kept? { nil }
    func keepOrbiNote(_ kept: OrbiKnown.Kept) async throws { throw AppError.unknown(detail: "orbi not supported") }
    func forgetAllOrbiKnows() async throws { throw AppError.unknown(detail: "orbi not supported") }
    func countOrbiHabitAgain(id: String) async throws { throw AppError.unknown(detail: "orbi not supported") }
    func saveWorkout(_ log: OrbiWorkoutLog, id: String?) async throws -> MemberWorkout { throw AppError.unknown(detail: "training not supported") }
    func deleteWorkout(id: String) async throws { throw AppError.unknown(detail: "training not supported") }
    func memberWorkouts() async throws -> [MemberWorkout] { [] }
    func exerciseHistory(id: String?, name: String) async throws -> OrbiExerciseHistory { OrbiExerciseHistory(count: 0, times: []) }
    func orbiConsent(locale: String) async throws -> OrbiConsent? { nil }
}
