import Foundation
import Testing
@testable import FunctionAlps

@Suite("SupabaseBackend — member_training_session · member_log_training_run")
struct TrainingBackendTests {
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

    @Test func readsTheSessionThroughTheRPC() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: TrainingLogicTests.sessionJSON)
        let session = try #require(try await make(transport).trainingSession(id: "5a1e0000-0000-4000-8000-000000000001"))
        #expect(session.blocks.count == 2)
        let request = try #require(transport.requests.first)
        #expect(request.url.path == "/rest/v1/rpc/member_training_session")
        #expect(try json(request)["p_session_id"] as? String == "5a1e0000-0000-4000-8000-000000000001")
    }

    @Test func aNullAnswerIsNoSession() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: "null")
        #expect(try await make(transport).trainingSession(id: "x") == nil)
    }

    @Test func logsARunWithTheServersArgumentNames() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: #""9d2c0000-0000-4000-8000-000000000009""#)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let id = try await make(transport).logTrainingRun(
            TrainingRunWrite(sessionId: "s-1", startedAt: start, completedAt: nil, blocksDone: 2, rpe: 7, enjoyment: nil, comment: "ok"))
        #expect(id == "9d2c0000-0000-4000-8000-000000000009")
        let request = try #require(transport.requests.first)
        #expect(request.url.path == "/rest/v1/rpc/member_log_training_run")
        let body = try json(request)
        #expect(body["p_session_id"] as? String == "s-1" && body["p_blocks_done"] as? Int == 2 && body["p_rpe"] as? Int == 7)
        #expect(body["p_comment"] as? String == "ok" && body["p_started_at"] is String)
        #expect(body["p_completed_at"] == nil && body["p_enjoyment"] == nil)
    }

    @Test func aRefusedRunThrows() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 403, json: #"{"message":"member_log_training_run: session not available"}"#)
        await #expect(throws: (any Error).self) {
            _ = try await make(transport).logTrainingRun(TrainingRunWrite(sessionId: "s", startedAt: Date(), completedAt: nil, blocksDone: 0, rpe: nil, enjoyment: nil, comment: ""))
        }
    }

    @Test func habitPlanSelectNamesTheTrainingColumn() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: "[]")   // no active plan
        transport.enqueue(status: 200, json: #"[{"id":"h","care_plan_item_id":null,"title":"T","description":null,"frequency_rule":null,"status":"active","source":"prescribed","pillar":null,"slot":null,"appears_after_habit_id":null,"easy_title":null,"easy_description":null,"rev_title":null,"rev_description":null,"created_at":"2026-12-01T00:00:00Z","training_session_id":"s-9"}]"#)
        transport.enqueue(status: 200, json: "[]")
        let plan = try await make(transport).habitPlan(patientId: "p", day: "2026-12-15", since: "2026-10-01")
        #expect(plan.habits.first?.linkedTrainingSessionId == "s-9")
        #expect(TrainingLogic.habit(for: "S-9", in: plan)?.id == "h")
        #expect(transport.requests[1].url.query?.contains("training_session_id") == true)
    }
}
