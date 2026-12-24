import Foundation
import Testing
@testable import FunctionAlps

/// Drinks: the drawing's sums, the marks for a dial, the search, sizes and times.
@Suite("Drinks")
struct DrinkLogicTests {
    private static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich") ?? .gmt
        return c
    }

    private let calendar = DrinkLogicTests.calendar

    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 23) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)) ?? .distantPast
    }

    private func drink(_ id: String, _ time: Date, ml: Int = 200, caffeine: Double? = nil) -> Drink {
        Drink(id: id, key: "x", label: nil, nameEn: "X", nameFr: "X", group: "coffee", ml: ml, takenAt: time, caffeineMg: caffeine, sugarG: nil, alcoholG: nil)
    }

    private func kind(_ key: String, _ grp: String, _ en: String, _ fr: String, ml: Int = 200) -> DrinkKind {
        DrinkKind(key: key, grp: grp, nameEn: en, nameFr: fr, sizes: [DrinkSize(key: "cup", ml: ml)])
    }

    private var catalogue: [DrinkKind] {
        [kind("water", "water", "Water", "Eau", ml: 250), kind("espresso", "coffee", "Espresso", "Expresso", ml: 40), kind("cafe_creme", "coffee", "Café crème", "Café crème"),
         kind("black_tea", "tea", "Black tea", "Thé noir"), kind("cappuccino", "coffee", "Cappuccino", "Cappuccino")]
    }

    @Test("The level is flat before the first drink, rises with each, and never leaves the drawing")
    func level() {
        let points = [DrinkPoint(minute: 480, ml: 250, caffeineMg: 0), DrinkPoint(minute: 780, ml: 500, caffeineMg: 0)]
        #expect(DrinkLogic.level(points, at: DrinkLogic.place(360)) == 0)
        let morning = DrinkLogic.level(points, at: DrinkLogic.place(600))
        let evening = DrinkLogic.level(points, at: DrinkLogic.place(1200))
        #expect(abs(morning - 250 / DrinkLogic.scaleMl) < 0.0001 && abs(evening - 750 / DrinkLogic.scaleMl) < 0.0001)
        let much = [DrinkPoint(minute: 600, ml: 3000, caffeineMg: 0), DrinkPoint(minute: 700, ml: 3000, caffeineMg: 0)]
        #expect(DrinkLogic.level(much, at: 1) < 1)
        #expect(DrinkLogic.level([], at: 1) == 0)
        #expect(DrinkLogic.place(60) == 0 && DrinkLogic.place(1440) == 1)
    }

    @Test("A drink noted now stands in the drawing now, not half an hour later")
    func levelNow() {
        let points = [DrinkPoint(minute: 480, ml: 250, caffeineMg: 0), DrinkPoint(minute: 780, ml: 500, caffeineMg: 0)]
        #expect(abs(DrinkLogic.level(points, at: DrinkLogic.place(780)) - 750 / DrinkLogic.scaleMl) < 0.0001)
        #expect(abs(DrinkLogic.level(points, at: DrinkLogic.place(740)) - 250 / DrinkLogic.scaleMl) < 0.0001)
    }

    @Test("The day in a few figures: decafs are no coffees, and what is not there is left out")
    func sums() {
        func one(_ group: String, _ mg: Double) -> Drink {
            Drink(id: group + String(mg), key: "x", label: nil, nameEn: "X", nameFr: "X", group: group, ml: 200, takenAt: at(9), caffeineMg: mg, sugarG: nil, alcoholG: nil)
        }
        func day(_ drinks: [Drink], water: Int, mg: Double) -> DrinkDay {
            DrinkDay(day: "2026-12-23", drinks: drinks, totalMl: 0, waterMl: water, caffeineMg: mg, sugarG: 0, alcoholG: 0, caffeineUnknown: 0)
        }
        let sums = DrinkLogic.sums(day([one("coffee", 80), one("coffee", 2), one("tea", 45), one("tea", 0), one("mate", 40)], water: 750, mg: 167))
        #expect(sums == DrinkLogic.Sums(coffees: 1, teas: 2, waterMl: 750, caffeineMg: 167))
        let words = DrinkWords.sums(sums)
        #expect(words.contains("2") && words.contains("750 ml") && words.split(separator: "·").count == 3)
        #expect(DrinkWords.sums(DrinkLogic.sums(day([one("juice", 0)], water: 0, mg: 0))).isEmpty)
    }

    @Test("Only drinks with caffeine are times for the dial, on the phone's clock")
    func times() {
        let times = DrinkLogic.caffeineTimes([drink("a", at(7, 30), caffeine: 80), drink("b", at(9), caffeine: 0), drink("c", at(10))], calendar: calendar)
        #expect(times.count == 1 && times.first?.minute == 450 && times.first?.mg == 80)
    }

    @Test("Marks stand on the dial's grid; two within a bar are one, and the strongest is full")
    func marks() {
        let marks = DrinkLogic.caffeineMarks([(minute: 450, mg: 80), (minute: 458, mg: 80), (minute: 800, mg: 40), (minute: 900, mg: 0), (minute: 1450, mg: 40)])
        #expect(marks == [CaffeineMark(minute: 0, mg: 40, weight: 0.25), CaffeineMark(minute: 450, mg: 160, weight: 1), CaffeineMark(minute: 795, mg: 40, weight: 0.25)])
        #expect(DrinkLogic.caffeineMarks([]).isEmpty)
        #expect(DrinkLogic.caffeineMarks([(minute: 450, mg: 80)], step: 0).isEmpty)
    }

    @Test("One tap offers their usual ones first, then the everyday ones, never one twice or one that is gone")
    func quick() {
        let start = DrinkLogic.quick([], catalogue: catalogue)
        #expect(start.map(\.key) == ["water", "espresso", "black_tea"] && start.first?.ml == 250)
        let mine = [DrinkFavourite(key: "espresso", ml: 80), DrinkFavourite(key: "gone", ml: 100), DrinkFavourite(key: nil, label: "Tonic", ml: 200)]
        #expect(DrinkLogic.quick(mine, catalogue: catalogue).map { $0.key ?? $0.label } == ["espresso", "Tonic", "water"])
        #expect(DrinkLogic.quick(mine, catalogue: []).count == 1)
    }

    @Test("Search takes both languages, no accents, the group's word, and looks past the open group")
    func search() {
        func keys(_ text: String, _ group: DrinkGroup? = nil) -> [String] {
            DrinkLogic.search(catalogue, text: text, group: group, groupName: { $0.rawValue }).map(\.key)
        }
        #expect(keys("creme") == ["cafe_creme"] && keys(" THE noir ") == ["black_tea"])
        #expect(keys("coffee") == ["espresso", "cafe_creme", "cappuccino"])
        #expect(keys("", .tea) == ["black_tea"] && keys("eau", .tea) == ["water"])
        #expect(keys("").count == 5 && keys("lava").isEmpty)
    }

    @Test("Plus and minus land on round amounts")
    func steps() {
        #expect(DrinkLogic.step(40, up: true) == 60 && DrinkLogic.step(40, up: false) == 20)
        #expect(DrinkLogic.step(25, up: true) == 40 && DrinkLogic.step(160, up: true) == 180)
        #expect(DrinkLogic.step(200, up: true) == 250 && DrinkLogic.step(200, up: false) == 180 && DrinkLogic.step(250, up: false) == 200)
        #expect(DrinkLogic.step(330, up: true) == 350 && DrinkLogic.step(330, up: false) == 300)
        #expect(DrinkLogic.step(3000, up: true) == 3000 && DrinkLogic.step(10, up: false) == 10)
    }

    @Test("The wheel holds every amount plus and minus reach, and the one it opens on")
    func wheel() {
        let wheel = DrinkLogic.wheel(with: 333)
        #expect(wheel.contains(333) && wheel.first == 10 && wheel.last == 3000 && wheel == wheel.sorted() && Set(wheel).count == wheel.count)
        var ml = 10
        while ml < 3000 { ml = DrinkLogic.step(ml, up: true); #expect(wheel.contains(ml)) }
    }

    @Test("One more is put earlier, never before six, and never more than the server takes")
    func several() {
        let three = DrinkLogic.oneMore(DrinkLogic.oneMore([at(13)], calendar: calendar), calendar: calendar)
        #expect(three == [at(8), at(10, 30), at(13)])
        #expect(DrinkLogic.oneMore([at(7)], calendar: calendar) == [at(6), at(7)])
        #expect(DrinkLogic.oneMore([at(5)], calendar: calendar) == [at(5), at(5)])
        var many = [at(20)]
        for _ in 0..<20 { many = DrinkLogic.oneMore(many, calendar: calendar) }
        #expect(many.count == DrinkLogic.most)
    }

    @Test("Maté is found by its other words, and opens as a family of its own")
    func mate() {
        let mate = DrinkKind(key: "mate", grp: "mate", nameEn: "Maté", nameFr: "Maté", sizes: [DrinkSize(key: "cup", ml: 250)], aliases: ["yerba", "mate"])
        for word in ["mate", "maté", "MATÉ", "yerba"] {
            #expect(DrinkLogic.search(catalogue + [mate], text: word, group: nil, groupName: { $0.rawValue }).map(\.key) == ["mate"])
        }
        #expect(mate.group == .mate && !mate.countsEspressos && mate.servings(mate.sizes.first) == nil)
    }

    @Test("A coffee counts its espressos, whatever the water")
    func espressos() throws {
        let json = #"{"key":"americano","grp":"coffee","name_en":"Americano","name_fr":"Café allongé","aliases":["lungo"],"caffeine_mg_per_serving":80,"sizes":[{"key":"cup","ml":180},{"key":"large","ml":300,"servings":2}]}"#
        let kind = try JSON.decode(DrinkKind.self, from: Data(json.utf8))
        #expect(kind.countsEspressos && kind.servings(kind.sizes[0]) == 1 && kind.servings(kind.sizes[1]) == 2)
        var two = drink("a", at(9), ml: 160, caffeine: 160)
        two.servings = 2
        let line = DrinkWords.line(two), other = DrinkWords.line(drink("b", at(9), ml: 160, caffeine: 50))
        #expect(line.contains("2") && !line.contains("160 mg") && other.contains("50"))
    }

    @Test("Late caffeine is one sentence about the clock; without it nothing is said")
    func late() {
        func day(_ late: DrinkLate?) -> DrinkDay {
            DrinkDay(day: "2026-12-23", drinks: [drink("a", at(17, 10), caffeine: 80)], totalMl: 200, waterMl: 0, caffeineMg: 80, sugarG: 0, alcoholG: 0, caffeineUnknown: 0, late: late)
        }
        #expect(DrinkWords.late(day(nil)) == nil && DrinkWords.late(day(DrinkLate(id: "gone", beforeBedMin: 300, bedtime: "23:00"))) == nil)
        let text = DrinkWords.late(day(DrinkLate(id: "a", beforeBedMin: 350, bedtime: "23:00")), calendar: calendar)
        #expect(text?.contains("17:10") == true && text?.contains("6") == true && text?.contains("mg") == false)
        #expect(DrinkWords.late(day(DrinkLate(id: "a", beforeBedMin: -30, bedtime: "23:00")), calendar: calendar)?.contains("23:00") == true)
    }

    @Test("A time is put on its day and never lies ahead")
    func dates() {
        let now = at(17, 20)
        #expect(DrinkLogic.date(day: "2026-12-23", time: at(7, 30), now: now, calendar: calendar) == at(7, 30))
        #expect(DrinkLogic.date(day: "2026-12-22", time: at(22, 15), now: now, calendar: calendar) == at(22, 15, day: 22))
        #expect(DrinkLogic.date(day: "2026-12-23", time: at(21), now: now, calendar: calendar) == now)
    }

    @Test("No figure stays no figure when it is read")
    func decoding() throws {
        let json = #"{"day":"2026-12-23","drinks":[{"id":"1","key":"matcha","name_en":"Matcha","name_fr":"Matcha","group":"tea","icon":"cup","ml":100,"taken_at":"2026-12-23T07:30:00.123456+00:00"},{"id":"2","label":"Tonic","group":"new","ml":200,"taken_at":"2026-12-23T09:00:00+00:00","caffeine_mg":0}],"total_ml":300,"water_ml":0,"caffeine_mg":0,"sugar_g":0.5,"alcohol_g":0,"caffeine_unknown":1}"#
        let day = try JSON.decode(DrinkDay.self, from: Data(json.utf8))
        #expect(day.drinks[0].caffeineMg == nil && day.drinks[0].kind == .tea && day.drinks[1].caffeineMg == 0)
        #expect(day.drinks[1].kind == .other && day.drinks[1].name(french: true) == "Tonic")
        #expect(day.caffeineUnknown == 1 && day.totalMl == 300)
        let line = DrinkWords.line(day.drinks[0])
        #expect(line == "100 ml")
    }
}

