import Foundation
import Observation

/// The member's released documents as one shared, observable value, plus the "a draft plan is being prepared"
/// flag the plan screen needs. Keyed BY PATIENT like `LabResultsService`: `AppDependencies` outlives a sign-out,
/// so a load first asks who is signed in and drops anything held for someone else.
@MainActor
@Observable
final class DocumentsService {
    private(set) var state: Loadable<[MemberDocument]> = .loading
    private(set) var isRefreshing = false
    /// A plan exists but is still a draft. Fails closed: any error reads as "no".
    private(set) var hasDraftPlan = false
    /// The member's consultation reports (`member_consultation_reports()`), newest consultation first, each joined with
    /// the release that opens it. Fails soft: when the function cannot be read the section is simply absent and the
    /// reports stay in the plain list (nothing is hidden by a failed read).
    private(set) var consultEntries: [ConsultationReportEntry] = []

    private let backend: any FunctionAlpsBackend
    private let members: MemberService
    private let auth: AuthService
    private let now: @Sendable () -> Date
    private var patientId: String?
    private var inflight: Task<Void, Never>?

    init(backend: any FunctionAlpsBackend, members: MemberService, auth: AuthService, now: @escaping @Sendable () -> Date = { Date() }) {
        self.backend = backend
        self.members = members
        self.auth = auth
        self.now = now
    }

    var documents: [MemberDocument] { state.value ?? [] }

    func load(force: Bool = false) async {
        if let running = inflight { await running.value; if !force { return } }
        let task = Task { [weak self] in
            guard let self else { return }
            await self.fetch(force: force)
        }
        inflight = task
        await task.value
        inflight = nil
    }

    private func adopt(_ member: Member) {
        if member.patientId != patientId {
            patientId = member.patientId
            state = .loading
            hasDraftPlan = false
            consultEntries = []
        }
    }

    private func fetch(force: Bool) async {
        do {
            let member = try await members.currentMember(forceRefresh: true)   // medical records: the patient is always re-confirmed with the server, never taken from the member cache
            adopt(member)
            var firstLoad = false
            if case .loading = state { firstLoad = true }
            guard force || firstLoad else { return }
            isRefreshing = !firstLoad
            defer { isRefreshing = false }
            let docs = DocumentsLogic.sorted(try await backend.memberDocuments())
            var reports: [ConsultationReport] = []
            do {
                reports = try await backend.memberConsultationReports()
            } catch let error as AppError {
                if case .unauthorized = error { throw error }
                Log.error(error, in: Log.data, context: "documents.consultReports")
            } catch {
                Log.error(.unknown(detail: String(describing: error)), in: Log.data, context: "documents.consultReports")
            }
            consultEntries = ConsultationReportsLogic.entries(reports: reports, documents: docs)
            state = docs.isEmpty && consultEntries.isEmpty ? .empty : .loaded(docs)
        } catch MemberService.MemberError.notRegistered {
            patientId = nil
            state = .empty
        } catch let error as AppError {
            Log.error(error, in: Log.data, context: "documents.load")
            if case .unauthorized = error {
                forget()
                await auth.handleUnauthorized()
                return
            }
            if case .loaded = state { return }
            state = .failed(error)
        } catch {
            if case .loaded = state { return }
            state = .failed(.unknown(detail: String(describing: error)))
        }
    }

    /// The plan screen's read. Never throws: a failure means "not known", which shows nothing extra.
    func loadDraftPlan() async {
        guard let member = try? await members.currentMember(forceRefresh: true) else { return }
        adopt(member)
        hasDraftPlan = (try? await backend.hasDraftPlan()) ?? false
    }

    /// The listed consultation report with this id (nil before the list is loaded or for an id the member has no report for).
    func entry(reportId: String) -> ConsultationReportEntry? {
        consultEntries.first { $0.report.reportId.lowercased() == reportId.lowercased() }
    }

