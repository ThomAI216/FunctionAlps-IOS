import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import FunctionAlps

private let ownRow = """
{"id": "own:11111111-0000-4000-8000-000000000001", "name": "Magnesium Bisglycinate", "dose_text": null, "units_per_moment": 2, "unit": "capsule",
 "moments": ["bedtime"], "days_rule": "weekdays", "days_of_week": [1, 3], "due_today": true, "status": "active", "since": "2026-12-20",
 "prescriber_name": null, "client_share": {"brand": true, "composition": true, "price": true, "learn_more": true},
 "composition": [{"label": "Magnesium", "amount": 100, "unit": "mg"}, {"label": "Rice flour", "amount": null, "unit": null}],
 "today": [{"moment": "bedtime", "taken": false, "taken_at": null}], "observance": null, "source": "own", "remind": true, "linked_plan_id": null,
 "product": {"ref": "cat:1", "name": "Magnesium Bisglycinate", "brand": "Example Nutrition", "per": "unit", "unit": "capsule",
             "facts": [{"name": "Magnesium", "form": "bisglycinate", "amount": "100", "unit": "mg", "nutrient_key": "magnesium"}],
             "source": "label", "sure": "yes"}}
"""

private let prescribedRow = """
{"id": "plan-1", "name": "Vitamin D3", "moments": ["bedtime"], "days_rule": "daily", "due_today": true, "status": "active",
 "client_share": {"brand": true, "composition": true, "price": false, "learn_more": false}, "today": [{"moment": "bedtime", "taken": false}]}
"""

private func own(_ id: String = "own:a", name: String = "Zinc", moments: [String] = ["morning"], rule: String = "daily", days: [Int]? = nil,
                 dueToday: Bool = true, remind: Bool? = true, units: Double? = nil) -> Supplement {
    var s = Supplement(id: id, name: name, unitsPerMoment: units, unit: "capsule", moments: moments, daysRule: rule, daysOfWeek: days, dueToday: dueToday)
    s.remind = remind
    return s
}

@Suite("Supplement scan: what the server says")
struct SupplementScanDecodingTests {
    @Test("An own supplement: the shared shape, its product, its composition as lines")
    func ownSupplement() throws {
        let s = try JSON.decode(Supplement.self, from: Data(ownRow.utf8))
        #expect(s.isOwn && s.wantsReminder)
        #expect(s.composition == "Magnesium 100 mg\nRice flour")
        #expect(s.product?.facts == [SupplementFact(name: "Magnesium", form: "bisglycinate", amount: 100, unit: "mg", nutrientKey: "magnesium")])
        #expect(s.product?.source == .label)
        #expect(SupplementLogic.doseText(s) == "You told us: 2 capsules")
    }

