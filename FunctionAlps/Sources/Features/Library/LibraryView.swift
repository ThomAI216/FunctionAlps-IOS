import SwiftUI

/// The Library tab (approved mockup "Library", 2026-12-23): the reading of today on its large cover, the member's tracks (what the
/// practice prescribed, then the Foundation Track day by day), the reads tied to their habits, a workout, the videos that play in
/// the app, and the themes. It stands on the Library's own dark green ground, white words on it. Search opens from the title. No show, no tracks grid, no supplements in this release.
struct LibraryView: View {
    @Environment(AppDependencies.self) private var dependencies
    @State private var model: LibraryViewModel?

    var body: some View {
        ZStack {
            if let model {
                LibraryScreen(model: model)
            } else {
                LibraryGroundLoading()
            }
        }
        // Behind the ground, for a page shorter than the screen.
        .background(Color(hex: 0x031A15).ignoresSafeArea())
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
    @State private var searchOpen = false
    @State private var softLock: LibrarySoftLock?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    header.id(Self.topAnchor)
                    if searchOpen || model.isSearching {
                        LibrarySearchField(text: $model.query, focused: $searchFocused).padding(.bottom, 24)
                    }
                    switch model.phase {
                    case .loading:
                        LibraryGroundLoading().frame(minHeight: 240)
                    case .failed(let message):
                        LibraryStatePane {
                            FAErrorState(title: String(localized: "library.error.title", defaultValue: "Couldn't load the library"), message: message) {
                                Task { await model.load() }
                            }
                        }
                    case .unauthorized:
                        LibraryStatePane {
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
                .reportsUnderClock()
                .livingGround(.library)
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
        .clockVeil(on: .library)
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
        HStack(alignment: .center, spacing: 12) {
            Text(String(localized: "library.tagline", defaultValue: "Learn at your pace"))
                .font(FATypography.display(34, relativeTo: .largeTitle)).foregroundStyle(LivingPage.library.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            searchButton
        }
        .padding(.top, 138)   // the ground's linked points have their place above the title, about 196 pt from the top of the screen
        .padding(.bottom, 18)
    }

    private var searchButton: some View {
        let open = searchOpen || model.isSearching
        return Button(action: toggleSearch) {
            Image(systemName: open ? "xmark" : "magnifyingglass").font(.system(size: 18, weight: .medium)).foregroundStyle(LivingPage.library.ink)
                .frame(width: 48, height: 48)
                .background(LivingPage.library.glass, in: Circle())
                .overlay { Circle().strokeBorder(LivingPage.library.glassRim, lineWidth: 1) }
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(open ? String(localized: "library.search.close", defaultValue: "Close the search")
                                 : String(localized: "library.search.label", defaultValue: "Search the library"))
    }

    private func toggleSearch() {
        if searchOpen || model.isSearching {
            model.query = ""
            searchFocused = false
            searchOpen = false
        } else {
            searchOpen = true
            // The field is on the page only from the next pass.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(80))
                searchFocused = true
            }
        }
    }

    // MARK: Home

    @ViewBuilder
    private func content(_ proxy: ScrollViewProxy) -> some View {
        let groups = model.dayGroups
        let reads = model.habitReads
        let videos = model.videos
        let topics = topicList
        if groups.isEmpty && reads.isEmpty && videos.isEmpty && !model.hasPrescribed && model.lead == nil {
            LibraryStatePane {
                FAEmptyState(title: String(localized: "library.empty.title", defaultValue: "Nothing here yet"),
                             message: String(localized: "library.empty.message", defaultValue: "New reads appear here as they are published."))
            }
            .padding(.bottom, 20)
        }
        if let lead = model.lead {
            LibraryLeadCard(lead: lead) { openArticle(lead.article) }
                .padding(.horizontal, -4)
                .padding(.bottom, 38)
        }
        if model.hasPrescribed {
            LibraryPathwaySection(model: model) { open($0) }
        }
        if !groups.isEmpty { trackSection(groups).id(LibraryViewModel.Anchor.track.rawValue) }
        if !reads.isEmpty { habitsSection(reads).id(LibraryViewModel.Anchor.forYou.rawValue) }
        LivingShelfSection()
        LibraryWorkoutsSection().id(LibraryViewModel.Anchor.workouts.rawValue)
        if !videos.isEmpty { watchSection(videos).id(LibraryViewModel.Anchor.watch.rawValue) }
        if !topics.isEmpty { topicsSection(topics, proxy: proxy) }
    }

    private func trackSection(_ groups: [LibraryDayGroup]) -> some View {
        let totals = FoundationLibraryLogic.readTotals(groups)
        return VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.track.title", defaultValue: "Your Foundation Track"),
                               note: String(localized: "library.track.progress", defaultValue: "\(totals.read) of \(totals.total) read"), page: .library)
            LibraryDayRail(groups: groups, today: model.today) { open($0) }
                .padding(.horizontal, -20)
        }
        .padding(.bottom, 40)
    }

    private func habitsSection(_ reads: [LibraryHabitRead]) -> some View {
        let covers = LibraryCovers.covers(for: reads.map(\.article))
        return VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.habits.title", defaultValue: "For your habits"),
                               note: String(localized: "library.habits.linked", defaultValue: "Tied to what you do at the moment."), page: .library)
            LibraryCoverRow {
                ForEach(Array(zip(reads, covers)), id: \.0.id) { read, cover in
                    LibraryUprightCover(cover: cover, title: read.article.title,
                                        line: read.article.minutes.map { String(localized: "library.minutes", defaultValue: "\($0) min") } ?? "",
                                        context: read.habitTitle) {
                        router.libraryPath.append(.read(read.article.slug))
                    }
                }
            }
        }
        .padding(.bottom, 40)
    }

    private func watchSection(_ videos: [LibraryVideo]) -> some View {
        let covers = LibraryCovers.covers(for: videos)
        return VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.watch.title", defaultValue: "Watch"),
                               note: String(localized: "library.watch.note", defaultValue: "plays in the app"), page: .library)
            LibraryCoverRow {
                ForEach(Array(zip(videos, covers)), id: \.0.id) { video, cover in
                    LibraryUprightCover(cover: cover, title: video.title, line: LibraryVideoCopy.source(video),
                                        context: String(localized: "library.video.a11y", defaultValue: "Video"),
                                        hint: String(localized: "library.video.hint", defaultValue: "Plays in the app"), plays: true) {
                        router.libraryPath.append(.libraryVideo(video))
                    }
                }
            }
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
            LibrarySectionHead(title: String(localized: "library.topics.title", defaultValue: "By topic"), page: .library)
            LibraryCoverRow(spacing: 14) {
                ForEach(Array(zip(topics, LibraryCovers.covers(topics: topics))), id: \.0.id) { topic, cover in
                    LibraryThemeTile(topic: topic, cover: cover) {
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
        // The results are rows of dark words: they keep the cream, as a sheet on the green.
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 320, alignment: .topLeading)
        .background { FloatGround().clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous)) }
        .padding(.horizontal, -4)
    }

    // MARK: Opening

    /// A day open to the member: its only read, or the page of its reads. A day still to come only says when it opens.
    private func open(_ group: LibraryDayGroup) {
        guard group.isOpenable else {
            softLock = LibrarySoftLock(day: group.day, titles: group.reads.map(\.title), cover: group.reads.first.map { LibraryCovers.cover(for: $0) })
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
            softLock = LibrarySoftLock(day: day, titles: [article.title], cover: LibraryCovers.cover(for: article))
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
        softLock = LibrarySoftLock(day: group.day, titles: group.reads.map(\.title), cover: group.reads.first.map { LibraryCovers.cover(for: $0) })
    }
    #endif
}
