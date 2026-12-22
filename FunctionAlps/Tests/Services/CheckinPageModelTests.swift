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
}
