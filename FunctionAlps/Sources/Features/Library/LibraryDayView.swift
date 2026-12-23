import SwiftUI

/// One Foundation Track day on its own page: the day's reads with their summaries (a day with several reads; a day
/// with one opens its read directly). Only a day that is open for the member gets here — a day still to come shows
/// its soft-lock sheet on the Library instead — and this page checks it again, so a link cannot skip ahead.
struct LibraryDayView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    let day: Int
    @State private var articles: [LibraryArticle] = []
    @State private var readSlugs: Set<String> = []
    @State private var phase: Phase = .loading

    private enum Phase { case loading, loaded, failed }

    private var today: Int? { FoundationLibraryLogic.currentDay(dependencies.track.status) }
    private var reads: [LibraryArticle] {
        let primary = dependencies.track.days.first { $0.day == day }?.readSlug.map { [day: $0] } ?? [:]
        return FoundationLibraryLogic.dayGroups(articles: articles, today: today, readSlugs: readSlugs, primary: primary).first { $0.day == day }?.reads ?? []
    }
    private var opensOn: Int? { today.flatMap { day > $0 ? day : nil } }

    var body: some View {
        CoverPage(cover: reads.first.map { LibraryCovers.cover(for: $0) }, style: .sheet, backLabel: String(localized: "library.title", defaultValue: "Library"), height: 440) {
            if let title = dayTitle {
                CoverPageTitle(eyebrow: eyebrow, title: title)
            } else {
                CoverPageTitle(title: eyebrow)
            }
        } content: {
            content
        }
        .navigationTitle(String(localized: "library.title", defaultValue: "Library"))
        .task { await load() }
        .onAppear { Task { await refreshRead() } }
    }

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            FALoadingState().frame(minHeight: 200)
        case .failed:
            FAErrorState(title: String(localized: "library.error.title", defaultValue: "Couldn't load the library"), message: "") { Task { await load() } }
        case .loaded:
            if let opensOn {
                FAEmptyState(title: LibraryDayCopy.status(.locked(opensOnDay: opensOn)),
                             message: LibrarySoftLockCopy.body(day: opensOn, today: today), systemImage: "lock")
            } else if reads.isEmpty {
                FAEmptyState(title: String(localized: "library.empty.title", defaultValue: "Nothing here yet"),
                             message: String(localized: "library.empty.message", defaultValue: "New reads appear here as they are published."))
            } else {
                if let summary { Text(summary).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted) }
                ForEach(Array(zip(reads, LibraryCovers.covers(for: reads))), id: \.0.id) { read, cover in row(read, cover: cover) }
            }
        }
    }

    /// "2 reads · 8 min", when there are several and every one has its reading time.
    private var summary: String? {
        let minutes = reads.compactMap(\.minutes)
        guard reads.count > 1, minutes.count == reads.count else { return nil }
        return String(localized: "library.day.summary", defaultValue: "\(reads.count) reads · \(minutes.reduce(0, +)) min")
    }

    private var eyebrow: String {
        [String(localized: "library.track.eyebrow", defaultValue: "Foundation Track"), String(localized: "library.day.n", defaultValue: "Day \(day)")].joined(separator: " · ")
    }

    private var dayTitle: String? {
        dependencies.track.days.first { $0.day == day }.flatMap { TrackLogic.text($0.titleEn, $0.titleFr, locale: dependencies.track.locale) }
    }

    private func row(_ read: LibraryArticle, cover: LibraryCover) -> some View {
        let done = readSlugs.contains(read.slug)
        let spoken: [String?] = [kicker(read), read.title, read.summary, done ? LibraryDayCopy.status(.read) : nil]
        return Button { router.libraryPath.append(.read(read.slug)) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 16) {
                    CoverTile(cover: cover, side: 92)
                    words(read, done: done)
                }
                .padding(.vertical, 20)
                PlanRule()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". "))
        .accessibilityAddTraits(.isButton)
    }

    private func words(_ read: LibraryArticle, done: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(kicker(read)).font(FATypography.sans(15, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.muted)
            Text(read.title).font(FATypography.display(24, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
            if !read.summary.isEmpty {
                Text(read.summary).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
            }
            if done {
                Label(LibraryDayCopy.status(.read), systemImage: "checkmark.circle.fill")
                    .font(FATypography.sans(15, .medium, relativeTo: .footnote)).foregroundStyle(HomeTheme.day.green)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func kicker(_ read: LibraryArticle) -> String {
        var parts: [String] = []
        if let topic = read.topic { parts.append(topic) }
        if let minutes = read.minutes { parts.append(String(localized: "library.minutes", defaultValue: "\(minutes) min")) }
        return parts.joined(separator: " · ")
    }

    private func load() async {
        phase = .loading
        guard let member = try? await dependencies.members.currentMember() else { phase = .failed; return }
        guard let list = await dependencies.library.articles(patientId: member.patientId) else { phase = .failed; return }
        articles = list
        readSlugs = await dependencies.library.readSlugs(patientId: member.patientId) ?? []
        phase = .loaded
    }

    private func refreshRead() async {
        guard phase == .loaded, let member = try? await dependencies.members.currentMember(),
              let slugs = await dependencies.library.readSlugs(patientId: member.patientId) else { return }
        readSlugs = slugs
    }
}