    /// The report's structured document (`member_report_doc`). nil: the function answered `null`. A 401 signs the member out,
    /// like the list does; any other error is the caller's to show.
    func reportDoc(reportId: String) async throws -> ReportDocPayload? {
        do {
            return try await backend.memberReportDoc(reportId: reportId)
        } catch let error as AppError {
            if case .unauthorized = error {
                forget()
                await auth.handleUnauthorized()
            }
            throw error
        }
    }

    /// What a tap on a consultation report does: its release when there is one (file or link, as any document),
    /// else the report's page on the members site. Never opens anything the database did not send.
    func resolve(_ entry: ConsultationReportEntry) async throws -> DocumentDestination {
        if let doc = entry.document { return try await resolve(doc) }
        guard let url = DocumentsLogic.webURL(linkPath: ConsultationReportsLogic.linkPath(reportId: entry.report.reportId)) else { throw AppError.notFound }
        return .browser(url)
    }

    /// What a tap on `doc` does: reads the release's file row, signs the object when there is one, and says
    /// where to go. The member's first open is recorded afterwards by `markSeen`.
    func resolve(_ doc: MemberDocument) async throws -> DocumentDestination {
        var file: DocumentFile?
        if doc.hasFile || doc.linkPath == nil { file = try await backend.memberDocumentFile(releaseId: doc.id) }
        switch DocumentsLogic.plan(for: doc, file: file) {
        case .sign(let bucket, let path):
            return .browser(try await backend.signedDocumentURL(bucket: bucket, path: path))
        case .destination(.report(let id, let web)):
            return try await hasReportPage(id) ? .report(id: id, web: web) : .browser(web)
        case .destination(.resource(let id, let web)):
            return try await resourcePage(id).map { DocumentDestination.html($0) } ?? .browser(web)
        case .destination(let destination):
            return destination
        case .unavailable:
            throw AppError.notFound
        }
    }

    /// Whether the report page would have something to show. A failed read says no (the members site still opens);
    /// a 401 has already signed the member out in `reportDoc` and is passed on.
    private func hasReportPage(_ reportId: String) async throws -> Bool {
        do {
            return try await reportDoc(reportId: reportId)?.doc?.visibleBlocks.isEmpty == false
        } catch let error as AppError {
            if case .unauthorized = error { throw error }
            Log.error(error, in: Log.data, context: "documents.reportDoc")
            return false
        }
    }

    /// The resource's own file, or nil (no grant, no file yet, a failed read): the members site then opens.
    private func resourcePage(_ resourceId: String) async throws -> String? {
        do {
            return try await backend.memberResourceHTML(resourceId: resourceId)
        } catch let error as AppError {
            if case .unauthorized = error {
                forget()
                await auth.handleUnauthorized()
                throw error
            }
            Log.error(error, in: Log.data, context: "documents.resource")
            return nil
        }
    }

    /// Records the open, then reflects it locally so "New" goes at once. A failed stamp is only logged.
    func markSeen(_ doc: MemberDocument) async {
        guard doc.isNew else { return }
        do {
            try await backend.markDocumentSeen(releaseId: doc.id)
        } catch {
            if let error = error as? AppError { Log.error(error, in: Log.data, context: "documents.markSeen") }
            return
        }
        guard case .loaded(let docs) = state else { return }
        let stamp = now()
        state = .loaded(docs.map { $0.id == doc.id ? $0.seen(at: stamp) : $0 })
        consultEntries = consultEntries.map {
            $0.document?.id == doc.id ? ConsultationReportEntry(report: $0.report, document: $0.document?.seen(at: stamp)) : $0
        }
    }

    func forget() {
        patientId = nil
        state = .loading
        hasDraftPlan = false
        consultEntries = []
    }
}

extension MemberDocument {
    func seen(at date: Date) -> MemberDocument {
        MemberDocument(id: id, kind: kind, title: title, sentAt: sentAt, firstSeenAt: firstSeenAt ?? date,
                       hasFile: hasFile, linkPath: linkPath, hasPreview: hasPreview, fromName: fromName)
    }
}
