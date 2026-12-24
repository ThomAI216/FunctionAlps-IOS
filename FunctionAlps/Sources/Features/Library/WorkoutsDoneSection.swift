import SwiftUI

/// "What you did" on the Workouts page: the workouts they told Orbi, each with its exercises; an exercise opens its own page. Hidden while there is none.
struct WorkoutsDoneSection: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var all = false

    private let theme = HomeTheme.day
    private static let first = 3

    var body: some View {
        switch dependencies.training.done {
        case .loaded(let workouts) where !workouts.isEmpty: list(workouts)
        case .failed(let message):
            FACard {
                FAErrorState(title: String(localized: "training.done.error", defaultValue: "Couldn't load what you did"), message: message) {
                    Task { await dependencies.training.loadDone(force: true) }
                }
            }
        case .idle, .loading, .loaded: EmptyView()
        }
    }

    private func list(_ workouts: [MemberWorkout]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "training.done.title", defaultValue: "What you did"))
                .font(FATypography.display(25, relativeTo: .title2)).foregroundStyle(theme.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 14)
            ForEach(all ? workouts : Array(workouts.prefix(Self.first))) { workout in card(workout) }
            if !all, workouts.count > Self.first {
                Button(String(localized: "training.done.all", defaultValue: "Show all \(workouts.count)")) { all = true }
                    .font(FATypography.sans(15, .semibold, relativeTo: .subheadline)).foregroundStyle(theme.green)
                    .frame(minHeight: 44)
            }
        }
    }

    private func card(_ workout: MemberWorkout) -> some View {
        FACard {
            VStack(alignment: .leading, spacing: 4) {
                Text(facts(workout)).font(FATypography.sans(14, relativeTo: .footnote)).foregroundStyle(theme.muted).monospacedDigit()
                Text(workout.title).font(FATypography.display(24, relativeTo: .title3)).foregroundStyle(theme.ink).padding(.bottom, 4)
                ForEach(Array(workout.exercises.enumerated()), id: \.offset) { _, exercise in row(exercise) }
            }
            .multilineTextAlignment(.leading)
        }
    }

    private func facts(_ workout: MemberWorkout) -> String {
        [TrendsFormat.longDayLabel(workout.day), workout.at, workout.minutes.map(DialWords.duration), workout.effort.flatMap(LifeTraining.Effort.init(rawValue:)).map(DayWords.effort)].compactMap { $0 }.joined(separator: ", ")
    }

    private func row(_ exercise: OrbiWorkoutLog.Exercise) -> some View {
        Button { router.libraryPath.append(.exerciseHistory(id: exercise.exerciseId, name: exercise.name)) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(exercise.name).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(theme.ink).frame(maxWidth: .infinity, alignment: .leading)
                Text(exercise.line).font(FATypography.sans(15, .semibold, relativeTo: .callout)).foregroundStyle(theme.ink).monospacedDigit()
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(theme.muted).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// One exercise: every time it was done, the best, a small curve.
struct ExerciseHistoryPage: View {
    let id: String?
    let name: String
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @State private var history: OrbiExerciseHistory?
    @State private var problem: String?

    private let theme = HomeTheme.day

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                LibraryBackButton(label: String(localized: "training.library.title", defaultValue: "Workouts")) { dismiss() }.foregroundStyle(theme.ink).padding(.top, 4)
                Text(name).font(FATypography.display(36, relativeTo: .largeTitle)).foregroundStyle(theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                states
            }
            .padding(.horizontal, 20)
            .padding(.bottom, FASpacing.navBarClearance)
        }
        .background { FloatGround().ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .refreshable { await load() }
        .task { await load() }
    }

    @ViewBuilder
    private var states: some View {
        if let history {
            if history.times.isEmpty {
                FACard { FAEmptyState(title: String(localized: "training.done.none", defaultValue: "Nothing yet"), message: String(localized: "training.done.none.message", defaultValue: "Tell Orbi what you did, and it stands here."), systemImage: "figure.strengthtraining.traditional") }
            } else {
                FACard { ExerciseTimes(history: history) }
            }
        } else if let problem {
            FACard { FAErrorState(title: String(localized: "training.done.error", defaultValue: "Couldn't load what you did"), message: problem) { Task { await load() } } }
        } else {
            FALoadingState().frame(minHeight: 240)
        }
    }

    private func load() async {
        problem = nil
        do {
            history = try await dependencies.backend.exerciseHistory(id: id, name: name)
        } catch let error as AppError {
            if case .unauthorized = error { await dependencies.auth.handleUnauthorized(); return }
            if history == nil { problem = error.userMessage }
        } catch is CancellationError {
            return
        } catch {
            if history == nil { problem = String(describing: error) }
        }
    }
}
