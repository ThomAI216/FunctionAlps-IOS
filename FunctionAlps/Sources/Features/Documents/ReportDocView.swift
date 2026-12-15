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
        VStack(spacing: 0) {
            CenteredHeader(title: model?.title ?? String(localized: "documents.consult.title.report", defaultValue: "Your consultation report"), hairline: true)
            if let model { content(model) } else { FALoadingState() }
        }
        .faWall()
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if model == nil { model = ReportDocViewModel(reportId: reportId, service: dependencies.documents) }
            await model?.load()
        }
    }

    @ViewBuilder
    private func content(_ model: ReportDocViewModel) -> some View {
        @Bindable var model = model
        Group {
            switch model.state {
            case .loading:
                FALoadingState(message: String(localized: "reportdoc.loading", defaultValue: "Loading your report…"))
            case .failed(let error):
                ScrollView {
                    VStack(spacing: 12) {
                        FACard {
                            // `.unauthorized` signs the member out in the service; the card still says what happened (rule 5).
                            FAErrorState(title: String(localized: "reportdoc.error.title", defaultValue: "Couldn't load your report"), message: error.userMessage) {
                                Task { await model.load() }
                            }
                        }
                        pdfButton(model)
                    }
                    .padding(16)
                }
            case .empty:
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        FAEmptyState(
                            title: String(localized: "reportdoc.empty.title", defaultValue: "This report is a PDF"),
                            message: String(localized: "reportdoc.empty.message", defaultValue: "The detailed view isn't available for this report. Open the PDF to read it."),
                            systemImage: "doc.richtext"
                        )
                        pdfButton(model)
                    }
                    .padding(16).padding(.bottom, FASpacing.navBarClearance)
                }
            case .loaded:
                ScrollView(showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        if !model.subtitle.isEmpty {
                            Text(model.subtitle).font(FATypography.callout).foregroundStyle(ProfilePalette.muted)
                        }
                        ForEach(model.blocks) { block in
                            BlockCard(block: block, links: model.links, open: openResource, openSession: { router.push(.training($0)) })
                        }
                        pdfButton(model)
                    }
                    .padding(16).padding(.bottom, FASpacing.navBarClearance)
                }
                .refreshable { await model.load() }
            }
        }
        .sheet(item: $model.page) { page in
            DocumentSafariView(url: page.url).ignoresSafeArea()
        }
        .alert(
            String(localized: "documents.open.error.title", defaultValue: "Couldn't open this document"),
            isPresented: Binding(get: { model.pdfError != nil }, set: { if !$0 { model.dismissPDFError() } })
        ) {
            Button(String(localized: "action.ok", defaultValue: "OK"), role: .cancel) {}
        } message: {
            Text(model.pdfError?.userMessage ?? "")
        }
    }

    private func pdfButton(_ model: ReportDocViewModel) -> some View {
        Button { Task { await model.openPDF() } } label: {
            HStack(spacing: 8) {
                if model.isOpeningPDF { ProgressView() } else { Image(systemName: "doc.richtext") }
                Text(String(localized: "reportdoc.pdf", defaultValue: "Open PDF"))
            }
            .font(FATypography.sans(14, .semibold, relativeTo: .subheadline))
            .foregroundStyle(FAColor.forest)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(model.isOpeningPDF)
        .accessibilityHint(String(localized: "reportdoc.pdf.hint", defaultValue: "Opens the report as a PDF"))
    }

    private func openResource(_ url: URL) { router.open(url) }
}

/// One block: its server title, then its content by shape.
private struct BlockCard: View {
    let block: ReportBlock
    let links: [String: String]
    let open: (URL) -> Void
    let openSession: (String) -> Void

