import Foundation
import Testing
@testable import FunctionAlps

/// The app's side of the widgets: what it writes for them, and the ticks it sends.
@Suite("Orbi's widgets: the day they get, the ticks they send")
@MainActor
struct OrbiWidgetSyncTests {
    /// The Keychain, in memory.
    private final class Box: @unchecked Sendable {
        private let lock = NSLock()
        private var stored: Data?
        var data: Data? { get { lock.withLock { stored } } set { lock.withLock { stored = newValue } } }
        var shelf: OrbiShelf { OrbiShelf(read: { self.data }, write: { self.data = $0 }, remove: { self.data = nil }) }
    }

    private let row = """
    {"id": "plan-1", "name": "Vitamin D3", "moments": ["morning", "bedtime"], "days_rule": "daily", "due_today": true, "status": "active",
     "today": [{"moment": "morning", "taken": false}, {"moment": "bedtime", "taken": false}]}
    """

    private func make(log: Int = 200) async -> (sync: OrbiWidgetSync, app: AppDependencies, box: Box, transport: MockTransport) {
        let row = row
        let transport = MockTransport(Array(repeating: { @Sendable request in
            switch request.url.lastPathComponent {
            case "member_supplements": HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: Data("[\(row)]".utf8))
            case "member_log_supplement": HTTPResponse(status: log, headers: ["Content-Type": "application/json"], body: Data("null".utf8))
            default: HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: Data("[]".utf8))
            }
        }, count: 80))
        let app = AppDependencies(environment: Fixtures.environment, transport: transport, sessionStore: InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture)))
        await app.auth.restore()
        let box = Box()
        let sync = OrbiWidgetSync(shelf: box.shelf, supplements: app.supplements, habits: app.habits, track: app.track, members: app.members, auth: app.auth, refresh: {})
        return (sync, app, box, transport)
    }

    private var today: String { ISO8601.dayString(Date()) }

    @Test("The list of supplements reaches the widgets as soon as it is read, for a week")
    func list() async {
        let (sync, app, box, _) = await make()
        await app.supplements.load()
        #expect(box.data != nil)
        #expect(sync.state.pills.count == 7)
        #expect(sync.state.pills(on: today).map(\.row) == ["pill.morning.plan-1", "pill.bedtime.plan-1"])
        #expect(!sync.state.talkKey.isEmpty)
    }

    @Test("A tick made on a widget is written once, then no longer waits")
    func sent() async {
        let (sync, app, box, transport) = await make()
        await app.supplements.load()
        var state = sync.state
        state.tick("pills.morning", done: true, day: today)
        box.shelf.save(state)
        await sync.send()
        await sync.send()
        #expect(transport.requests.filter { $0.url.lastPathComponent == "member_log_supplement" }.count == 1)
        #expect(sync.state.ticks.isEmpty)
    }

    @Test("Not written: the tick waits, and the widget keeps showing it")
    func waits() async {
        let (sync, app, box, _) = await make(log: 400)
        await app.supplements.load()
        var state = sync.state
        state.tick("pill.morning.plan-1", done: true, day: today)
        box.shelf.save(state)
        await sync.send()
        #expect(sync.state.ticks.count == 1)
        await app.supplements.load()
        #expect(sync.state.pills(on: today, at: .morning).first?.taken == true)
    }

    @Test("Signed out: nothing is left, and nothing more is written")
    func cleared() async {
        let (sync, app, box, _) = await make()
        await app.supplements.load()
        sync.clear()
        #expect(box.data == nil)
        #expect(sync.state == OrbiWidgetState())
        app.state.phase = .signedOut
        sync.take(OrbiWidgetDay(day: today, sleepTold: true, lastAnswer: 8, workout: nil, actions: [], times: [:]))
        #expect(box.data == nil)
    }

    @Test("A supplement of some weekdays shows on those days only")
    func weekdays() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        let wednesday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 9))!
        // Only the member's own rule is certain for the days ahead (`SupplementReminders.isDue`).
        let own = SupplementID.ownPrefix + "a"
        let one = Supplement(id: own, name: "A", moments: ["morning"], daysRule: "weekdays", daysOfWeek: [1, 3], dueToday: true)
        let paused = Supplement(id: "b", name: "B", moments: ["morning"], dueToday: false)
        let days = OrbiWidgetSync.pillDays([one, paused], from: wednesday, calendar: calendar)
        #expect(days.map(\.day).first == "2026-12-23" && days.count == 7)
        #expect(days.filter { $0.pills.contains { $0.id == own } }.map(\.day) == ["2026-12-23", "2026-12-28"])
        #expect(days[0].pills.map(\.id) == [own] && days[1].pills.map(\.id) == ["b"])
    }
}
