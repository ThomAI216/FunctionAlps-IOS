import SwiftUI

/// The whole day behind Home's Actions and Supplements pills: every action of the moment with its how-to, what is already done (and can
/// be taken back), the week's workouts, the care plan and the supplements. Home itself shows only what is left right now.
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
        .faWall()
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
                VStack(spacing: 12) {
                    if supplementsFirst { HomeSupplementsCard().id("showcase.supplements") }
                    if TrackLogic.showsRoutine(trackDay: trackDay) {
                        PlanTodayCard(morningCheckinDone: content.today.isDone(.morning),
                                      wakeTime: SleepSpecials.clock(CheckinEngine.moment(for: .morning, in: content.today.moments)?.sleepWakeTime),
                                      patientId: content.member.patientId, onTrack: trackDay != nil)
                    }
                    if trackDay != nil { TrackActionsCard().id("showcase.habits") }
                    HomeWeekCard()
                    if !supplementsFirst { HomeSupplementsCard().id("showcase.supplements") }
                    if TrackLogic.showsHealthPlan(trackDay: trackDay, hasPlan: hasPlan) { CarePlanTodayCard() }
                }
                .padding(.horizontal, 18)
                .padding(.top, 8)
                .padding(.bottom, FASpacing.navBarClearance)
            }
            #if DEBUG
            .task { await Showcase.scroll(proxy, to: "showcase.habits", on: .habits, anchor: UnitPoint(x: 0.5, y: 0.12)) }
            .task { await Showcase.scroll(proxy, to: "showcase.habits", on: .habitOpen, anchor: UnitPoint(x: 0.5, y: 0.12)) }
            .task {
                for scene in [Showcase.Screen.focusHome, .focusHomeDone, .focusHomeMissed, .focusHomeLate, .focusTrackHome] {
                    await Showcase.scroll(proxy, to: "showcase.kickoffRow", on: scene, anchor: UnitPoint(x: 0.5, y: 0.4))
                }
            }
            .task { await Showcase.scroll(proxy, to: "showcase.supplements", on: .supplementsHome, anchor: UnitPoint(x: 0.5, y: 0.4)) }
            #endif
        }
    }
}
