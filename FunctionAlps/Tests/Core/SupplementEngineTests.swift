import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import FunctionAlps

@Suite("Supplements engine: what the server says")
struct SupplementEngineDecodingTests {
    @Test("A bank product carries who checked it, its picture and how the pack says to take it")
    func product() throws {
        let p = try JSON.decode(SupplementProduct.self, from: Data("""
        {"name": "Magnesium", "facts": [], "source": "catalogue", "entity_id": "e1", "reviewed": true, "image": "products/m.jpg", "status": "found",
         "use": {"form": "powder", "taken_as": "water", "temperature": "cold", "rhythm": "around_training"}}
        """.utf8))
        #expect(p.entityId == "e1" && p.reviewed == true && p.image == "products/m.jpg" && p.status == .found)
        #expect(p.use == SupplementUse(form: .powder, takenAs: .water, temperature: .cold, rhythm: .aroundTraining))
        #expect(SupplementWords.use(p.use) == "Powder, in cold water")
        #expect(SupplementWords.isChecked(p) == true)
    }

    @Test("Words we do not know, wrong types and an older server never lose the product")
    func lenient() throws {
        let odd = try JSON.decode(SupplementProduct.self, from: Data(#"{"name": "A", "source": "web", "reviewed": "yes", "image": 3, "use": {"form": "paste", "taken_as": 1}, "status": "later"}"#.utf8))
        #expect(odd.reviewed == nil && odd.status == nil && odd.use == SupplementUse())
        #expect(SupplementWords.use(odd.use) == nil)
        #expect(SupplementWords.isChecked(odd) == false)
        let old = try JSON.decode(SupplementFinding.self, from: Data(#"{"products": [{"name": "A"}]}"#.utf8))
        #expect(!old.canSearch && old.products.first?.use == nil)
        #expect(try JSON.decode(SupplementFinding.self, from: Data(#"{"products": [], "can_search": true}"#.utf8)).canSearch)
        #expect(SupplementWords.isChecked(.typed(name: "A")) == nil)
    }

    @Test("A web search: its steps, an unknown step goes on, no status is a failure")
    func lookup() throws {
        func read(_ json: String) throws -> SupplementLookup { try JSON.decode(SupplementLookup.self, from: Data(json.utf8)) }
        #expect(try read(#"{"id": "l", "status": "not_found"}"#).status == .notFound)
        #expect(try read(#"{"id": "l", "status": "tasting"}"#).status == .searching)
        #expect(try read(#"{"id": "l"}"#).status == .failed)
        #expect(try read(#"{"id": "l", "status": "done", "product": {"name": "Zinc"}}"#).product?.name == "Zinc")
        #expect(try read(#"{"id": "l", "status": "done", "product": {"name": " "}}"#).product == nil)
    }

    @Test("A tip keeps its words and sources; care comes last; an unknown kind is still the practice's sentence")
    func tips() throws {
        let tips = try JSON.decode([SupplementTip].self, from: Data("""
        [{"kind": "caution", "text": " Ask first. ", "sources": []},
         {"kind": "food", "text": "Best on an empty stomach.", "empty_stomach": true, "sources": [{"title": "A", "url": "https://a.org"}, {"url": null}]},
         {"kind": "new", "text": "Words.", "empty_stomach": "maybe"}, {"kind": "food", "empty_stomach": true}]
        """.utf8))
        #expect(tips[1].emptyStomach && tips[1].sources == [.init(title: "A", url: "https://a.org")])
        #expect(tips[2].kind == nil && !tips[2].emptyStomach && tips[2].sources.isEmpty)
        #expect(SupplementWords.inOrder(tips).map(SupplementWords.tip) == ["Best on an empty stomach.", "Words.", "Best on an empty stomach.", "Ask first."])
    }

    @Test("What is sent: the bank's product, the open search and the purpose; the web gets a name, never the label")
    func sent() throws {
        var product = SupplementProduct.typed(name: "Zinc")
        product.entityId = "e1"
        var intake = SupplementIntake()
        intake.toggle(.morning)
        intake.purpose = .skinHair
        let draft = try #require(intake.draft(product, lookupId: "l1"))
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase   // as `HTTPRequest.json` sends it
        let body = try #require(JSONSerialization.jsonObject(with: encoder.encode(draft)) as? [String: Any])
        #expect(body["entity_id"] as? String == "e1" && body["lookup_id"] as? String == "l1" && body["purpose"] as? String == "skin_hair")
        let question = SupplementResearchQuestion(query: String(repeating: "a", count: 900), locale: "en")
        #expect(question.query?.count == SupplementQuestion.maxLength)
        #expect(SupplementResearchQuestion(brand: "B", locale: "en").isEmpty)
    }

    @Test("Changing one keeps its purpose and its open search")
    func kept() throws {
        let s = try JSON.decode(Supplement.self, from: Data("""
        {"id": "own:a", "name": "Zinc", "moments": ["morning"], "days_rule": "daily", "due_today": true, "status": "active", "today": [], "source": "own",
         "client_share": {"brand": true, "composition": true, "price": true, "learn_more": true}, "purpose": "sleep", "lookup_id": "l1"}
        """.utf8))
        #expect(s.purpose == .sleep && s.lookupId == "l1")
        #expect(SupplementIntake(s).purpose == .sleep)
    }
}

@Suite("Supplements engine: the web search")
struct SupplementHuntTests {
    private func start(_ status: SupplementLookup.Status = .queued) -> SupplementHunt { SupplementHunt(SupplementLookup(id: "l", status: status)) }

    @Test("Queued, searching, reading, found")
    func found() {
        var hunt = start()
        hunt.answered(.init(id: "l", status: .searching))
        hunt.answered(.init(id: "l", status: .reading))
        #expect(hunt.isOpen && hunt.status == .reading)
        hunt.answered(.init(id: "l", status: .done, product: .typed(name: "Zinc")))
        #expect(hunt.end == .found(.typed(name: "Zinc")))
        hunt.answered(.init(id: "l", status: .failed))
        #expect(hunt.end == .found(.typed(name: "Zinc")), "an end stays")
    }

    @Test("Found for somebody before: done at once, one question brings the product; still none is not found")
    func doneBefore() {
        var hunt = start(.done)
        #expect(hunt.isOpen)
        hunt.answered(.init(id: "l", status: .done))
        #expect(hunt.end == .notFound)
    }

    @Test("Four minutes at most, and the search goes on without us")
    func tooLong() {
        var hunt = start()
        for _ in 0..<(SupplementHunt.maxAsks - 1) { hunt.answered(.init(id: "l", status: .searching)) }
        #expect(hunt.isOpen)
        hunt.answered(.init(id: "l", status: .searching))
        #expect(hunt.end == .tooLong)
    }

    @Test("A lost answer is no ending; five in a row are")
    func missed() {
        var hunt = start()
        for _ in 0..<4 { hunt.missed() }
        hunt.answered(.init(id: "l", status: .searching))
        for _ in 0..<4 { hunt.missed() }
        #expect(hunt.isOpen)
        hunt.missed()
        #expect(hunt.end == .failed)
        #expect(SupplementHunt(.init(id: "", status: .queued)).end == .failed)
    }
}

@Suite("Supplements engine: the scan's way", .serialized)
@MainActor
struct SupplementSearchFlowTests {
    private func make(_ answers: [String: (Int, String)], reading: LabelReading = LabelReading()) -> (SupplementScanModel, MockTransport) {
        let transport = MockTransport(Array(repeating: { @Sendable request in
            let hit = answers.first { request.url.absoluteString.contains($0.key) }?.value ?? (404, "{}")
            return HTTPResponse(status: hit.0, headers: ["Content-Type": "application/json"], body: Data(hit.1.utf8))
        }, count: 40))
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: transport),
                                      store: InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture)))
        let requester = AuthorizedRequester(sessions: sessions, transport: transport)
        let backend = SupabaseBackend(rest: PostgRESTClient(environment: Fixtures.environment, requester: requester),
                                      functions: EdgeFunctionClient(environment: Fixtures.environment, requester: requester),
                                      storage: StorageClient(environment: Fixtures.environment, requester: requester))
        let service = SupplementService(backend: backend, auth: AuthService(sessions: sessions, state: AppState()), notifications: NotificationService(backend: backend))
        return (SupplementScanModel(service: service, read: { _ in reading }), transport)
    }

