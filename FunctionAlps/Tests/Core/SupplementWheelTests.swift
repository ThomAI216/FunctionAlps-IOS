import Foundation
import Testing
@testable import FunctionAlps

private let coffee = SupplementEffect(kind: .felt, starts: 20, peaks: 45, ends: 300, label: "Caffeine")

private func taken(_ id: String, _ at: String, _ ticked: Bool = true, moment: SupplementMoment = .morning, effect: SupplementEffect? = nil) -> SupplementTaken {
    SupplementTaken(supplementId: id, name: id, moment: moment, at: at, ticked: ticked, effect: effect)
}

private func layer(_ list: [SupplementTaken], now: Int = 23 * 60) -> DialSupplements { DialSupplements(SupplementDay(day: "2026-12-23", taken: list), now: now) }

@Suite("Supplements on the wheel: reading the day")
struct SupplementDayTests {
    private func read(_ json: String) throws -> SupplementDay { try JSON.decode(SupplementDay.self, from: Data(json.utf8)) }

    @Test("The server's shape, and an odd line that costs only itself")
    func lenient() throws {
        let day = try read(#"""
        {"day":"2026-12-23","new":1,"taken":[
          {"id":"own:1","name":"Coffee pill","moment":"morning","at":"08:00","ticked":true,"effect":{"kind":"felt","starts":20,"peaks":45.0,"ends":300,"ends_floor":true,"label":"Caffeine","words":"  ","empty_stomach":true,"caution":"Not late."}},
          {"id":"p2","name":"Vitamin D","moment":"noon","at":null,"ticked":false,"effect":{"kind":"builds","words":"Over weeks."}},
          {"id":"p3","name":"Later","moment":"never","at":"07:00","ticked":"yes","effect":{"kind":"magic"}},
          {"name":"No id"}, 7]}
        """#)
        #expect(day.taken.map(\.supplementId) == ["own:1", "p2", "p3"])
        #expect(day.taken[0].id == "own:1.morning")
        #expect(day.taken[0].minute == 480)
        #expect(day.taken[0].effect?.course == .init(starts: 20, peaks: 45, ends: 300, endsFloor: true))
        #expect(day.taken[0].effect?.emptyStomach == true)
        #expect(day.taken[0].effect?.caution == "Not late.")
        #expect(day.taken[0].effect?.words == nil)
        #expect(day.taken[1].minute == nil)
        #expect(day.taken[1].effect?.kind == .builds)
        #expect(day.taken[1].effect?.emptyStomach == nil)
        #expect(day.taken[1].effect?.caution == nil)
        #expect(day.taken[2].effect == nil)
        #expect(day.taken[2].moment == .day)
        #expect(!day.taken[2].ticked)
        #expect(try read("{}").taken.isEmpty)
    }

    @Test("Times that make no sense draw and say nothing")
    func nonsense() {
        #expect(SupplementEffect(kind: .felt, starts: 60, peaks: 30, ends: 200).course == nil)
        #expect(SupplementEffect(kind: .felt, starts: 20, ends: 300).course == nil)
        #expect(SupplementEffect(kind: .felt, peaks: 45, ends: 30).course == nil)
        #expect(SupplementEffect(kind: .felt, starts: 0, peaks: 10, ends: 1440).course == nil)
        #expect(SupplementEffect(kind: .builds, starts: 20, peaks: 45, ends: 300).course == nil)
        #expect(SupplementEffectWords.effect(taken("X", "08:00", effect: SupplementEffect(kind: .felt, starts: 20))) == nil)
    }
}

@Suite("Supplements on the wheel: the lights")
struct DialSupplementsTests {
    @Test("A light over midnight is one light")
    func midnight() throws {
        let wheel = layer([taken("Late", "22:30", moment: .bedtime, effect: coffee)])
        let item = try #require(wheel.items.first)
        let whole = DialLight.reach(0, minute: item.minute, course: try #require(item.course))
        #expect(whole.from == 1370)
        #expect(whole.to == 1650)
    }

    @Test("It rises to the strongest time and fades: every stronger part lies inside the weaker one")
    func shape() throws {
        let item = try #require(layer([taken("A", "08:00", effect: coffee)]).items.first)
        let course = try #require(item.course)
        let steps = (0...10).map { DialLight.reach(Double($0) / 10, minute: item.minute, course: course) }
        for (outer, inner) in zip(steps, steps.dropFirst()) {
            #expect(inner.from >= outer.from)
            #expect(inner.to <= outer.to)
        }
        #expect(abs(steps[10].from - 525) < 0.001)
        #expect(abs(steps[10].to - 525) < 0.001)
    }

    @Test("Without a start it fades in from when it is taken; without an end it fades over a short while")
    func missingEnds() throws {
        let peakOnly = try #require(SupplementEffect(kind: .felt, peaks: 50).course)
        #expect(peakOnly.from == 0)
        #expect(peakOnly.to == 140)
        // Never round the ring into itself.
        #expect(SupplementEffect(kind: .felt, peaks: 1400).course?.to == 1410)
    }

    @Test("An end that is only the longest time tested: still light there, faded after it, and said as at least")
    func floor() throws {
        let floor = SupplementEffect(kind: .felt, peaks: 45, ends: 300, endsFloor: true)
        #expect(floor.course?.to == 390)
        #expect(SupplementEffect(kind: .felt, peaks: 45, ends: 1430, endsFloor: true).course?.to == 1430)
        #expect(SupplementEffect(kind: .felt, peaks: 45, endsFloor: true).course?.endsFloor == false)
        #expect(try JSON.decode(SupplementEffect.self, from: Data(#"{"kind":"felt","peaks":45,"ends":300}"#.utf8)).course?.endsFloor == false)
        let item = taken("Caffeine", "08:00", effect: floor)
        // A faint light still reaches past the end itself.
        #expect(DialLight.reach(0.1, minute: 480, course: try #require(floor.course)).to > 780)
        #expect(SupplementEffectWords.effect(item) == "Strongest around 08:45, acts at least until 13:00")
        #expect(SupplementEffectWords.times(item).map(SupplementEffectWords.short) == ["strongest about 08:45", "at least until 13:00"])
        #expect(SupplementEffectWords.times(taken("Caffeine", "08:14", effect: floor))?.to == "13:00")
        // The bank's own caffeine row, as the server sends it.
        let row = try JSON.decode(SupplementEffect.self, from: Data(#"{"key":"caffeine","kind":"felt","peaks":100,"ends":360,"ends_floor":true,"label":"Caffeine","words":"x"}"#.utf8))
        #expect(row.key == "caffeine")
        #expect(row.course?.from == 0)
        #expect(row.course?.to == 450)
        #expect(SupplementEffectWords.effect(taken("Pre", "08:00", effect: row)) == "Caffeine: strongest around 09:40, acts at least until 14:00")
        let both = taken("Caffeine", "08:00", effect: SupplementEffect(kind: .felt, starts: 20, peaks: 45, ends: 300, endsFloor: true))
        #expect(SupplementEffectWords.effect(both) == "Acts from about 08:20, at least until 13:00, strongest around 08:45")
    }

    @Test("Not ticked and its time gone: a sign, and no light that says it acts")
    func missed() {
        let list = [taken("A", "08:00", false, effect: coffee)]
        #expect(layer(list, now: 7 * 60).items.first?.course != nil)
        #expect(layer(list, now: 9 * 60).items.first?.course == nil)
        #expect(layer(list, now: 9 * 60).marks.count == 1)
        // A bedtime after midnight is still ahead in the evening.
        #expect(layer([taken("B", "00:15", false, moment: .bedtime, effect: coffee)], now: 22 * 60).items.first?.course != nil)
    }

    @Test("Taken together: one sign with a count; ticked and not, or a bean and a capsule, never share one")
    func marks() {
        let wheel = layer([taken("A", "08:00"), taken("B", "08:10"), taken("C", "08:05", false), taken("Coffee", "08:00"), taken("D", "12:30"), taken("E", "")])
        #expect(wheel.marks.map(\.ids) == [["A.morning", "B.morning"], ["Coffee.morning"], ["C.morning"], ["D.morning"]])
        #expect(wheel.marks.map(\.sign) == [.capsule, .bean, .capsule, .capsule])
        #expect(wheel.items.count == 5)
        #expect(wheel.tickedCount == 4)
        // Side by side, never on top of each other.
        let places = wheel.places(track: 150, width: 17)
        #expect(zip(places, places.dropFirst()).allSatisfy { abs($1 - $0) > 25 })
        #expect(DialSupplements.empty.places(track: 150, width: 17).isEmpty)
    }

    @Test("A finger means the sign beside it; a tap goes through what stands together, then lets go")
    func touch() {
        let wheel = layer([taken("Coffee", "08:00", effect: coffee), taken("B", "08:00")])
        #expect(wheel.hits(475) == ["Coffee.morning", "B.morning"])
        #expect(wheel.hits(660).isEmpty)
        #expect(wheel.tapped(480, chosen: nil) == "Coffee.morning")
        #expect(wheel.tapped(480, chosen: "Coffee.morning") == "B.morning")
        #expect(wheel.tapped(480, chosen: "B.morning") == nil)
        #expect(wheel.tapped(1000, chosen: "B.morning") == nil)
        #expect(layer([taken("A", "23:50")]).hits(10) == ["A.morning"])
        #expect(DialSupplements.empty.hits(480).isEmpty)
    }

    @Test("A bean for caffeine and cacao, a drop for a drink, a capsule for the rest")
    func signs() {
        func sign(_ name: String, _ key: String? = nil, label: String? = nil) -> SupplementSign {
            SupplementSign.of(taken(name, "08:00", effect: key == nil && label == nil ? nil : SupplementEffect(kind: .felt, key: key, peaks: 50, label: label)))
        }
        #expect(sign("Pre", "caffeine") == .bean)
        #expect(sign("Pre", label: "Caféine") == .bean)
        #expect(sign("Café du matin") == .bean)
        #expect(sign("Theobromine") == .bean)
        #expect(sign("Magnesium", "magnesium") == .capsule)
        #expect(sign("Coffee flavoured collagen", "collagen") == .capsule)
        #expect(sign("Caffeine free complex") == .capsule)
        #expect(sign("Salts", "electrolytes") == .drop)
        #expect(sign("Magnesium drink", "magnesium") == .drop)
        #expect(sign("L-theanine") == .capsule)
        #expect(sign("Vitamin D3") == .capsule)
    }

    @Test("In words: rounded clock times, the compound named only when the product does not say it")
    func words() {
        let item = taken("Caffeine", "08:02", effect: coffee)
        #expect(SupplementEffectWords.times(item) == .init(from: "08:20", peak: "08:45", to: "13:00"))
        #expect(SupplementEffectWords.effect(item) == "Acts from about 08:20 to about 13:00, strongest around 08:45")
        #expect(SupplementEffectWords.effect(taken("Pre", "08:00", effect: coffee))?.hasPrefix("Caffeine: acts from about 08:20") == true)
        // What no source gives is not said, whatever is drawn.
        let peak = taken("Taurine", "08:00", effect: SupplementEffect(kind: .felt, peaks: 90))
        #expect(SupplementEffectWords.effect(peak) == "Strongest around 09:30")
        #expect(SupplementEffectWords.times(peak).map(SupplementEffectWords.short) == ["strongest about 09:30"])
        #expect(SupplementEffectWords.effect(taken("Y", "08:00", effect: SupplementEffect(kind: .felt, starts: 10, peaks: 50))) == "Acts from about 08:10, strongest around 08:50")
        #expect(SupplementEffectWords.effect(taken("Z", "08:00", effect: SupplementEffect(kind: .felt, peaks: 100, ends: 360))) == "Strongest around 09:40, until about 14:00")
        #expect(SupplementEffectWords.times(taken("X", "22:30", effect: coffee))?.to == "03:30")
        #expect(SupplementEffectWords.effect(taken("D", "08:00", effect: .init(kind: .builds))) == "Builds up over weeks")
        #expect(SupplementEffectWords.effect(taken("S", "08:00", effect: .init(kind: .steady))) == nil)
        #expect(SupplementEffectWords.effect(taken("N", "08:00")) == nil)
        #expect(SupplementEffectWords.taken(taken("N", "12:30", false)) == "Usually at 12:30")
    }
}

@Suite("Supplements on Home: when the card is there")
struct SupplementDueTests {
    private func row(_ id: String, _ moment: SupplementMoment, _ taken: Bool = false) -> SupplementLogic.Row {
        SupplementLogic.Row(supplementId: id, name: id, dose: nil, moment: moment, taken: taken, isCurrent: false)
    }

    private func card(_ rows: [SupplementLogic.Row], _ now: Int, day: SupplementDay? = nil, kept: Set<String> = []) -> SupplementDue.Card? {
        SupplementDue.card(rows, day: day, times: SupplementTimes(), now: now, kept: kept)
    }

    @Test("From an hour before its time until it is ticked")
    func near() {
        let rows = [row("D", .morning), row("M", .bedtime)]
        #expect(card(rows, 6 * 60 + 59) == nil)
        #expect(card(rows, 7 * 60)?.rows.map(\.supplementId) == ["D"])
        #expect(card(rows, 7 * 60)?.minute == 480)
        #expect(card(rows, 14 * 60)?.moment == .morning)
        #expect(card([row("D", .morning, true), row("M", .bedtime)], 14 * 60) == nil)
        #expect(card([], 14 * 60) == nil)
    }

    @Test("It speaks of the latest moment and keeps the earlier open ones, in the order of the day")
    func late() {
        let now = card([row("O", .noon), row("D", .morning), row("M", .bedtime)], 12 * 60)
        #expect(now?.moment == .noon)
        #expect(now?.rows.map(\.supplementId) == ["D", "O"])
    }

    @Test("Ticked on the card: the row stays, then the card is done; not kept, it is gone")
    func done() {
        let rows = [row("D", .morning, true), row("O", .morning, true)]
        let kept: Set<String> = ["D.morning", "O.morning"]
        #expect(card(rows, 8 * 60, kept: kept)?.isDone == true)
        #expect(card(rows, 8 * 60) == nil)
        #expect(card([row("D", .morning, true), row("O", .morning)], 8 * 60, kept: ["D.morning"])?.open.map(\.supplementId) == ["O"])
        // A new day: what was kept yesterday is open again and waits for its time.
        #expect(card([row("D", .morning)], 10, kept: kept) == nil)
    }

    @Test("The member's usual time wins over the reminder's; a bedtime after midnight does not start at midnight")
    func times() {
        let day = SupplementDay(day: "2026-12-23", taken: [taken("D", "06:30", false), taken("M", "00:15", false, moment: .bedtime)])
        #expect(card([row("D", .morning)], 5 * 60 + 30, day: day)?.minute == 390)
        #expect(card([row("M", .bedtime)], 9 * 60, day: day) == nil)
        #expect(card([row("M", .bedtime)], 23 * 60 + 20, day: day)?.minute == 15)
    }
}

@Suite("Supplements on the wheel: the service")
@MainActor
struct SupplementDayServiceTests {
    private func make(_ answers: [String: (Int, String)]) -> (SupplementService, MockTransport) {
        let transport = MockTransport(Array(repeating: { @Sendable request in
            let answer = answers[request.url.lastPathComponent] ?? (200, "[]")
            return HTTPResponse(status: answer.0, headers: ["Content-Type": "application/json"], body: Data(answer.1.utf8))
        }, count: 30))
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: transport),
                                      store: InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture)))
        let requester = AuthorizedRequester(sessions: sessions, transport: transport)
        let backend = SupabaseBackend(rest: PostgRESTClient(environment: Fixtures.environment, requester: requester),
                                      functions: EdgeFunctionClient(environment: Fixtures.environment, requester: requester),
                                      storage: StorageClient(environment: Fixtures.environment, requester: requester))
        let service = SupplementService(backend: backend, auth: AuthService(sessions: sessions, state: AppState()), notifications: NotificationService(backend: backend))
        return (service, transport)
    }

    private func reads(_ transport: MockTransport) -> Int { transport.requests.filter { $0.url.lastPathComponent == "member_supplement_day" }.count }

    @Test("One read however many ask, one more after a tick, nothing left after signing out")
    func cache() async {
        let (service, transport) = make([
            "member_supplement_day": (200, #"{"day":"x","taken":[{"id":"own:1","name":"A","moment":"morning","at":"08:00","ticked":false}]}"#),
            "member_own_supplements": (200, #"[{"id":"own:1","name":"A","moments":["morning"],"due_today":true,"status":"active","today":[]}]"#),
        ])
        await service.load()
        await service.loadDay()
        await service.loadDay()
        #expect(reads(transport) == 1)
        #expect(service.today?.taken.count == 1)
        await service.setTaken(true, supplementId: "own:1", moment: .morning)
        await service.loadDay()
        #expect(reads(transport) == 2)
        service.reset()
        #expect(service.today == nil)
    }

    @Test("A failed read says so and is asked again")
    func fails() async {
        let (service, transport) = make(["member_supplement_day": (404, #"{"message":"no function"}"#)])
        await service.loadDay()
        #expect(service.dayFailed)
        #expect(service.today == nil)
        await service.loadDay()
        #expect(reads(transport) == 2)
    }
}
