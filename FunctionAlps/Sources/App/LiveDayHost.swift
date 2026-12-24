import SwiftUI

/// Keeps the day true while the app is open: whatever changes it is read at once, and the widget gets the same day.
struct LiveDayHost: ViewModifier {
    let router: AppRouter
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.scenePhase) private var scenePhase

    private var day: LiveDayService { dependencies.liveDay }

    func body(content: Content) -> some View { written(followed(content)) }

    // In two halves: one chain of them all is slow for the compiler.
    private func followed(_ page: some View) -> some View {
        page
            .onAppear { day.follow(whole: true) }
            // A check-in, a meal.
            .onChange(of: dependencies.freshness.homeVersion) { _, _ in day.follow() }
            // A card of Orbi; and when he closes, what was said to him without one.
            .onChange(of: router.homeChanges) { _, _ in day.follow() }
            .onChange(of: router.orbiShown) { _, shown in if !shown { day.follow(whole: true) } }
            // Health has something new: a night may have come with the walk.
            .onChange(of: dependencies.walks.walks) { _, _ in day.follow(whole: true) }
            .onChange(of: dependencies.schedule.entries) { _, _ in day.follow(whole: true) }
    }

    private func written(_ page: some View) -> some View {
        page
            .onChange(of: day.facts) { _, _ in YourDayWriter.write(dependencies) }
            .onChange(of: dependencies.walks.walks) { _, _ in YourDayWriter.write(dependencies) }
            .onChange(of: dependencies.foodLife.version) { _, _ in YourDayWriter.write(dependencies) }
            // Again with the last ticks as the member leaves.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { day.follow(whole: true) } else { YourDayWriter.write(dependencies) }
            }
    }
}
