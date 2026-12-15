import Foundation
import Testing
@testable import FunctionAlps

@Suite("Report doc — tolerant decoding, links, layout helpers")
struct ReportDocTests {
    /// The wire of `member_report_doc`: the wrapper, a doc with one block of every shape, an unknown block key, a block
    /// with an unknown content type, a bad line and unknown keys at every level.
    static let json = """
    {
     "report_id":"0b9c3a52-6f1e-4c1a-9d57-3f1f0a1d2e3b","consultation_id":"c1","language":"en","kind":"client_final",
     "links":{"magnesium-guide":"https://members.functionalps.ch/open/library/magnesium-guide?t=abc123"},
     "doc":{"v":2,"kind":"follow_up","language":"en","future":{"x":1},"blocks":[
      {"id":"b1","key":"summary","title":"Summary","shape":"prose","origin":"ai","extra":true,
       "content":{"type":"prose","paragraphs":[{"text":" You slept better. ","refs":["line:1"]},{"nope":1}]}},
      {"id":"b2","key":"internal_notes","title":"Hidden","shape":"prose","content":{"type":"prose","paragraphs":[{"text":"never shown"}]}},
      {"id":"b3","key":"since_last","title":"Since the last consultation","shape":"lines",
       "content":{"type":"lines","items":[{"text":"Energy is up","tag":"improved","ref":"line:2"},{"tag":"new"},{"text":"Bloating","tag":"worse"}]}},
      {"id":"b4","key":"agreed","title":"What we agreed","shape":"lines",
       "content":{"type":"lines","items":[{"text":"Walk after dinner","by":"client"},{"text":"Book labs","by":"clinician"}]}},
      {"id":"b5","key":"supplements","title":"Supplements","shape":"table",
       "content":{"type":"table","columns":[{"key":"item","label":"Supplement"},{"key":"dose","label":"Dose"}],
        "rows":[{"cells":{"item":"Magnesium","dose":300,"reason_kind":"base"},"tag":"new"},{"cells":{"item":"Zinc","dose":null}}]}},
      {"id":"b6","key":"meal_plan","title":"Your meal plan","shape":"plan",
       "content":{"type":"plan","plan":"meal","snapshot":{"v":1,"plan_id":"p","fingerprint":"f","name":"Week 1","start_date":"2026-12-14","days":7,"weeks":1,"people":1,"show_calories":false,
         "moments":[{"uid":"m1","type":"breakfast"},{"uid":"m2","type":"mid_morning_snack"}],
         "cells":[{"day_index":1,"moment_uid":"m2","titles":["Apple"],"portions":1,"note":null},{"day_index":0,"moment_uid":"m2","titles":["Nuts","Seeds"],"portions":1,"note":"a handful"},{"day_index":0,"moment_uid":"m1","titles":["Porridge"],"portions":1,"note":null}],
         "diets":["Gluten free"],"paused":["Dairy"],"readings":[]},
        "recipes":[{"cells":{"item":"Porridge","detail":"10 min"}}],"reasons":[{"kind":"base","text":"Steady energy"}]}},
      {"id":"b7","key":"exercise_plan","title":"Your exercise plan","shape":"plan",
       "content":{"type":"plan","plan":"exercise","sessions":[{"id":"2f1c9a52-6f1e-4c1a-9d57-3f1f0a1d2e3b","title":"Strength A","goal":"Legs","estMinutes":30,"blocks":[{"name":"Squat","mode":"reps","sets":3,"reps":10,"workSec":null,"restSec":60,"note":""},{"title":"bad"}]}]}},
      {"id":"b8","key":"resources","title":"Resources","shape":"lines",
       "content":{"type":"lines","items":[{"text":"Magnesium guide","resource":{"slug":"magnesium-guide","itemId":"i1"}}]}},
      {"id":"b9","key":"next_steps","title":"Next steps","shape":"lines",
       "content":{"type":"lines","items":[{"text":"See you in four weeks"}],"next":{"outcome":"date_set","appointment":{"startsAt":"2027-01-12T09:00:00.000Z","minutes":45,"typeLabel":"Follow-up","practitionerName":"Alessandra","where":null,"joinUrl":"https://meet.example/abc"}}}},
      {"id":"b10","key":"warning_signs","title":"Warning signs","shape":"lines","content":{"type":"hologram","items":[]}},
      {"id":"b11","key":"discussed","title":"What we talked about","shape":"prose","content":{"type":"prose","paragraphs":[]}}
     ]}
    }
    """

    static func payload(reportId: String) -> ReportDocPayload {
        let text = json.replacingOccurrences(of: "0b9c3a52-6f1e-4c1a-9d57-3f1f0a1d2e3b\",\"consultation_id", with: "\(reportId)\",\"consultation_id")
        return try! ReportDocPayload.decode(Data(text.utf8))!
    }