@Suite("SupabaseBackend: member_drink RPCs")
struct DrinksBackendTests {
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

    private let empty = #"{"day":"2026-12-23","drinks":[],"total_ml":0,"water_ml":0,"caffeine_mg":0,"sugar_g":0,"alcohol_g":0,"caffeine_unknown":0}"#

    @Test("Adding sends the server's argument names; no time means now")
    func add() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: empty)
        let day = try await make(transport).addDrinks([DrinkDraft(key: "espresso", ml: 40, servings: 1, via: .home), DrinkDraft(key: "espresso", ml: 60, at: .distantPast)], day: "2026-12-23")
        #expect(day.drinks.isEmpty)
        let request = try #require(transport.requests.first)
        #expect(request.url.path == "/rest/v1/rpc/member_drinks_add")
        let sent = try #require(request.body)
        let body = try #require(try JSONSerialization.jsonObject(with: sent) as? [String: Any])
        let drinks = try #require(body["p_drinks"] as? [[String: Any]])
        #expect(drinks.count == 2 && drinks[0]["key"] as? String == "espresso" && drinks[0]["ml"] as? Int == 40 && drinks[0]["servings"] as? Double == 1)
        #expect(body["p_day"] as? String == "2026-12-23" && body["p_via"] as? String == "home")
        #expect(drinks[0]["at"] == nil && drinks[0]["label"] == nil && drinks[1]["at"] != nil && drinks[1]["servings"] == nil)
    }

    @Test("Changing sends only what changed")
    func update() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: empty)
        _ = try await make(transport).updateDrink(id: "d1", ml: 80, servings: nil, at: nil, day: nil)
        let request = try #require(transport.requests.first)
        #expect(request.url.path == "/rest/v1/rpc/member_drink_change")
        let sent = try #require(request.body)
        let body = try #require(try JSONSerialization.jsonObject(with: sent) as? [String: Any])
        #expect(Set(body.keys) == ["p_id", "p_ml"])
    }
}
