import Foundation
import Testing
@testable import FunctionAlps

@Suite("SupabaseBackend — member_scheduled_workouts · member_complete_calendar_entry")
struct ScheduleBackendTests {
    private func make(_ transport: MockTransport) -> SupabaseBackend {
        let store = InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture))
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: transport), store: store)
        let requester = AuthorizedRequester(sessions: sessions, transport: transport)
        return SupabaseBackend(
            rest: PostgRESTClient(environment: Fixtures.environment, requester: requester),
            functions: EdgeFunctionClient(environment: Fixtures.environment, requester: requester),
            storage: StorageClient(environment: Fixtures.environment, requester: requester)
        )
    }

    private func json(_ request: HTTPRequest) throws -> [String: Any] {
        let body = try #require(request.body)
        return try #require(JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    @Test func readsTheRangeThroughTheRPCAndSkipsABadRow() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: """
        [{"id":"e1","session_id":"s1","scheduled_on":"2026-12-21","start_time":"18:00","status":"sent","title":"A","est_minutes":10,"has_video":false,"block_count":2},
         {"title":"no id"}]
        """)
        let rows = try await make(transport).scheduledWorkouts(from: "2026-12-20", to: "2027-01-03")
        #expect(rows.map(\.id) == ["e1"])
        let request = try #require(transport.requests.first)
        #expect(request.url.path == "/rest/v1/rpc/member_scheduled_workouts")
        let body = try json(request)
        #expect(body["p_from"] as? String == "2026-12-20" && body["p_to"] as? String == "2027-01-03")
    }

    @Test func aNullAnswerIsAnEmptyCalendar() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: "null")
        #expect(try await make(transport).scheduledWorkouts(from: "a", to: "b").isEmpty)
    }

    @Test func completesAnEntryWithTheServersArgumentNames() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: "true")
        let marked = try await make(transport).completeCalendarEntry(entryId: "e1", runId: "r1")
        #expect(marked)
        let request = try #require(transport.requests.first)
        #expect(request.url.path == "/rest/v1/rpc/member_complete_calendar_entry")
        let body = try json(request)
        #expect(body["p_entry_id"] as? String == "e1" && body["p_run_id"] as? String == "r1")
    }

    @Test func falseMeansNotMarked() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: "false")
        #expect(try await make(transport).completeCalendarEntry(entryId: "e1", runId: "r1") == false)
    }
}
