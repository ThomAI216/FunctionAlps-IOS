import SwiftUI

/// The whole day behind Home's "Your day" (owner, 2026-12-23): the same circle, every action of the day under it with its icon, then the
/// supplements, the week's workouts and the care plan. The icon ticks, the name opens how to do it.
struct TodayActionsView: View {
    @Environment(AppDependencies.self) private var dependencies
    let supplementsFirst: Bool
    @State private var model: HomeViewModel?

    private var trackDay: Int? {
        if case .today(let day) = dependencies.track.mode { return day }
        return nil
    }

    private var hasPlan: Bool? {
        if case .loaded(let plan) = dependencies.habits.phase { return plan.header != nil }
        return nil
    }

    var body: some View {
        Group {
            switch model?.state {
            case .loaded(let content)?: page(content)
            case .failed(let error)?:
                FAErrorState(title: String(localized: "home.error.title", defaultValue: "Couldn't load today"), message: error.userMessage) { Task { await model?.load() } }
            case .empty?:
                FAEmptyState(title: String(localized: "habit.card.empty", defaultValue: "No actions today"),
                             message: String(localized: "habit.card.emptyMessage", defaultValue: "Your next ones appear here."))
            default: FALoadingState()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fuelSheet()
        .navigationTitle(String(localized: "home.actions.title", defaultValue: "Your day"))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard model == nil else { return }
            let m = HomeViewModel(members: dependencies.members, dashboard: dependencies.dashboard, auth: dependencies.auth, messaging: nil, freshness: dependencies.freshness)
            model = m
            await m.load()
        }
        .onAppear { if let model { Task { await model.loadIfStale() } } }
    }

    private func page(_ content: HomeViewModel.Content) -> some View {
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    if supplementsFirst { HomeSupplementsCard().id("showcase.supplements") }
                    TimelineView(.everyMinute) { timeline in day(content, at: timeline.date) }
                        .id("showcase.habits")
                    if !supplementsFirst { HomeSupplementsCard().id("showcase.supplements") }
                    HomeWeekCard()
                    if TrackLogic.showsHealthPlan(trackDay: trackDay, hasPlan: hasPlan) { CarePlanTodayCard() }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, FASpacing.navBarClearance)
            }
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: "showcase.habits", on: .habits, anchor: UnitPoint(x: 0.5, y: 0.12)) }
            .task { await Showcase.scroll(proxy, to: "showcase.habits", on: .habitOpen, anchor: UnitPoint(x: 0.5, y: 0.12)) }
            .task { await Showcase.scroll(proxy, to: "showcase.supplements", on: .supplementsHome, anchor: UnitPoint(x: 0.5, y: 0.4)) }
            #endif
        }
    }

    private func day(_ content: HomeViewModel.Content, at date: Date) -> some View {
        let rows = HomeRows.build(dependencies, today: content.today, hour: HomeClock.hour(at: date), showsTrack: trackDay != nil,
                                  showsRoutine: TrackLogic.showsRoutine(trackDay: trackDay), whole: true)
        return HomeDayCard(today: content.today.day, minuteOfDay: HomeClock.minuteOfDay(at: date), rows: rows, waiting: HomeRows.isWaiting(dependencies),
                           failed: HomeRows.failedToRead(dependencies, showsTrack: trackDay != nil), whole: true, note: easier(rows),
                           onRetry: { HomeRows.retry(dependencies) }) { HomeRows.toggle($0, dependencies) }
    }

    /// The one sentence the day writes itself (owner, 2026-09-25): only when a habit is gentler because readiness is below the member's
    /// own baseline. A gentler one on a day they said was low says nothing.
    private func easier(_ rows: [HomeActionRow]) -> String? {
        let readiness = dependencies.focus.focus?.readiness
        guard readiness?.bandValue == .low, readiness?.vsBaseline == true else { return nil }
        let gentler = rows.contains { row in
            if case .habit(let action) = row.kind { action.face == .easy } else { false }
        }
        return gentler ? String(localized: "focus.reason.readinessLow", defaultValue: "Your recovery is below your usual — an easier version today.") : nil
    }
}
