import SwiftUI

/// Today's workout, from an hour before its time until it is done.
struct HomeWorkoutBlock: View {
    let theme: HomeTheme
    let entry: ScheduledWorkout

    private var title: String { entry.title.isEmpty ? String(localized: "home.week.workout", defaultValue: "Workout") : entry.title }

    private var detail: String {
        var parts: [String] = []
        if let time = ScheduleLogic.timeText(entry) { parts.append(String(localized: "home.workout.startsAt", defaultValue: "Starts at \(time)")) }
        if let minutes = entry.estMinutes, minutes > 0 {
            parts.append(entry.hasVideo ? String(localized: "home.workout.video", defaultValue: "\(minutes) min video") : String(localized: "action.minutes", defaultValue: "\(minutes) min"))
        }
        return parts.isEmpty ? String(localized: "home.week.anytime", defaultValue: "Any time") : parts.joined(separator: ", ")
    }

    var body: some View {
        NavigationLink(value: Route.trainingEntry(sessionId: entry.sessionId, entryId: entry.id)) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(FATypography.sans(15, .semibold, relativeTo: .headline)).foregroundStyle(theme.ink)
                    Text(detail).font(FATypography.sans(12, relativeTo: .caption)).foregroundStyle(theme.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "play.fill").font(.system(size: 17)).foregroundStyle(Color.white)
                    .frame(width: 48, height: 48).background(theme.play, in: Circle()).accessibilityHidden(true)
            }
            .padding(.vertical, 14).padding(.leading, 18).padding(.trailing, 14)
            .modifier(HomeGlass(theme: theme, radius: 22))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// The five signals. Their colour and movement follow the member's own answer; a tap opens the check-in.
struct HomeSignalsBlock: View {
    let theme: HomeTheme
    let values: FeelingValues
    /// Last night's hours, when the check-in or a watch knows them.
    let sleepHours: Double?

    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(String(localized: "home.signals.title", defaultValue: "Your signals"))
                    .font(FATypography.sans(13, .semibold, relativeTo: .footnote)).textCase(.uppercase).tracking(0.6).foregroundStyle(theme.ink2)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Text(String(localized: "home.signals.hint", defaultValue: "Tap one to check in"))
                    .font(FATypography.sans(13, relativeTo: .footnote)).foregroundStyle(theme.muted)
            }
            card(.focus)
            HStack(spacing: 12) { card(.energy); card(.sleep) }
            HStack(spacing: 12) { card(.mood); card(.digestion) }
        }
    }

    private func card(_ kind: SignalKind) -> some View {
        let value = values[kind]
        let hours: Double? = kind == .sleep ? sleepHours : nil
        let shown: String
        let unit: String
        switch kind {
        case .focus: shown = "\(value ?? 0)"; unit = ""
        case .digestion: shown = "\((value ?? 0) * 10)"; unit = ""
        case .sleep where hours != nil: shown = SignalText.average(hours ?? 0); unit = "h"
        default: shown = "\(value ?? 0)"; unit = value == nil ? "" : "/10"
        }
        return NavigationLink(value: Route.feel) {
            SignalCard(kind: kind, title: SignalText.title(kind), score: value.map(Double.init), value: shown, unit: unit,
                       word: value.map { SignalText.word(kind, $0) } ?? "", hours: hours, dark: theme.dark)
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "home.checkin.cta", defaultValue: "Check in"))
    }
}