    @Test("A prescription's composition is read as text or as lines, and an odd one never loses the list")
    func composition() throws {
        func decode(_ composition: String) throws -> Supplement {
            try JSON.decode(Supplement.self, from: Data(#"{"id":"p","name":"X","moments":["morning"],"composition":\#(composition)}"#.utf8))
        }
        #expect(try decode(#""Zinc 15 mg""#).composition == "Zinc 15 mg")
        #expect(try decode(#"[{"label":"Zinc","amount":15,"unit":"mg"}]"#).composition == "Zinc 15 mg")
        #expect(try decode("{}").composition == nil)
        #expect(try decode("null").composition == nil)
    }

    @Test("A finding: unknown words fall back to the careful reading, a nameless product is left out")
    func finding() throws {
        let json = """
        {"products": [
          {"ref": "x", "name": "Omega-3", "per": "pack", "units_per_serving": "2", "source": "somewhere_new", "sure": "maybe",
           "other_ingredients": ["Gelatin", "Glycerin"], "facts": [{"name": "EPA", "amount": 500, "unit": "mg"}, {"name": " "}, {"name": "Sugar", "amount": 0, "unit": "g"}]},
          {"ref": "y", "name": ""}],
         "label_read": true, "needs_back": false, "prescribed": {"id": "plan-1", "name": "Omega-3"}}
        """
        let finding = try JSON.decode(SupplementFinding.self, from: Data(json.utf8))
        let product = try #require(finding.products.first)
        #expect(finding.products.count == 1)
        #expect(product.per == .serving && product.source == .web && product.sure == .check)
        #expect(product.unitsPerServing == 2)
        #expect(product.otherIngredients == "Gelatin, Glycerin")
        #expect(product.facts.map(\.name) == ["EPA"])
        #expect(finding.prescribed == .init(id: "plan-1", name: "Omega-3"))
        #expect(finding.labelRead && !finding.needsBack)
        #expect(try JSON.decode(SupplementFinding.self, from: Data("{}".utf8)).products.isEmpty)
    }

    @Test("Open Food Facts keeps its name both ways")
    func source() throws {
        let product = SupplementProduct(ref: "r", name: "X", source: .openFoodFacts)
        #expect(String(decoding: try JSONEncoder().encode(product), as: UTF8.self).contains("open_food_facts"))
    }

    @Test("The day's nutrients: nothing known is nil, never a zero")
    func nutrients() {
        let day = SupplementNutrients(day: "2026-12-22", nutrients: [.init(key: "magnesium", amount: 100, unit: "mg", from: ["Magnesium"]),
                                                                     .init(key: "zinc", amount: 0, unit: "mg", from: [])])
        #expect(day.entry("magnesium")?.amount == 100)
        #expect(day.entry("zinc") == nil)
        #expect(day.entry("iron") == nil)
    }

    @Test("The question is capped: 200 lines of 160 characters; no lines is no key")
    func question() {
        let long = SupplementQuestion(lines: Array(repeating: String(repeating: "a", count: 300), count: 300), locale: "en")
        #expect(long.lines?.count == 200)
        #expect(long.lines?.first?.count == 160)
        #expect(SupplementQuestion(query: "zinc", locale: "fr").lines == nil)
    }
}

@Suite("Supplement scan: one list of prescribed and own")
struct SupplementMergeTests {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return c
    }

    private func date(_ iso: String) -> Date { ISO8601.parse(iso)! }

    @Test("Prescribed first, then own; a row without the own prefix is not taken for one")
    func merge() {
        let prescribed = [Supplement(id: "p", name: "Zinc prescribed", moments: ["morning"])]
        let list = SupplementLogic.merged(prescribed: prescribed, own: [own(name: "Acerola"), Supplement(id: "stray", name: "Stray")])
        #expect(list.map(\.id) == ["p", "own:a"])
        // Same moment: the prescribed one stays above, whatever the names.
        let rows = SupplementLogic.rows(list, now: date("2026-12-22T08:00:00Z"), calendar: calendar)
        #expect(rows.map(\.id) == ["p.morning", "own:a.morning"])
        #expect(rows.map(\.isOwn) == [false, true])
        #expect(SupplementLogic.planOrder(list.reversed()).map(\.id) == ["p", "own:a"])
    }

    @Test("The id says whose it is")
    func ids() {
        #expect(SupplementID.own("own:abc") == "abc")
        #expect(SupplementID.own("abc") == nil)
        #expect(SupplementID.own("own:") == nil)
    }

    @Test("What they told us, or nothing at all")
    func words() {
        #expect(SupplementLogic.doseText(own(units: 1)) == "You told us: 1 capsule")
        #expect(SupplementLogic.doseText(own(units: nil)) == nil)
        #expect(SupplementWords.basis(SupplementProduct(ref: "r", name: "X", unit: "capsule", per: .unit, source: .nih)) == "In one capsule")
        #expect(SupplementWords.basis(SupplementProduct(ref: "r", name: "X", unit: "capsule", per: .serving, unitsPerServing: 2, source: .nih)) == "In one serving of 2 capsules")
        #expect(SupplementWords.basis(SupplementProduct(ref: "r", name: "X", per: .serving, unitsPerServing: 2, source: .nih)) == "In one serving")
    }

    @Test("An own supplement joins the grouped reminder of its moment only with its switch on")
    func reminders() {
        let list = [Supplement(id: "p", name: "Magnesium", moments: ["evening"]), own("own:yes", moments: ["evening"]),
                    own("own:no", moments: ["evening"], remind: false), own("own:unsaid", moments: ["morning"], remind: nil)]
        let plan = SupplementReminders.plan(supplements: list, prefs: .default, now: date("2026-12-22T06:00:00Z"), calendar: calendar)
        #expect(!plan.isEmpty)
        #expect(plan.allSatisfy { $0.extra["ids"].map { Set($0.split(separator: ",")) == ["p", "own:yes"] } ?? false })
        #expect(SupplementLogic.reminderLine(own(remind: false), prefs: .default) == nil)
    }

    @Test("Later days: the member's own rule is enough; a prescribed alternate day is not guessed")
    func laterDays() {
        let alternate = own(rule: "alternate", dueToday: true)
        #expect(!SupplementReminders.isDue(alternate, daysAhead: 1, weekday: 3))
        #expect(SupplementReminders.isDue(alternate, daysAhead: 2, weekday: 4))
        #expect(SupplementReminders.isDue(own(rule: "alternate", dueToday: false), daysAhead: 1, weekday: 3))
        #expect(SupplementReminders.isDue(own(rule: "weekdays", days: [3]), daysAhead: 1, weekday: 3))
        #expect(!SupplementReminders.isDue(own(rule: "weekdays", days: [3]), daysAhead: 2, weekday: 4))
        #expect(!SupplementReminders.isDue(Supplement(id: "p", name: "X", daysRule: "alternate"), daysAhead: 2, weekday: 4))
    }
}

@Suite("Supplement scan: checking it and how they take it")
struct SupplementDraftTests {
    private let product = SupplementProduct(ref: "r", name: "Magnesium", brand: "Example Nutrition", unit: "capsule", facts: [
        SupplementFact(name: "Magnesium", form: "citrate", amount: 100, unit: "mg", nutrientKey: "magnesium"), SupplementFact(name: "Zinc", amount: 5, unit: "mg", nutrientKey: "zinc"),
    ], source: .nih, sourceName: "Label", sourceUrl: "https://example.org", sure: .likely)

