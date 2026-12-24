import SwiftUI

/// The whole day behind Home's "Your day" (owner, approved pictures "Vos actions", 2026-12-24): every action of the day as a card on its
/// signal's colour, then the supplements, the week's workouts and the care plan.
struct TodayActionsView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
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
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    LibraryBackButton(label: String(localized: "tab.home", defaultValue: "Home")) { dismiss() }
                        .id("actions.top")
                    contents { withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo("actions.top", anchor: .top) } }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, FASpacing.navBarClearance)
                .reportsUnderClock()
                .steadyWidth()
            }
            .clockVeil()
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: "showcase.supplements", on: .supplementsHome, anchor: UnitPoint(x: 0.5, y: 0.4)) }
            #endif
        }
        .foregroundStyle(HomeTheme.day.ink)
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task {
            guard model == nil else { return }
            let m = HomeViewModel(members: dependencies.members, dashboard: dependencies.dashboard, auth: dependencies.auth, messaging: nil, freshness: dependencies.freshness)
            model = m
            await m.load()
        }
        .onAppear { if let model { Task { await model.loadIfStale() } } }
    }

    @ViewBuilder
    private func contents(onTop: @escaping () -> Void) -> some View {
        switch model?.state {
        case .loaded(let content)?:
            page(content, onTop: onTop)
        case .failed(let error)?:
            FAErrorState(title: String(localized: "home.error.title", defaultValue: "Couldn't load today"), message: error.userMessage) { Task { await model?.load() } }
                .padding(.top, 80)
        case .empty?:
            FAEmptyState(title: String(localized: "habit.card.empty", defaultValue: "No actions today"),
                         message: String(localized: "habit.card.emptyMessage", defaultValue: "Your next ones appear here."))
                .padding(.top, 80)
        default:
            FALoadingState().frame(minHeight: 400)
        }
    }

    private func page(_ content: HomeViewModel.Content, onTop: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if supplementsFirst { HomeSupplementsCard().id("showcase.supplements") }
            TimelineView(.everyMinute) { timeline in
                ActionDayList(today: content.today, minuteOfDay: HomeClock.minuteOfDay(at: timeline.date), note: easier, onTop: onTop)
            }
            .padding(.bottom, 16)
            if !supplementsFirst { HomeSupplementsCard().id("showcase.supplements") }
            HomeWeekCard()
            if TrackLogic.showsHealthPlan(trackDay: trackDay, hasPlan: hasPlan) { CarePlanTodayCard() }
        }
        .padding(.top, 2)
    }

    /// The one sentence the day writes itself (owner, 2026-09-25): only when a habit is gentler because readiness is below the member's
    /// own baseline. A gentler one on a day they said was low says nothing.
    private var easier: String? {
        let readiness = dependencies.focus.focus?.readiness
        guard readiness?.bandValue == .low, readiness?.vsBaseline == true else { return nil }
        guard dependencies.habits.actions(band: .low).contains(where: { $0.face == .easy }) else { return nil }
        return String(localized: "focus.reason.readinessLow", defaultValue: "Your recovery is below your usual — an easier version today.")
    }
}
