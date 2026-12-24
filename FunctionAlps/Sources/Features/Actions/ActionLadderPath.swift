import SwiftUI

/// The levels of an action as a path, the next one on top: as many circles as the level's number. The server decides when one opens
/// (`member_level_up`); this shows the same arithmetic (`LadderLogic`).
struct ActionLadderPath: View {
    let ladder: ActionLadder
    let habit: HabitRow
    let plan: HabitPlan
    let busy: Bool
    /// What the server answered to the last try.
    let note: String?
    let onTry: () -> Void
    /// The next level, opened: what it is.
    @State private var showsNext = false

    private var state: LevelState { LadderLogic.state(habit, ladder: ladder, plan: plan) }
    private var locale: String { TodayFocus.locale() }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if ladder.hiddenNext {
                ActionLevelRow(number: ladder.count, state: .ahead, title: String(localized: "ladder.comingSoon.row", defaultValue: "Coming soon"),
                               line: ladder.next == nil ? words(state) : nil, last: false) {}
            }
            ForEach(Array(ladder.levels.enumerated()).reversed(), id: \.element.id) { index, card in
                row(index, card)
            }
            if let note {
                Text(note).font(FATypography.sans(15, .medium, relativeTo: .subheadline))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 18)
            }
        }
        .animation(.easeOut(duration: 0.2), value: showsNext)
    }

    @ViewBuilder
    private func row(_ index: Int, _ card: ActionCardRow) -> some View {
        let title = ActionCardLogic.pick(card.title, card.titleFr, locale: locale) ?? card.title
        let last = index == 0
        if index < ladder.index {
            ActionLevelRow(number: index + 1, state: .done, title: title, line: String(localized: "actions.level.done", defaultValue: "Done"), last: last) {}
        } else if index == ladder.index {
            ActionLevelRow(number: index + 1, state: .now, title: title, line: since, last: last) {}
        } else if index == ladder.index + 1 {
            ActionLevelRow(number: index + 1, state: .ahead, title: title, line: words(state), last: last) { next(index + 1, card) }
        } else {
            ActionLevelRow(number: index + 1, state: .ahead, title: title, line: nil, last: last) {}
        }
    }

    // MARK: The next level

    @ViewBuilder
    private func next(_ number: Int, _ card: ActionCardRow) -> some View {
        if let about = ActionCardLogic.pick(card.description, card.descriptionFr, locale: locale) {
            if showsNext {
                Text(about).font(FATypography.sans(15, relativeTo: .subheadline)).fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
            Button { showsNext.toggle() } label: {
                HStack(spacing: 5) {
                    Text(showsNext ? String(localized: "actions.level.less", defaultValue: "Show less") : String(localized: "actions.level.more", defaultValue: "What it is"))
                        .font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    Image(systemName: showsNext ? "chevron.up" : "chevron.down").font(.system(size: 11, weight: .semibold)).accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(String(localized: "ladder.a11y.showNext", defaultValue: "Shows the next level"))
        }
        if case .ready = state {
            ActionGoButton(title: String(localized: "actions.level.try", defaultValue: "Try level \(number)"), busy: busy, action: onTry)
            Text(String(localized: "ladder.stay", defaultValue: "Or stay at this level: nothing is lost either way."))
                .font(FATypography.sans(14, relativeTo: .footnote)).fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
    }

    private func words(_ state: LevelState) -> String {
        let needed = LadderLogic.completionsToLevelUp
        switch state {
        case .building(let done, _):
            let rule = String(localized: "ladder.building", defaultValue: "Done \(needed) times in 7 days opens the next level.")
            let count = String(localized: "ladder.count", defaultValue: "\(min(done, needed)) of \(needed)")
            return rule + " " + count + "."
        case .ready: return String(localized: "ladder.ready", defaultValue: "The next level is open.")
        case .waiting(let from):
            let day = ActionDates.long(from)
            return String(localized: "ladder.waiting", defaultValue: "Ready. One change per routine per week: from \(day).")
        case .locked: return String(localized: "ladder.locked", defaultValue: "Your practitioner keeps this level for now.")
        case .comingSoon: return String(localized: "ladder.comingSoon", defaultValue: "The next level is coming soon.")
        case .top: return String(localized: "ladder.top", defaultValue: "You are at the top of this ladder.")
        }
    }

    private var since: String {
        let day = ActionDates.short(habit.levelSince.map { String($0.prefix(10)) } ?? habit.createdDay)
        return String(localized: "actions.level.since", defaultValue: "Since \(day)")
    }
}

/// One level: its circles on the thread, its name, a line, and what can be done about it.
private struct ActionLevelRow<More: View>: View {
    let number: Int
    let state: ActionScene.Level
    let title: String
    let line: String?
    /// The first level has no thread under it.
    let last: Bool
    @ViewBuilder let more: More

    private var head: String {
        let level = String(localized: "actions.level", defaultValue: "Level \(number)")
        return state == .now ? level + " · " + String(localized: "actions.level.here", defaultValue: "you are here") : level
    }

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(spacing: 0) {
                ActionDrawing(kind: .level(number, state)).frame(width: 72, height: 72)
                if !last { Rectangle().fill(Color.white.opacity(0.5)).frame(width: 1).frame(maxHeight: .infinity) }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                words
                more
            }
            .padding(.top, 8).padding(.bottom, last ? 0 : 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(head).font(FATypography.sans(14, relativeTo: .footnote))
            Text(title).font(FATypography.display(state == .now ? 25 : 20, relativeTo: state == .now ? .title2 : .title3))
            if let line { Text(line).font(FATypography.sans(14, relativeTo: .footnote)) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// Dates for `YYYY-MM-DD` day keys: a key, not a moment, so it is read in UTC and never slips a day.
enum ActionDates {
    /// "Monday 13 October".
    static func long(_ day: String) -> String { text(day, .dateTime.weekday(.wide).day().month(.wide)) }
    /// "13 October".
    static func short(_ day: String) -> String { text(day, .dateTime.day().month(.wide)) }

    private static func text(_ day: String, _ style: Date.FormatStyle) -> String {
        guard let date = HabitEngine.date(day) else { return day }
        var style = style
        if let utc = TimeZone(identifier: "UTC") { style.timeZone = utc }
        return date.formatted(style)
    }
}
