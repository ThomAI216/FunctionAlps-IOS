import Foundation
import Testing
@testable import FunctionAlps

@Suite("Consultation reports — decoding, join, routing")
struct ConsultationReportsTests {
    static let a = "0b9c3a52-6f1e-4c1a-9d57-3f1f0a1d2e3b"
    static let b = "7d2a9e10-1c3b-4f55-8a64-5e9b7c0d1f22"

    /// The wire of `member_consultation_reports()`: newest consultation first; the second row is sparse.
    static let json = """
    [
     {"report_id":"\(a)","report_kind":"client_final","consultation_id":"c1","consultation_at":"2026-12-10T09:00:00.000+00:00","call_kind":"follow_up","practitioner_first_name":"Alessandra","practitioner_last_name":"Ginsburg","practitioner_name":"Alessandra Ginsburg","is_video":true,"duration_minutes":45},
     {"report_id":"\(b)","report_kind":"kickoff","consultation_id":null,"consultation_at":null,"call_kind":null,"practitioner_first_name":null,"practitioner_last_name":null,"practitioner_name":null,"is_video":null,"duration_minutes":null}
    ]
    """

    func reports() throws -> [ConsultationReport] { try JSON.decode([ConsultationReport].self, from: Data(Self.json.utf8)) }

    private func release(_ id: String, linkPath: String?, kind: DocumentKind = .report) -> MemberDocument {
        MemberDocument(id: id, kind: kind, title: "Report", sentAt: Date(timeIntervalSince1970: 1_800_000_000), hasFile: true, linkPath: linkPath)
    }

    @Test func decodesTheFunctionRowsAndToleratesNulls() throws {
        let r = try reports()
        #expect(r.count == 2)
        #expect(r[0].reportId == Self.a && r[0].reportKind == "client_final" && r[0].consultationAt != nil)
        #expect(r[0].practitionerFirstName == "Alessandra" && r[0].isVideo == true && r[0].durationMinutes == 45)
        #expect(r[1].consultationAt == nil && r[1].practitionerName == nil && r[1].durationMinutes == nil)
        // Only the report id is required; a bad date or number reads as nil, never a failed list.
        let odd = try JSON.decode([ConsultationReport].self, from: Data(#"[{"report_id":"x","consultation_at":"not a date","duration_minutes":"soon"}]"#.utf8))
        #expect(odd.count == 1 && odd[0].consultationAt == nil && odd[0].durationMinutes == nil)
    }

    @Test func aReleaseLinkPathNamesItsReport() {
        #expect(ConsultationReportsLogic.reportId(fromLinkPath: "/dashboard/reports/\(Self.a)") == Self.a)
        #expect(ConsultationReportsLogic.reportId(fromLinkPath: "/dashboard/reports/\(Self.a.uppercased())?x=1") == Self.a)
        #expect(ConsultationReportsLogic.reportId(fromLinkPath: "/dashboard/reports/not-an-id") == nil)
        #expect(ConsultationReportsLogic.reportId(fromLinkPath: "/dashboard/plan") == nil)
        #expect(ConsultationReportsLogic.reportId(fromLinkPath: nil) == nil)
    }

    @Test func reportsJoinTheirReleaseNewestFirst() throws {
        let docs = [
            release("rel-a", linkPath: "/dashboard/reports/\(Self.a)"),
            release("rel-plan", linkPath: "/dashboard/plan", kind: .carePlan),
            release("rel-other", linkPath: nil),
        ]
        let entries = ConsultationReportsLogic.entries(reports: try reports().reversed(), documents: docs)
        #expect(entries.map(\.id) == [Self.a, Self.b], "dated first, undated last")
        #expect(entries[0].document?.id == "rel-a")
        #expect(entries[1].document == nil, "no live release row: the entry still shows, and opens the report's page")
        #expect(ConsultationReportsLogic.claimedDocumentIds(entries) == ["rel-a"])
        #expect(entries[0].isNew && !entries[1].isNew)
        // A non-report release is never claimed even when its path looks like a report.
        let wrongKind = ConsultationReportsLogic.entries(reports: try reports(), documents: [release("x", linkPath: "/dashboard/reports/\(Self.a)", kind: .invoice)])
        #expect(wrongKind[0].document == nil)
    }

    @Test func theCardSaysOnlyWhatTheRowHas() throws {
        let r = try reports()
        let full = ConsultationReportsLogic.subtitle(r[0])
        #expect(full.contains("Alessandra") && full.contains("45") && full.contains("2026"))
        #expect(ConsultationReportsLogic.subtitle(r[1]).isEmpty)
        #expect(ConsultationReportsLogic.title(r[0]) != ConsultationReportsLogic.title(r[1]), "kick-off has its own title")
        // The full name's first word stands in when the first name is missing.
        let named = ConsultationReport(reportId: Self.a, practitionerName: "Thomas Convent")
        #expect(ConsultationReportsLogic.subtitle(named).contains("Thomas") && !ConsultationReportsLogic.subtitle(named).contains("Convent"))
    }

    @Test func theDeepLinkIsDocumentsReportId() throws {
        #expect(ConsultationReportsLogic.route(reportId: Self.a.uppercased())?.absoluteString == "functionalps://documents/report/\(Self.a)")
        #expect(ConsultationReportsLogic.route(reportId: "../../x") == nil)
        #expect(ConsultationReportsLogic.linkPath(reportId: Self.a.uppercased()) == "/dashboard/reports/\(Self.a)")
        #expect(DocumentsLogic.webURL(linkPath: ConsultationReportsLogic.linkPath(reportId: Self.a))?.host == "members.functionalps.ch")
    }

    @Test func aPushForAReleasedReportRoutes() throws {
        func data(_ text: String) throws -> JSONValue { try TrackJSON.decode(JSONValue.self, from: Data(text.utf8)) }
        let item = try data(#"{"items":[{"kind":"report","report_id":"\#(Self.a)","report_event":"new_report"}],"count":1}"#)
        #expect(NotificationRouting.route(data: item)?.absoluteString == "functionalps://documents/report/\(Self.a)")
        let own = try data(#"{"route":"functionalps://documents/report/\#(Self.b)","items":[]}"#)
        #expect(NotificationRouting.route(data: own)?.absoluteString == "functionalps://documents/report/\(Self.b)")
        let noId = try data(#"{"items":[{"kind":"report","report_event":"new_report"}]}"#)
        #expect(NotificationRouting.route(data: noId)?.absoluteString == "functionalps://documents")
    }

    @Test("documents/report/<id> opens Documents on the Profile tab and leaves the id for the page; a bad id leaves none")
    @MainActor
    func routerParse() throws {
        let router = AppRouter()
        router.open(try #require(URL(string: "functionalps://documents/report/\(Self.a.uppercased())")))
        #expect(router.tab == .profile && router.profilePath == [.documents])
        #expect(router.pendingReportId == Self.a)
        router.pendingReportId = nil
        router.open(try #require(URL(string: "functionalps://documents/report/nope")))
        #expect(router.profilePath == [.documents] && router.pendingReportId == nil)
        router.open(try #require(URL(string: "functionalps://documents")))
        #expect(router.pendingReportId == nil)
    }
}
