import SwiftUI

/// "Your day" on Home (owner, 2026-12-23): how much of the morning, the day and the evening is done, then the day as a circle across the
/// whole card with the drawing of the moment in its middle (Orbi when nothing is due), on the colour of that moment, and under it the
/// actions still to do: a done one leaves and the next comes in. Each action is also a dot on the circle, and ticking it fills the dot.
/// The circle opens the member's day, the line at the bottom opens the whole list. Which lines show, and where the dots stand, is `HomeDay`.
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
    /// A sentence above the actions, when the day has one.
    var note: String?
    let onRetry: () -> Void
    let onToggle: (HomeActionRow) -> Void

    @Environment(AppDependencies.self) private var dependencies
    /// Ticked a moment ago: these rows keep their place, and their days in a row light up.
    @State private var held: Set<String> = []
    @State private var runs: [String: Int] = [:]

    private var life: FoodLifeService { dependencies.foodLife }
    private var now: HabitSlot { HabitSlot.current(hour: minuteOfDay / 60) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        let day = YourDay.dial(read: life.read, today: life.days[today], weekday: YourDay.weekday(today)).adding(dependencies.walks.walks)
        let told = YourDay.told(life.read)
        let all = HomeDay.arranged(HomeDay.clocked(rows, day: day), wake: day.wake, bed: day.bed)
        let moment = DayNow.pick(day: day, minute: minuteOfDay, rows: all)
        VStack(spacing: 4) {
            if !whole { title.padding(.horizontal, 20) }
            if !noneYet, !failed { tally(HomeDay.counts(all)) }
            circle(day, next: told ? day.next(after: minuteOfDay) : nil, dots: HomeDay.dots(all, now: now, wake: day.wake, bed: day.bed), art: moment.art)
            VStack(alignment: .leading, spacing: 4) {
                if life.read != nil, !told { invitation }
                if let note {
                    Text(note).font(FATypography.sans(15, relativeTo: .callout)).fixedSize(horizontal: false, vertical: true).padding(.vertical, 6)
                }
                // Whole: the order of the day, and nothing moves when it is ticked.
                list(whole ? all : HomeDay.shown(all, now: now, held: held))
                walked
                footer(left: HomeDay.left(all, now: now))
            }
            .padding(.horizontal, 20).padding(.top, 8)
        }
        .foregroundStyle(Color.white)
        .padding(.top, 14).padding(.bottom, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { FuelGround(moment.look) }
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

    // MARK: What is done

    /// "2/3" for the morning, the day and the evening, side by side.
    private func tally(_ counts: [HomeDay.Count]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(counts) { count in
                VStack(spacing: 1) {
                    Text(verbatim: "\(count.done)/\(count.total)").font(FATypography.sans(22, .semibold, relativeTo: .title3)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text(Self.name(count.part)).font(FATypography.sans(13, relativeTo: .footnote)).opacity(0.85)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
                .opacity(count.part.rank < now.rank ? 0.7 : 1)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(String(localized: "home.day.count", defaultValue: "\(Self.name(count.part)): \(count.done) of \(count.total) done"))
            }
        }
        .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 6)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .animation(.easeInOut(duration: 0.3), value: counts)
    }

    private static func name(_ part: HabitSlot) -> String {
        switch part {
        case .morning: HabitSlot.morning.label
        case .midday: String(localized: "home.day.during", defaultValue: "In the day")
        case .evening: HabitSlot.evening.label
        }
    }

    // MARK: The circle

    /// As wide as the card, on every phone.
    private func circle(_ day: DialDay, next: DialStop?, dots: [DialAction], art: FineArtKind?) -> some View {
        NavigationLink(value: Route.foodLife(.hub)) {
            ViewThatFits(in: .horizontal) {
                dial(day, dots: dots, art: art, size: 344)
                dial(day, dots: dots, art: art, size: 328)
                dial(day, dots: dots, art: art, size: 284)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(day, next: next, dots: dots))
        .accessibilityAddTraits(.isButton)
    }

    private func dial(_ day: DialDay, dots: [DialAction], art: FineArtKind?, size: CGFloat) -> some View {
        DayDial(day: day, size: size, look: .large, actions: dots, now: minuteOfDay)
            .overlay { DayMiddle(art: art, size: DayDial.innerDiameter(size: size, actions: !dots.isEmpty)) }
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
                HomeDayRow(row: row, done: row.done || held.contains(row.id), justDone: held.contains(row.id), opensDetail: whole) { tap(row) }
                    .overlay(alignment: .top) {
                        if row.id != shown.first?.id {
                            Rectangle().fill(Color.white.opacity(0.16)).frame(height: 0.7).padding(.leading, HomeDayRow.mark + HomeDayRow.gap)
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
                    .overlay { Circle().strokeBorder(Color.white.opacity(0.8), lineWidth: 1.6) }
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
                        .background(Color.white.opacity(0.22), in: Circle())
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

/// One action under the circle, across the card: its icon is also its tick, then its name, its days in a row and when it is for.
struct HomeDayRow: View {
    static let mark: CGFloat = 40
    static let gap: CGFloat = 13

    let row: HomeActionRow
    let done: Bool
    /// Ticked a moment ago: its days in a row light up.
    let justDone: Bool
    /// On the day's own page the icon ticks and the name opens how to do it; on Home the whole row ticks.
    var opensDetail = false
    let onTap: () -> Void

    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        switch row.kind {
        case .checkin:
            page(.checkin(.morning))
        case .kickoff:
            page(.kickoff)
        case .habit(let action):
            self.action(detail: .action(action.id))
        case .track(let action):
            self.action(detail: .habit(action.key))
        }
    }

    private func page(_ route: Route) -> some View {
        NavigationLink(value: route) { label }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(done ? doneLabel : row.title)
            .accessibilityValue(done ? "" : when)
            .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func action(detail: Route) -> some View {
        if opensDetail { split(detail: detail) } else { tickable(detail: detail) }
    }

    private func split(detail: Route) -> some View {
        HStack(spacing: 0) {
            Button(action: onTap) {
                icon.padding(.trailing, Self.gap).frame(minHeight: 58).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(done ? doneLabel : String(localized: "plan.a11y.markDone", defaultValue: "Mark as done: \(row.title)"))
            .accessibilityAddTraits(done ? .isSelected : [])
            NavigationLink(value: detail) {
                HStack(spacing: 10) {
                    words
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                }
                .padding(.vertical, 8)
                .frame(minHeight: 58)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(row.title)
            .accessibilityValue(Text(verbatim: "\(when), \(streak)"))
            .accessibilityHint(String(localized: "action.a11y.open", defaultValue: "Opens how to do it"))
            .accessibilityAddTraits(.isButton)
        }
        .foregroundStyle(Color.white)
    }

    private func tickable(detail: Route) -> some View {
        let how = String(localized: "home.routine.how", defaultValue: "How to do it")
        return Button(action: onTap) { label }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(done ? doneLabel : String(localized: "plan.a11y.markDone", defaultValue: "Mark as done: \(row.title)"))
            .accessibilityValue(Text(verbatim: "\(when), \(streak)"))
            .accessibilityAddTraits(done ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction(named: Text(how)) { router.push(detail) }
            .contextMenu { Button { router.push(detail) } label: { Label(how, systemImage: "book") } }
    }

    private var doneLabel: String { String(localized: "plan.a11y.done", defaultValue: "Done: \(row.title)") }

    private var label: some View {
        HStack(spacing: Self.gap) {
            icon
            words
        }
        .foregroundStyle(Color.white)
        .padding(.vertical, 8)
        .frame(minHeight: 58)
        .contentShape(Rectangle())
    }

    private var words: some View {
        // Large words: the time goes under the name.
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Text(HomeDay.shortName(row.title))
                .font(FATypography.sans(17, relativeTo: .body))
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if row.streak > 0 { flame }
                Text(when).font(FATypography.sans(15, row.opensPage && !done ? .semibold : .regular, relativeTo: .subheadline)).monospacedDigit()
            }
            .lineLimit(1).fixedSize()
        }
        .opacity(done && !justDone ? 0.7 : 1)
        .multilineTextAlignment(.leading)
    }

    private var icon: some View {
        ZStack {
            if done {
                Circle().fill(Color.white)
                Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(Color(hex: 0x12302A))
            } else {
                // White: the card takes the colour of the moment, and a coloured sign would sink into its own.
                Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.6)
                Image(systemName: row.look.symbol).font(.system(size: 17)).foregroundStyle(Color.white)
            }
        }
        .frame(width: Self.mark, height: Self.mark)
        .accessibilityHidden(true)
    }

    private var flame: some View {
        HStack(spacing: 2) {
            Image(systemName: "flame").font(.system(size: 11, weight: .semibold))
            Text(verbatim: "\(row.streak)").font(FATypography.sans(13, .semibold, relativeTo: .footnote)).monospacedDigit()
        }
        .foregroundStyle(justDone ? Color(hex: 0xFFB36B) : Color(hex: 0xFFDDB0))
        .scaleEffect(justDone && !reduceMotion ? 1.15 : 1, anchor: .leading)
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: justDone)
    }

    /// Its time, or its part of the day; a page to open says "Start".
    private var when: String {
        if row.opensPage, !done { return String(localized: "action.breath.start", defaultValue: "Start") }
        if let clock = row.clock { return DialClock.text(clock) }
        switch row.slot {
        case .morning: return HabitSlot.morning.label
        case .midday: return String(localized: "home.day.during", defaultValue: "In the day")
        case .evening: return HabitSlot.evening.label
        }
    }

    private var streak: String {
        if row.streak < 1 { return String(localized: "track.card.new", defaultValue: "New") }
        if row.streak == 1 { return String(localized: "home.streak.one", defaultValue: "1 day") }
        return String(localized: "home.streak.many", defaultValue: "\(row.streak) days")
    }
}

extension HomeActionLook {
    var symbol: String {
        switch self {
        case .checkin: "bubble.left"
        case .light: "sun.max"
        case .breath: "circle.circle"
        case .mind: "brain.head.profile"
        case .writing: "pencil"
        case .movement: "figure.walk"
        case .strength: "dumbbell"
        case .food: "fork.knife"
        case .water: "drop"
        case .night: "moon"
        case .reading: "book"
        case .other: "leaf"
        }
    }

    /// The colours of the circle, so an action and its hours look alike.
    var color: Color {
        switch self {
        case .light, .movement, .strength: DialTint.color(.training)
        case .breath, .mind: DialTint.color(.calm)
        case .writing, .reading: DialTint.color(.writing)
        case .food: DialTint.color(.meal)
        case .night: DialTint.color(.sleep)
        case .checkin, .water, .other: DialDots.color
        }
    }
}
