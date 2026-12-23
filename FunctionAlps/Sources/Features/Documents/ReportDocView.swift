import SwiftUI

/// One consultation report, laid out natively in the document's own block order (summary, since last time, what we
/// talked about, what we agreed, actions, supplements, meal plan, exercise plan, resources, next steps, warning signs).
/// Every word comes from the server's blocks; only the chrome (tags, buttons, "Day 1") is the app's, en + fr.
/// Resources open through their https link: mapped to the Library page locally when the app can show it.
/// The report's PDF stays one tap away.
struct ReportDocView: View {
    let reportId: String
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model: ReportDocViewModel?

    var body: some View {
        PaperScene(backLabel: String(localized: "documents.title", defaultValue: "Documents"), look: .green, minHeight: 340, wordsAtFoot: true) {
            art
        } words: {
            words
        } sheet: {
            if let model { content(model) } else { FALoadingState() }
        }
        .refreshable { await model?.load() }
        .task {
            if model == nil { model = ReportDocViewModel(reportId: reportId, service: dependencies.documents) }
            await model?.load()
        }
        .modifier(ReportPresentations(model: model))
    }

    /// Two sources whose waves cross, fading out where the words stand.
    private var art: some View {
        FineArt(.meet)
            .mask(LinearGradient(stops: [.init(color: .black, location: 0.48), .init(color: .black.opacity(0.14), location: 0.76)], startPoint: .top, endPoint: .bottom))
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let subtitle = model?.subtitle, !subtitle.isEmpty {
                Text(subtitle).font(FATypography.sans(15, relativeTo: .callout)).fixedSize(horizontal: false, vertical: true)
            }
            PaperTitle(model?.title ?? String(localized: "documents.consult.title.report", defaultValue: "Your consultation report"))
        }
    }

    @ViewBuilder
    private func content(_ model: ReportDocViewModel) -> some View {
        switch model.state {
        case .loading:
            FALoadingState(message: String(localized: "reportdoc.loading", defaultValue: "Loading your report…"))
        case .failed(let error):
            // `.unauthorized` signs the member out in the service; the page still says what happened (rule 5).
            FAErrorState(title: String(localized: "reportdoc.error.title", defaultValue: "Couldn't load your report"), message: error.userMessage) {
                Task { await model.load() }
            }
            pdfButton(model)
        case .empty:
            FAEmptyState(
                title: String(localized: "reportdoc.empty.title", defaultValue: "This report is a PDF"),
                message: String(localized: "reportdoc.empty.message", defaultValue: "The detailed view isn't available for this report. Open the PDF to read it."),
                systemImage: "doc.richtext"
            )
            pdfButton(model)
        case .loaded:
            ForEach(model.blocks) { block in
                BlockSection(block: block, links: model.links, open: openResource, openSession: { router.push(.training($0)) })
            }
            // A report released without its file has no PDF to offer: this page is the report.
            if model.entry?.document?.hasFile == true { pdfButton(model) }
        }
    }

    private func pdfButton(_ model: ReportDocViewModel) -> some View {
        Button { Task { await model.openPDF() } } label: {
            HStack(spacing: 8) {
                if model.isOpeningPDF { ProgressView() }
                Text(String(localized: "reportdoc.pdf", defaultValue: "Open PDF"))
            }
            .font(FATypography.sans(17, .semibold, relativeTo: .headline))
            .foregroundStyle(HomeTheme.day.green)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(HomeTheme.day.green.opacity(0.1), in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(model.isOpeningPDF)
        .accessibilityHint(String(localized: "reportdoc.pdf.hint", defaultValue: "Opens the report as a PDF"))
    }

    private func openResource(_ url: URL) { router.open(url) }
}

/// The PDF in the in-app browser, or why it could not open.
private struct ReportPresentations: ViewModifier {
    let model: ReportDocViewModel?

    func body(content: Content) -> some View {
        content
            .sheet(item: Binding(get: { model?.page }, set: { model?.page = $0 })) { page in
                DocumentSafariView(url: page.url).ignoresSafeArea()
            }
            .alert(
                String(localized: "documents.open.error.title", defaultValue: "Couldn't open this document"),
                isPresented: Binding(get: { model?.pdfError != nil }, set: { if !$0 { model?.dismissPDFError() } })
            ) {
                Button(String(localized: "action.ok", defaultValue: "OK"), role: .cancel) {}
            } message: {
                Text(model?.pdfError?.userMessage ?? "")
            }
    }
}

/// One block: its server title, then its content by shape.
private struct BlockSection: View {
    let block: ReportBlock
    let links: [String: String]
    let open: (URL) -> Void
    let openSession: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !block.title.isEmpty { FuelHeading(block.title) }
            shape
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var shape: some View {
        switch block.content {
        case .prose(let paragraphs):
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, p in
                if !p.text.isEmpty { Text(p.text).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4).fixedSize(horizontal: false, vertical: true) }
            }
        case .lines(let items, let next):
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                LineRow(item: item, links: links, open: open)
                PlanRule()
            }
            if let next { NextView(next: next) }
        case .table(let columns, let rows):
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                RowView(row: row, columns: columns)
                PlanRule()
            }
        case .mealPlan(let plan):
            MealPlanView(plan: plan)
        case .exercisePlan(let sessions):
            ForEach(sessions) { session in
                SessionView(session: session, open: openSession)
                PlanRule()
            }
        case .unknown:
            EmptyView()
        }
    }
}

