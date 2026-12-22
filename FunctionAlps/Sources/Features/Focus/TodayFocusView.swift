import SwiftUI

/// Where the member lands once the check-in is done: Orbi, a thank-you, the one thing that comes next, and the day's essentials.
/// Every action named here is one the member already has (their plan, their track), and the focus is the server's own (`member-daily-focus`):
/// nothing is advised by the app itself. `TodayFocusCard` keeps the morning's focus and its habit choice below.
struct TodayFocusView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model: HomeViewModel?

    private var hour: Int { HomeClock.hour() }
    private var theme: HomeTheme { hour >= HomeLayout.eveningHour ? .night : .day }

    private var trackDay: Int? {
        if case .today(let day) = dependencies.track.mode { return day }
        return nil
    }

    var body: some View {
        let rows = self.rows
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                FAOrbMark(size: 264)
                    .background { Circle().fill(Color(hex: 0x3B774D, opacity: theme.dark ? 0.3 : 0.16)).blur(radius: 34).padding(-14) }
                    .padding(.top, 24)
                    .accessibilityHidden(true)
                words(rows).padding(.top, 24).padding(.bottom, 26)
                VStack(spacing: 14) {
                    if !rows.isEmpty || failed {
                        HomeRoutineBlock(title: String(localized: "after.essentials", defaultValue: "Today's essentials"), now: HabitSlot.current(hour: hour), rows: rows,
                                         waiting: waiting, failed: failed, onRetry: retry) { HomeRows.toggle($0, dependencies) }
                    }
                    ShortNightOffer(theme: theme, hour: hour)
                    if hour < HomeLayout.eveningHour { TodayFocusCard().modifier(HomeWarmGround(on: theme.dark)) }
                    Button { router.pop() } label: {
                        Text(String(localized: "focus.page.home", defaultValue: "Back to Home")).font(FATypography.sans(16, .semibold, relativeTo: .body)).foregroundStyle(theme.green)
                            .frame(maxWidth: .infinity, minHeight: 56).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity)
        .background { LinearGradient(colors: [theme.sheetTop, theme.sheetBottom], startPoint: .top, endPoint: .bottom).ignoresSafeArea() }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            guard model == nil else { return }
            let m = HomeViewModel(members: dependencies.members, dashboard: dependencies.dashboard, auth: dependencies.auth, messaging: nil, freshness: dependencies.freshness)
            model = m
            await m.load()
            guard let content = m.state.value else { return }
            let habits = dependencies.habits
            await habits.load(patientId: content.member.patientId, day: content.today.day)
        }
    }

    // MARK: What it says

    private func words(_ rows: [HomeActionRow]) -> some View {
        let next = nextRow(rows)
        return VStack(spacing: 6) {
            Text(thanks(next: next != nil)).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(theme.muted)
            Text(sentence(next, rows)).font(FATypography.display(31, relativeTo: .largeTitle)).foregroundStyle(theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 330)
        .animation(.easeInOut(duration: 0.35), value: next?.id)
    }

    /// The first action still open, from now on.
    private func nextRow(_ rows: [HomeActionRow]) -> HomeActionRow? {
        let open = rows.filter { !$0.done && $0.id != "checkin" }
        let now = HabitSlot.current(hour: hour)
        return open.first { $0.slot == now } ?? open.first { $0.slot.rank > now.rank }
    }

    private func thanks(next: Bool) -> String {
        if isLighter { return String(localized: "after.lighter", defaultValue: "A short night, so we made today lighter.") }
        let name = model?.state.value?.member.firstName ?? ""
        if name.isEmpty { return next ? String(localized: "after.thanks.next", defaultValue: "Thank you. Next:") : String(localized: "after.thanks", defaultValue: "Thank you.") }
        return next ? String(localized: "after.thanks.name.next", defaultValue: "Thank you, \(name). Next:") : String(localized: "after.thanks.name", defaultValue: "Thank you, \(name).")
    }

    private func sentence(_ next: HomeActionRow?, _ rows: [HomeActionRow]) -> String {
        if let next { return next.title }
        if hour < HomeLayout.eveningHour, let headline = dependencies.focus.focus?.cell?.headline { return headline }
        if !rows.isEmpty, rows.allSatisfy(\.done) { return String(localized: "home.routine.allDone", defaultValue: "All done for today") }
        return String(localized: "after.saved", defaultValue: "Your check-in is saved.")
    }

    /// Said only when it is true: the night was short, and the server gave this morning its lighter routine.
    private var isLighter: Bool {
        guard hour < HomeLayout.eveningHour, let cell = dependencies.focus.focus?.cell, cell.hardMorning, cell.kickoff != nil,
              let moments = model?.state.value?.today.moments, let minutes = CheckinEngine.moment(for: .morning, in: moments)?.sleepDurationMin else { return false }
        return minutes < 390
    }

    // MARK: The day's actions, as Home shows them

    private var rows: [HomeActionRow] {
        guard let today = model?.state.value?.today else { return [] }
        return HomeRows.build(dependencies, today: today, hour: hour, showsTrack: trackDay != nil, showsRoutine: TrackLogic.showsRoutine(trackDay: trackDay))
    }

    private var waiting: Bool {
        switch dependencies.habits.phase {
        case .idle, .loading: true
        default: false
        }
    }

    private var failed: Bool {
        if case .failed = model?.state { return true }
        if case .failed = dependencies.habits.phase { return true }
        return false
    }

    private func retry() {
        let habits = dependencies.habits
        Task {
            if case .failed = model?.state { await model?.load() }
            if case .failed = habits.phase { await habits.retry() }
        }
    }
}
