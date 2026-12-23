import Foundation
import Testing
@testable import FunctionAlps

/// Records every backend call in order so the capture choreography can be asserted.
final class RecordingBackend: FunctionAlpsBackend, @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [String] = []
    var calls: [String] { lock.withLock { _calls } }
    func record(_ call: String) { lock.withLock { _calls.append(call) } }

    var analyzeFailures = 0
    var uploadFails = false
    var storedMeal: MealLog?
    private(set) var lastAnalyze: AnalyzeMealRequest?
    private(set) var lastPending: PendingMealInput?
    private(set) var lastNote: (String, String?)?
    var signCount = 0

    /// What a reading of the member's words answers; nil = the reading fails.
    var extraction: ((String) -> NoteExtraction.Proposal?)?
    func checkinExtract(note: String, locale: String, menu: NoteExtraction.Menu) async throws -> NoteExtraction.Proposal {
        record("extract:\(note)")
        guard let extraction else { return NoteExtraction.Proposal() }
        guard let proposal = extraction(note) else { throw AppError.server(status: 502) }
        return proposal
    }

    func currentPatientId() async throws -> String? { "p1" }
    func memberProfile(patientId: String) async throws -> MemberProfile? { nil }
    func meals(patientId: String, since: Date) async throws -> [MealLog] { record("meals"); return [] }
    func dailyCheckin(patientId: String, day: String) async throws -> DailyCheckin? { nil }
    func careTeam() async throws -> [CareMember] { [] }
    func unreadClinicianMessageCount(patientId: String) async throws -> Int { 0 }
    func meal(id: String) async throws -> MealLog? { record("meal"); return storedMeal }
    func createPendingMeal(_ input: PendingMealInput) async throws -> String { record("create"); lastPending = input; return "row-1" }
    func attachMealPhotos(mealId: String, paths: [String]) async throws { record("attach:\(paths.joined(separator: ","))") }
    func transcribeAudio(base64: String, mimeType: String) async throws -> String { "" }
    func preprocessMeal(transcript: String, mealType: String?, locale: String) async throws -> MealPreprocess { MealPreprocess(language: nil, cleanedTranscript: transcript, items: []) }
    func analyzeMeal(_ request: AnalyzeMealRequest) async throws {
        record("analyze")
        lastAnalyze = request
        let remaining = lock.withLock { analyzeFailures }
        if remaining > 0 {
            lock.withLock { analyzeFailures -= 1 }
            throw AppError.server(status: 502)
        }
    }
    func updateMealNote(mealId: String, note: String?) async throws { record("note"); lastNote = (mealId, note) }
    func deleteMeal(id: String) async throws { record("delete:\(id)") }
    func updateMealType(mealId: String, mealType: MealLog.MealType) async throws { record("type:\(mealId):\(mealType.rawValue)") }
    func uploadMealPhoto(userId: String, jpeg: Data) async throws -> String {
        record("upload:\(userId)")
        if uploadFails { throw AppError.server(status: 500) }
        return "\(userId)/\(jpeg.count).jpg"
    }
    func mealPhotoURL(path: String) async throws -> URL { record("sign"); signCount += 1; return URL(string: "https://example.invalid/\(path)?token=t")! }
    func removeMealPhotos(paths: [String]) async throws { record("removePhotos:\(paths.joined(separator: ","))") }

    func dailyCheckins(patientId: String, since: String) async throws -> [DailyCheckin] { [] }
    func memberScores(tzOffsetMinutes: Int) async throws -> MemberScores { throw AppError.notFound }
    func libraryStage() async throws -> RelationshipStage { .lead }
    func libraryRaw(patientId: String) async throws -> LibraryRaw { throw AppError.notFound }
    func libraryItem(slug: String) async throws -> LibraryGetRow? { nil }
    func libraryTopicCovers() async throws -> [LibraryTopicCoverRow] { [] }
    func insertLessonProgress(patientId: String, trackId: String?, contentSlug: String) async throws {}
    func showLibrary() async throws -> ShowLibrary { throw AppError.notFound }
    func showEpisode(slug: String) async throws -> ShowEpisode? { nil }
    func showProgress(patientId: String) async throws -> [ShowProgressRow] { [] }
    func mealReaction(mealId: String) async throws -> MealReaction? { nil }
    func mealReactions(patientId: String, since: Date) async throws -> [String: MealReaction] { [:] }
    func saveMealReaction(_ write: MealReactionWrite) async throws {}
    func registerPatient(firstName: String, lastName: String, email: String) async throws -> RegisterOutcome { .patient(id: "registered") }
    func stampOnboardingComplete(patientId: String) async throws -> Date { Date() }
    func confirmAdult(dateOfBirth: String) async throws -> Bool { true }
    var adultFromRecord: Bool? = nil
    func confirmAdultFromRecord() async throws -> Bool? { adultFromRecord }
    func intakeBaseline(patientId: String) async throws -> IntakeBaselineRead? { nil }
    func resolveFoods(_ requests: [MealEdit.PricingRequest]) async throws -> [MealEdit.ResolvedPricing]? { [] }
    func updateMealAnalysis(mealId: String, draft: MealDraft) async throws {}
    func foodAliasTarget(foodItemId: String) async throws -> FoodAliasTarget? { nil }
    func upsertFoodAlias(_ row: FoodAliasRow) async throws -> FoodAliasWrite { .inserted }
    /// Tests of the watcher plug a fake channel in here; unset = no realtime (the poll path).
    var subscribeHook: (@Sendable (String, @escaping @Sendable (MealLog) -> Void, @escaping @Sendable (RealtimeLifecycle) -> Void) -> RealtimeSubscription)?
    func userPatterns(patientId: String) async throws -> [UserPattern] { [] }
    func activeProtocols(patientId: String) async throws -> ProtocolData { .none }
    func subscribeMeal(id: String, onRow: @escaping @Sendable (MealLog) -> Void, onLifecycle: @escaping @Sendable (RealtimeLifecycle) -> Void) -> RealtimeSubscription {
        record("subscribe:\(id)")
        return subscribeHook?(id, onRow, onLifecycle) ?? .inert
    }
    func gutToday(patientId: String, day: String) async throws -> GutTodayRead? { record("gutRead:\(day)"); return nil }
    func gutHistory(patientId: String, since: String, before: String) async throws -> [GutDay] { [] }
    var gutUpsertFails = false
    func upsertGutCheckin(patientId: String, day: String, write: GutCheckinWrite) async throws {
        record("gutUpsert:\(day)")
        if gutUpsertFails { throw AppError.network(detail: "offline") }
    }
    func notificationPrefs(patientId: String) async throws -> NotificationPrefsRow? { nil }
    func saveNotificationPrefs(_ row: NotificationPrefsRow) async throws {}
    func savePushToken(_ write: PushTokenWrite) async throws {}
    func favorites(patientId: String) async throws -> [FavoriteMeal] { [] }
    func addFavorite(_ meal: MealLog, patientId: String) async throws -> FavoriteMeal { throw AppError.notFound }
    func removeFavorite(id: String) async throws {}
    func touchFavorite(id: String) async throws {}
    func relogMeal(_ source: RelogSource, patientId: String) async throws -> String { "relog" }

    func carePlan(patientId: String) async throws -> CarePlan? { nil }
    func labResults() async throws -> [LabResultRow] { [] }
    func memberDocuments() async throws -> [MemberDocument] { [] }
    func memberDocumentFile(releaseId: String) async throws -> DocumentFile? { nil }
    func memberConsultationReports() async throws -> [ConsultationReport] { [] }
    func signedDocumentURL(bucket: String, path: String) async throws -> URL { URL(string: "https://example.invalid/\(bucket)/\(path)")! }
    func markDocumentSeen(releaseId: String) async throws {}
    func hasDraftPlan() async throws -> Bool { false }
    func entitlements(patientId: String) async throws -> [EntitlementRow] { [] }
    func saveBaseline(patientId: String, values: BaselineValues) async throws {}
    func saveNutritionProfile(patientId: String, profile: NutritionProfileWrite) async throws {}
    func memberClinicId(userId: String) async throws -> String? { nil }
    func messages() async throws -> [PatientMessage] { [] }
    func sendMessage(patientId: String, clinicId: String, body: String, context: MessageContext?) async throws -> String { "msg" }
    func markMessagesRead() async throws {}
    func messageResources() async throws -> [MessageResource] { [] }
    func personalTracks() async throws -> [PersonalTrack] { [] }
    func openedLibrarySlugs(patientId: String) async throws -> Set<String> { [] }
    func markMessageResourceOpened(id: String) async throws -> Bool { false }
    func sendFeedback(message: String, appVersion: String) async throws {}
    func deleteAccount() async throws {}
    func consents(locale: String) async throws -> [ConsentItem] { [] }
    func recordConsents(_ decisions: [ConsentDecision], presentedKeys: [String], privacyNoticeVersion: String, locale: String, channel: String) async throws {}
    func revokeConsent(key: String) async throws {}
    func legalDocuments(keys: [String], locale: String) async throws -> [LegalDocument] { [] }
    func dataCount(table: String, patientId: String) async throws -> Int { 0 }
    func dataRows(table: String, patientId: String) async throws -> Data { record("rows:\(table)"); return Data("[]".utf8) }
    func ingestWearable(_ batch: WearableBatch) async throws -> WearableIngestResult { WearableIngestResult(ok: true, rawEventId: nil, daily: batch.daily.count, epoch: batch.epoch.count, connection: nil) }
    func wearableDaily(patientId: String, since: String) async throws -> [WearableLabeledRow] { [] }
    func wearableSleepRows(patientId: String, since: String) async throws -> [WearableNightRow] { [] }
    func dailyFocus(recompute: Bool, locale: String) async throws -> TodayFocus { TodayFocus(day: "2026-09-25", needsCheckin: true, offers: []) }
    func habitPlan(patientId: String, day: String, since: String) async throws -> HabitPlan { HabitPlan(day: day, header: nil, phases: [], habits: [], completions: []) }
    func completeHabit(patientId: String, habitId: String, day: String, at: Date) async throws -> String { "c-1" }
    func actionBank() async throws -> [ActionCardRow] { [] }
    func addOwnHabit(_ habit: OwnHabitInsert) async throws -> String { "h-own" }
    func removeOwnHabit(id: String) async throws {}
    func ladderCards() async throws -> [ActionCardRow] { [] }
    func levelUp(habitId: String) async throws {}
    func nextAppointment(after: Date) async throws -> AppointmentRow? { nil }
    func clientCarePlan() async throws -> ClientCarePlanRaw { .empty }
    func lastAppointment(before: Date) async throws -> AppointmentRow? { nil }
    func activePlanObjective(patientId: String) async throws -> String? { nil }
    func deleteHabitCompletion(id: String) async throws {}
    func evaluateHabitGates(day: String) async throws {}
    func setFocusOfferCompleted(id: String, completed: Bool) async throws {}
    func wearableConnections(patientId: String) async throws -> [WearableConnectionRow] { [] }
    func wearableVendors() async throws -> [WearableVendorRow] { [] }
    func vendorConnectStart(vendor: String) async throws -> VendorConnectStart { VendorConnectStart(url: URL(string: "https://example.test")!, vendor: vendor) }
    func wearableVendorAccounts(patientId: String) async throws -> [WearableVendorAccountRow] { [] }
    func vendorDisconnect(vendor: String, erase: Bool) async throws {}
    func vendorSyncNow() async throws {}
    func startTrack(code: String) async throws {}
    func trackStatus(code: String) async throws -> TrackStatus? { nil }
    func trackDays(code: String) async throws -> [TrackDay] { [] }
    func trackQuestionnaires(code: String) async throws -> [TrackQuestionnaire] { [] }
    func trackResponses(patientId: String) async throws -> [TrackResponse] { [] }
    func saveTrackResponse(_ write: TrackResponseWrite) async throws -> TrackResponse {
        TrackResponse(id: "r-1", questionnaireId: write.questionnaireId, answers: write.answers, submitted: write.submit,
                      submittedAt: write.submit ? write.at : nil, updatedAt: write.at)
    }
    func trackActivity(patientId: String, code: String) async throws -> [TrackActivityItem] { [] }
    func addTrackActivity(patientId: String, code: String, item: TrackActivityItem) async throws {}
    func removeTrackActivity(patientId: String, code: String, item: TrackActivityItem) async throws {}
    func actionCards(ids: [String]) async throws -> [ActionCardRow] { [] }
    func trackSummary(code: String, day: Int) async throws -> TrackSummary? { nil }
    func notificationData(id: String) async throws -> JSONValue? { nil }
    var moments: [CheckinMoment] = []
    var carry: DailyCheckinCarry?
    private(set) var lastMoment: CheckinMoment?
    private(set) var lastPatch: DaySummaryPatch?
    private(set) var lastEvents: [CheckinEvent] = []
    func checkinMoments(patientId: String, day: String) async throws -> [CheckinMoment] { record("moments:\(day)"); return moments }
    func upsertCheckinMoment(patientId: String, day: String, moment: CheckinMoment) async throws { record("upsertMoment:\(moment.slot.rawValue)"); lastMoment = moment }
    func dailyCheckinCarry(patientId: String, day: String) async throws -> DailyCheckinCarry? { record("carry"); return carry }
    func upsertDailySummary(patientId: String, day: String, patch: DaySummaryPatch) async throws { record("upsertSummary"); lastPatch = patch }
    func insertCheckinEvents(patientId: String, events: [CheckinEvent]) async throws { record("events:\(events.count)"); lastEvents = events; dayEvents += events }
    var dayEvents: [CheckinEvent] = []
    var feelingOfDay: DayFeeling?
    func checkinEvents(patientId: String, dimensions: [String], since: Date) async throws -> [CheckinEvent] { dayEvents.filter { dimensions.contains($0.dimension) && $0.ts >= since } }
    func dayFeeling(patientId: String, day: String) async throws -> DayFeeling? { feelingOfDay }
    private(set) var lastSubmission: CheckinSubmission?
    /// Echoes what the RPC would reply: the reference engine's scoring of the same raw answers.
    func submitCheckin(day: String, slot: MomentSlot, submission: CheckinSubmission) async throws -> CheckinSubmitResult {
        record("submit:\(slot.rawValue):\(day)"); lastSubmission = submission
        let scored = CheckinEngine.momentFromAnswers(slot: slot, answers: submission.answers, catalogPills: [:], note: submission.note, submittedAt: submission.submittedAt)
        return CheckinSubmitResult(moment: scored, momentCount: 1, scoredBy: "server", redFlags: .none)
    }
}

