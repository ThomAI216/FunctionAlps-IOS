import SwiftUI

/// The day's actions. On Home (`plain`, owner 2026-12-23) they are hairline lines on the sheet, under the circle at the top of the
/// page. Elsewhere, the day as a circle across the whole card, with what comes next in its middle, and under it
/// the day's actions, the next ones first. Each action is also a dot on the circle, and ticking it fills the dot. The circle opens the
/// member's day, the line at the bottom opens the whole list. Which lines show, and where the dots stand, is `HomeDay`.
struct HomeDayCard: View {
    /// The member's today, "yyyy-MM-dd".
    let today: String
    let minuteOfDay: Int
    let rows: [HomeActionRow]
    /// The plan is still being read: no conclusion yet.
    let waiting: Bool
    /// The day's actions could not be read: the card says so instead of "all done".
    let failed: Bool
    /// The page behind Home's card: every action of the day, each name opening how to do it.
    var whole = false
    /// On Home's sheet: the lines only, in the sheet's ink.
    var plain: HomeTheme? = nil
    /// A sentence above the actions, when the day has one.
    var note: String?
    let onRetry: () -> Void
    let onToggle: (HomeActionRow) -> Void

    @Environment(AppDependencies.self) private var dependencies
    /// Ticked a moment ago: these rows keep their place, and their days in a row light up.
    @State private var held: Set<String> = []
    @State private var last: String?
    @State private var runs: [String: Int] = [:]

    private var life: FoodLifeService { dependencies.foodLife }
    private var now: HabitSlot { HabitSlot.current(hour: minuteOfDay / 60) }

    var body: some View {
        if let theme = plain { lines(theme) } else { card }
    }

