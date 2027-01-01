#if DEBUG
import Foundation

/// Answers every backend call from `ShowcaseData` — the screenshot build's whole world. No network, no CM OS,
/// no real member: see `Showcase`. Writes are accepted and forgotten.
final class ShowcaseBackend: FunctionAlpsBackend, @unchecked Sendable {
    private let screen = Showcase.screen
    /// The "check-in done" screenshot: today's evening moment is in.
    private var eveningDone: Bool { screen == .checkinDone }

    func currentPatientId() async throws -> String? { ShowcaseData.patientId }
    func memberProfile(patientId: String) async throws -> MemberProfile? { ShowcaseData.profile(onboarded: screen != .onboarding && screen != .discovery) }
    /// Sample words for one screenshot only; the real ones come from the server.
    func orbiConsent(locale: String) async throws -> OrbiConsent? {
        guard screen == .orbiChoice else { return nil }
        return OrbiConsent(consentKey: OrbiConsent.key, version: "sample", locale: locale, title: "Orbi with Claude (sample)",
                           summary: "A sample summary of the choice.", bodyMd: "## Sample\n\nSample text for the screenshot.\n\n- One\n\n- Two",
                           contentHash: nil, accepted: false, decided: false)
    }

    func meals(patientId: String, since: Date) async throws -> [MealLog] {
        let meals = ShowcaseData.meals(since: since)
        // `-FAPage fasting`: a day on which nothing was eaten, on Home's fuel card and on the day's page.
        return Showcase.nutritionPage == "fasting" ? meals.filter { !Calendar.current.isDateInToday($0.loggedAt) } : meals
    }
    func dailyCheckin(patientId: String, day: String) async throws -> DailyCheckin? {
        // The morning shots catch up a MISSED yesterday: its day row must not exist.
        if Showcase.isMorningShot { return nil }
        return ShowcaseData.dailyCheckins(includeToday: eveningDone || Showcase.hasFeeling).first { $0.day == day }
    }
    func unreadClinicianMessageCount(patientId: String) async throws -> Int { 1 }
    /// Home with the green kickoff row: the morning check-in is in (a feeling saved), so the day's list opens with it.
    func dayFeeling(patientId: String, day: String) async throws -> DayFeeling? {
        if Showcase.hasFeeling { return DayFeeling(day: day, mood: 80, energy: 70, motivation: 55) }
        return ShowcaseFocus.homeIsOn ? DayFeeling(day: day, mood: 35, energy: 30, motivation: 40) : nil
    }

