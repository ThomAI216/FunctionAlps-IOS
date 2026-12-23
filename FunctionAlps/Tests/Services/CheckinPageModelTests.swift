import Foundation
import Testing
@testable import FunctionAlps

/// The page saves by itself: these pin what one save writes, and what it never does.
@Suite("CheckinPageModel: the check-in that saves as you go")
@MainActor
struct CheckinPageModelTests {
    private let noon = Date(timeIntervalSince1970: 1_788_350_400)   // 2026-09-02T12:00:00Z
    private var utc: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(secondsFromGMT: 0)!; return c }

    /// `pause` is an hour: nothing is written until a test flushes.
    private func make(_ backend: RecordingBackend, _ kind: CheckinSheet.Kind, yesterday: Bool = false) -> CheckinPageModel {
        let store = InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture))
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: MockTransport()), store: store)
        let noon = self.noon
        return CheckinPageModel(kind: kind, checkins: CheckinService(backend: backend, calendar: utc, now: { noon }), gut: GutService(backend: backend, calendar: utc, now: { noon }),
                                members: MemberService(sessions: sessions, backend: backend), auth: AuthService(sessions: sessions, state: AppState()), wearables: nil,
                                yesterday: yesterday, pause: .seconds(3600))
    }

    private func writes(_ backend: RecordingBackend) -> [String] {
        backend.calls.filter { $0.hasPrefix("submit:") || $0.hasPrefix("gutUpsert:") }
    }

    @Test("Opening and leaving writes nothing")
    func openingWritesNothing() async {
        let backend = RecordingBackend()
        let model = make(backend, .daily)
        await model.load()
        #expect(model.phase == .ready)
        #expect(await model.flush())
        #expect(await model.finish())
        #expect(writes(backend).isEmpty)
        #expect(!model.checkedIn)
    }

    @Test("Many touches are one save, on the evening row; a second flush has nothing left")
    func oneSave() async {
        let backend = RecordingBackend()
        let model = make(backend, .daily)
        await model.load()
        for step in 1...8 { model.set(.energy, step) }
        #expect(await model.flush())
        #expect(await model.flush())
        #expect(writes(backend) == ["submit:evening:2026-09-02"])
        #expect(backend.lastSubmission?.answers[.energy]?.sliders["body"] == 80)
        #expect(model.checkedIn && model.saveState == .saved)
    }

    @Test("The night told in the evening goes to the morning row and keeps what that row held")
    func nightKeepsTheMorning() async {
        let backend = RecordingBackend()
        backend.moments = [CheckinMoment(slot: .morning, submittedAt: noon, energyMind: 60, note: "early start")]
        let model = make(backend, .daily)
        await model.load()
        model.edit { $0.setNight(bed: "23:00", wake: "07:00") }
        #expect(await model.flush())
        #expect(writes(backend) == ["submit:morning:2026-09-02"])
        #expect(backend.lastSubmission?.answers[.energy]?.sliders["mind"] == 60)
        #expect(backend.lastSubmission?.note == "early start")
    }

    @Test("The morning's stress is saved as calm on the morning row, beside what that row held")
    func morningStress() async {
        let backend = RecordingBackend()
        backend.moments = [CheckinMoment(slot: .morning, submittedAt: noon, energyMind: 60)]
        let model = make(backend, .morning)
        await model.load()
        model.set(.stress, SignalKind.stress.shown(8))
        #expect(await model.flush())
        #expect(writes(backend) == ["submit:morning:2026-09-02"])
        #expect(backend.lastSubmission?.answers[.stress]?.sliders["calm"] == 30)
        #expect(backend.lastSubmission?.answers[.energy]?.sliders["mind"] == 60)
    }

    @Test("Later in the day the sliders open on the morning's answers; moving one is a new entry and leaves the others alone")
    func laterTheSameDay() async {
        let backend = RecordingBackend()
        backend.moments = [CheckinMoment(slot: .morning, submittedAt: noon, energyMind: 80, stressScore: 60)]
        backend.feelingOfDay = DayFeeling(day: "2026-09-02", mood: 70, energy: 90)
        backend.dayEvents = [DayCurve.event(DayEntry(kind: .energy, step: 9, at: noon.addingTimeInterval(-3 * 3600)))]
        let model = make(backend, .daily)
        await model.load()
        #expect(model.step(.energy) == 9 && model.step(.mood) == 7 && model.step(.focus) == 8 && model.step(.stress) == 6)
        #expect(model.canMoveAgain(.energy) && model.sheet.step(.energy) == nil)
        #expect(await model.flush())
        #expect(writes(backend).isEmpty)   // looking is not answering
        model.set(.energy, 4)
        #expect(await model.flush())
        #expect(backend.lastSubmission?.answers[.energy]?.sliders["body"] == 40)
        #expect(backend.lastSubmission?.answers[.mood]?.sliders["mood"] == nil)
        #expect(backend.lastEvents == [CheckinEvent(dimension: "energy_now", value: 40, ts: noon)])
        #expect(model.trail(.energy).map(\.step) == [9, 4])
        let writesSoFar = backend.calls.count
        #expect(await model.flush())
        #expect(backend.calls.count == writesSoFar)
        #expect(await model.finish())      // Done confirms what the page shows
        #expect(backend.lastSubmission?.answers[.mood]?.sliders["mood"] == 70)
    }

    @Test("A saved answer can move again, in the morning too, and focus leaves its own entry")
    func movesAfterSaving() async {
        let backend = RecordingBackend()
        let model = make(backend, .morning)
        await model.load()
        model.set(.energy, 8); model.set(.focus, 7)
        #expect(await model.flush())
        model.set(.energy, 5)
        #expect(await model.flush())
        #expect(backend.dayEvents.filter { $0.dimension == "energy_now" }.map(\.value) == [80, 50])
        #expect(backend.dayEvents.filter { $0.dimension == "focus_now" }.map(\.value) == [70])
    }

    @Test("A day caught up tomorrow leaves no entry: nobody knows at what time it felt so")
    func caughtUpLeavesNoEntry() async {
        let backend = RecordingBackend()
        let model = make(backend, .daily, yesterday: true)
        await model.load()
        model.set(.mood, 6)
        #expect(await model.flush())
        #expect(backend.dayEvents.allSatisfy { !$0.dimension.hasSuffix("_now") })
    }

    @Test("Digestion alone is saved, and is not a check-in")
    func digestionAlone() async {
        let backend = RecordingBackend()
        let model = make(backend, .daily)
        await model.load()
        model.set(.digestion, 7)
        #expect(await model.flush())
        #expect(writes(backend) == ["gutUpsert:2026-09-02"])
        #expect(!model.checkedIn)
    }

    @Test("A caught-up day is written on that day")
    func yesterday() async {
        let backend = RecordingBackend()
        let model = make(backend, .daily, yesterday: true)
        await model.load()
        model.set(.mood, 6)
        #expect(await model.flush())
        #expect(writes(backend) == ["submit:evening:2026-09-01"])
    }

    @Test("Before the day is read, nothing can be answered or saved")
    func nothingBeforeLoading() async {
        let backend = RecordingBackend()
        let model = make(backend, .daily)
        model.set(.mood, 6)
        #expect(model.sheet.step(.mood) == nil)
        #expect(await model.flush())
        #expect(writes(backend).isEmpty)
    }

    @Test("Answers taken back are cleared on the server, not left there")
    func takenBack() async {
        let backend = RecordingBackend()
        let model = make(backend, .daily)
        await model.load()
        model.set(.digestion, 7)
        #expect(await model.flush())
        model.edit { $0.setSlider("gut.comfort.comfort", nil) }
        #expect(await model.flush())
        #expect(writes(backend) == ["gutUpsert:2026-09-02", "gutUpsert:2026-09-02"])
    }

    // MARK: Told to Orbi

    @Test("The card is there at the word, before anything was read, and its value comes at the pause")
    func toldToOrbi() async {
        let backend = RecordingBackend()
        backend.extraction = { _ in .init(sliders: ["sleep.refreshed": 1]) }
        let model = make(backend, .morning)
        await model.load()
        model.beginTalk()
        model.listen(to: "j'ai mal dormi")
        #expect(model.talkCards == [.sleep] && model.sheet.step(.sleep) == nil)
        #expect(!backend.calls.contains { $0.hasPrefix("extract:") })
        await model.pauseTalk("j'ai mal dormi")
        #expect(model.sheet.slider("sleep.refreshed") == 25 && model.heard == [.sleep])
    }

    @Test("Several pauses read all the words each time and write them once in the note")
    func oneNote() async {
        let backend = RecordingBackend()
        let model = make(backend, .morning)
        await model.load()
        model.edit { $0.note = "déjà écrit" }
        model.beginTalk()
        await model.pauseTalk("j'ai mal dormi")
        await model.pauseTalk("j'ai mal dormi")
        await model.endTalk("j'ai mal dormi mais ça va")
        #expect(model.sheet.note == "déjà écrit\n\nj'ai mal dormi mais ça va")
        #expect(backend.calls.filter { $0.hasPrefix("extract:") } == ["extract:j'ai mal dormi", "extract:j'ai mal dormi mais ça va"])
        #expect(!model.hasUnreadWords)
    }

    @Test("What the member set is never touched; what Orbi filled follows the words, until the member moves it")
    func neverOverwritten() async {
        let backend = RecordingBackend()
        backend.extraction = { $0.contains("en fait") ? .init(sliders: ["sleep.refreshed": 3, "feeling.energy": 4, "feeling.mood": 0]) : .init(sliders: ["sleep.refreshed": 1, "feeling.energy": 1, "feeling.mood": 3]) }
        let model = make(backend, .morning)
        await model.load()
        model.set(.mood, 6)
        model.beginTalk()
        await model.pauseTalk("mal dormi, peu d'énergie")
        #expect(model.sheet.step(.mood) == 6 && model.sheet.slider("feeling.energy") == 25)
        model.set(.energy, 8)
        await model.endTalk("mal dormi, peu d'énergie. en fait bien dormi")
        #expect(model.sheet.slider("sleep.refreshed") == 75)
        #expect(model.sheet.step(.energy) == 8 && model.sheet.step(.mood) == 6)
        model.undoFill()
        #expect(model.sheet.slider("sleep.refreshed") == nil && model.sheet.step(.energy) == 8 && model.sheet.step(.mood) == 6)
        #expect(model.talkCards.isEmpty)
    }

    @Test("An emergency is answered on the phone: nothing is sent to be read, the words stay in the note")
    func emergencyIsNotRead() async {
        let backend = RecordingBackend()
        let model = make(backend, .morning)
        await model.load()
        await model.endTalk("I slept badly and I have chest pain")
        #expect(model.needsAPerson && model.fixedReply?.kind == .emergency)
        #expect(!backend.calls.contains { $0.hasPrefix("extract:") })
        #expect(model.sheet.note == "I slept badly and I have chest pain")
    }

    @Test("A reading that fails keeps the words, says so, and the next pause tries again")
    func readingFails() async {
        let backend = RecordingBackend()
        backend.extraction = { _ in nil }
        let model = make(backend, .morning)
        await model.load()
        model.beginTalk()
        await model.pauseTalk("j'ai mal dormi")
        #expect(model.readFailed && model.hasUnreadWords && model.sheet.note == "j'ai mal dormi")
        backend.extraction = { _ in .init(sliders: ["sleep.refreshed": 0]) }
        await model.endTalk("j'ai mal dormi")
        #expect(!model.readFailed && model.sheet.slider("sleep.refreshed") == 0)
    }
}