    @Test("A corrected figure is the member's, no longer the database's")
    func corrected() {
        var edit = SupplementEdit(product)
        edit.change(0, name: "Magnesium", amount: 120, unit: "mg")
        #expect(edit.product.facts[0] == SupplementFact(name: "Magnesium", form: "citrate", amount: 120, unit: "mg", nutrientKey: "magnesium"))
        #expect(edit.product.source == .typed && edit.product.sourceUrl == nil)
        edit.change(1, name: "Copper", amount: 1, unit: "mg")
        #expect(edit.product.facts[1].nutrientKey == nil)
    }

    @Test("Opening a line without changing it, or removing one, keeps the source")
    func untouched() {
        var edit = SupplementEdit(product)
        edit.change(0, name: "Magnesium", amount: 100, unit: "mg")
        edit.remove(1)
        #expect(edit.product.source == .nih)
        #expect(edit.product.facts.map(\.name) == ["Magnesium"])
        edit.add(name: " Iron ", amount: nil, unit: " ")
        #expect(edit.product.facts.last == SupplementFact(name: "Iron"))
        #expect(Set(edit.lines.map(\.id)).count == edit.lines.count)
    }

    @Test("Words longer than the server keeps are cut, never refused")
    func longest() {
        var edit = SupplementEdit(product)
        edit.name = String(repeating: "a", count: 200)
        edit.brand = String(repeating: "b", count: 200)
        edit.add(name: String(repeating: "c", count: 200), amount: 1, unit: String(repeating: "d", count: 40))
        #expect(edit.product.name.count == 160 && edit.product.brand?.count == 120)
        #expect(edit.product.facts.last?.name.count == 160 && edit.product.facts.last?.unit?.count == 24)
    }