    func meal(id: String) async throws -> MealLog? { ShowcaseData.meal(id: id) }
    func nutrientReferenceIntakes() async throws -> [NutrientReference] { ShowcaseData.nutrientReferences }
    func nutrients(mealId: String?, day: String?, locale: String?) async throws -> NutrientPayload? { ShowcaseNutrients.payload(meal: mealId) }
    func nutrientText(locale: String?) async throws -> NutrientTextCatalogue? { ShowcaseNutrients.catalogue }
    func createPendingMeal(_ input: PendingMealInput) async throws -> String { "stub" }
    func attachMealPhotos(mealId: String, paths: [String]) async throws {}
    func transcribeAudio(base64: String, mimeType: String) async throws -> String { "" }
    func preprocessMeal(transcript: String, mealType: String?, locale: String) async throws -> MealPreprocess { MealPreprocess(language: nil, cleanedTranscript: transcript, items: []) }
    func analyzeMeal(_ request: AnalyzeMealRequest) async throws {}
    func updateMealNote(mealId: String, note: String?) async throws {}
    func deleteMeal(id: String) async throws {}
    func updateMealType(mealId: String, mealType: MealLog.MealType) async throws {}
    func uploadMealPhoto(userId: String, jpeg: Data) async throws -> String { "stub/photo.jpg" }
    func mealPhotoURL(path: String) async throws -> URL {
        if path.hasPrefix("https://"), let url = URL(string: path) { return url }
        return Bundle.main.url(forResource: "plate-demo", withExtension: "jpg") ?? URL(fileURLWithPath: "/dev/null")
    }
    func removeMealPhotos(paths: [String]) async throws {}
    func dailyCheckins(patientId: String, since: String) async throws -> [DailyCheckin] {
        (Showcase.isTrends ? ShowcaseData.trendCheckins() : ShowcaseData.dailyCheckins(includeToday: eveningDone || Showcase.hasFeeling)).filter { $0.day >= since }
    }
    func memberScores(tzOffsetMinutes: Int) async throws -> MemberScores { guard let s = ShowcaseData.scores() else { throw AppError.notFound }; return s }
    func libraryStage() async throws -> RelationshipStage { .active }
    func libraryRaw(patientId: String) async throws -> LibraryRaw { ShowcaseLibrary.isOn ? ShowcaseLibrary.raw() : ShowcaseData.libraryRaw() }
    func libraryItem(slug: String) async throws -> LibraryGetRow? {
        if ShowcaseLibrary.isOn { return ShowcaseLibrary.item(slug: slug) }
        return ShowcaseTrack.read(slug: slug) ?? ShowcaseData.libraryItem(slug: slug)
    }
    func libraryTopicCovers() async throws -> [LibraryTopicCoverRow] { ShowcaseData.covers }
    func signalExplanations(locale: String) async throws -> [SignalExplanation] { ShowcaseSignals.rows(locale: locale) }
    func insertLessonProgress(patientId: String, trackId: String?, contentSlug: String) async throws {}
    func showLibrary() async throws -> ShowLibrary { ShowcaseData.showLibrary() }
    func showEpisode(slug: String) async throws -> ShowEpisode? { ShowcaseData.showEpisode(slug: slug) }
    func showProgress(patientId: String) async throws -> [ShowProgressRow] { ShowcaseData.showProgress() }
    func mealReaction(mealId: String) async throws -> MealReaction? { nil }
    func mealReactions(patientId: String, since: Date) async throws -> [String: MealReaction] {
        // The first meal is left without an answer: unfolded, it shows the question and the estimate.
        if Showcase.isRecentMeals { return ShowcaseData.trendMealReactions().filter { $0.key != "showcase-meal-breakfast-0" } }
        return Showcase.isTrends ? ShowcaseData.trendMealReactions() : [:]
    }
    func mealDigestion(mealId: String) async throws -> MealDigestionProfile? { ShowcaseData.digestion }
    func saveMealReaction(_ write: MealReactionWrite) async throws {}
    func registerPatient(firstName: String, lastName: String, email: String) async throws -> RegisterOutcome { .patient(id: ShowcaseData.patientId) }
    func stampOnboardingComplete(patientId: String) async throws -> Date { Date() }
    func confirmAdult(dateOfBirth: String) async throws -> Bool { true }
    func confirmAdultFromRecord() async throws -> Bool? { true }
    func intakeBaseline(patientId: String) async throws -> IntakeBaselineRead? { nil }
    func resolveFoods(_ requests: [MealEdit.PricingRequest]) async throws -> [MealEdit.ResolvedPricing]? { [] }
    func updateMealAnalysis(mealId: String, draft: MealDraft) async throws {}
    func foodAliasTarget(foodItemId: String) async throws -> FoodAliasTarget? { nil }
    func upsertFoodAlias(_ row: FoodAliasRow) async throws -> FoodAliasWrite { .inserted }
    func signalGoals(patientId: String) async throws -> [SignalGoal] {
        let goals: [(name: String, target: Double, unit: String?)] = [("energy", 8.5, nil), ("mood", 7, nil), ("stress", 3, nil), ("sleep", 8, "h")]
        return goals.compactMap { SignalGoal(signal: $0.name, target: $0.target, unit: $0.unit) }
    }
    func userPatterns(patientId: String) async throws -> [UserPattern] { Showcase.isTrends ? ShowcaseData.sharedPatterns() : [] }
    func activeProtocols(patientId: String) async throws -> ProtocolData { .none }
    func subscribeMeal(id: String, onRow: @escaping @Sendable (MealLog) -> Void, onLifecycle: @escaping @Sendable (RealtimeLifecycle) -> Void) -> RealtimeSubscription { .inert }
    func gutToday(patientId: String, day: String) async throws -> GutTodayRead? {
        guard Showcase.hasFeeling else { return nil }
        var answers = GutAnswerSet.blank
        answers[.comfort] = GutAnswers(sliders: ["comfort": 80])
        let read = GutDay(day: day, comfort: 80, stool: nil, reactions: nil, overall: 80, stoolQuality: nil, stoolFrequency: nil, completedAt: Date())
        return GutTodayRead(answers: answers, notes: nil, completedAt: Date(), day: read)
    }
    func gutDays(patientId: String, since: String) async throws -> [GutDay] { Showcase.isTrends ? ShowcaseData.trendGutDays().filter { $0.day >= since } : [] }
    func checkinMomentsRange(patientId: String, since: String) async throws -> [String: [CheckinMoment]] {
        if Showcase.isTrends { return ShowcaseData.trendMoments().filter { $0.key >= since } }
        // The last nights, told in the mornings: "Same as yesterday" and the usual night. No daily check-in, so yesterday can still be offered.
        guard Showcase.isMorningShot || Showcase.isCheckinInProgress else { return [:] }
        return ShowcaseData.trendMoments().filter { $0.key >= since && $0.key < ISO8601.dayString(Date(), calendar: .current) }.mapValues { rows in
            rows.map { CheckinMoment(slot: .morning, submittedAt: $0.submittedAt, sleepDurationMin: $0.sleepDurationMin, sleepBedTime: $0.sleepBedTime, sleepWakeTime: $0.sleepWakeTime) }
        }
    }
    func gutHistory(patientId: String, since: String, before: String) async throws -> [GutDay] { ShowcaseData.gutHistory().filter { $0.day >= since && $0.day < before } }
    func upsertGutCheckin(patientId: String, day: String, write: GutCheckinWrite) async throws {}
    func notificationPrefs(patientId: String) async throws -> NotificationPrefsRow? { nil }
    func saveNotificationPrefs(_ row: NotificationPrefsRow) async throws {}
    func savePushToken(_ write: PushTokenWrite) async throws {}
    func favorites(patientId: String) async throws -> [FavoriteMeal] { [] }
    func addFavorite(_ meal: MealLog, patientId: String) async throws -> FavoriteMeal { throw AppError.notFound }
    func removeFavorite(id: String) async throws {}
    func touchFavorite(id: String) async throws {}
    func relogMeal(_ source: RelogSource, patientId: String) async throws -> String { "relog" }

