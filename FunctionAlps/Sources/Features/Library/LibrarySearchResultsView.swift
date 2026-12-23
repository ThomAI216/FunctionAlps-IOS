import SwiftUI

// MARK: - Search results (topics first, then articles, habits, videos)

struct LibrarySearchResultsView: View {
    let query: String
    let results: LibrarySearch.Results
    let today: Int?
    let onTopic: (LibrarySearch.Topic) -> Void
    let onArticle: (LibraryArticle) -> Void
    let onHabit: (LibraryHabit) -> Void
    let onVideo: (LibraryVideo) -> Void

    var body: some View {
        if results.isEmpty {
            VStack(spacing: 8) {
                Text(String(localized: "library.search.none", defaultValue: "No results"))
                    .font(FATypography.display(26, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                Text(String(localized: "library.search.noneMessage", defaultValue: "Try another word."))
                    .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.top, 70)
            .accessibilityElement(children: .combine)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                if !results.topics.isEmpty {
                    FuelFlow(spacing: 8) {
                        ForEach(results.topics) { topic in
                            FuelChip(title: topic.name) { onTopic(topic) }
                        }
                    }
                    .padding(.bottom, 24)
                }
                if !results.articles.isEmpty { articles }
                if !results.habits.isEmpty { habits }
                if !results.videos.isEmpty { videos }
            }
        }
    }

    private var articles: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.search.articles", defaultValue: "Articles"), note: "\(results.articles.count)")
            ForEach(Array(zip(results.articles, LibraryCovers.covers(for: results.articles))), id: \.0.id) { article, cover in
                let day = FoundationLibraryLogic.opensOn(article, today: today)
                LibraryArtRow(cover: cover, title: article.title, subtitle: line(article, lockedDay: day),
                              end: day == nil ? .chevron : .locked) { onArticle(article) }
            }
        }
        .padding(.bottom, 24)
    }

    private var habits: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.search.habits", defaultValue: "Habits"), note: "\(results.habits.count)")
            ForEach(Array(zip(results.habits, LibraryCovers.covers(named: results.habits.map { (slug: "", title: $0.title) }))), id: \.0.id) { habit, cover in
                let line = [habit.moment?.label, String(localized: "library.practice.inActions", defaultValue: "in your actions")]
                    .compactMap { $0 }.joined(separator: " · ")
                LibraryArtRow(cover: cover, title: habit.title, subtitle: line) { onHabit(habit) }
            }
        }
        .padding(.bottom, 24)
    }

    private var videos: some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.search.videos", defaultValue: "Videos"), note: "\(results.videos.count)")
            ForEach(Array(zip(results.videos, LibraryCovers.covers(for: results.videos))), id: \.0.id) { video, cover in
                LibraryArtRow(cover: cover, title: video.title, subtitle: LibraryVideoCopy.source(video)) { onVideo(video) }
            }
        }
    }

    private func line(_ article: LibraryArticle, lockedDay: Int?) -> String {
        var parts: [String] = []
        if let topic = article.topic { parts.append(topic) }
        if let minutes = article.minutes { parts.append(String(localized: "library.minutes", defaultValue: "\(minutes) min")) }
        if let day = article.day, article.isFoundationTrack { parts.append(String(localized: "library.day.n", defaultValue: "Day \(day)")) }
        if let lockedDay { parts.append(LibraryDayCopy.status(.locked(opensOnDay: lockedDay))) }
        return parts.joined(separator: " · ")
    }
}