    @Test("The amount starts empty and may stay empty")
    func emptyAmount() throws {
        var intake = SupplementIntake()
        #expect(intake.amount.isEmpty && intake.moments.isEmpty)
        #expect(intake.draft(product) == nil)
        intake.toggle(.morning)
        let draft = try #require(intake.draft(product))
        #expect(draft.units == nil && draft.remind && draft.daysOfWeek == nil && draft.planId == nil)
        let json = String(decoding: try JSONEncoder().encode(draft), as: UTF8.self)
        #expect(!json.contains("units\""))
    }

    @Test("A comma is a decimal; words and zero are not an amount")
    func amounts() {
        var intake = SupplementIntake()
        intake.toggle(.morning)
        intake.amount = "1,5"
        #expect(intake.draft(product)?.units == 1.5)
        for odd in ["two", "0", "-1", "nan"] {
            intake.amount = odd
            #expect(intake.amountIsOdd && intake.draft(product) == nil)
        }
    }

    @Test("Any time stands alone and has no reminder; some days need days")
    func moments() {
        var intake = SupplementIntake()
        intake.toggle(.morning)
        intake.toggle(.day)
        #expect(intake.moments == [.day])
        #expect(intake.draft(product)?.remind == false)
        intake.toggle(.evening)
        intake.toggle(.morning)
        #expect(intake.draft(product)?.moments == [.morning, .evening])
        intake.rule = .weekdays
        #expect(intake.draft(product) == nil)
        intake.toggle(weekday: 5)
        intake.toggle(weekday: 1)
        #expect(intake.draft(product)?.daysOfWeek == [1, 5])
    }

    @Test("Linked to a prescription: its moments, no amount and no second reminder")
    func linked() {
        let plan = Supplement(id: "plan-1", name: "Magnesium", unitsPerMoment: 2, moments: ["evening"])
        let draft = OwnSupplementDraft.linked(product, planId: "plan-1", prescription: plan)
        #expect(draft.planId == "plan-1" && draft.units == nil && !draft.remind)
        #expect(draft.moments == [.evening])
        #expect(OwnSupplementDraft.linked(product, planId: "x", prescription: nil).moments == [.day])
    }
}

@Suite("Supplement scan: the label's text")
struct LabelTextTests {
    private func piece(_ text: String, x: Double, y: Double, width: Double = 0.3) -> LabelPiece {
        LabelPiece(text: text, box: CGRect(x: x, y: y, width: width, height: 0.02))
    }

    @Test("A table's amounts join the names on their row; prose columns stay apart")
    func rows() {
        let lines = LabelText.lines([
            piece("15 %", x: 0.85, y: 0.302, width: 0.1), piece("Zinc", x: 0.1, y: 0.34), piece("100 mg", x: 0.6, y: 0.301, width: 0.1),
            piece("Magnesium", x: 0.1, y: 0.3), piece("5 mg", x: 0.6, y: 0.341, width: 0.1), piece("Keep dry", x: 0.1, y: 0.5), piece("Made in Switzerland", x: 0.6, y: 0.5),
        ])
        #expect(lines == ["Magnesium 100 mg 15 %", "Zinc 5 mg", "Keep dry", "Made in Switzerland"])
    }

    @Test("An amount with no name on its row keeps its own line; blanks go")
    func alone() {
        #expect(LabelText.lines([piece("60 capsules", x: 0.1, y: 0.8), piece("  ", x: 0.1, y: 0.1)]) == ["60 capsules"])
    }

    @Test("Only a product barcode counts")
    func barcode() {
        #expect(LabelText.barcode(["https://example.org", "7612345678900"]) == "7612345678900")
        #expect(LabelText.barcode(["LOT12345", "123"]) == nil)
    }