    private func decoded() throws -> ReportDocPayload { try #require(try ReportDocPayload.decode(Data(Self.json.utf8))) }

    @Test func nullIsNilNotAnError() throws {
        #expect(try ReportDocPayload.decode(Data("null".utf8)) == nil)
        #expect(try ReportDocPayload.decode(Data(" null\n".utf8)) == nil)
    }

    @Test func decodesTheWrapperAndKeepsDocumentOrder() throws {
        let p = try decoded()
        #expect(p.reportId == "0b9c3a52-6f1e-4c1a-9d57-3f1f0a1d2e3b" && p.consultationId == "c1" && p.language == "en" && p.kind == "client_final")
        let doc = try #require(p.doc)
        #expect(doc.version == 2 && doc.language == "en")
        // The unknown key `internal_notes` is dropped; every other block keeps its place.
        #expect(doc.blocks.map(\.key) == [.summary, .sinceLast, .agreed, .supplements, .mealPlan, .exercisePlan, .resources, .nextSteps, .warningSigns, .discussed])
        #expect(!doc.blocks.contains { $0.title == "Hidden" })
    }

    @Test func emptyAndUnknownBlocksAreNotShown() throws {
        let doc = try #require(try decoded().doc)
        // `warning_signs` has an unknown content type, `discussed` has no paragraph: neither is laid out.
        #expect(doc.visibleBlocks.map(\.key) == [.summary, .sinceLast, .agreed, .supplements, .mealPlan, .exercisePlan, .resources, .nextSteps])
    }

    @Test func proseAndLinesSkipWhatDoesNotRead() throws {
        let doc = try #require(try decoded().doc)
        guard case .prose(let paragraphs) = doc.blocks[0].content else { Issue.record("summary is prose"); return }
        #expect(paragraphs.map(\.text) == ["You slept better."], "trimmed, and the paragraph without text is skipped")
        guard case .lines(let since, _) = doc.blocks[1].content else { Issue.record("since_last is lines"); return }
        #expect(since.map(\.text) == ["Energy is up", "Bloating"], "the line with no text is skipped")
        #expect(since.map(\.tag) == ["improved", "worse"])
        guard case .lines(let agreed, _) = doc.blocks[2].content else { Issue.record("agreed is lines"); return }
        #expect(agreed.map(\.by) == ["client", "clinician"])
    }

    @Test func tableCellsKeepTheirOwnKeysAndNumbersReadAsText() throws {
        let doc = try #require(try decoded().doc)
        guard case .table(let columns, let rows) = doc.blocks[3].content else { Issue.record("supplements is a table"); return }
        #expect(columns.map(\.key) == ["item", "dose"])
        #expect(rows.count == 2)
        #expect(rows[0].cells["dose"] == "300", "a number is shown as text")
        #expect(rows[0].cells["reason_kind"] == "base", "snake_case cell keys are NOT converted to camelCase")
        #expect(rows[0].tag == "new")
        #expect(rows[1].cells["dose"] == nil, "a null cell is absent")
        let pairs = ReportDocLogic.pairs(row: rows[0], columns: columns).map { "\($0.label)=\($0.value)" }
        #expect(pairs == ["Supplement=Magnesium", "Dose=300", "=base"], "declared columns first; an undeclared key shows its value with no label")
        #expect(ReportDocLogic.pairs(row: rows[1], columns: columns).map(\.value) == ["Zinc"])
    }

    @Test func theMealPlanGridFollowsTheMomentOrder() throws {
        let doc = try #require(try decoded().doc)
        guard case .mealPlan(let plan) = doc.blocks[4].content, let snap = plan.snapshot else { Issue.record("meal plan with a snapshot"); return }
        #expect(snap.name == "Week 1" && snap.days == 7 && snap.diets == ["Gluten free"] && snap.paused == ["Dairy"])
        let grid = ReportDocLogic.grid(snap)
        #expect(grid.map(\.index) == [0, 1])
        #expect(grid[0].meals.map(\.moment) == ["Breakfast", "Mid morning snack"], "moments in the snapshot's order, a data key made readable")
        #expect(grid[0].meals[1].titles == ["Nuts", "Seeds"] && grid[0].meals[1].note == "a handful")
        #expect(plan.recipes.count == 1 && plan.reasons.map(\.text) == ["Steady energy"])
    }

    @Test func exerciseSessionsKeepTheirBlocksAndSkipTheBadOne() throws {
        let doc = try #require(try decoded().doc)
        guard case .exercisePlan(let sessions) = doc.blocks[5].content else { Issue.record("exercise plan"); return }
        #expect(sessions.count == 1 && sessions[0].title == "Strength A" && sessions[0].estMinutes == 30)
        #expect(sessions[0].blocks.map(\.name) == ["Squat"])
        #expect(sessions[0].blocks[0].sets == 3 && sessions[0].blocks[0].reps == 10 && sessions[0].blocks[0].restSec == 60)
    }

    @Test func nextStepsCarryTheAppointmentAndOnlyHttpsLinks() throws {
        let doc = try #require(try decoded().doc)
        guard case .lines(_, let next) = doc.blocks[7].content, case .dateSet(let appointment)? = next, let a = appointment else { Issue.record("date_set"); return }
        #expect(a.minutes == 45 && a.typeLabel == "Follow-up" && a.place == nil)
        #expect(ReportDocLogic.appointmentDate(a.startsAt) == Date(timeIntervalSince1970: 1799744400))
        #expect(ReportDocLogic.appointmentDate("2027-01-12T09:00:00Z") != nil)
        #expect(ReportDocLogic.httpsURL(a.joinUrl)?.absoluteString == "https://meet.example/abc")
        #expect(ReportDocLogic.httpsURL("http://meet.example/abc") == nil)
        #expect(ReportDocLogic.httpsURL("javascript:alert(1)") == nil)
        #expect(ReportDocLogic.httpsURL("functionalps://documents") == nil)
        #expect(ReportDocLogic.httpsURL(nil) == nil)
    }

    @Test func aBookingOutcomeDecodes() throws {
        let json = #"{"report_id":"r","doc":{"v":2,"blocks":[{"id":"n","key":"next_steps","title":"Next steps","content":{"type":"lines","items":[],"next":{"outcome":"client_books","bookingUrl":"https://members.functionalps.ch/book"}}}]}}"#
        let doc = try #require(try ReportDocPayload.decode(Data(json.utf8))?.doc)
        guard case .lines(_, let next) = doc.blocks[0].content, case .clientBooks(let url)? = next else { Issue.record("client_books"); return }
        #expect(url == "https://members.functionalps.ch/book")
        #expect(!doc.blocks[0].isEmpty, "a booking outcome is content even with no lines")
    }

    @Test func resourceLinksPreferTheServersAndStayOnTheMembersSite() throws {
        let p = try decoded()
        #expect(ReportDocLogic.resourceURL(slug: "magnesium-guide", links: p.links)?.absoluteString == "https://members.functionalps.ch/open/library/magnesium-guide?t=abc123")
        // No row in report_links: the tokenless link.
        #expect(ReportDocLogic.resourceURL(slug: "sleep-basics", links: [:])?.absoluteString == "https://members.functionalps.ch/open/library/sleep-basics")
        // A server link on another host is not trusted.
        #expect(ReportDocLogic.resourceURL(slug: "x", links: ["x": "https://evil.example/open/library/x"])?.absoluteString == "https://members.functionalps.ch/open/library/x")
        // A malformed slug is never turned into a link.
        #expect(ReportDocLogic.resourceURL(slug: "Bad Slug", links: [:]) == nil)
        #expect(ReportDocLogic.resourceURL(slug: "-x", links: [:]) == nil)
        #expect(ReportDocLogic.resourceURL(slug: "", links: [:]) == nil)
        // The app maps that https link to the Library locally (no network).
        let url = try #require(ReportDocLogic.resourceURL(slug: "magnesium-guide", links: p.links))
        #expect(AppRouter.universalLinkRoute(url)?.absoluteString == "functionalps://library/magnesium-guide")
    }

    @Test func aDocWithoutBlocksOrAnOldReportHasNothingToShow() throws {
        let old = try #require(try ReportDocPayload.decode(Data(#"{"report_id":"r","consultation_id":null,"language":"en","kind":"client_final","doc":null,"links":{}}"#.utf8)))
        #expect(old.doc == nil && old.links.isEmpty)
        let bad = try #require(try ReportDocPayload.decode(Data(#"{"report_id":"r","doc":"not an object","links":[1,2]}"#.utf8)))
        #expect(bad.doc == nil && bad.links.isEmpty, "a doc or links of the wrong shape reads as absent, never throws")
        let empty = try #require(try ReportDocPayload.decode(Data(#"{"report_id":"r","doc":{"v":2,"blocks":[]}}"#.utf8)))
        #expect(empty.doc?.visibleBlocks.isEmpty == true)
    }
}

/// The wire: `POST /rest/v1/rpc/member_report_doc` with `{"p_report_id": …}` under the member's bearer.
@Suite("SupabaseBackend — member_report_doc")
struct ReportDocBackendTests {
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

    @Test func callsTheFunctionWithTheReportId() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: ReportDocTests.json)
        let payload = try await make(transport).memberReportDoc(reportId: "rid-1")
        #expect(payload?.doc?.blocks.isEmpty == false)
        let request = try #require(transport.requests.first)
        #expect(request.method == .post)
        #expect(request.url.path.hasSuffix("/rest/v1/rpc/member_report_doc"))
        #expect(String(decoding: request.body ?? Data(), as: UTF8.self).contains("\"p_report_id\":\"rid-1\""))
        #expect(request.headers["Authorization"] == "Bearer access-1")
    }

    @Test func aNullAnswerIsNil() async throws {
        let transport = MockTransport()
        transport.enqueue(status: 200, json: "null")
        #expect(try await make(transport).memberReportDoc(reportId: "rid-2") == nil)
    }

    @Test func aRefusedCallThrowsTheMappedError() async {
        let transport = MockTransport()
        transport.enqueue(status: 404, json: #"{"message":"nope"}"#)
        await #expect(throws: AppError.self) { _ = try await make(transport).memberReportDoc(reportId: "rid-3") }
    }
}
