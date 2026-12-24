import SwiftUI

/// The moment an action is ticked: the thread of its days rises, today's point opens, and the number of days in a row stands large.
struct ActionDoneCard: View {
    let item: ActionItem
    let onUndo: () -> Void

    private var days: Int { max(1, item.row.streak) }

    private var unit: String {
        days == 1 ? String(localized: "actions.run.day", defaultValue: "day") : String(localized: "actions.run.days", defaultValue: "days in a row")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                ActionDoneMark(size: 28)
                Text(String(localized: "actions.done.now", defaultValue: "Done just now")).font(FATypography.sans(15, relativeTo: .subheadline))
            }
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 22)
            ActionRunDrawing(days: days).frame(height: 186)
            number.padding(.horizontal, 22).padding(.top, 14)
            foot.padding(.horizontal, 22).padding(.top, 4)
        }
        .padding(.top, 20).padding(.bottom, 16)
        .actionCard(item.look.theme, radius: 36)
    }

    private var number: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(verbatim: "\(days)").font(.system(size: 84, weight: .light)).tracking(-3).monospacedDigit()
            Text(unit).font(FATypography.display(26, relativeTo: .title2)).fixedSize(horizontal: false, vertical: true)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ActionDaysLine.words(days))
    }

    private var foot: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(item.title).font(FATypography.sans(15, relativeTo: .subheadline))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onUndo) {
                Text(String(localized: "food.relog.undo", defaultValue: "Undo")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
                    .frame(minHeight: 44)
                    .padding(.leading, 8)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// Comes up from below once, after what was just ticked.
struct ActionComes: ViewModifier {
    @State private var here = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(here ? 1 : 0)
            .offset(y: here || reduceMotion ? 0 : 46)
            .onAppear {
                withAnimation(reduceMotion ? nil : Animation.easeOut(duration: 1.1).delay(0.5)) { here = true }
            }
    }
}