    var body: some View {
        FACard {
            VStack(alignment: .leading, spacing: 10) {
                if !block.title.isEmpty {
                    Text(block.title).font(FATypography.title).foregroundStyle(FAColor.ink)
                        .accessibilityAddTraits(.isHeader)
                }
                switch block.content {
                case .prose(let paragraphs):
                    ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, p in
                        if !p.text.isEmpty { Text(p.text).font(FATypography.body).foregroundStyle(FAColor.ink).fixedSize(horizontal: false, vertical: true) }
                    }
                case .lines(let items, let next):
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in LineRow(item: item, links: links, open: open) }
                    if let next { NextView(next: next) }
                case .table(let columns, let rows):
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in RowView(row: row, columns: columns) }
                case .mealPlan(let plan):
                    MealPlanView(plan: plan)
                case .exercisePlan(let sessions):
                    ForEach(sessions) { SessionView(session: $0, open: openSession) }
                case .unknown:
                    EmptyView()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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

private struct TagChip: View {
    let text: String
    var body: some View {
        Text(text).font(FATypography.label).foregroundStyle(FAColor.forest)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(FAColor.forestGlow, in: Capsule())
    }
}

private struct LineRow: View {
    let item: ReportLine
    let links: [String: String]
    let open: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•").foregroundStyle(FAColor.forestSoft).accessibilityHidden(true)
                Text(item.text).font(FATypography.body).foregroundStyle(FAColor.ink).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 6) {
                if let tag = item.tag, let label = tagLabel(tag) { TagChip(text: label) }
                if let by = item.by { byChip(by) }
            }
            .padding(.leading, 16)
            if let slug = item.resourceSlug, let url = ReportDocLogic.resourceURL(slug: slug, links: links) {
                Button { open(url) } label: {
                    Label(String(localized: "reportdoc.resource.open", defaultValue: "Open"), systemImage: "arrow.up.right")
                        .font(FATypography.sans(13, .semibold, relativeTo: .footnote)).foregroundStyle(FAColor.forest)
                        .frame(minHeight: 36)
                }
                .buttonStyle(.plain)
                .padding(.leading, 16)
                .accessibilityLabel("\(String(localized: "reportdoc.resource.open", defaultValue: "Open")): \(item.text)")
            }
        }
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
            if let tag = row.tag, let label = tagLabel(tag) { TagChip(text: label) }
            ForEach(Array(pairs.enumerated()), id: \.offset) { index, pair in
                if index == 0 {
                    Text(pair.value).font(FATypography.headline).foregroundStyle(FAColor.ink)
                } else {
                    Text(pair.label.isEmpty ? pair.value : "\(pair.label): \(pair.value)").font(FATypography.callout).foregroundStyle(FAColor.inkSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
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
                    Label(String(localized: "reportdoc.next.book", defaultValue: "Book your next appointment"), systemImage: "calendar.badge.plus")
                        .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(FAColor.forest)
                        .frame(minHeight: 44, alignment: .leading)
                }
            }
        }
    }

    @ViewBuilder private func appointmentView(_ a: ReportAppointment) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let date = ReportDocLogic.appointmentDate(a.startsAt) {
                Text(date.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                    .font(FATypography.headline).foregroundStyle(FAColor.ink)
            }
            let detail = [a.typeLabel, a.practitionerName,
                          a.minutes.map { String(format: String(localized: "documents.consult.minutes", defaultValue: "%d min"), $0) },
                          a.place].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            if !detail.isEmpty { Text(detail).font(FATypography.callout).foregroundStyle(FAColor.inkSecondary) }
            if let url = ReportDocLogic.httpsURL(a.joinUrl) {
                Link(destination: url) {
                    Label(String(localized: "reportdoc.next.join", defaultValue: "Open the video link"), systemImage: "video")
                        .font(FATypography.sans(13, .semibold, relativeTo: .footnote)).foregroundStyle(FAColor.forest)
                        .frame(minHeight: 36, alignment: .leading)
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
                if let name = snap.name, !name.isEmpty { Text(name).font(FATypography.headline).foregroundStyle(FAColor.ink) }
                if !snap.diets.isEmpty { labelled(String(localized: "reportdoc.meal.diets", defaultValue: "Diets"), snap.diets.joined(separator: ", ")) }
                if !snap.paused.isEmpty { labelled(String(localized: "reportdoc.meal.paused", defaultValue: "Paused"), snap.paused.joined(separator: ", ")) }
                ForEach(ReportDocLogic.grid(snap), id: \.index) { day in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(String(format: String(localized: "reportdoc.day", defaultValue: "Day %d"), day.index + 1))
                            .font(FATypography.sans(13, .bold, relativeTo: .footnote)).foregroundStyle(FAColor.forest)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(Array(day.meals.enumerated()), id: \.offset) { _, meal in
                            Text("\(meal.moment): \(meal.titles.joined(separator: " / "))" + (meal.note.map { " (\($0))" } ?? ""))
                                .font(FATypography.callout).foregroundStyle(FAColor.ink).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            ForEach(Array(plan.recipes.enumerated()), id: \.offset) { _, row in
                RowView(row: row, columns: [])
            }
            ForEach(Array(plan.reasons.enumerated()), id: \.offset) { _, reason in
                Text(reason.text).font(FATypography.callout).foregroundStyle(FAColor.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func labelled(_ label: String, _ value: String) -> some View {
        Text("\(label): \(value)").font(FATypography.callout).foregroundStyle(FAColor.inkSecondary).fixedSize(horizontal: false, vertical: true)
    }
}

private struct SessionView: View {
    let session: ReportSession
    let open: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(session.title).font(FATypography.headline).foregroundStyle(FAColor.ink)
            if let goal = session.goal, !goal.isEmpty { Text(goal).font(FATypography.callout).foregroundStyle(FAColor.inkSecondary) }
            if let minutes = session.estMinutes, minutes > 0 {
                Text(String(format: String(localized: "documents.consult.minutes", defaultValue: "%d min"), minutes))
                    .font(FATypography.caption).foregroundStyle(ProfilePalette.muted)
            }
            ForEach(Array(session.blocks.enumerated()), id: \.offset) { _, block in
                Text(line(block)).font(FATypography.callout).foregroundStyle(FAColor.ink).fixedSize(horizontal: false, vertical: true)
            }
            if UUID(uuidString: session.id) != nil {
                Button { open(session.id.lowercased()) } label: {
                    Label(String(localized: "reportdoc.session.open", defaultValue: "Open the session"), systemImage: "figure.strengthtraining.traditional")
                        .font(FATypography.sans(13, .semibold, relativeTo: .footnote)).foregroundStyle(FAColor.forest)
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