private func tagLabel(_ tag: String) -> String? {
    switch tag {
    case "improved": return String(localized: "reportdoc.tag.improved", defaultValue: "Improved")
    case "new": return String(localized: "reportdoc.tag.new", defaultValue: "New")
    case "same": return String(localized: "reportdoc.tag.same", defaultValue: "Same")
    case "worse": return String(localized: "reportdoc.tag.worse", defaultValue: "Worse")
    case "open": return String(localized: "reportdoc.tag.open", defaultValue: "Open question")
    default: return nil
    }
}

/// A word on a soft pill. The word carries the meaning; the colour only helps the eye.
private struct TagChip: View {
    let text: String
    var tag: String? = nil

    private var ground: Color {
        switch tag {
        case "improved": Color(hex: 0xD3E7D9)
        case "new": Color(hex: 0xDDE0F4)
        case "worse": Color(hex: 0xF3DAD3)
        default: Color(hex: 0xE4E1D3)
        }
    }

    var body: some View {
        Text(text).font(FATypography.sans(13, .medium, relativeTo: .caption)).foregroundStyle(HomeTheme.day.ink)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(ground, in: Capsule())
    }
}

private struct LineRow: View {
    let item: ReportLine
    let links: [String: String]
    let open: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(item.text).font(FATypography.sans(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let tag = item.tag, let label = tagLabel(tag) { TagChip(text: label, tag: tag) }
            }
            if let by = item.by { byChip(by) }
            if let slug = item.resourceSlug, let url = ReportDocLogic.resourceURL(slug: slug, links: links) {
                Button { open(url) } label: {
                    Label(String(localized: "reportdoc.resource.open", defaultValue: "Open"), systemImage: "arrow.up.right")
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(String(localized: "reportdoc.resource.open", defaultValue: "Open")): \(item.text)")
            }
        }
        .padding(.vertical, 10)
    }

    @ViewBuilder private func byChip(_ by: String) -> some View {
        switch by {
        case "client": TagChip(text: String(localized: "reportdoc.by.client", defaultValue: "You"))
        case "clinician": TagChip(text: String(localized: "reportdoc.by.clinician", defaultValue: "Your practitioner"))
        default: EmptyView()
        }
    }
}

private struct RowView: View {
    let row: ReportRow
    let columns: [ReportColumn]

