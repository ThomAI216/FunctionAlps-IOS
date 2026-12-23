import SwiftUI

/// "Workouts" in the Library tab: the card to start with, and the way to the page with all of them (`WorkoutsPage`).
struct LibraryWorkoutsSection: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router

    var body: some View {
        let training = dependencies.training
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "library.move.title", defaultValue: "Move"),
                               note: String(localized: "library.move.note", defaultValue: "Sessions to follow, in the app."), page: .library)
            switch training.library {
            case .idle, .loading:
                LibraryGroundLoading().frame(minHeight: 120)
            case .failed(let message):
                LibraryStatePane {
                    FAErrorState(title: String(localized: "training.library.error", defaultValue: "Couldn't load the workouts"), message: message) {
                        Task { await training.loadLibrary(force: true) }
                    }
                }
            case .loaded(let items):
                if let lead = WorkoutShelf.lead(items, entries: dependencies.schedule.entries, now: Date()) {
                    WorkoutLeadCard(lead: lead, onCover: true).padding(.horizontal, -4)
                    if items.count > 1 { allButton(items.count) }
                } else {
                    WorkoutsEmptyCard()
                }
            }
        }
        .padding(.bottom, 36)
        .task {
            await training.loadLibrary()
            await dependencies.schedule.load()
        }
    }

    private func allButton(_ count: Int) -> some View {
        Button { router.libraryPath.append(.workouts) } label: {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Text(String(localized: "training.library.seeAll", defaultValue: "See all \(count) workouts"))
                        .font(FATypography.sans(16.5, relativeTo: .body)).foregroundStyle(LivingPage.library.ink)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    PlanChevron(onDeep: true)
                }
                .frame(minHeight: 60)
                PlanRule(onDeep: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }
}