@Suite("MealService")
struct MealServiceTests {
    private let noon = Date(timeIntervalSince1970: 1_788_350_400) // 2026-09-02T12:00:00Z
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c }

    private func service(_ backend: RecordingBackend, now: Date? = nil) -> MealService {
        MealService(backend: backend, calendar: utc, now: { now ?? Date() }, retryDelayNanoseconds: 0)
    }

    @Test func photoCaptureIsRowThenPhotoThenModel() async throws {
        let backend = RecordingBackend()
        let jpeg = Data([1, 2, 3])
        let id = try await service(backend).capture(MealCaptureInput(photos: [jpeg], source: .photo), patientId: "p1", userId: "auth-1") { id in
            backend.record("rowCreated:\(id)")
        }
        #expect(id == "row-1")
        #expect(backend.calls == ["create", "rowCreated:row-1", "upload:auth-1", "attach:auth-1/3.jpg", "analyze"])
        let analyze = try #require(backend.lastAnalyze)
        #expect(analyze.mealId == "row-1")
        #expect(analyze.imageBase64s == [jpeg.base64EncodedString()])
        #expect(analyze.description == nil)
        let pending = try #require(backend.lastPending)
        #expect(pending.source == .photo)
        #expect(pending.description == nil)
        #expect(pending.patientId == "p1")
    }

    @Test func textCaptureSkipsStorageAndRetriesThreeTimes() async throws {
        let backend = RecordingBackend()
        backend.analyzeFailures = 5
        _ = try await service(backend).capture(MealCaptureInput(description: " oats and berries ", source: .text), patientId: "p1", userId: "auth-1")
        #expect(backend.calls == ["create", "analyze", "analyze", "analyze"])
        #expect(backend.lastAnalyze?.description == "oats and berries")
        #expect(backend.lastPending?.description == "oats and berries")
    }

    @Test func photoCaptureCallsTheModelOnceEvenOnFailure() async throws {
        let backend = RecordingBackend()
        backend.analyzeFailures = 5
        _ = try await service(backend).capture(MealCaptureInput(photos: [Data([9])], source: .photo), patientId: "p1", userId: "u")
        #expect(backend.calls.filter { $0 == "analyze" }.count == 1)
    }

    @Test func failedUploadStillAnalysesFromBytes() async throws {
        let backend = RecordingBackend()
        backend.uploadFails = true
        _ = try await service(backend).capture(MealCaptureInput(photos: [Data([9])], source: .photo), patientId: "p1", userId: "u")
        #expect(backend.calls == ["create", "upload:u", "analyze"])
        #expect(backend.lastAnalyze?.imageBase64s.count == 1)
    }

    @Test func mealTypeFollowsTheClock() {
        func at(_ hour: Int) -> MealLog.MealType {
            var comps = DateComponents(); comps.year = 2026; comps.month = 9; comps.day = 3; comps.hour = hour
            return MealService.mealType(at: utc.date(from: comps)!, calendar: utc)
        }
        #expect(at(7) == .breakfast)
        #expect(at(10) == .breakfast)
        #expect(at(11) == .lunch)
        #expect(at(14) == .lunch)
        #expect(at(16) == .snack)
        #expect(at(19) == .dinner)
        #expect(at(23) == .dinner)
    }

    @Test func pendingRowUsesTheServiceClockAndSlot() async throws {
        let backend = RecordingBackend()
        _ = try await service(backend, now: noon).capture(MealCaptureInput(description: "x", source: .voice), patientId: "p1", userId: "u")
        #expect(backend.lastPending?.mealType == .lunch)
        #expect(backend.lastPending?.loggedAt == noon)
        #expect(backend.lastPending?.source == .voice)
    }

    @Test func reanalyzePhotoMealReadsFromStorage() async throws {
        let backend = RecordingBackend()
        let meal = MealLog(id: "m1", loggedAt: Date(), name: "Bowl", photoPaths: ["u/1.jpg"])
        await service(backend).reanalyze(meal, description: "")
        let request = try #require(backend.lastAnalyze)
        #expect(request.reanalyze)
        #expect(request.imageBase64s.isEmpty)
        #expect(request.description == nil)
    }

    @Test func reanalyzeTextMealFallsBackToStoredName() async throws {
        let backend = RecordingBackend()
        backend.analyzeFailures = 1
        let meal = MealLog(id: "m1", loggedAt: Date(), name: "oats", source: .text)
        await service(backend).reanalyze(meal, description: nil)
        #expect(backend.lastAnalyze?.description == "oats")
        #expect(backend.calls.filter { $0 == "analyze" }.count == 2)
    }

    @Test func normalizesNotesLikeTheDatabaseCheck() {
        #expect(MealService.normalizeNote(nil) == nil)
        #expect(MealService.normalizeNote("   ") == nil)
        #expect(MealService.normalizeNote("  hi  ") == "hi")
        let long = String(repeating: "a", count: 2500)
        #expect(MealService.normalizeNote(long)?.count == 2000)
    }

    @Test func noteUpdateSendsNormalisedValue() async throws {
        let backend = RecordingBackend()
        try await service(backend).updateNote(mealId: "m1", note: "  ")
        #expect(backend.lastNote?.1 == nil)
    }

    @Test func deleteRemovesPhotosFirst() async throws {
        let backend = RecordingBackend()
        try await service(backend).delete(MealLog(id: "m1", loggedAt: Date(), photoPaths: ["u/1.jpg", "u/2.jpg"]))
        #expect(backend.calls == ["removePhotos:u/1.jpg,u/2.jpg", "delete:m1"])
    }

    @Test func signedURLsAreCached() async throws {
        let backend = RecordingBackend()
        let s = service(backend, now: noon)
        _ = try await s.photoURL(path: "u/1.jpg")
        _ = try await s.photoURL(path: "u/1.jpg")
        _ = try await s.photoURL(path: "u/2.jpg")
        #expect(backend.signCount == 2)
    }

    @Test func recentMealsCoverThirtyDays() async throws {
        let backend = RecordingBackend()
        _ = try await service(backend).recentMeals(patientId: "p1")
        #expect(backend.calls == ["meals"])
    }
}

