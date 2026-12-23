import SwiftUI

/// "Workouts" in the Library tab: the card to start with, and the way to the page with all of them (`WorkoutsPage`).
struct LibraryWorkoutsSection: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router

    var body: some View {
        let training = dependencies.training
        VStack(alignment: .leading, spacing: 0) {
            LibrarySectionHead(title: String(localized: "training.library.title", defaultValue: "Workouts"),
                               note: String(localized: "training.library.note", defaultValue: "Follow-along videos and sessions from your practice"))
            switch training.library {
            case .idle, .loading:
                FALoadingState().frame(minHeight: 120)
            case .failed(let message):
                FACard {
                    FAErrorState(title: String(localized: "training.library.error", defaultValue: "Couldn't load the workouts"), message: message) {
                        Task { await training.loadLibrary(force: true) }
                    }
                }
            case .loaded(let items):
                if let lead = WorkoutShelf.lead(items, entries: dependencies.schedule.entries, now: Date()) {
                    WorkoutLeadCard(lead: lead)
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
            HStack(spacing: 6) {
                Text(String(localized: "training.library.seeAll", defaultValue: "See all \(count) workouts"))
                    .font(FATypography.sans(15, .semibold, relativeTo: .body))
                    .multilineTextAlignment(.leading)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(HomeTheme.day.green)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 6)
    }
}
