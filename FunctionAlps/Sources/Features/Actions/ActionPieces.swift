import SwiftUI

// What the action pages share: the coloured card, the title of a page, the days in a row, the tick.

/// A card on its signal's colour, white on top.
struct ActionCardGround: ViewModifier {
    let theme: CoverTheme
    var radius: CGFloat = 30

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .foregroundStyle(Color.white)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { CoverGround(theme: theme, lamp: UnitPoint(x: 0.88, y: 0.16), lighting: .card) }
            .clipShape(shape)
            .overlay { CoverRim(radius: radius) }
            .contentShape(shape)
    }
}

extension View {
    func actionCard(_ theme: CoverTheme, radius: CGFloat = 30) -> some View { modifier(ActionCardGround(theme: theme, radius: radius)) }
}

/// A serif title with a quiet line under it, on the cream.
struct ActionTitle: View {
    let title: String
    var line: String? = nil
    var size: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(FATypography.display(size, relativeTo: size > 30 ? .largeTitle : .title2)).foregroundStyle(HomeTheme.day.ink)
                .accessibilityAddTraits(.isHeader)
            if let line {
                Text(line).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
    }
}

/// The line over the title and the title of an action, with its drawing beside it; with very large letters the drawing goes above.
struct ActionHeading: View {
    let line: String
    let title: String
    let look: ActionLook
    var size: CGFloat = 24
    var drawing: CGFloat = 62
    var days: Int? = nil
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 12) {
                ActionSignView(look: look, size: drawing)
                words
            }
        } else {
            HStack(alignment: .top, spacing: 14) {
                words
                ActionSignView(look: look, size: drawing).padding(.top, 4)
            }
        }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(line).font(FATypography.sans(14, relativeTo: .footnote))
            Text(title).font(FATypography.display(size, relativeTo: size > 28 ? .largeTitle : .title2))
            if let days { ActionDaysLine(days: days).padding(.top, 7) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The last days on a thread, and how many in a row.
struct ActionDaysLine: View {
    let days: Int

    static func words(_ days: Int) -> String {
        if days < 1 { return String(localized: "actions.run.none", defaultValue: "Starts today") }
        if days == 1 { return String(localized: "home.streak.one", defaultValue: "1 day") }
        return String(localized: "habit.streak.a11y", defaultValue: "\(days) days in a row")
    }

    var body: some View {
        HStack(spacing: 10) {
            ActionDrawing(kind: .days(run: min(6, max(0, days)), today: false)).frame(width: 84, height: 14)
            Text(Self.words(days)).font(FATypography.sans(14, relativeTo: .footnote))
        }
    }
}

/// "To do", with its ring of points: one tap ticks.
struct ActionTickPill: View {
    /// How much white lies under its words.
    nonisolated static let glass: Double = 0.12

    let title: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ActionDrawing(kind: .waiting).frame(width: 24, height: 24)
                Text(String(localized: "actions.todo", defaultValue: "To do")).font(FATypography.sans(14, .medium, relativeTo: .footnote))
            }
            .padding(.leading, 9).padding(.trailing, 15).padding(.vertical, 6)
            .frame(minHeight: 40)
            .background(Color.white.opacity(Self.glass), in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.55), lineWidth: 1.5) }
            .frame(minHeight: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "plan.a11y.markDone", defaultValue: "Mark as done: \(title)"))
    }
}

/// The white disc with its tick.
struct ActionDoneMark: View {
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: "checkmark").font(.system(size: size * 0.42, weight: .bold)).foregroundStyle(Color(hex: 0x1F5A3C))
            .frame(width: size, height: size)
            .background(Color.white, in: Circle())
            .accessibilityHidden(true)
    }
}

/// The one thing to press on a coloured card.
struct ActionGoButton: View {
    let title: String
    var busy = false
    let action: () -> Void

    var body: some View { FuelButton(title: title, busy: busy, onDeep: true, tone: .neutral, action: action) }

    /// "Start · 5 min".
    static func start(_ minutes: Int) -> String {
        let start = String(localized: "action.breath.start", defaultValue: "Start")
        let time = String(localized: "action.minutes", defaultValue: "\(minutes) min")
        return start + " · " + time
    }
}

/// The card's steps, numbered. On the coloured cards and on the cream.
struct ActionStepList: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Text(verbatim: "\(index + 1)").font(.system(size: 20, weight: .light)).monospacedDigit()
                        .frame(minWidth: 14, alignment: .leading)
                        .accessibilityHidden(true)
                    Text(step).font(FATypography.sans(15.5, relativeTo: .body))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(String(localized: "action.a11y.step", defaultValue: "Step \(index + 1): \(step)"))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
