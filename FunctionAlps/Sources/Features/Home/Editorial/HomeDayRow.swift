import SwiftUI

/// One action of the day, across the card: its icon is also its tick, then its name, its days in a row and when it is for.
/// On Home's sheet it is a plain line: a round tick, the name, the days in a row under it, the time.
struct HomeDayRow: View {
    static let mark: CGFloat = 40
    static let gap: CGFloat = 13

    let row: HomeActionRow
    let done: Bool
    /// Ticked a moment ago: its days in a row light up.
    let justDone: Bool
    /// On the day's own page the icon ticks and the name opens how to do it; on Home the whole row ticks.
    var opensDetail = false
    /// Set on Home's sheet: the plain look, in the sheet's own ink.
    var sheet: HomeTheme? = nil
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
            if let sheet {
                tick(sheet)
                plainWords(sheet)
            } else {
                icon
                words
            }
        }
        .foregroundStyle(sheet?.ink ?? Color.white)
        .padding(.vertical, 8)
        .frame(minHeight: 58)
        .contentShape(Rectangle())
    }

    private func tick(_ theme: HomeTheme) -> some View {
        ZStack {
            if done {
                Circle().fill(theme.button)
                Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Color.white)
            } else {
                Circle().strokeBorder(theme.muted.opacity(0.55), lineWidth: 1.4)
            }
        }
        .frame(width: 30, height: 30)
        .frame(width: Self.mark)
        .accessibilityHidden(true)
    }

    private func plainWords(_ theme: HomeTheme) -> some View {
        let layout = typeSize >= .xxLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(HomeDay.shortName(row.title)).font(FATypography.sans(17, relativeTo: .body)).lineLimit(3)
                if row.streak > 0 {
                    Text(streak).font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(justDone ? theme.streak : theme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(when).font(FATypography.sans(14, row.opensPage && !done ? .semibold : .regular, relativeTo: .footnote)).monospacedDigit()
                .foregroundStyle(theme.muted)
                .lineLimit(1).fixedSize()
        }
        .opacity(done && !justDone ? 0.7 : 1)
        .multilineTextAlignment(.leading)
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
                Circle().fill(row.look.color)
                Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(Color(hex: 0x12302A))
            } else {
                Circle().strokeBorder(row.look.color, lineWidth: 1.6)
                Image(systemName: row.look.symbol).font(.system(size: 17)).foregroundStyle(row.look.color)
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
