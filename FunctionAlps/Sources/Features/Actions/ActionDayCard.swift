import SwiftUI

/// An action still to do: its drawing, its days in a row, the tick. A touch opens it in place: the reason, the way to do it, "Start",
/// and the way to its own page.
struct ActionDayCard: View {
    let item: ActionItem
    let open: Bool
    let onOpen: () -> Void
    let onTick: () -> Void
    let onStart: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onOpen) {
                ActionHeading(line: item.when, title: item.title, look: item.look, days: item.row.streak)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.row.title)
            .accessibilityValue(item.when + ", " + ActionDaysLine.words(item.row.streak))
            .accessibilityHint(hint)
            .accessibilityAddTraits([.isButton, .isHeader])
            if open { ActionInside(item: item, onStart: onStart).transition(.opacity) }
            foot
            if open { way }
        }
        .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 12)
        .actionCard(item.look.theme)
    }

    private var hint: String {
        open ? String(localized: "habit.row.a11y.close", defaultValue: "Hides the description")
            : String(localized: "habit.row.a11y.open", defaultValue: "Shows the description")
    }

    private var foot: some View {
        HStack {
            ActionTickPill(title: item.title, action: onTick)
            Spacer(minLength: 12)
            Button(action: onOpen) {
                Image(systemName: "chevron.down").font(.system(size: 17, weight: .light)).opacity(0.85)
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
        .padding(.top, 12)
        .padding(.trailing, -10)
    }

    @ViewBuilder
    private var way: some View {
        if let detail = item.detail {
            PlanRule(onDeep: true).padding(.top, 8)
            NavigationLink(value: detail) {
                HStack(spacing: 6) {
                    Text(String(localized: "actions.see", defaultValue: "See the action")).font(FATypography.sans(16, .semibold, relativeTo: .body))
                    Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// What an opened card adds: why, the drawing of how, the steps, and the button that begins.
struct ActionInside: View {
    let item: ActionItem
    let onStart: () -> Void
    @Environment(AppRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlanRule(onDeep: true)
            if let why = item.why {
                Text(why).font(FATypography.display(20, relativeTo: .title3)).lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
            }
            if let curve = item.curve {
                ActionDrawing(kind: .curve(curve)).frame(height: 150).padding(.top, 10)
            } else if item.look.sign == .walk {
                ActionDrawing(kind: .steps).frame(height: 128).padding(.top, 14)
            }
            if let steps = item.content?.steps, !steps.isEmpty { ActionStepList(steps: steps).padding(.top, 18) }
            begin
        }
        .padding(.top, 18)
    }

    @ViewBuilder
    private var begin: some View {
        if let session = item.session {
            ActionGoButton(title: String(localized: "training.open", defaultValue: "Open the session")) { router.push(.training(session)) }
                .padding(.top, 18)
        } else if let minutes = item.minutes {
            ActionGoButton(title: ActionGoButton.start(minutes), action: onStart).padding(.top, 18)
        }
    }
}

/// An action that is done steps back to one line; its mark takes the tick back. The check-in and the kickoff routine have the same line
/// before they are done too: they are pages to open, not ticks.
struct ActionQuietCard: View {
    let item: ActionItem
    let onUndo: () -> Void

    private var done: Bool { item.row.done }

    private var line: String {
        if item.row.opensPage { return done ? item.when : String(localized: "action.breath.start", defaultValue: "Start") }
        return item.look.signal.label + " · " + ActionDaysLine.words(item.row.streak)
    }

    var body: some View {
        HStack(spacing: 4) {
            if let detail = item.detail {
                NavigationLink(value: detail) { words }.buttonStyle(.plain)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(done ? String(localized: "plan.a11y.done", defaultValue: "Done: \(item.row.title)") : item.row.title)
                    .accessibilityValue(line)
                    .accessibilityAddTraits(.isButton)
            } else {
                words
            }
            mark
        }
        .padding(.leading, 16).padding(.trailing, 9).padding(.vertical, 6)
        .actionCard(item.look.theme, radius: 26)
    }

    private var words: some View {
        HStack(spacing: 14) {
            ActionSignView(look: item.look, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title).font(FATypography.display(18, relativeTo: .headline))
                Text(line).font(FATypography.sans(13.5, relativeTo: .footnote))
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var mark: some View {
        if item.row.opensPage {
            Group {
                if done { ActionDoneMark() } else { PlanChevron(onDeep: true) }
            }
            .frame(width: 44, height: 44)
        } else {
            Button(action: onUndo) { ActionDoneMark().frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "actions.undo.a11y", defaultValue: "Undo: \(item.title)"))
        }
    }
}