    /// The sample supplements (a Foundation Track lead has none). Ticks are not stored: the screenshots show the sample as it is.
    func supplements() async throws -> [Supplement] { ShowcaseTrack.isOn ? [] : ShowcaseData.supplements }

    /// A lead on the Foundation Track has no care plan yet.
    func carePlan(patientId: String) async throws -> CarePlan? { ShowcaseTrack.isOn ? nil : ShowcaseData.carePlan }
    func labResults() async throws -> [LabResultRow] { [] }
    func memberDocuments() async throws -> [MemberDocument] { [] }
    func memberDocumentFile(releaseId: String) async throws -> DocumentFile? { nil }
    func memberConsultationReports() async throws -> [ConsultationReport] { [] }
    func signedDocumentURL(bucket: String, path: String) async throws -> URL { URL(string: "https://example.invalid/\(bucket)/\(path)")! }
    func markDocumentSeen(releaseId: String) async throws {}
    func hasDraftPlan() async throws -> Bool { false }
    func entitlements(patientId: String) async throws -> [EntitlementRow] { [EntitlementRow(accessType: "full_access", status: "active", startsAt: nil, expiresAt: nil)] }
    func saveBaseline(patientId: String, values: BaselineValues) async throws {}
    func saveNutritionProfile(patientId: String, profile: NutritionProfileWrite) async throws {}
    func memberClinicId(userId: String) async throws -> String? { nil }
    func messages() async throws -> [PatientMessage] { ShowcaseData.messages() }
    func sendMessage(patientId: String, clinicId: String, body: String, context: MessageContext?) async throws -> String { "msg" }
    func careTeam() async throws -> [CareMember] { ShowcaseData.careTeam() }
    func messageResources() async throws -> [MessageResource] { ShowcaseData.messageResources() }
    func personalTracks() async throws -> [PersonalTrack] { ShowcaseData.personalTracks() }
    func openedLibrarySlugs(patientId: String) async throws -> Set<String> { ShowcaseLibrary.isOn ? ShowcaseLibrary.readSlugs : ["showcase-post-meal-walking"] }
    func markMessageResourceOpened(id: String) async throws -> Bool { false }
    func markMessagesRead() async throws {}
    func sendFeedback(message: String, appVersion: String) async throws {}
    func deleteAccount() async throws {}
    func consents(locale: String) async throws -> [ConsentItem] { [] }
    func recordConsents(_ decisions: [ConsentDecision], presentedKeys: [String], privacyNoticeVersion: String, locale: String, channel: String) async throws {}
    func revokeConsent(key: String) async throws {}
    func legalDocuments(keys: [String], locale: String) async throws -> [LegalDocument] { [] }
    func dataCount(table: String, patientId: String) async throws -> Int { 0 }
    func dataRows(table: String, patientId: String) async throws -> Data { Data("[]".utf8) }
    func ingestWearable(_ batch: WearableBatch) async throws -> WearableIngestResult { WearableIngestResult(ok: true, rawEventId: nil, daily: batch.daily.count, epoch: batch.epoch.count, connection: nil) }
    func wearableDaily(patientId: String, since: String) async throws -> [WearableLabeledRow] { Showcase.isTrends ? ShowcaseData.ouraDaily(since: since) : [] }
    func wearableSleepRows(patientId: String, since: String) async throws -> [WearableNightRow] {
        if Showcase.isTrends { return ShowcaseData.ouraNights(since: since) }
        return screen == .checkinWearable ? ShowcaseData.ouraNight(day: since) : []
    }
    func dailyFocus(recompute: Bool, locale: String) async throws -> TodayFocus {
        ShowcaseFocus.isOn ? ShowcaseFocus.focus() : TodayFocus(day: ShowcaseData.day(0), needsCheckin: false, offers: [])
    }
    func kickoffRun(patientId: String, day: String) async throws -> KickoffRun? { ShowcaseFocus.kickoffRun(day: day) }
    func saveKickoffRun(patientId: String, columns: ColumnPatch) async throws {}
    func eveningFollowup(patientId: String, day: String) async throws -> EveningFollowup? { screen == .focusEvening ? ShowcaseFocus.evening : nil }
    func habitPlan(patientId: String, day: String, since: String) async throws -> HabitPlan {
        // A lead has no prescribed plan: the track's own actions are the day's actions.
        // A Foundation Track member who also has a plan (`focus-track-home`): the plan's habits sit in the routine card, the track's own in theirs.
        if ShowcaseTrack.isOn && screen != .focusTrackHome { return HabitPlan(day: day, header: nil, phases: [], habits: [], completions: []) }
        return ShowcaseActions.isOn ? ShowcaseActions.plan(day: day) : ShowcaseData.habitPlan(day: day)
    }
    func completeHabit(patientId: String, habitId: String, day: String, at: Date) async throws -> String { "c-1" }
    func actionBank() async throws -> [ActionCardRow] {
        if ShowcaseActions.isOn { return ShowcaseActions.cards }
        let cards = Array(ShowcaseData.cards.values) + (ShowcaseFocus.isOn ? ShowcaseFocus.cards : [])
        return cards.filter { $0.memberCanAdd == true }.sorted { ($0.pillar ?? "", $0.title) < ($1.pillar ?? "", $1.title) }
    }
    func addOwnHabit(_ habit: OwnHabitInsert) async throws -> String { "h-own" }
    func removeOwnHabit(id: String) async throws {}
    func ladderCards() async throws -> [ActionCardRow] { ShowcaseActions.isOn ? ShowcaseActions.cards : ShowcaseLibrary.isOn ? ShowcaseLibrary.cards : Array(ShowcaseData.cards.values) }
    func levelUp(habitId: String) async throws {}
    func trainingSession(id: String) async throws -> TrainingSession? { ShowcaseTraining.session(id: id) }
    func logTrainingRun(_ run: TrainingRunWrite) async throws -> String { "showcase-run" }
    func workoutLibrary() async throws -> [WorkoutLibraryItem] { ShowcaseTraining.library }
    func scheduledWorkouts(from: String, to: String) async throws -> [ScheduledWorkout] { ShowcaseTraining.schedule }
    func completeCalendarEntry(entryId: String, runId: String) async throws -> Bool { true }
    func nextAppointment(after: Date) async throws -> AppointmentRow? { nil }
    func clientCarePlan() async throws -> ClientCarePlanRaw { .empty }
    func lastAppointment(before: Date) async throws -> AppointmentRow? {
        AppointmentRow(id: "showcase-consult", title: "Consultation", startsAt: ISO8601.string(ShowcaseData.at(-12, 10)), endsAt: nil, location: nil, meetingLink: nil, status: "completed")
    }
    func activePlanObjective(patientId: String) async throws -> String? { ShowcaseData.objective }
    func deleteHabitCompletion(id: String) async throws {}
    func evaluateHabitGates(day: String) async throws {}
    func setFocusOfferCompleted(id: String, completed: Bool) async throws {}
    func wearableConnections(patientId: String) async throws -> [WearableConnectionRow] { [] }
    func wearableVendors() async throws -> [WearableVendorRow] { [] }
    func vendorConnectStart(vendor: String) async throws -> VendorConnectStart { VendorConnectStart(url: URL(string: "https://example.test")!, vendor: vendor) }
    func wearableVendorAccounts(patientId: String) async throws -> [WearableVendorAccountRow] { Showcase.isTrends ? ShowcaseData.ouraAccounts() : [] }
    func vendorDisconnect(vendor: String, erase: Bool) async throws {}
    func vendorSyncNow() async throws {}
    func startTrack(code: String) async throws {}
    func trackStatus(code: String) async throws -> TrackStatus? { ShowcaseTrack.isOn ? ShowcaseTrack.status() : nil }
    func trackDays(code: String) async throws -> [TrackDay] {
        if ShowcaseHabits.isOn { return ShowcaseHabits.days }
        if ShowcaseLibrary.isOn { return ShowcaseLibrary.days }
        return ShowcaseTrack.isOn ? ShowcaseTrack.days : []
    }
    func trackQuestionnaires(code: String) async throws -> [TrackQuestionnaire] { ShowcaseTrack.isOn ? ShowcaseTrack.questionnaires : [] }
    func trackResponses(patientId: String) async throws -> [TrackResponse] { ShowcaseTrack.isOn ? ShowcaseTrack.responses() : [] }
    func saveTrackResponse(_ write: TrackResponseWrite) async throws -> TrackResponse {
        TrackResponse(id: "r-1", questionnaireId: write.questionnaireId, answers: write.answers, submitted: write.submit,
                      submittedAt: write.submit ? write.at : nil, updatedAt: write.at)
    }
    func trackActivity(patientId: String, code: String) async throws -> [TrackActivityItem] {
        if ShowcaseHabits.isOn { return ShowcaseHabits.activity() }
        return ShowcaseTrack.isOn ? ShowcaseTrack.activity() : []
    }
    func addTrackActivity(patientId: String, code: String, item: TrackActivityItem) async throws {}
    func removeTrackActivity(patientId: String, code: String, item: TrackActivityItem) async throws {}
    func actionCards(ids: [String]) async throws -> [ActionCardRow] {
        (ShowcaseHabits.isOn ? ShowcaseHabits.cards : ShowcaseLibrary.isOn ? ShowcaseLibrary.cards : ShowcaseTrack.cards).filter { ids.contains($0.id) }
    }
    func trackSummary(code: String, day: Int) async throws -> TrackSummary? { ShowcaseTrack.isOn ? ShowcaseTrack.summary() : nil }
    func notificationData(id: String) async throws -> JSONValue? { nil }
    func checkinMoments(patientId: String, day: String) async throws -> [CheckinMoment] {
        // The wearable shot is a first check-in of the day, so the ring's night fills the card.
        if screen == .checkinWearable || Showcase.isMorningShot { return [] }
        // Home with the green kickoff row: this morning's check-in is in, and woke at 06:45 (so the routine is due at 07:45).
        if ShowcaseFocus.homeIsOn { return [CheckinMoment(slot: .morning, submittedAt: Date(), sleepWakeTime: ShowcaseFocus.wakeTime)] }
        if Showcase.hasFeeling { return [CheckinMoment(slot: .morning, submittedAt: Date(), energyMind: 60, sleepRefreshed: 80, sleepDurationMin: 445)] }
        // Today's daily check-in, where a scene shows it already answered.
        return Showcase.isCheckinInProgress || eveningDone ? [ShowcaseData.eveningMoment()] : []
    }
    func upsertCheckinMoment(patientId: String, day: String, moment: CheckinMoment) async throws {}
    func dailyCheckinCarry(patientId: String, day: String) async throws -> DailyCheckinCarry? { nil }
    func upsertDailySummary(patientId: String, day: String, patch: DaySummaryPatch) async throws {}
    func insertCheckinEvents(patientId: String, events: [CheckinEvent]) async throws {}
    func submitCheckin(day: String, slot: MomentSlot, submission: CheckinSubmission) async throws -> CheckinSubmitResult {
        CheckinSubmitResult(moment: CheckinMoment(slot: slot, submittedAt: submission.submittedAt), momentCount: 1, scoredBy: "server", redFlags: .none)
    }
}
#endif
