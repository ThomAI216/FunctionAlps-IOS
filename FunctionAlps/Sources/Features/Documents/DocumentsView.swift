import SwiftUI
import SafariServices

/// "Documents": everything the care team released to the member, newest first, filtered by kind. Each row has a
/// small sheet of paper in the kind's colour; the kind's NAME and a "New" label carry the meaning, never
/// the colour alone (rule 10). A file opens as a signed URL, a link on the members site, the plan on its own page,
/// all in the app where the app can show it, else in the in-app browser; the first open is recorded.
struct DocumentsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model: DocumentsViewModel?

    var body: some View {
        PaperScene(backLabel: String(localized: "tab.profile", defaultValue: "Profile"), look: .protein) {
            art
        } words: {
            PaperTitle(String(localized: "documents.title", defaultValue: "Documents"))
        } sheet: {
            if let model { content(model) } else { FALoadingState() }
        }
        .refreshable { await model?.load(force: true) }
        .task {
            if model == nil { model = DocumentsViewModel(service: dependencies.documents) }
            await model?.load()
            await openPendingReport()
        }
        .onChange(of: router.pendingReportId) { _, id in
            guard id != nil else { return }
            Task { await openPendingReport() }
        }
        .modifier(DocumentPresentations(model: model))
    }

    private var art: some View {
        VStack {
            Spacer(minLength: 0)
            HStack {
                Spacer(minLength: 0)
                FineArt(.sheets).frame(width: 226, height: 246)
            }
        }
        .padding(.trailing, -20)
        .padding(.bottom, 26)
    }

    /// A push tap (`functionalps://documents/report/<id>`) leaves the id on the router; the list opens that report once
    /// it is loaded, then clears it so Back does not reopen it.
    private func openPendingReport() async {
        guard let model, let id = router.pendingReportId else { return }
        if case .loading = model.state { return }
        router.pendingReportId = nil   // consumed, or nothing to open (empty / failed list): never left for a later visit
        if case .loaded = model.state { await model.openReport(id: id) }
    }

    @ViewBuilder
    private func content(_ model: DocumentsViewModel) -> some View {
        switch model.state {
        case .loading:
            FALoadingState(message: String(localized: "documents.loading", defaultValue: "Loading your documents…"))
        case .failed(let error):
            FAErrorState(title: String(localized: "documents.error.title", defaultValue: "Couldn't load your documents"), message: error.userMessage) {
                Task { await model.load(force: true) }
            }
        case .empty:
            FAEmptyState(
                title: String(localized: "documents.empty.title", defaultValue: "No documents yet"),
                message: String(localized: "documents.empty.message", defaultValue: "Reports, lab reports, resources and invoices from your care team will appear here."),
                systemImage: "doc.text"
            )
        case .loaded:
            list(model)
        }
    }

    private func list(_ model: DocumentsViewModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            DocumentFilterBar(selection: Binding(get: { model.filter }, set: { model.filter = $0 }), count: model.count(for:))
            rows(model)
        }
    }

    private func rows(_ model: DocumentsViewModel) -> some View {
        let docs = model.visible
        let entries = model.consultEntries
        return LazyVStack(alignment: .leading, spacing: 0) {
            if !entries.isEmpty {
                Text(String(localized: "documents.consult.header", defaultValue: "Your consultation reports"))
                    .font(FATypography.display(22, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
                    .accessibilityAddTraits(.isHeader)
                ForEach(entries) { entry in
                    ConsultReportRow(entry: entry, isOpening: model.openingId == entry.id) { Task { await model.open(entry) } }
                    PlanRule()
                }
            }
            if docs.isEmpty && entries.isEmpty {
                FAEmptyState(
                    title: String(localized: "documents.filter.empty.title", defaultValue: "Nothing here"),
                    message: String(localized: "documents.filter.empty.message", defaultValue: "No documents of this kind yet."),
                    systemImage: "tray"
                )
                .padding(.top, 24)
            }
            ForEach(docs) { doc in
                DocumentRow(doc: doc, isOpening: model.openingId == doc.id) { Task { await model.open(doc) } }
                PlanRule()
            }
        }
    }
}

/// What a tap can bring up: the file in the in-app browser, the plan or report page, or why it could not open.
private struct DocumentPresentations: ViewModifier {
    let model: DocumentsViewModel?
    @Environment(AppRouter.self) private var router

    // In three steps: as one chain it was too long for the compiler.
    func body(content: Content) -> some View {
        alerted(routed(sheets(content)))
    }

    private var page: Binding<DocumentsViewModel.Page?> { Binding(get: { model?.page }, set: { model?.page = $0 }) }
    private var htmlPage: Binding<DocumentsViewModel.HTMLPage?> { Binding(get: { model?.htmlPage }, set: { model?.htmlPage = $0 }) }
    private var hasError: Binding<Bool> { Binding(get: { model?.openError != nil }, set: { if !$0 { model?.dismissError() } }) }

    private func sheets(_ content: some View) -> some View {
        content
            .sheet(item: page) { page in DocumentSafariView(url: page.url).ignoresSafeArea() }
            .sheet(item: htmlPage) { page in DocumentHTMLSheet(title: page.title, html: page.html) }
    }

    private func routed(_ content: some View) -> some View {
        content
            .onChange(of: model?.articleToShow) { _, slug in
                if let slug { model?.articleToShow = nil; router.push(.read(slug)) }
            }
            .onChange(of: model?.showPlan ?? false) { _, show in
                if show { model?.showPlan = false; router.push(.carePlan) }
            }
            .onChange(of: model?.reportToShow) { _, id in
                if let id { model?.reportToShow = nil; router.push(.reportDoc(id)) }
            }
    }

    private func alerted(_ content: some View) -> some View {
        content.alert(String(localized: "documents.open.error.title", defaultValue: "Couldn't open this document"), isPresented: hasError) {
            Button(String(localized: "action.ok", defaultValue: "OK"), role: .cancel) {}
        } message: {
            Text(model?.openError?.userMessage ?? "")
        }
    }
}

/// One consultation report: the title, then the kind, the consultation's date, practitioner, mode and length,
/// "New" on the right. Tapping opens the report's release.
private struct ConsultReportRow: View {
    let entry: ConsultationReportEntry
    let isOpening: Bool
    let action: () -> Void

    var body: some View {
        let title = ConsultationReportsLogic.title(entry.report)
        let subtitle = ConsultationReportsLogic.subtitle(entry.report)
        let detail = [DocumentKind.report.label, subtitle].filter { !$0.isEmpty }.joined(separator: " · ")
        DocumentLine(title: title, detail: detail, kind: .report, isNew: entry.isNew, isOpening: isOpening, action: action)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([title, subtitle, entry.isNew ? String(localized: "documents.new", defaultValue: "New") : ""].filter { !$0.isEmpty }.joined(separator: ", "))
            .accessibilityAddTraits(.isButton)
    }
}

/// The filter: a horizontally scrolling strip of words, the chosen one on a soft pill.
private struct DocumentFilterBar: View {
    @Binding var selection: DocumentFilter
    let count: (DocumentFilter) -> Int

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(DocumentFilter.allCases) { filter in chip(filter) }
            }
            .padding(.vertical, 6)
        }
    }

    private func chip(_ filter: DocumentFilter) -> some View {
        let selected = selection == filter
        return Button { selection = filter } label: {
            Text(filter == .all ? filter.title : "\(filter.title) \(count(filter))")
                .font(FATypography.sans(15, selected ? .semibold : .regular, relativeTo: .subheadline))
                .foregroundStyle(selected ? HomeTheme.day.ink : HomeTheme.day.muted)
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(selected ? HomeTheme.day.green.opacity(0.1) : Color.clear, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// One document.
private struct DocumentRow: View {
    let doc: MemberDocument
    let isOpening: Bool
    let action: () -> Void

    var body: some View {
        let detail = [doc.kind.label, DocumentsLogic.subtitle(doc)].filter { !$0.isEmpty }.joined(separator: " · ")
        DocumentLine(title: doc.title, detail: detail, kind: doc.kind, isNew: doc.isNew, isOpening: isOpening, action: action)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibility)
            .accessibilityAddTraits(.isButton)
    }

    private var accessibility: String {
        var parts = [doc.kind.label, doc.title, DocumentsLogic.subtitle(doc)]
        if doc.isNew { parts.append(String(localized: "documents.new", defaultValue: "New")) }
        return parts.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// A hairline row: a small sheet of paper in the kind's colour, the words, then "New" or the chevron.
private struct DocumentLine: View {
    let title: String
    let detail: String
    let kind: DocumentKind
    let isNew: Bool
    let isOpening: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                paper
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Text(detail).font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if isNew {
                    Text(String(localized: "documents.new", defaultValue: "New"))
                        .font(FATypography.sans(13, .semibold, relativeTo: .caption)).foregroundStyle(Color.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Color(hex: 0xB04330), in: Capsule())
                } else {
                    PlanChevron()
                }
            }
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isOpening)
    }

    private var paper: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return ZStack {
            shape.fill(Color(hex: kind.tintHex))
            if isOpening {
                ProgressView().tint(Color.white)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(0..<4, id: \.self) { _ in
                        Rectangle().fill(Color.white.opacity(0.7)).frame(width: 28, height: 1)
                    }
                }
            }
        }
        .frame(width: 50, height: 64)
        .accessibilityHidden(true)
    }
}

/// `SFSafariViewController` (a system view, no package): renders a signed PDF inline and shares no cookies with
/// the app. Presented in a sheet.
struct DocumentSafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        return SFSafariViewController(url: url, configuration: config)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
