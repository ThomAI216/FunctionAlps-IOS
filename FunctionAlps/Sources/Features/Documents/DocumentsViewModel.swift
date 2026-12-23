import Foundation
import Observation

/// The Documents screen's state: which filter is on, which document is opening, what is presented, and
/// what to say when a document cannot be opened. View → ViewModel → Service (rule 1).
@MainActor
@Observable
final class DocumentsViewModel {
    /// A page or file to show in the in-app browser.
    struct Page: Identifiable, Equatable {
        let url: URL
        var id: String { url.absoluteString }
    }

    /// A resource's own HTML page, read from storage.
    struct HTMLPage: Identifiable, Equatable {
        let id: String
        let title: String
        let html: String
    }

    var filter: DocumentFilter = .all
    private(set) var openingId: String?
    var page: Page?
    /// Set when a tap resolves to the app's own plan page; the view pushes it and clears it.
    var showPlan = false
    /// Set when a consultation report is tapped: the view pushes its structured page (`Route.reportDoc`) and clears it.
    /// The PDF (its release) stays one tap away on that page ("Open PDF").
    var reportToShow: String?
    var htmlPage: HTMLPage?
    /// Set when a link is a library article: the view pushes the reader and clears it.
    var articleToShow: String?
    private(set) var openError: AppError?

    private let service: DocumentsService

    init(service: DocumentsService) { self.service = service }

    var state: Loadable<[MemberDocument]> { service.state }

    /// The consultation reports, own section on top of "All" and "Reports".
    var consultEntries: [ConsultationReportEntry] { filter.showsConsultReports ? service.consultEntries : [] }

    /// The list for the current filter, newest first. A report shown in the consultation section is not repeated.
    /// Empty while a filter matches nothing (own empty state).
    var visible: [MemberDocument] {
        let claimed = ConsultationReportsLogic.claimedDocumentIds(service.consultEntries)
        return DocumentsLogic.filtered(service.documents, by: filter).filter { !claimed.contains($0.id) }
    }

    /// Counts the filters can show; `nil`-free so the strip never reflows. A consultation report counts once.
    func count(for filter: DocumentFilter) -> Int {
        let claimed = ConsultationReportsLogic.claimedDocumentIds(service.consultEntries)
        let plain = service.documents.filter { filter.includes($0.kind) && !claimed.contains($0.id) }.count
        return plain + (filter.showsConsultReports ? service.consultEntries.count : 0)
    }

    var unseen: Int { DocumentsLogic.unseenCount(service.documents) }

    func load(force: Bool = false) async { await service.load(force: force) }

    func dismissError() { openError = nil }

    /// Opens a consultation report: the structured page is the default (it records the open once it shows); its PDF
    /// is that page's "Open PDF".
    func open(_ entry: ConsultationReportEntry) async {
        guard openingId == nil else { return }
        reportToShow = entry.report.reportId.lowercased()
    }

    /// A tapped push (`functionalps://documents/report/<id>`): opens that report once the list is loaded. An id the
    /// member has no report for just leaves her on the Documents page.
    func openReport(id: String) async {
        func find() -> ConsultationReportEntry? { service.consultEntries.first { $0.id.lowercased() == id.lowercased() } }
        // A report released a moment ago is not in a list loaded before the push: read it again once.
        if find() == nil { await service.load(force: true) }
        guard let entry = find() else { return }
        await open(entry)
    }

    /// Opens a document: resolves it, presents it, then records the open (never before it showed).
    func open(_ doc: MemberDocument) async {
        guard openingId == nil else { return }
        openingId = doc.id
        openError = nil
        defer { openingId = nil }
        do {
            switch try await service.resolve(doc) {
            case .browser(let url): page = Page(url: url)
            case .plan: showPlan = true
            case .article(let slug): articleToShow = slug
            case .report(let id, _): reportToShow = id
            case .resource(_, let web): page = Page(url: web)
            case .html(let html): htmlPage = HTMLPage(id: doc.id, title: doc.title, html: html)
            }
            await service.markSeen(doc)
        } catch let error as AppError {
            openError = error
        } catch {
            openError = .unknown(detail: String(describing: error))
        }
    }
}

extension DocumentFilter {
    /// The consultation reports sit on "All" and "Reports".
    var showsConsultReports: Bool { self == .all || self == .reports }
}
