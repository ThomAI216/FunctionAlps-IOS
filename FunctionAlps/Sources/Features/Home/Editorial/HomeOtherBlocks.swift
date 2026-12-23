import SwiftUI

/// Today's workout on one line, when another card leads. `HomeWorkoutCard` is the large one.
struct HomeWorkoutBlock: View {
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
                    Text(title).font(FATypography.sans(21, relativeTo: .title3)).tracking(-0.3).lineLimit(2).minimumScaleFactor(0.8)
                    Text(detail).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(Color.white.opacity(0.78))
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "play.fill").font(.system(size: 17)).foregroundStyle(Color(hex: 0x1C2434))
                    .frame(width: 48, height: 48).background(Color.white, in: Circle()).accessibilityHidden(true)
            }
            .padding(.vertical, 14).padding(.horizontal, 22)
            .frame(minHeight: 112)
            .modifier(HomeDeepCard(look: .workout))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// The six signals: grey and asking until the member answers, then in the colour and movement of their own answer.
/// A tap opens the check-in on that signal.
struct HomeSignalsBlock: View {
    let theme: HomeTheme
    let values: FeelingValues
    /// Last night's hours, when the check-in or a watch knows them.
    let sleepHours: Double?
    let onOpen: (SignalKind) -> Void

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) { card(.energy); card(.sleep) }
            card(.focus)
            HStack(spacing: 12) { card(.mood); card(.digestion) }
            card(.stress)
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
        case .stress: shown = value.map { "\(kind.shown($0))" } ?? ""; unit = ""
        case .sleep where hours != nil: shown = SignalText.average(hours ?? 0); unit = "h"
        default: shown = "\(value ?? 0)"; unit = "/10"
        }
        return Button { onOpen(kind) } label: {
            SignalCard(kind: kind, title: SignalText.title(kind), score: value.map(Double.init), value: shown, unit: unit,
                       word: value.map { SignalText.word(kind, $0) } ?? "", question: SignalText.question(kind), hours: hours, dark: theme.dark)
        }
        .buttonStyle(.plain)
        .accessibilityHint(String(localized: "home.checkin.cta", defaultValue: "Check in"))
    }
}