@Suite("MealPhotoRef")
struct MealPhotoRefTests {
    @Test func resolvesEveryStoredShape() {
        #expect(MealPhotoRef.storagePath("uid/1.jpg") == "uid/1.jpg")
        #expect(MealPhotoRef.storagePath("/uid/1.jpg") == "uid/1.jpg")
        #expect(MealPhotoRef.storagePath("https://x.supabase.co/storage/v1/object/public/meal-images/uid/1.jpg") == "uid/1.jpg")
        #expect(MealPhotoRef.storagePath("https://x.supabase.co/storage/v1/object/sign/meal-images/uid/1.jpg?token=abc") == "uid/1.jpg")
        #expect(MealPhotoRef.storagePath("https://elsewhere.example/photo.jpg") == nil)
        #expect(MealPhotoRef.storagePath("   ") == nil)
        #expect(MealPhotoRef.storagePath(nil) == nil)
    }

    @Test func photoUrlsWinAndAreNeverConcatenated() {
        #expect(MealPhotoRef.paths(photoUrl: "a.jpg", photoUrls: ["a.jpg", "b.jpg"]) == ["a.jpg", "b.jpg"])
        #expect(MealPhotoRef.paths(photoUrl: "a.jpg", photoUrls: []) == ["a.jpg"])
        #expect(MealPhotoRef.paths(photoUrl: nil, photoUrls: nil) == [])
    }
}

@Suite("MealLog status")
struct MealLogStatusTests {
    @Test func absentStatusMeansComplete() {
        let meal = MealLog(id: "1", loggedAt: Date())
        #expect(meal.status == .complete)
        #expect(meal.isAnalysed)
    }

    @Test func terminalStates() {
        #expect(MealLog.AnalysisStatus.complete.isTerminal)
        #expect(MealLog.AnalysisStatus.needsInput.isTerminal)
        #expect(MealLog.AnalysisStatus.failed.isTerminal)
        #expect(!MealLog.AnalysisStatus.queued.isTerminal)
        #expect(!MealLog.AnalysisStatus.identifying.isTerminal)
        #expect(!MealLog.AnalysisStatus.pricing.isTerminal)
        #expect(MealLog.AnalysisStatus(rawValue: "needs_input") == .needsInput)
    }
}
