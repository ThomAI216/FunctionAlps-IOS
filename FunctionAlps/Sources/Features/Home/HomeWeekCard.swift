import SwiftUI

/// "Your week": the workouts the practice scheduled for the next 7 days, a row each — day, time, title, minutes, and a check
/// once done. A tap opens the workout (with its calendar entry, so finishing it ticks the row). Hidden when there are none
/// (and while the calendar has not loaded or could not be read: it is a supplement to Home, never a blocker).
struct HomeWeekCard: View {
    @Environment(AppDependencies.self) private var dependencies

    private struct Row: Identifiable {
        let section: ScheduleLogic.DaySection
        let entry: ScheduledWorkout
        var id: String { entry.id }
    }

    var body: some View {
        let sections = dependencies.schedule.week()
        if !sections.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(String(localized: "home.week.title", defaultValue: "Your week"))
                    .font(FATypography.sans(17, .semibold, relativeTo: .headline))
                    .foregroundStyle(FAColor.ink)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    let rows = sections.flatMap { section in section.entries.map { Row(section: section, entry: $0) } }
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { Divider().overlay(FAColor.separator) }
                        WeekRow(section: row.section, entry: row.entry)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .faDeepGlass(cornerRadius: 28)
        }
    }
}

private struct WeekRow: View {
    let section: ScheduleLogic.DaySection
    let entry: ScheduledWorkout

    private var dayName: String {
        switch section.offset {
        case 0: String(localized: "home.week.today", defaultValue: "Today")
        case 1: String(localized: "home.week.tomorrow", defaultValue: "Tomorrow")
        default: section.date.formatted(.dateTime.weekday(.wide))
        }
    }

    private var detail: String {
        var parts: [String] = []
        parts.append(ScheduleLogic.timeText(entry) ?? String(localized: "home.week.anytime", defaultValue: "Any time"))
        if let m = entry.estMinutes, m > 0 { parts.append(String(localized: "action.minutes", defaultValue: "\(m) min")) }
        return parts.joined(separator: " · ")
    }

    private var title: String { entry.title.isEmpty ? String(localized: "home.week.workout", defaultValue: "Workout") : entry.title }

    @ViewBuilder
    var body: some View {
        if UUID(uuidString: entry.sessionId) != nil {
            NavigationLink(value: Route.trainingEntry(sessionId: entry.sessionId.lowercased(), entryId: entry.id.lowercased())) { row }
                .buttonStyle(.plain)
                .accessibilityHint(String(localized: "home.week.hint", defaultValue: "Opens the workout"))
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 12) {
            Text(dayName)
                .font(FATypography.sans(13, .semibold, relativeTo: .footnote))
                .foregroundStyle(section.offset == 0 ? FAColor.forest : FAColor.inkSecondary)
                .frame(width: 84, alignment: .leading)
                .lineLimit(1).minimumScaleFactor(0.8)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(FAColor.ink)
                    .lineLimit(2)
                Text(detail)
                    .font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(FAColor.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if entry.isDone {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(FAColor.forest)
                    .accessibilityLabel(String(localized: "home.week.done", defaultValue: "Done"))
            } else {
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(FAColor.inkMuted)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