    var body: some View {
        let pairs = ReportDocLogic.pairs(row: row, columns: columns)
        VStack(alignment: .leading, spacing: 3) {
            if let tag = row.tag, let label = tagLabel(tag) { TagChip(text: label, tag: tag) }
            ForEach(Array(pairs.enumerated()), id: \.offset) { index, pair in
                if index == 0 {
                    Text(pair.value).font(FATypography.sans(16, .semibold, relativeTo: .body))
                } else {
                    Text(pair.label.isEmpty ? pair.value : "\(pair.label): \(pair.value)")
                        .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
    }
}

private struct NextView: View {
    let next: ReportNext

    var body: some View {
        switch next {
        case .dateSet(let appointment):
            if let a = appointment { appointmentView(a) }
        case .clientBooks(let bookingURL):
            if let url = ReportDocLogic.httpsURL(bookingURL) {
                Link(destination: url) {
                    Text(String(localized: "reportdoc.next.book", defaultValue: "Book your next appointment"))
                        .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(Color.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20).padding(.vertical, 12)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(HomeTheme.day.button, in: Capsule())
                        .contentShape(Capsule())
                }
            }
        }
    }

    @ViewBuilder private func appointmentView(_ a: ReportAppointment) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let date = ReportDocLogic.appointmentDate(a.startsAt) {
                Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                    .font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            }
            let detail = [a.typeLabel, a.practitionerName,
                          a.minutes.map { String(format: String(localized: "documents.consult.minutes", defaultValue: "%d min"), $0) },
                          a.place].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            if !detail.isEmpty { Text(detail).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted) }
            if let url = ReportDocLogic.httpsURL(a.joinUrl) {
                Link(destination: url) {
                    Label(String(localized: "reportdoc.next.join", defaultValue: "Open the video link"), systemImage: "video")
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                        .frame(minHeight: 44, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}

private struct MealPlanView: View {
    let plan: ReportMealPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let snap = plan.snapshot {
                if let name = snap.name, !name.isEmpty { Text(name).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink) }
                if !snap.diets.isEmpty { labelled(String(localized: "reportdoc.meal.diets", defaultValue: "Diets"), snap.diets.joined(separator: ", ")) }
                if !snap.paused.isEmpty { labelled(String(localized: "reportdoc.meal.paused", defaultValue: "Paused"), snap.paused.joined(separator: ", ")) }
                ForEach(ReportDocLogic.grid(snap), id: \.index) { day in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(String(format: String(localized: "reportdoc.day", defaultValue: "Day %d"), day.index + 1))
                            .font(FATypography.display(19, relativeTo: .title3)).foregroundStyle(HomeTheme.day.ink)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(Array(day.meals.enumerated()), id: \.offset) { _, meal in
                            Text("\(meal.moment): \(meal.titles.joined(separator: " / "))" + (meal.note.map { " (\($0))" } ?? ""))
                                .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            ForEach(Array(plan.recipes.enumerated()), id: \.offset) { _, row in
                RowView(row: row, columns: [])
            }
            ForEach(Array(plan.reasons.enumerated()), id: \.offset) { _, reason in
                Text(reason.text).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func labelled(_ label: String, _ value: String) -> some View {
        Text("\(label): \(value)").font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted).fixedSize(horizontal: false, vertical: true)
    }
}

private struct SessionView: View {
    let session: ReportSession
    let open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.title).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            if let goal = session.goal, !goal.isEmpty { Text(goal).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted) }
            if let minutes = session.estMinutes, minutes > 0 {
                Text(String(format: String(localized: "documents.consult.minutes", defaultValue: "%d min"), minutes))
                    .font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
            }
            ForEach(Array(session.blocks.enumerated()), id: \.offset) { _, block in
                Text(line(block)).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink).fixedSize(horizontal: false, vertical: true)
            }
            if UUID(uuidString: session.id) != nil {
                Button { open(session.id.lowercased()) } label: {
                    Label(String(localized: "reportdoc.session.open", defaultValue: "Open the session"), systemImage: "figure.strengthtraining.traditional")
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                        .frame(minHeight: 44, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }

    private func line(_ b: ReportSession.Block) -> String {
        var parts = [b.name]
        if let sets = b.sets, sets > 0 { parts.append(String(format: String(localized: "reportdoc.sets", defaultValue: "%d sets"), sets)) }
        if b.mode == "reps", let reps = b.reps, reps > 0 { parts.append(String(format: String(localized: "reportdoc.reps", defaultValue: "%d reps"), reps)) }
        if b.mode == "time", let work = b.workSec, work > 0 { parts.append(String(format: String(localized: "reportdoc.work", defaultValue: "%d s"), work)) }
        if let rest = b.restSec, rest > 0 { parts.append(String(format: String(localized: "reportdoc.rest", defaultValue: "%d s rest"), rest)) }
        if let note = b.note, !note.isEmpty { parts.append(note) }
        return parts.joined(separator: " · ")
    }
}
