import SwiftUI

/// "Your last four weeks": a point per day done, an arc from one to the next, Monday to Sunday.
struct ActionWeeksView: View {
    let weeks: ActionWeeks
    let ink: UInt32
    @Environment(\.dynamicTypeSize) private var typeSize

    private var large: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ActionSectionTitle(String(localized: "actions.weeks", defaultValue: "Your last four weeks"))
            if weeks.due > 0 {
                Text(Self.count(weeks.done, weeks.due))
                    .font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    .padding(.top, 4)
            }
            letters
            ForEach(weeks.weeks) { week in
                if week.ago > 0 { PlanRule() }
                row(week)
            }
        }
    }

    private var letters: some View {
        HStack(spacing: 12) {
            if !large { Color.clear.frame(width: 118, height: 1) }
            HStack(spacing: 0) {
                ForEach(Array(Self.weekdays().enumerated()), id: \.offset) { _, letter in
                    Text(letter).frame(maxWidth: .infinity)
                }
            }
            .font(FATypography.sans(13, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(.top, 14)
        .accessibilityHidden(true)
    }

    private func row(_ week: ActionWeeks.Week) -> some View {
        let layout = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .bottom, spacing: 12))
        return layout {
            Text(Self.name(week.ago)).font(FATypography.sans(14.5, relativeTo: .subheadline))
                .foregroundStyle(week.ago == 0 ? HomeTheme.day.ink : HomeTheme.day.muted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: large ? nil : 118, alignment: .leading)
            ActionDrawing(kind: .week(week, today: week.ago == 0 ? weeks.today : nil), tint: Color(hex: ink)).frame(height: 38)
        }
        .padding(.top, 8).padding(.bottom, 6)
        .frame(minHeight: 52)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.name(week.ago))
        .accessibilityValue(Self.count(week.done, week.due))
    }

    private static func count(_ done: Int, _ due: Int) -> String {
        done < 2 ? String(localized: "actions.weeks.count.one", defaultValue: "\(done) of \(due) days")
            : String(localized: "actions.weeks.count", defaultValue: "\(done) out of \(due) days")
    }

    private static func name(_ ago: Int) -> String {
        switch ago {
        case 0: String(localized: "habit.thisWeek", defaultValue: "This week")
        case 1: String(localized: "actions.weeks.last", defaultValue: "Last week")
        default: String(localized: "actions.weeks.ago", defaultValue: "\(ago) weeks ago")
        }
    }

    /// Monday first, in the app's language.
    private static func weekdays() -> [String] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: TodayFocus.locale())
        let sunday = calendar.veryShortStandaloneWeekdaySymbols
        return Array(sunday.dropFirst()) + sunday.prefix(1)
    }
}