    @Test("Front and back together, each line once, the first barcode kept")
    func both() {
        let both = LabelReading(lines: ["A", "B"], barcode: nil).adding(LabelReading(lines: ["B", "C"], barcode: "12345678"))
        #expect(both == LabelReading(lines: ["A", "B", "C"], barcode: "12345678"))
    }
}

@Suite("Supplement scan: the service")
@MainActor
struct SupplementOwnServiceTests {
    /// Answers by path, as the prescribed and the own list are read at the same time.
    private func make(_ answers: [String: (Int, String)]) -> (SupplementService, MockTransport) {
        let transport = MockTransport(Array(repeating: { @Sendable request in
            let name = request.url.lastPathComponent
            let answer = answers[name] ?? (200, "[]")
            return HTTPResponse(status: answer.0, headers: ["Content-Type": "application/json"], body: Data(answer.1.utf8))
        }, count: 40))
        let store = InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture))
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: transport), store: store)
        let requester = AuthorizedRequester(sessions: sessions, transport: transport)
        let backend = SupabaseBackend(rest: PostgRESTClient(environment: Fixtures.environment, requester: requester),
                                      functions: EdgeFunctionClient(environment: Fixtures.environment, requester: requester),
                                      storage: StorageClient(environment: Fixtures.environment, requester: requester))
        let defaults = UserDefaults(suiteName: "supplement-scan-tests-\(UUID().uuidString)")!
        let service = SupplementService(backend: backend, auth: AuthService(sessions: sessions, state: AppState()),
                                        notifications: NotificationService(backend: backend, defaults: defaults), defaults: defaults)
        return (service, transport)
    }

    private func body(_ request: HTTPRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func sent(_ name: String, _ transport: MockTransport) -> [HTTPRequest] { transport.requests.filter { $0.url.lastPathComponent == name } }

    @Test("Both lists become one, the prescribed first")
    func both() async {
        let (service, _) = make(["member_supplements": (200, "[\(prescribedRow)]"), "member_own_supplements": (200, "[\(ownRow)]")])
        await service.load()
        #expect(service.supplements.map(\.isOwn) == [false, true])
        #expect(service.prescribed.map(\.id) == ["plan-1"])
        #expect(!service.ownFailed)
    }

    @Test("The own list failing never fails the prescribed one")
    func ownFails() async {
        let (service, _) = make(["member_supplements": (200, "[\(prescribedRow)]"), "member_own_supplements": (400, #"{"message":"boom"}"#)])
        await service.load()
        #expect(service.supplements.map(\.id) == ["plan-1"])
        #expect(service.ownFailed)
    }

    @Test("Signing out leaves nothing of the member behind")
    func reset() async {
        let (service, _) = make(["member_supplements": (200, "[\(prescribedRow)]"), "member_own_supplements": (200, "[\(ownRow)]")])
        await service.load()
        service.reset()
        #expect(service.phase == .idle)
        #expect(service.supplements.isEmpty)
    }

    @Test("A notification's Taken goes to the right place by its id, with nothing loaded")
    func coldStart() async throws {
        let (service, transport) = make(["member_log_supplement": (200, "{}"), "member_own_supplement_log": (200, "{}")])
        let today = ISO8601.dayString(Date())
        await service.logTaken(.init(moment: .evening, day: today, supplementIds: ["plan-1", "own:u-1"]))
        let logged = sent("member_own_supplement_log", transport)
        #expect(logged.count == 1)
        let own = try body(try #require(logged.first))
        #expect(own["p_id"] as? String == "u-1")
        #expect(own["p_moment"] as? String == "evening")
        #expect(own["p_taken"] as? Bool == true)
        let others = transport.requests.filter { request in
            guard let sent = request.body else { return false }
            return String(decoding: sent, as: UTF8.self).contains("plan-1")
        }
        #expect(others.count == 1)
        #expect(others.first?.url.lastPathComponent != "member_own_supplement_log")
    }

    @Test("Adding sends the draft; changing sends the bare id")
    func put() async throws {
        let (service, transport) = make(["member_own_supplement_put": (200, #"{"id":"own:u-1"}"#)])
        var intake = SupplementIntake()
        intake.toggle(.morning)
        let draft = try #require(intake.draft(.typed(name: "Zinc")))
        try await service.save(draft)
        try await service.save(draft, id: "own:u-1")
        let puts = try sent("member_own_supplement_put", transport).map(body)
        #expect(puts.count == 2)
        #expect(puts.first?["p_id"] == nil)
        #expect(puts.last?["p_id"] as? String == "u-1")
        let sentDraft = try #require(puts.first?["p_draft"] as? [String: Any])
        #expect(sentDraft["days_rule"] as? String == "daily")
        #expect(sentDraft["units"] == nil)
        #expect((sentDraft["product"] as? [String: Any])?["source"] as? String == "typed")
    }

    @Test("Refusals keep their meaning")
    func refusals() async {
        let (service, _) = make(["supplement-identify": (403, #"{"error":"consent_required"}"#)])
        await #expect(throws: FoodLifeError.consentRequired) { _ = try await service.identify(SupplementQuestion(query: "zinc", locale: "en")) }
        let (unread, _) = make(["supplement-identify": (422, #"{"error":"unreadable"}"#)])
        await #expect(throws: FoodLifeError.unreadable) { _ = try await unread.identify(SupplementQuestion(query: "zinc", locale: "en")) }
    }
}

@Suite("Supplement scan: the steps")
@MainActor
struct SupplementScanModelTests {
    private func make(_ status: Int, _ json: String, reading: LabelReading) -> (SupplementScanModel, MockTransport) {
        let transport = MockTransport(Array(repeating: { @Sendable _ in
            HTTPResponse(status: status, headers: ["Content-Type": "application/json"], body: Data(json.utf8))
        }, count: 20))
        let sessions = SessionManager(auth: SupabaseAuthClient(environment: Fixtures.environment, transport: transport),
                                      store: InMemorySessionStore(session: Fixtures.session(expiresAt: .distantFuture)))
        let requester = AuthorizedRequester(sessions: sessions, transport: transport)
        let backend = SupabaseBackend(rest: PostgRESTClient(environment: Fixtures.environment, requester: requester),
                                      functions: EdgeFunctionClient(environment: Fixtures.environment, requester: requester),
                                      storage: StorageClient(environment: Fixtures.environment, requester: requester))
        let service = SupplementService(backend: backend, auth: AuthService(sessions: sessions, state: AppState()), notifications: NotificationService(backend: backend))
        return (SupplementScanModel(service: service, read: { _ in reading }), transport)
    }

    private func settle(_ model: SupplementScanModel) async {
        for _ in 0..<200 where model.step == .reading || model.step == .searching { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test("Front, skip the back, search with the words and the barcode only, then the product")
    func scan() async throws {
        let (model, transport) = make(200, #"{"products":[{"ref":"r","name":"Zinc","per":"unit","source":"label","sure":"yes","facts":[]}],"needs_back":true}"#,
                                      reading: LabelReading(lines: ["Zinc"], barcode: "7612345678900"))
        model.picked([UIImage()])
        #expect(model.step == .turnOver)
        model.skipBack()
        #expect(model.step == .reading)
        await settle(model)
        #expect(model.step == .product)
        #expect(model.edit?.name == "Zinc")
        #expect(model.needsBack)
        let request = try #require(transport.requests.first)
        let data = try #require(request.body)
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(body.keys) == ["barcode", "lines", "locale"])
    }

    @Test("Nothing readable: back to the first page with a word, and no search")
    func unreadable() async {
        let (model, transport) = make(200, "{}", reading: LabelReading())
        model.picked([UIImage(), UIImage()])
        await settle(model)
        #expect(model.step == .start)
        #expect(model.notice != nil)
        #expect(transport.requests.isEmpty)
    }

    @Test("A refused search says so and the typed name can still be added")
    func refused() async {
        let (model, _) = make(429, #"{"error":"daily_limit"}"#, reading: LabelReading())
        model.typedName = "Zinc"
        model.searchTyped()
        #expect(model.step != .product)
        for _ in 0..<200 where model.notice == nil { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(model.step == .start)
        model.addByName()
        #expect(model.step == .product)
        #expect(model.edit?.product.source == .typed)
    }
}
