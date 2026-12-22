import SwiftUI

/// The workout library as its own page (owner's mockup, 2026-12-22): one card to start with, then every workout of the
/// practice as a large card. The chips narrow by area; level and "made for" sit behind the filter button.
struct WorkoutsPage: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var filter = TrainingLogic.WorkoutFilter()

    private let theme = HomeTheme.day

    var body: some View {
        ScrollViewReader { scroller in
            ScrollView(showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 12) {
                    TrainingBackRow(title: String(localized: "library.title", defaultValue: "Library"))
                    heading
                    states
                }
                .padding(.horizontal, 20)
                .padding(.bottom, FASpacing.navBarClearance)
            }
            .background {
                LinearGradient(colors: [theme.sheetTop, theme.sheetBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            }
            .toolbar(.hidden, for: .navigationBar)
            .refreshable { await load(force: true) }
            .task {
                await load(force: false)
            #if DEBUG
                await Showcase.scroll(scroller, to: Self.moreAnchor, on: .workoutsMore)
            #endif
            }
        }
    }

    private static let moreAnchor = "more"

    private func load(force: Bool) async {
        await dependencies.training.loadLibrary(force: force)
        await dependencies.schedule.load(force: force)
    }

    private var items: [WorkoutLibraryItem] {
        if case .loaded(let items) = dependencies.training.library { return items }
        return []
    }

    private var heading: some View {
        HStack(alignment: .center) {
            Text(String(localized: "training.library.title", defaultValue: "Workouts"))
                .font(FATypography.display(36, relativeTo: .largeTitle)).foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if !items.isEmpty { filterMenu }
        }
    }

    @ViewBuilder
    private var states: some View {
        switch dependencies.training.library {
        case .idle, .loading:
            FALoadingState().frame(minHeight: 240)
        case .failed(let message):
            FACard {
                FAErrorState(title: String(localized: "training.library.error", defaultValue: "Couldn't load the workouts"), message: message) {
                    Task { await load(force: true) }
                }
            }
        case .loaded(let all):
            if all.isEmpty { WorkoutsEmptyCard() } else { list(all) }
        }
    }

    @ViewBuilder
    private func list(_ all: [WorkoutLibraryItem]) -> some View {
        chips(all)
        if filter.isActive {
            let shown = TrainingLogic.filter(all, by: filter)
            if shown.isEmpty { noMatch } else { cards(shown) }
        } else if let lead = WorkoutShelf.lead(all, entries: dependencies.schedule.entries, now: Date()) {
            WorkoutLeadCard(lead: lead)
            let rest = all.filter { $0.id != lead.item.id }
            if !rest.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text(String(localized: "training.library.more", defaultValue: "More workouts"))
                        .font(FATypography.display(25, relativeTo: .title2)).foregroundStyle(theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 8)
                    Text(verbatim: "\(rest.count)").font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(theme.muted)
                }
                .padding(.top, 14)
                .id(Self.moreAnchor)
                cards(rest)
            }
        }
    }

    private func cards(_ items: [WorkoutLibraryItem]) -> some View {
        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
            let focus = item.focus.map(TrainingLogic.focusTitle).joined(separator: ", ")
            WorkoutBigCard(item: item, lead: focus, turned: index.isMultiple(of: 2)) {
                router.libraryPath.append(.training(item.id.lowercased()))
            }
        }
    }

    private var noMatch: some View {
        FACard {
            VStack(spacing: 8) {
                FAEmptyState(title: String(localized: "training.library.noMatch", defaultValue: "No workouts match"),
                             message: String(localized: "training.library.noMatch.message", defaultValue: "Try another filter."),
                             systemImage: "line.3.horizontal.decrease.circle")
                Button(String(localized: "training.library.clear", defaultValue: "Clear filters")) { filter = .init() }
                    .font(FATypography.sans(13, .semibold, relativeTo: .subheadline)).foregroundStyle(FAColor.forest)
            }
        }
    }

    // MARK: Narrowing

    private func chips(_ all: [WorkoutLibraryItem]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(String(localized: "training.library.everything", defaultValue: "All"), on: filter.focus == nil) { filter.focus = nil }
                ForEach(TrainingLogic.availableFocus(all), id: \.self) { key in
                    chip(TrainingLogic.focusTitle(key), on: filter.focus == key) { filter.focus = key }
                }
            }
        }
        .scrollClipDisabled()
        .padding(.bottom, 6)
    }

    private func chip(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(FATypography.sans(14, .medium, relativeTo: .subheadline)).foregroundStyle(on ? Color.white : theme.ink2)
                .padding(.horizontal, 15).padding(.vertical, 11)
                .background(on ? theme.green : Color.white, in: Capsule())
                .overlay { Capsule().strokeBorder(Color(hex: 0x16301F, opacity: on ? 0 : 0.08), lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var filterMenu: some View {
        let narrowed = filter.level != nil || filter.audience != nil
        return Menu {
            Picker(String(localized: "training.stat.level", defaultValue: "Level"), selection: $filter.level) {
                Text(String(localized: "training.library.anyLevel", defaultValue: "Any level")).tag(TrainingLevel?.none)
                ForEach(TrainingLevel.allCases) { level in Text(level.title).tag(TrainingLevel?.some(level)) }
            }
            Picker(String(localized: "training.library.madeFor", defaultValue: "Made for"), selection: $filter.audience) {
                Text(String(localized: "training.library.everyone", defaultValue: "Everyone")).tag(String?.none)
                Text(TrainingLogic.audienceTitle("women")).tag(String?.some("women"))
                Text(TrainingLogic.audienceTitle("men")).tag(String?.some("men"))
            }
        } label: {
            Image(systemName: "slider.horizontal.3").font(.system(size: 17, weight: .medium))
                .foregroundStyle(narrowed ? Color.white : theme.ink2)
                .frame(width: 44, height: 44)
                .background(narrowed ? theme.green : Color.white, in: Circle())
                .overlay { Circle().strokeBorder(Color(hex: 0x16301F, opacity: narrowed ? 0 : 0.08), lineWidth: 1) }
        }
        .accessibilityLabel(String(localized: "training.library.filter", defaultValue: "Filter by level"))
        .accessibilityAddTraits(narrowed ? .isSelected : [])
    }
}

/// The library before the practice has put anything in it.
struct WorkoutsEmptyCard: View {
    var body: some View {
        FACard {
            FAEmptyState(title: String(localized: "training.library.empty", defaultValue: "No workouts in your library yet"),
                         message: String(localized: "training.library.empty.message", defaultValue: "Workouts from your practice will appear here."),
                         systemImage: "figure.strengthtraining.traditional")
        }
    }
}