    private func wait(_ model: SupplementScanModel, until done: (SupplementScanModel) -> Bool) async {
        for _ in 0..<300 where !done(model) { try? await Task.sleep(for: .milliseconds(10)) }
    }

    private func type(_ name: String, in model: SupplementScanModel) {
        model.typedName = name
        model.searchTyped()
    }

    @Test("A typed name gives a list; one of it opens, and the list is one tap back")
    func list() async {
        let (model, _) = make(["supplement-identify": (200, #"{"products": [{"name": "A"}, {"name": "B"}], "can_search": true}"#)])
        type("Magnesium", in: model)
        await wait(model) { $0.step == .results }
        #expect(model.step == .results && model.products.count == 2 && model.canSearchWeb)
        model.open(1)
        #expect(model.step == .product && model.edit?.name == "B")
        model.backToResults()
        #expect(model.step == .results)
    }

    @Test("Nothing in the bank: the web is searched by itself, with the name only, and what it finds is asked about")
    func web() async throws {
        let (model, transport) = make(["supplement-identify": (200, #"{"products": [], "can_search": true}"#),
                                       "supplement-research": (202, #"{"id": "l1", "status": "queued"}"#),
                                       "member_supplement_lookup": (200, #"{"id": "l1", "status": "done", "product": {"name": "Found it", "source": "web"}}"#)])
        type("Rare one", in: model)
        await wait(model) { $0.hunt != nil }
        #expect(model.step == .hunting && model.waitingProduct?.status == .searching)
        #expect(SupplementHunt.pause * SupplementHunt.maxAsks == .seconds(240))
        await model.followHunt(pause: .milliseconds(1))
        #expect(model.step == .product && model.edit?.name == "Found it")
        let sent = try #require(transport.requests.first { $0.url.absoluteString.contains("supplement-research") }?.body)
        let body = try #require(JSONSerialization.jsonObject(with: sent) as? [String: Any])
        #expect(Set(body.keys) == ["query", "locale"])
    }

    @Test("A label without a name or a barcode asks for the name: its lines never go to the web")
    func needsName() async {
        let (model, transport) = make(["supplement-identify": (200, #"{"products": [], "can_search": true}"#)], reading: LabelReading(lines: ["Zinc 10 mg"]))
        model.picked([UIImage()])
        model.skipBack()
        await wait(model) { $0.step == .notFound }
        #expect(model.miss == .needsName)
        #expect(!transport.requests.contains { $0.url.absoluteString.contains("supplement-research") })
    }

    @Test("Search switched off, or used up: the page says so, and the name can still be added")
    func off() async {
        for (status, miss) in [(503, SupplementScanModel.Miss.off), (429, .limit)] {
            let (model, _) = make(["supplement-identify": (200, #"{"products": [], "can_search": true}"#), "supplement-research": (status, #"{"error": "x"}"#)])
            type("Rare one", in: model)
            await wait(model) { $0.step == .notFound }
            #expect(model.miss == miss && model.waitingProduct == nil)
            model.addByName()
            #expect(model.step == .product && model.edit?.name == "Rare one")
        }
    }

    @Test("While the sheet is open no answer moves the page")
    func held() async {
        let (model, _) = make(["supplement-identify": (200, #"{"products": [], "can_search": true}"#),
                               "supplement-research": (202, #"{"id": "l1", "status": "queued"}"#),
                               "member_supplement_lookup": (200, #"{"id": "l1", "status": "done", "product": {"name": "Found it"}}"#)])
        type("Rare one", in: model)
        await wait(model) { $0.hunt != nil }
        model.holdsHunt = true
        let follow = Task { await model.followHunt(pause: .milliseconds(5)) }
        try? await Task.sleep(for: .milliseconds(60))
        #expect(model.step == .hunting)
        model.holdsHunt = false
        await follow.value
        #expect(model.step == .product)
    }
}

/// A product was found fourteen seconds after the app was left, and nobody asked for it again (owner, 2026-12-25).
@Suite("A supplement search goes on without its page", .serialized)
@MainActor
struct SupplementSearchesTests {
    private final class Server {
        var answers: [SupplementLookup?]
        var asked = 0, told = 0
        var clock = Date(timeIntervalSince1970: 1_800_000_000)
        var member: String? = "m1"
        init(_ answers: [SupplementLookup?]) { self.answers = answers }
        func next() throws -> SupplementLookup {
            asked += 1
            guard let answer = answers.count > 1 ? answers.removeFirst() : answers[0] else { throw AppError.offline }
            return answer
        }
    }

    private let looking = SupplementLookup(id: "l1", status: .searching)
    private let done = SupplementLookup(id: "l1", status: .done, product: .typed(name: "Found it"))

    private func make(_ server: Server, _ defaults: UserDefaults) -> SupplementSearches {
        SupplementSearches(defaults: defaults, now: { Date(timeIntervalSince1970: 1_800_000_000) }, member: { server.member },
                           ask: { _ in try server.next() }, tell: { server.told += 1 })
    }

    private func store() throws -> UserDefaults { try #require(UserDefaults(suiteName: "searches-\(UUID().uuidString)")) }

    private func wait(_ done: () -> Bool) async { for _ in 0..<300 where !done() { try? await Task.sleep(for: .milliseconds(10)) } }

    @Test("While the page asks nobody else does; once it is left the product is found, kept, and said once")
    func left() async throws {
        let server = Server([done]), searches = make(server, try store())
        searches.begin(id: "l1", name: "Rare one")
        try await Task.sleep(for: .milliseconds(40))
        #expect(server.asked == 0)
        searches.page(false)
        await wait { searches.found != nil }
        #expect(searches.found?.name == "Found it" && searches.kept?.name == "Rare one" && server.told == 1)
        searches.forget()
        #expect(searches.kept == nil && searches.found == nil)
    }

    @Test("The app was closed: opened again, it asks at once and finds it")
    func closed() async throws {
        let defaults = try store(), server = Server([done])
        make(server, defaults).begin(id: "l1", name: "Rare one")
        let again = make(server, defaults)
        #expect(again.kept == nil)
        again.resume()
        await wait { again.found != nil }
        #expect(again.found?.name == "Found it")
    }

    @Test("Somebody else on this phone never sees it; before anybody is known it stays")
    func member() throws {
        let defaults = try store(), server = Server([looking])
        make(server, defaults).begin(id: "l1", name: "Rare one")
        server.member = nil
        make(server, defaults).resume()
        server.member = "m2"
        let other = make(server, defaults)
        other.resume()
        #expect(other.kept == nil)
        server.member = "m1"
        let gone = make(server, defaults)
        gone.resume()
        #expect(gone.kept == nil, "it was let go")
    }

    @Test("A lost answer is asked again; no product at the end lets the search go")
    func ends() async throws {
        let lost = Server([nil, nil, looking, done]), searches = make(lost, try store())
        searches.begin(id: "l1", name: "Rare one")
        await searches.follow(try #require(searches.kept), pause: .milliseconds(1))
        #expect(lost.asked == 4 && searches.found != nil)
        let none = Server([looking, SupplementLookup(id: "l1", status: .notFound)]), second = make(none, try store())
        second.begin(id: "l1", name: "Rare one")
        await second.follow(try #require(second.kept), pause: .milliseconds(1))
        #expect(second.kept == nil && none.told == 0)
    }
}

@Suite("The pill that opens")
struct PillOpeningTests {
    private let pill = PillOpening(field: CGSize(width: 393, height: 446), clear: CGRect(x: 4, y: 96, width: 385, height: 300))

    @Test("Closed, then open, then at rest at the edges")
    func timeline() {
        #expect(PillOpening.parted(PillOpening.parts) == 0 && PillOpening.receded(PillOpening.recedes) == 0)
        #expect(PillOpening.parted(PillOpening.closed) == 0)
        #expect(PillOpening.parted(1.6) > 0.9)
        let end = PillOpening.settled(12)
        #expect(abs(PillOpening.parted(end) - 1) < 0.01 && PillOpening.receded(end) == 1)
        let left = pill.half(.left, end), right = pill.half(.right, end)
        #expect(left.shift < -pill.length * 0.5 && abs(left.shift + right.shift) < 0.001)
        #expect(right.opacity < 0.3)
    }

    @Test("It lands in the middle, tilted up to the right")
    func arrival() {
        let first = pill.arrival(0), last = pill.arrival(6)
        #expect(first.opacity == 0 && first.scale < last.scale && first.dx > 0)
        #expect(abs(last.scale - 1) < 0.001 && abs(last.dx) < 0.1 && abs(last.tilt - PillOpening.tilt) < 0.001 && PillOpening.tilt < 0)
        #expect(pill.length <= 330 && abs(pill.center.x - 196.5) < 0.01)
    }

    @Test("A molecule leaves from the opening as a grain and ends exactly in its place")
    func flight() throws {
        let place = CGPoint(x: 60, y: 150)
        #expect(pill.flight(3, to: place, opacity: 0.6, chance: 0.2, PillOpening.out) == nil)
        let start = try #require(pill.flight(3, to: place, opacity: 0.6, chance: 0.2, PillOpening.out + 3 * PillOpening.step + 0.01))
        #expect(hypot(start.point.x - pill.center.x, start.point.y - pill.center.y) < pill.radius)
        #expect(start.bead > 0.95 && start.drawn == 0)
        let end = try #require(pill.flight(3, to: place, opacity: 0.6, chance: 0.2, PillOpening.settled(12)))
        #expect(hypot(end.point.x - 60, end.point.y - 150) < 0.001)
        #expect(abs(end.scale - 1) < 0.001 && end.drawn == 1 && abs(end.turn) < 0.001 && abs(end.opacity - 0.6) < 0.001 && end.bead == 0)
    }

    @Test("Nothing loose floats over the title, and a second visit starts with the pill there")
    func grains() {
        let clock = 3.0, pose = pill.pose(clock, time: clock)
        let over = pill.grains.map { pill.speck($0, pose, time: clock) }.filter { Double($0.point.y) < pill.top - 18 && $0.alpha > 0.001 }
        #expect(!pill.grains.isEmpty && over.isEmpty)
        #expect(PillOpening.clock(0, pace: .full) == 0)
        #expect(PillOpening.clock(0, pace: .brief) < PillOpening.parts && pill.arrival(PillOpening.clock(0, pace: .brief)).opacity == 1)
        #expect(PillOpening(center: .zero, length: 30).grains.isEmpty)
    }

    @Test("What floats is what they take; a quiet few complete it, and one product's page shows only its own")
    func cast() {
        var s = Supplement(id: "own:a", name: "Night", moments: ["bedtime"])
        s.product = SupplementProduct(ref: "n", name: "Night", facts: [SupplementFact(name: "Magnesium", nutrientKey: "magnesium"), SupplementFact(name: "Unknown")], source: .label)
        #expect(SupplementContents.keys([s, s]) == ["magnesium"])
        #expect(SupplementContents.keys(Supplement(id: "p", name: "Vitamin D3", moments: ["morning"])) == ["vitamin_d3"])
        #expect(SupplementContents.keys(Supplement(id: "p", name: "Ferment", moments: ["morning"])).isEmpty)
        let all = MoleculeDriftCast.supplements(["magnesium", "omega3", "epa", "nothing"]).items
        #expect(all.first?.key == "magnesium" && all.filter { $0.key == "epa" }.count == 1 && all.count <= 12)
        #expect(Set(MoleculeDriftCast.inside(["magnesium"]).items.map(\.key)) == ["magnesium"])
        #expect(MoleculeDriftCast.inside([]).items.isEmpty)
    }

    @Test("Next is this moment, then a later one, then what was left earlier")
    func next() {
        func row(_ moment: SupplementMoment, _ taken: Bool) -> SupplementLogic.Row {
            .init(supplementId: moment.rawValue, name: "A", dose: nil, moment: moment, taken: taken, isCurrent: false)
        }
        #expect(SupplementLogic.next([row(.morning, false), row(.evening, false)], at: .noon)?.moment == .evening)
        #expect(SupplementLogic.next([row(.morning, false), row(.evening, true)], at: .noon)?.moment == .morning)
        #expect(SupplementLogic.next([row(.morning, true)], at: .morning) == nil)
    }
}
