import Foundation
import Testing
@testable import FunctionAlps

/// "If they say they don't drink alcohol we need to not show it" (owner, 2026-12-25), and the buttons that follow what one usually has.
@Suite("What a member drinks at all")
struct DrinkHabitsTests {
    private static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich") ?? .gmt
        return c
    }
    private let calendar = DrinkHabitsTests.calendar
    private let list = ShowcaseDrinkList.kinds

    private func drink(_ key: String, _ hour: Int, day: Int = 22, ml: Int = 200) -> Drink {
        let at = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour)) ?? .distantPast
        return Drink(id: "\(key)-\(day)-\(hour)", key: key, label: nil, nameEn: key, nameFr: key, group: list.first { $0.key == key }?.grp, ml: ml, takenAt: at, caffeineMg: nil, sugarG: nil, alcoholG: nil)
    }
    private func days(_ drinks: [Drink]) -> [DrinkDay] {
        [DrinkDay(day: "2026-12-22", drinks: drinks, totalMl: 0, waterMl: 0, caffeineMg: 0, sugarG: 0, alcoholG: 0, caffeineUnknown: 0)]
    }
    private func buttons(_ hour: Int, _ drinks: [Drink] = [], favourites: [DrinkFavourite] = [], _ habits: DrinkHabits = DrinkHabits()) -> [DrinkButton] {
        let shows = habits.alcohol != DrinkHabits.Answer.none
        return DrinkButton.all(minute: hour * 60, days: days(drinks), favourites: favourites, catalogue: list, habits: habits, showsAlcohol: shows, calendar: calendar)
    }
    private let dry = DrinkHabits(alcohol: DrinkHabits.Answer.none, alcoholFrom: .questionnaire)

    // MARK: The buttons

    @Test("Before there is a log: a coffee first in the morning, water later, and alcohol last while nobody said")
    func plain() {
        #expect(buttons(8).map(\.category) == [.coffee, .water, .soft, .alcohol] && buttons(8).map(\.kind.key) == ["espresso", "water", "orange_juice", "beer"])
        #expect(buttons(20).map(\.category) == [.water, .coffee, .soft, .alcohol] && buttons(20).last?.kind.key == "red_wine")
    }

    @Test("Their own log decides the order, and what stands in each button, at this part of the day")
    func own() {
        let log = [drink("red_wine", 20, ml: 125), drink("red_wine", 21, ml: 150), drink("beer", 13), drink("water", 19), drink("americano", 9), drink("americano", 8), drink("cola", 15, ml: 330)]
        let evening = buttons(20, log)
        #expect(evening.map(\.category) == [.alcohol, .water, .coffee, .soft])
        #expect(evening[0].kind.key == "red_wine" && evening[0].ml == 150 && evening[2].kind.key == "americano" && evening[3].usual == DrinkFavourite(key: "cola", ml: 330))
        #expect(buttons(8, log).first?.category == .coffee && buttons(13, log).first { $0.category == .alcohol }?.kind.key == "beer")
        #expect(buttons(8, [], favourites: [DrinkFavourite(key: "matcha", ml: 90)]).first?.kind.key == "matcha")
    }

    @Test("Unknown and none logged: alcohol stays last even when the others are never had; one logged and it takes its place")
    func unknown() {
        #expect(buttons(20, [drink("cola", 20)]).last?.category == .alcohol)
        #expect(buttons(20, [drink("beer", 20)]).first?.category == .alcohol)
        #expect(buttons(20, [], DrinkHabits(alcohol: .drinks)).map(\.category) == [.water, .coffee, .soft, .alcohol])
    }

    @Test("No caffeine: water first, then a decaf or a herbal tea, and no cola")
    func free() {
        let none = DrinkHabits(caffeine: DrinkHabits.Answer.none)
        #expect(buttons(8, [], none).map(\.category) == [.water, .coffee, .soft, .alcohol] && buttons(8, [], none).map(\.kind.key) == ["water", "decaf_coffee", "orange_juice", "beer"])
        #expect(buttons(20, [drink("espresso", 20)], none).first { $0.category == .coffee }?.kind.key == "herbal_tea")
        #expect(DrinkUsual.start(minute: 480, days: [], favourites: [], catalogue: list, free: true)?.key == "decaf_coffee")
    }

    // MARK: None hides everything, everywhere

    @Test("Who said none sees no alcohol: not in the buttons, the row, the shelf, the start or the list")
    func hidden() {
        let offered = DrinkHabits.offered(list, alcohol: false), shelf = DrinkShelf(offered)
        #expect(!buttons(20, [drink("red_wine", 20), drink("red_wine", 21)], dry).contains { $0.category == .alcohol })
        #expect(!offered.contains { $0.group == .alcohol } && offered.count == DrinkListFixture.plain.count)
        #expect(Set(shelf.tabs).isDisjoint(with: [.beerWine, .cocktails, .strong]) && shelf.kinds.contains { $0.key == "virgin_mojito" })
        let start = DrinkUsual.start(minute: 1230, days: days([drink("red_wine", 20), drink("red_wine", 21)]), favourites: [DrinkFavourite(key: "red_wine", ml: 125)], catalogue: offered, calendar: calendar)
        #expect(start?.key == "water")
        #expect(DrinkLogic.search(list, offered: offered, text: "", groupName: { $0.rawValue }) == offered)
        // The one that is opened stays where it is looked at.
        #expect(DrinkHabits.offered(list, alcohol: false, also: "red_wine").filter { $0.group == .alcohol }.map(\.key) == ["red_wine"])
    }

    @Test("Nobody types into alcohol by accident; called by its own name it is found")
    func search() {
        let offered = DrinkHabits.offered(list, alcohol: false)
        func keys(_ text: String) -> [String] { DrinkLogic.search(list, offered: offered, text: text, groupName: { $0.rawValue }).map(\.key) }
        for text in ["cola", "col", "tonic", "mojito", "vi", "alco", "ging"] { #expect(!keys(text).contains { DrinkListFixture.alcohol[$0] != nil }, "\(text)") }
        #expect(keys("wine").contains("red_wine") && keys("vin").contains("red_wine") && keys("bière").contains("beer"))
        #expect(DrinkLogic.search(list, offered: list, text: "win", groupName: { $0.rawValue }).contains { $0.key == "red_wine" })
    }

    @Test("Read as the server answers it; a word this app does not know is no answer")
    func decoding() throws {
        let read = try JSON.decode(DrinkHabits.self, from: Data(#"{"alcohol":"none","alcohol_from":"questionnaire","caffeine":null,"caffeine_from":null}"#.utf8))
        #expect(read == dry)
        #expect(try JSON.decode(DrinkHabits.self, from: Data(#"{"alcohol":"sometimes"}"#.utf8)) == DrinkHabits())
    }
}

/// The service's part: never a flash of alcohol, kept on the phone, gone at sign-out.
@MainActor
@Suite("The drinks service and what a member drinks")
struct DrinkHabitsServiceTests {
    /// What the server answers: a profile, "I do not know this function", or nothing.
    private final class Server: HTTPTransport, @unchecked Sendable {
        enum Says { case json(String), absent, offline }
        let says: Says
        init(_ says: Says) { self.says = says }

        func send(_ request: HTTPRequest) async throws -> HTTPResponse {
            func answer(_ json: String, _ status: Int = 200) -> HTTPResponse { HTTPResponse(status: status, headers: ["Content-Type": "application/json"], body: Data(json.utf8)) }
            switch request.url.lastPathComponent {
            case "drink_catalogue": return answer(ShowcaseDrinkList.json)
            case "member_drinks": return answer(#"{"day":"2026-12-23","drinks":[],"total_ml":0,"water_ml":0,"caffeine_mg":0,"sugar_g":0,"alcohol_g":0,"caffeine_unknown":0}"#)
            case "member_drink_profile_set": return answer(#"{"alcohol":"none","alcohol_from":"member"}"#)
            case "member_drink_profile":
                switch says {
                case .json(let json): return answer(json)
                case .absent: return answer("{}", 404)
                case .offline: throw AppError.offline
                }
            default: return answer("[]")
            }
        }
    }

    private func make(_ says: Server.Says, _ defaults: UserDefaults) -> DrinksService {
        let transport = Server(says)
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: transport), store: InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture)))
        let requester = AuthorizedRequester(sessions: sessions, transport: transport)
        let backend = SupabaseBackend(rest: PostgRESTClient(environment: Fixtures.environment, requester: requester), functions: EdgeFunctionClient(environment: Fixtures.environment, requester: requester),
                                      storage: StorageClient(environment: Fixtures.environment, requester: requester))
        return DrinksService(backend: backend, auth: AuthService(sessions: sessions, state: AppState()), defaults: defaults, now: { PlanLogic.date(from: "2026-12-23") ?? .distantPast })
    }

    private func fresh(_ name: String) -> UserDefaults {
        let defaults = UserDefaults(suiteName: name) ?? .standard
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private let none = #"{"alcohol":"none","alcohol_from":"questionnaire"}"#

    @Test("No alcohol before the server has answered, none after it said none, and at the next start none from the first moment")
    func neverFlashes() async {
        let defaults = fresh("drinks.none")
        let service = make(.json(none), defaults)
        #expect(!service.showsAlcohol && !service.offered().contains { $0.group == .alcohol })
        await service.load()
        #expect(service.phase == .loaded && !service.showsAlcohol && !service.offered().isEmpty && !service.buttons.contains { $0.category == .alcohol })
        // Without a network the next time.
        let later = make(.offline, defaults)
        #expect(!later.showsAlcohol && later.habits.alcoholFrom == .questionnaire)
        await later.load()
        #expect(!later.showsAlcohol)
        later.reset()
        #expect(make(.offline, defaults).habits == DrinkHabits())
    }

    @Test("An older server knows nothing of the question: alcohol is offered as before, last")
    func olderServer() async {
        let service = make(.absent, fresh("drinks.absent"))
        await service.load()
        #expect(service.showsAlcohol && service.buttons.last?.category == .alcohol && DrinkShelf(service.offered()).tabs.contains(.cocktails))
    }

    @Test("Said on the phone it holds at once, and nothing else is changed")
    func said() async {
        let defaults = fresh("drinks.said")
        let service = make(.json("{}"), defaults)
        await service.load()
        #expect(service.showsAlcohol)
        #expect(await service.say(alcohol: DrinkHabits.Answer.none))
        #expect(!service.showsAlcohol && service.habits.alcoholFrom == .member && service.habits.caffeine == nil)
    }
}
