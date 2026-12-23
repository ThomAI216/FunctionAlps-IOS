import Foundation
import Observation

/// One consultation report as a structured page: loads the frozen document, shows it, and keeps the report's PDF one
/// tap away. View → ViewModel → Service (rule 1).
@MainActor
@Observable
final class ReportDocViewModel {
    private(set) var state: Loadable<ReportDocPayload> = .loading
    /// The PDF (or members page), in the in-app browser.
    var page: DocumentsViewModel.Page?
    private(set) var isOpeningPDF = false
    private(set) var pdfError: AppError?

    let reportId: String
    private let service: DocumentsService

    init(reportId: String, service: DocumentsService) {
        self.reportId = reportId.lowercased()
        self.service = service
    }

    /// The list row this page belongs to (title, date, practitioner); nil when the list is not loaded.
    var entry: ConsultationReportEntry? { service.entry(reportId: reportId) }
    var title: String { entry.map { ConsultationReportsLogic.title($0.report) } ?? String(localized: "documents.consult.title.report", defaultValue: "Your consultation report") }
    var subtitle: String { entry.map { ConsultationReportsLogic.subtitle($0.report) } ?? "" }
    var links: [String: String] { state.value?.links ?? [:] }
    var blocks: [ReportBlock] { state.value?.doc?.visibleBlocks ?? [] }

    func load() async {
        state = .loading
        do {
            guard let payload = try await service.reportDoc(reportId: reportId), let doc = payload.doc, !doc.visibleBlocks.isEmpty else {
                // Not available as a document (a report approved before the structured form, or not released): the PDF is the way.
                state = .empty
                return
            }
            state = .loaded(payload)
            if let release = entry?.document { await service.markSeen(release) }   // "New" goes once the report showed
        } catch let error as AppError {
            Log.error(error, in: Log.data, context: "documents.reportDoc")
            state = .failed(error)
        } catch {
            state = .failed(.unknown(detail: String(describing: error)))
        }
    }

    func openPDF() async {
        guard !isOpeningPDF, let entry else { if entry == nil { pdfError = .notFound }; return }
        isOpeningPDF = true
        pdfError = nil
        defer { isOpeningPDF = false }
        do {
            switch try await service.resolve(entry) {
            case .browser(let url): page = DocumentsViewModel.Page(url: url)
            case .report(_, let web), .resource(_, let web): page = DocumentsViewModel.Page(url: web)
            case .plan, .article, .html: break
            }
            if let release = entry.document { await service.markSeen(release) }
        } catch let error as AppError {
            pdfError = error
        } catch {
            pdfError = .unknown(detail: String(describing: error))
        }
    }

    func dismissPDFError() { pdfError = nil }
}
