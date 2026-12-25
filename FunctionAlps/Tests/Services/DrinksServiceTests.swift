import Foundation
import Testing
@testable import FunctionAlps

@MainActor
@Suite("DrinksService: one shared copy of the days")
struct DrinksServiceTests {
    private let now = PlanLogic.date(from: "2026-12-23") ?? .distantPast   // noon, on the phone's clock

    private func make(_ transport: any HTTPTransport) -> DrinksService {
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: transport), store: InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture)))
        let requester = AuthorizedRequester(sessions: sessions, transport: transport)
        let backend = SupabaseBackend(rest: PostgRESTClient(environment: Fixtures.environment, requester: requester),
                                      functions: EdgeFunctionClient(environment: Fixtures.environment, requester: requester),
                                      storage: StorageClient(environment: Fixtures.environment, requester: requester))
        let now = self.now
        return DrinksService(backend: backend, auth: AuthService(sessions: sessions, state: AppState()), defaults: UserDefaults(suiteName: "drinks.service") ?? .standard, now: { now })
    }

    /// Answers by the name of the call, whatever the order.
    private func script(_ transport: MockTransport, _ answers: [String: String], times: Int = 12) {
        for _ in 0..<times {
            transport.enqueue { request in
                guard let json = answers[request.url.lastPathComponent] else { return HTTPResponse(status: 404, headers: [:], body: Data("{}".utf8)) }
                return HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: Data(json.utf8))
            }
        }
    }

    private func day(_ key: String, _ ids: [String]) -> String {
        let drinks = ids.map { #"{"id":"\#($0)","key":"espresso","name_en":"Espresso","name_fr":"Expresso","group":"coffee","ml":40,"taken_at":"2026-12-23T07:30:00+00:00","caffeine_mg":80}"# }
        return #"{"day":"\#(key)","drinks":[\#(drinks.joined(separator: ","))],"total_ml":\#(ids.count * 40),"water_ml":0,"caffeine_mg":\#(ids.count * 80),"sugar_g":0,"alcohol_g":0,"caffeine_unknown":0}"#
    }

    private let list = #"[{"key":"espresso","grp":"coffee","name_en":"Espresso","name_fr":"Expresso","sizes":[{"key":"shot","ml":40},{"key":"double","ml":80,"servings":2}]}]"#

    @Test("Loads the day, adds with one tap, and takes it back")
    func addAndUndo() async throws {
        let transport = MockTransport()
        script(transport, ["member_drinks": day("2026-12-23", ["a"]), "drink_catalogue": list, "member_drink_favourites": "[]",
                           "member_drinks_add": day("2026-12-23", ["a", "b"]), "member_drink_remove": day("2026-12-23", ["a"])])
        let service = make(transport)
        await service.load()
        #expect(service.phase == .loaded && service.today?.drinks.map(\.id) == ["a"])
        #expect(service.caffeineTimes.map(\.mg) == [80])
        let usual = try #require(service.quick.first)
        #expect(usual == DrinkFavourite(key: "espresso", ml: 40))
        await service.add(usual)
        #expect(service.today?.drinks.count == 2 && service.justAdded.map(\.id) == ["b"] && service.adding == nil)
        await service.undo()
        #expect(service.today?.drinks.map(\.id) == ["a"] && service.justAdded.isEmpty)
    }

    @Test("Two at once: both are the ones just added, and undo takes both back")
    func several() async throws {
        let transport = MockTransport()
        script(transport, ["member_drinks": day("2026-12-23", ["a"]), "drink_catalogue": list, "member_drink_favourites": "[]"], times: 3)
        let service = make(transport)
        await service.load()
        script(transport, ["member_drinks_add": day("2026-12-23", ["b", "a", "c"]), "member_drink_favourites": "[]"], times: 2)
        #expect(await service.add([DrinkDraft(key: "espresso", ml: 40), DrinkDraft(key: "espresso", ml: 40)], day: "2026-12-23"))
        #expect(service.justAdded.map(\.id) == ["b", "c"])
        script(transport, ["member_drink_remove": day("2026-12-23", ["b", "a"]), "member_drink_favourites": "[]"], times: 2)
        script(transport, ["member_drink_remove": day("2026-12-23", ["a"]), "member_drink_favourites": "[]"], times: 2)
        await service.undo()
        #expect(service.today?.drinks.map(\.id) == ["a"] && service.justAdded.isEmpty)
    }

    @Test("Moved to yesterday, it leaves today")
    func move() async throws {
        let transport = MockTransport()
        script(transport, ["member_drinks": day("2026-12-23", ["a"]), "drink_catalogue": list, "member_drink_favourites": "[]"], times: 3)
        let service = make(transport)
        await service.load()
        let drink = try #require(service.today?.drinks.first)
        script(transport, ["member_drink_change": day("2026-12-22", ["a"]), "member_drinks": day("2026-12-23", []), "member_drink_favourites": "[]"])
        #expect(await service.update(drink, ml: 40, at: drink.takenAt, day: "2026-12-23", to: "2026-12-22"))
        #expect(service.today?.drinks.isEmpty == true && service.days["2026-12-22"]?.drinks.count == 1)
    }

    @Test("A database without drinks hides the card; another failure says so")
    func missing() async {
        let absent = MockTransport()
        script(absent, [:])
        let service = make(absent)
        await service.load()
        #expect(service.phase == .unavailable)
        let broken = MockTransport()
        for _ in 0..<6 { broken.enqueue(status: 500, json: "{}") }
        let other = make(broken)
        await other.load()
        if case .failed = other.phase {} else { Issue.record("expected a failure, got \(other.phase)") }
    }

    /// The day's read is slow and carries what was true when it was asked; everything else answers at once.
    private struct SlowDay: HTTPTransport {
        let answers: [String: String]

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            let name = request.url.lastPathComponent
            if name == "member_drinks" { try await Task.sleep(for: .milliseconds(150)) }
            return HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: Data((answers[name] ?? "[]").utf8))
        }
    }

    @Test("A coffee added while the day is still being read does not vanish when that read arrives")
    func olderRead() async {
        let service = make(SlowDay(answers: ["member_drinks": day("2026-12-23", ["a"]), "drink_catalogue": list, "member_drinks_add": day("2026-12-23", ["a", "b"])]))
        async let reading: Void = service.load()
        try? await Task.sleep(for: .milliseconds(40))
        #expect(await service.add([DrinkDraft(key: "espresso", ml: 40)], day: "2026-12-23"))
        #expect(service.today?.drinks.count == 2)
        await reading
        #expect(service.phase == .loaded && service.today?.drinks.map(\.id) == ["a", "b"])
    }

    @Test("Two quick taps are two drinks, counted at once, and undo takes the last one back")
    func quickTaps() async {
        let service = make(Counting(list: list))
        await service.load()
        let screen = DrinkPourModel(service: service, day: "2026-12-23", looks: .empty)
        screen.add()
        screen.add()
        #expect(screen.tally?.count == 2)
        for _ in 0..<100 where screen.saving { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(screen.added.map(\.id) == ["d1", "d2"] && screen.tally?.count == 2 && screen.service.today?.drinks.count == 2)
        await screen.undo()
        #expect(screen.added.map(\.id) == ["d1"] && screen.tally?.count == 1)
    }

    /// Holds one more drink after each add and one less after each remove.
    private final class Counting: HTTPTransport, @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0
        private let list: String

        init(list: String) { self.list = list }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            let name = request.url.lastPathComponent
            let now: Int = lock.withLock {
                if name == "member_drinks_add" { count += 1 }
                if name == "member_drink_remove" { count -= 1 }
                return count
            }
            if name == "member_drinks_add" { try await Task.sleep(for: .milliseconds(30)) }
            let drinks = (0..<now).map { #"{"id":"d\#($0 + 1)","key":"espresso","name_en":"Espresso","name_fr":"Expresso","group":"coffee","ml":40,"taken_at":"2026-12-23T07:30:00+00:00","caffeine_mg":80}"# }
            let day = #"{"day":"2026-12-23","drinks":[\#(drinks.joined(separator: ","))],"total_ml":0,"water_ml":0,"caffeine_mg":0,"sugar_g":0,"alcohol_g":0,"caffeine_unknown":0}"#
            let answer = name == "drink_catalogue" ? list : (name == "member_drink_favourites" ? "[]" : day)
            return HTTPResponse(status: 200, headers: ["Content-Type": "application/json"], body: Data(answer.utf8))
        }
    }
}