    private func lines(_ theme: HomeTheme) -> some View {
        let day = YourDay.dial(read: life.read, today: life.days[today], weekday: YourDay.weekday(today)).adding(dependencies.walks.walks)
        let all = HomeDay.arranged(HomeDay.clocked(rows, day: day), wake: day.wake, bed: day.bed)
        return VStack(alignment: .leading, spacing: 4) {
            if life.read != nil, !YourDay.told(life.read) { invitation }
            list(HomeDay.listed(HomeDay.shown(all, now: now, held: held, last: last), held: held))
            walked
            footer(left: HomeDay.left(all, now: now))
        }
        .foregroundStyle(theme.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        let day = YourDay.dial(read: life.read, today: life.days[today], weekday: YourDay.weekday(today)).adding(dependencies.walks.walks)
        let told = YourDay.told(life.read)
        let all = HomeDay.arranged(HomeDay.clocked(rows, day: day), wake: day.wake, bed: day.bed)
        VStack(spacing: 4) {
            if !whole { title.padding(.horizontal, 20) }
            circle(day, next: told ? day.next(after: minuteOfDay) : nil, dots: HomeDay.dots(all, now: now, wake: day.wake, bed: day.bed))
            VStack(alignment: .leading, spacing: 4) {
                if life.read != nil, !told { invitation }
                if let note {
                    Text(note).font(FATypography.sans(15, relativeTo: .callout)).fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
                }
                // Whole: the order of the day, and nothing moves when it is ticked.
                list(whole ? all : HomeDay.listed(HomeDay.shown(all, now: now, held: held, last: last), held: held))
                walked
                footer(left: HomeDay.left(all, now: now))
            }
            .padding(.horizontal, 20).padding(.top, 8)
        }
        .foregroundStyle(Color.white)
        .padding(.top, 14).padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { FuelGround(.green) }
        .clipShape(shape)
        .contentShape(shape)
        .task(id: life.version) { await YourDay.load(life, date: today) }
    }

    private var name: String { String(localized: "food.life.day", defaultValue: "Your day") }

    private var title: some View {
        NavigationLink(value: Route.foodLife(.hub)) {
            HStack {
                Text(name).font(FATypography.display(27, relativeTo: .title2)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: The circle

    /// As wide as the card, on every phone.
    private func circle(_ day: DialDay, next: DialStop?, dots: [DialAction]) -> some View {
        NavigationLink(value: Route.foodLife(.hub)) {
            ViewThatFits(in: .horizontal) {
                dial(day, next: next, dots: dots, size: 344)
                dial(day, next: next, dots: dots, size: 328)
                dial(day, next: next, dots: dots, size: 284)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(day, next: next, dots: dots))
        .accessibilityAddTraits(.isButton)
    }

    private func dial(_ day: DialDay, next: DialStop?, dots: [DialAction], size: CGFloat) -> some View {
        DayDial(day: day, size: size, look: .large, point: next.map(YourDay.centred), actions: dots)
            .allowsHitTesting(false)
            .padding(.horizontal, 6)
    }

    private func spoken(_ day: DialDay, next: DialStop?, dots: [DialAction]) -> String {
        var parts = [name]
        if let next { parts.append(YourDay.nextLine(next)) }
        parts.append(DialWords.actions(dots, wake: day.wake))
        return parts.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    private var invitation: some View {
        NavigationLink(value: Route.foodLife(.hub)) {
            Text(YourDay.invitation)
                .font(FATypography.sans(15, .semibold, relativeTo: .callout))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: The actions

    /// Nothing but the check-in: they have no action of their own yet.
    private var noneYet: Bool { !failed && !waiting && rows.allSatisfy { $0.id == "checkin" } }

    private func list(_ shown: [HomeActionRow]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shown) { row in
                HomeDayRow(row: row, done: row.done || held.contains(row.id), justDone: held.contains(row.id), opensDetail: whole, sheet: plain) { tap(row) }
                    .overlay(alignment: .top) {
                        if row.id != shown.first?.id {
                            Rectangle().fill((plain?.ink ?? Color.white).opacity(0.16)).frame(height: 0.7).padding(.leading, HomeDayRow.mark + HomeDayRow.gap)
                        }
                    }
                    .transition(.opacity)
            }
            if noneYet { choose }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(.easeInOut(duration: 0.4), value: shown.map(\.id))
    }

    private var choose: some View {
        NavigationLink(value: Route.actionBank) {
            HStack(spacing: HomeDayRow.gap) {
                Image(systemName: "plus").font(.system(size: 16, weight: .semibold))
                    .frame(width: HomeDayRow.mark, height: HomeDayRow.mark)
                    .overlay { Circle().strokeBorder((plain?.ink ?? Color.white).opacity(0.8), lineWidth: 1.6) }
                    .accessibilityHidden(true)
                Text(String(localized: "bank.open", defaultValue: "Choose an action"))
                    .font(FATypography.sans(17, relativeTo: .body))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: What the watch counted

    /// The day's latest walk or activity, already done: nothing to tick. A tap asks how they feel now.
    @ViewBuilder
    private var walked: some View {
        if let walk = dependencies.walks.walks.last {
            NavigationLink(value: Route.feel) {
                HStack(spacing: HomeDayRow.gap) {
                    Image(systemName: WalkWords.symbol(walk.kind)).font(.system(size: 16, weight: .semibold))
                        .frame(width: HomeDayRow.mark, height: HomeDayRow.mark)
                        .foregroundStyle(Color.white)
                        .background(DialTint.color(.training).opacity(0.85), in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(WalkWords.name(walk)).font(FATypography.sans(17, relativeTo: .body))
                        Text(WalkWords.figures(walk)).font(FATypography.sans(14, relativeTo: .footnote)).opacity(0.85)
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint(String(localized: "feel.title", defaultValue: "How do you feel?"))
        }
    }

    // MARK: The line at the bottom

    @ViewBuilder
    private func footer(left: Int) -> some View {
        if failed {
            Button(action: onRetry) {
                line(String(localized: "habit.card.error", defaultValue: "Couldn't load your actions"), symbol: "arrow.clockwise")
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "action.retry", defaultValue: "Try again"))
        } else if noneYet {
            Text(String(localized: "lock.actions.message", defaultValue: "Meanwhile, you can pick a foundation action to start with."))
                .font(FATypography.sans(15, relativeTo: .callout))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8)
        } else if whole {
            if !waiting { bank }
        } else if !waiting {
            NavigationLink(value: Route.todayActions(supplementsFirst: false)) { line(sentence(left), symbol: "chevron.right") }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "home.day.all", defaultValue: "Opens all of today's actions"))
        }
    }

    private var bank: some View {
        NavigationLink(value: Route.actionBank) { line(String(localized: "bank.open", defaultValue: "Choose an action"), symbol: "chevron.right") }
            .buttonStyle(.plain)
    }

    private func line(_ text: String, symbol: String) -> some View {
        HStack(spacing: 7) {
            Text(text).font(FATypography.sans(15, relativeTo: .callout))
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Image(systemName: symbol).font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func sentence(_ left: Int) -> String {
        if left == 1 { return String(localized: "home.day.left.one", defaultValue: "One thing left today.") }
        if left > 1 { return String(localized: "home.day.left", defaultValue: "\(left) things left today.") }
        guard rows.allSatisfy(\.done) else { return String(localized: "home.routine.none", defaultValue: "Nothing left for now") }
        let done = String(localized: "home.routine.allDone", defaultValue: "All done for today")
        let tomorrow = String(localized: "home.routine.tomorrow", defaultValue: "See you tomorrow morning.")
        return "\(done). \(tomorrow)"
    }

    // MARK: Ticking

    /// One tap ticks, another takes it back, at any moment while the row is on the card.
    private func tap(_ row: HomeActionRow) {
        let id = row.id
        runs[id, default: 0] += 1
        let run = runs[id]
        if held.contains(id) || row.done {
            held.remove(id)
            onToggle(row)
            return
        }
        last = id
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { _ = held.insert(id) }
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        onToggle(row)
        Task {
            try? await Task.sleep(for: .milliseconds(1700))
            guard runs[id] == run else { return }
            withAnimation(.easeInOut(duration: 0.4)) { _ = held.remove(id) }
        }
    }
}
