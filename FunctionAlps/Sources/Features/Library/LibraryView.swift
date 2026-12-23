import SwiftUI

/// The Library tab (the approved redesign): search at the top, then the Foundation Track day by day, the reads tied
/// to the member's habits, whatever the practice prescribed (personal tracks, what it sent, priority tracks), the
/// workouts, the videos that play in the app, and the topics. No show, no tracks grid, no supplements in this release.
struct LibraryView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: LibraryViewModel?

    var body: some View {
        ZStack {
            if let model {
                LibraryScreen(model: model)
            } else {
                FALoadingState()
            }
        }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        // Hidden here; it names the Library in the back button of the screens it opens ("‹ Bibliothèque").
        .navigationTitle(String(localized: "library.title", defaultValue: "Library"))
        .task {
            if model == nil {
                let m = LibraryViewModel(library: dependencies.library, members: dependencies.members, track: dependencies.track,
                                         habits: dependencies.habits, messaging: dependencies.messaging)
                model = m
                await m.load()
            }
        }
    }
}

private struct LibraryScreen: View {
    @Bindable var model: LibraryViewModel
    @Environment(AppRouter.self) private var router
    @FocusState private var searchFocused: Bool
    @State private var softLock: LibrarySoftLock?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header.id(Self.topAnchor)
                    LibrarySearchField(text: $model.query, focused: $searchFocused).padding(.bottom, 28)
                    switch model.phase {
                    case .loading:
                        FALoadingState().frame(minHeight: 240)
                    case .failed(let message):
                        FACard {
                            FAErrorState(title: String(localized: "library.error.title", defaultValue: "Couldn't load the library"), message: message) {
                                Task { await model.load() }
                            }
                        }
                    case .unauthorized:
                        FACard {
                            FAEmptyState(title: String(localized: "library.unauthorized.title", defaultValue: "Please sign in again"),
                                         message: String(localized: "library.unauthorized.message", defaultValue: "Your session ended. Sign in to see your library."),
                                         systemImage: "lock")
                        }
                    case .loaded:
                        if model.isSearching { searchResults } else { content(proxy) }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, FASpacing.navBarClearance)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await model.load() }
            #if DEBUG
            .task(id: model.phase) {
                guard model.phase == .loaded else { return }
                await Showcase.scroll(proxy, to: LibraryViewModel.Anchor.workouts.rawValue, on: .libraryWorkouts)
            }
            #endif
        }
        .sheet(item: $softLock) { lock in
            LibrarySoftLockSheet(lock: lock, today: model.today, dayTitle: model.dayTitle(lock.day))
        }
        .onAppear { Task { await model.refreshRead() } }
        #if DEBUG
        .task(id: model.phase) { await showcaseSoftLock() }
        #endif
    }

    // MARK: Header

    private static let topAnchor = "library.top"

    private var header: some View {
        Text(String(localized: "library.tagline", defaultValue: "Learn at your pace"))
            .font(FATypography.display(32, relativeTo: .largeTitle)).foregroundStyle(HomeTheme.day.ink)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 8)
            .padding(.trailing, 60)   // the profile orb
            .padding(.bottom, 12)
    }

    // MARK: Home

    @ViewBuilder
    private func content(_ proxy: ScrollViewProxy) -> some View {
        let groups = model.dayGroups
        let reads = model.habitReads
        let videos = model.videos
        let topics = topicList
        if groups.isEmpty && reads.isEmpty && videos.isEmpty && !model.hasPrescribed {
            FACard {
                FAEmptyState(title: String(localized: "library.empty.title", defaultValue: "Nothing here yet"),
                             message: String(localized: "library.empty.message", defaultValue: "New reads appear here as they are published."))
            }
            .padding(.bottom, 20)
        }
        if !groups.isEmpty { trackSection(groups).id(LibraryViewModel.Anchor.track.rawValue) }
        if !reads.isEmpty { habitsSection(reads).id(LibraryViewModel.Anchor.forYou.rawValue) }
        if model.hasPrescribed {
            LibraryPathwaySection(model: model) { open($0) }
        }
        LibraryWorkoutsSection().id(LibraryViewModel.Anchor.workouts.rawValue)
        if !videos.isEmpty { watchSection(videos).id(LibraryViewModel.Anchor.watch.rawValue) }
        if !topics.isEmpty { topicsSection(topics, proxy: proxy) }
    }

    private func trackSection(_ groups: [LibraryDayGroup]) -> some View {
        let totals = FoundationLibraryLogic.readTotals(groups)
        return VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.track.title", defaultValue: "Your Foundation Track"),
                               note: String(localized: "library.track.progress", defaultValue: "\(totals.read) of \(totals.total) read"))
            LibraryDayRail(groups: groups, today: model.today) { open($0) }
                .padding(.horizontal, -20)
        }
        .padding(.bottom, 36)
    }

    private func habitsSection(_ reads: [LibraryHabitRead]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.habits.title", defaultValue: "For your habits"),
                               note: String(localized: "library.habits.note", defaultValue: "tied to what you do now"))
            ForEach(reads) { read in
                let minutes = read.article.minutes.map { String(localized: "library.minutes", defaultValue: "\($0) min") }
                LibraryArtRow(topic: read.article.topicKey, title: read.article.title,
                              subtitle: [read.habitTitle, minutes].compactMap { $0 }.joined(separator: " · ")) {
                    router.libraryPath.append(.read(read.article.slug))
                }
            }
        }
        .padding(.bottom, 36)
    }

    private func watchSection(_ videos: [LibraryVideo]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.watch.title", defaultValue: "Watch"),
                               note: String(localized: "library.watch.note", defaultValue: "plays in the app"))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(Array(videos.enumerated()), id: \.element.id) { index, video in
                        LibraryVideoTile(video: video, look: index.isMultiple(of: 2) ? .minerals : .vitamins) {
                            router.libraryPath.append(.libraryVideo(video))
                        }
                        .frame(width: 230)
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.horizontal, -20)
        }
        .padding(.bottom, 36)
    }

    // MARK: By topic

    /// The pillars the library's reads have, in the order they appear.
    private var topicList: [LibrarySearch.Topic] {
        var keys: [String] = []
        for article in model.articles {
            if let key = article.topicKey, !keys.contains(key) { keys.append(key) }
        }
        return keys.compactMap { key in LibraryLogic.topicName(key).map { LibrarySearch.Topic(key: key, name: $0) } }
    }

    private func topicsSection(_ topics: [LibrarySearch.Topic], proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.topics.title", defaultValue: "By topic"))
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(topics) { topic in
                    LibraryTopicCard(topic: topic) {
                        model.query = topic.name
                        proxy.scrollTo(Self.topAnchor, anchor: .top)
                    }
                }
            }
        }
    }

    // MARK: Search

    private var searchResults: some View {
        LibrarySearchResultsView(
            query: model.query, results: model.searchResults, today: model.today,
            onTopic: { model.query = $0.name },
            onArticle: { openArticle($0) },
            onHabit: { habit in
                switch habit.target {
                case .habit(let id): router.libraryPath.append(.action(id))
                case .trackCard(let id, let face): router.libraryPath.append(.trackCard(id, face: face))
                }
            },
            onVideo: { router.libraryPath.append(.libraryVideo($0)) }
        )
    }

    // MARK: Opening

    /// A day open to the member: its only read, or the page of its reads. A day still to come only says when it opens.
    private func open(_ group: LibraryDayGroup) {
        guard group.isOpenable else {
            softLock = LibrarySoftLock(day: group.day, titles: group.reads.map(\.title))
            return
        }
        if group.reads.count == 1, let only = group.reads.first {
            router.libraryPath.append(.read(only.slug))
        } else {
            router.libraryPath.append(.libraryDay(group.day))
        }
    }

    private func openArticle(_ article: LibraryArticle) {
        if let day = FoundationLibraryLogic.opensOn(article, today: model.today) {
            softLock = LibrarySoftLock(day: day, titles: [article.title])
        } else {
            router.libraryPath.append(.read(article.slug))
        }
    }

    // MARK: What the practice prescribed (kept)

    private func open(_ t: TrackWithProgress) {
        guard t.state != .locked else { return }
        router.libraryPath.append(.track(t.slug))
    }

    #if DEBUG
    /// The showcase's soft-lock shot: the sheet opens by itself on the day after today.
    private func showcaseSoftLock() async {
        guard Showcase.screen == .libraryLocked, model.phase == .loaded else { return }
        try? await Task.sleep(for: .seconds(1.2))
        guard let today = model.today, let group = model.dayGroups.first(where: { $0.day == today + 1 }) else { return }
        softLock = LibrarySoftLock(day: group.day, titles: group.reads.map(\.title))
    }
    #endif
}
