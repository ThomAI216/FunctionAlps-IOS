import Foundation
import Testing
@testable import FunctionAlps

@Suite("The entrance of the private beta")
struct EntranceTests {
    private static func memory() -> EntranceMemory { EntranceMemory(defaults: UserDefaults(suiteName: "entrance-" + UUID().uuidString)!) }

    private func service(_ transport: MockTransport, memory: EntranceMemory) -> EntranceService {
        let store = InMemorySessionStore(session: Fixtures.session(expiresAt: Date().addingTimeInterval(3600)))
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: transport), store: store)
        let requester = AuthorizedRequester(sessions: sessions, transport: transport)
        let backend = SupabaseBackend(rest: PostgRESTClient(environment: Fixtures.environment, requester: requester),
                                      functions: EdgeFunctionClient(environment: Fixtures.environment, requester: requester),
                                      storage: StorageClient(environment: Fixtures.environment, requester: requester))
        return EntranceService(client: EntranceClient(environment: Fixtures.environment, transport: transport), backend: backend, memory: memory)
    }

    @Test("A good code waits on the phone; a wrong one says why and leaves nothing")
    func checking() async throws {
        let transport = MockTransport(), memory = Self.memory()
        let door = service(transport, memory: memory)
        transport.enqueue(status: 200, json: #"{"ok":false,"reason":"unknown"}"#)
        #expect(try await door.check("nope").refusal == .unknown)
        #expect(memory.code == nil)
        transport.enqueue(status: 200, json: #"{"ok":true,"group":"family"}"#)
        #expect(try await door.check(" maman -27 ").ok)
        #expect(memory.code == "MAMAN-27")
        let sent = transport.requests.last
        #expect(sent?.url.path().hasSuffix("/rest/v1/rpc/app_code_check") == true)
        #expect(String(decoding: sent?.body ?? Data(), as: UTF8.self) == #"{"p_code":"MAMAN-27"}"#)
        #expect(sent?.headers["Authorization"] == nil)
    }

    @Test("The waiting code is used once the member is known, and only once")
    func passing() async {
        let transport = MockTransport(), memory = Self.memory()
        memory.keep(code: "BETA")
        transport.enqueue(status: 200, json: #"{"ok":true,"group":"beta"}"#)
        transport.enqueue(status: 200, json: #"{"state":"open","group":"beta"}"#)
        #expect(await service(transport, memory: memory).pass(userId: "u1", onboarded: false) == .open)
        #expect(memory.code == nil && memory.knows("u1"))
        #expect(transport.requests.map { $0.url.lastPathComponent } == ["member_redeem_code", "member_app_entry"])
    }

    @Test("A new account without a code is asked for one, with the reason when its code was refused")
    func asked() async {
        let transport = MockTransport(), memory = Self.memory()
        memory.keep(code: "BETA")
        transport.enqueue(status: 200, json: #"{"ok":false,"reason":"full"}"#)
        transport.enqueue(status: 200, json: #"{"state":"code","group":null}"#)
        #expect(await service(transport, memory: memory).pass(userId: "u1", onboarded: false) == .needsCode(.full))
        #expect(!memory.knows("u1"))
    }

    @Test("Without an answer, whoever was in stays in, and somebody new waits; the code is kept")
    func unreachable() async {
        let memory = Self.memory()
        memory.keep(code: "BETA")
        #expect(await service(MockTransport(), memory: memory).pass(userId: "new", onboarded: false) == .unreachable)
        #expect(memory.code == "BETA")
        #expect(await service(MockTransport(), memory: memory).pass(userId: "old", onboarded: true) == .open)
        memory.remember("u2")
        #expect(await service(MockTransport(), memory: memory).pass(userId: "u2", onboarded: false) == .open)
    }

    @Test("A reason this build does not know reads as an unknown code")
    func laterReason() { #expect(AccessCodeAnswer(ok: false, reason: "later").refusal == .unknown) }
}

@Suite("The discovery")
struct DiscoveryTests {
    @Test("Three goals at most, and a second touch takes one away")
    func goals() {
        var goals: [String] = []
        for goal in DiscoveryLogic.goals.prefix(4) { goals = DiscoveryLogic.toggled(goal, in: goals) }
        #expect(goals == ["energy", "sleep", "stress"])
        #expect(DiscoveryLogic.toggled("sleep", in: goals) == ["energy", "stress"])
    }

    @Test("Nothing goes on with a figure missing or impossible")
    func figures() {
        var draft = DiscoveryDraft(age: "42", height: "172", weight: "68")
        #expect(DiscoveryLogic.canGoOn(.body, draft))
        draft.weight = ""
        #expect(!DiscoveryLogic.canGoOn(.body, draft))
        draft.weight = "68"
        draft.age = "12"
        #expect(!DiscoveryLogic.canGoOn(.body, draft))
        #expect(!DiscoveryLogic.canGoOn(.sex, draft) && !DiscoveryLogic.canGoOn(.goals, draft))
    }

    @Test("The answers are day 1's own, and only what was said")
    func answers() {
        let said = DiscoveryLogic.answers(DiscoveryDraft(week: "shift", goals: ["lose_weight"], wake: "06:30"))
        #expect(said == ["wake_time_workdays": .string("06:30"), "work_schedule_type": .string("shift"), "primary_goals": .array([.string("lose_weight")])])
        #expect(DiscoveryLogic.answers(DiscoveryDraft()) == ["wake_time_workdays": .string("07:00")])
    }

    @Test("A stand-in is never said as a name")
    func names() {
        #expect(DiscoveryLogic.firstName("Anne Martin") == "Anne")
        #expect(DiscoveryLogic.firstName("Member") == nil && DiscoveryLogic.firstName("anne@mail.ch") == nil && DiscoveryLogic.firstName(nil) == nil)
    }
}

@Suite("The woven Orbi")
struct OrbiWeaveTests {
    @Test("Every thread crosses the thirteen others twice, over and under in turn")
    func alternates() {
        #expect(OrbiWeaveMath.threads.count == 14)
        for thread in OrbiWeaveMath.threads {
            #expect(thread.crossings.count == 26)
            for (k, crossing) in thread.crossings.enumerated() { #expect(crossing.over != thread.crossings[(k + 1) % 26].over) }
        }
    }

    @Test("Where one passes over, the other passes under")
    func agree() {
        for (i, a) in OrbiWeaveMath.threads.enumerated() {
            for b in OrbiWeaveMath.threads.dropFirst(i + 1) {
                let p = OrbiWeaveMath.unit(OrbiWeaveMath.cross(a.axis, b.axis))
                #expect(height(a, at: p) * height(b, at: p) < 0)
            }
        }
    }

    private func height(_ thread: OrbiWeaveMath.Thread, at p: SIMD3<Double>) -> Double {
        let near = thread.points.indices.max { OrbiWeaveMath.dot(thread.points[$0], p) < OrbiWeaveMath.dot(thread.points[$1], p) }!
        return thread.lift[near]
    }

    @Test("No three threads meet in a point, so the weave can always be read")
    func apart() {
        let axes = OrbiWeaveMath.axes
        for i in axes.indices {
            for j in axes.indices.dropFirst(i + 1) {
                let p = OrbiWeaveMath.unit(OrbiWeaveMath.cross(axes[i], axes[j]))
                for k in axes.indices where k != i && k != j { #expect(abs(OrbiWeaveMath.dot(axes[k], p)) > 0.05) }
            }
        }
    }

    @Test("Nothing woven draws no thread; a thread on its way has one end; all fourteen have none")
    func pieces() {
        func drawn(_ woven: Double) -> [OrbiWeaveMath.Piece] { OrbiWeaveMath.pieces(at: 3, share: { OrbiWeaveMath.share($0, of: woven) }) }
        #expect(drawn(0).isEmpty)
        #expect(drawn(0.4).filter(\.tip).count == 1 && Set(drawn(0.4).map(\.thread)) == [0])
        #expect(Set(drawn(14).map(\.thread)).count == 14 && !drawn(14).contains(where: \.tip))
    }

    @Test("On its own it weaves, holds and comes undone")
    func alone() {
        #expect(OrbiWeave.alone(0) == 0 && OrbiWeave.alone(8) == 7 && OrbiWeave.alone(18) == 14 && OrbiWeave.alone(24) == 7)
    }
}
