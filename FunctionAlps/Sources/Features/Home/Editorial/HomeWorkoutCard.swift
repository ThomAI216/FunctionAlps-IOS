import SwiftUI

/// The workout as Home's large card, from an hour before it (owner, 2026-12-23): when it starts, what it works on a lit body, its first
/// exercises and the way in.
struct HomeWorkoutCard: View {
    let entry: ScheduledWorkout
    let minuteOfDay: Int

    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dynamicTypeSize) private var typeSize

    private static let exercises = 4
    private static let figure: CGFloat = 268

    private var session: TrainingSession? { dependencies.training.session(entry.sessionId) }
    private var title: String { entry.title.isEmpty ? String(localized: "home.week.workout", defaultValue: "Workout") : entry.title }

    /// "In 40 minutes", then "It's time".
    private var away: String {
        let left = (HomeLayout.minutes(of: entry.startTime) ?? minuteOfDay) - minuteOfDay
        return left > 1 ? String(localized: "home.workout.in", defaultValue: "In \(left) minutes") : String(localized: "home.workout.now", defaultValue: "It's time")
    }

    private var detail: String {
        var parts: [String] = []
        if let minutes = entry.estMinutes, minutes > 0 {
            parts.append(entry.hasVideo ? String(localized: "home.workout.video", defaultValue: "\(minutes) min video") : String(localized: "action.minutes", defaultValue: "\(minutes) min"))
        }
        if let count = session?.blocks.count, count > 1 { parts.append(String(localized: "training.exercises.count", defaultValue: "\(count) exercises")) }
        return parts.joined(separator: ", ")
    }

    var body: some View {
        NavigationLink(value: Route.trainingEntry(sessionId: entry.sessionId, entryId: entry.id)) {
            VStack(alignment: .leading, spacing: 14) {
                words
                if let blocks = session?.blocks, !blocks.isEmpty { list(blocks) }
                start
            }
            .padding(20)
            .background(alignment: .topTrailing) { if !typeSize.isAccessibilitySize { body(of: session) } }
            .modifier(HomeDeepCard(look: .workout))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .task(id: entry.sessionId) { await dependencies.training.load(sessionId: entry.sessionId) }
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(away).font(FATypography.sans(16, relativeTo: .callout))
            Spacer(minLength: 12)
            if let time = ScheduleLogic.timeText(entry) {
                Text(time).font(.system(size: 56, weight: .light)).tracking(-2).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
            }
            Text(title)
                .font(FATypography.display(27, relativeTo: .title2))
                .fixedSize(horizontal: false, vertical: true)
            if !detail.isEmpty { Text(detail).font(FATypography.sans(15, relativeTo: .callout)) }
        }
        .multilineTextAlignment(.leading)
        .padding(.trailing, typeSize.isAccessibilitySize ? 0 : 128)   // the body stands there
        .frame(maxWidth: .infinity, minHeight: Self.figure - 20, alignment: .leading)
    }

    /// The body fades where the exercises start.
    private func body(of session: TrainingSession?) -> some View {
        let light = session.map { TrainingLogic.light(of: $0) } ?? WorkoutLight(primary: [], secondary: [], fromFocus: false)
        return WorkoutBodyFigure(side: TrainingLogic.bodySide(for: light.primary), primary: light.primary, secondary: light.secondary)
            .frame(width: Self.figure * WorkoutBodyFigure.aspect, height: Self.figure)
            .mask { LinearGradient(stops: [.init(color: .black, location: 0.82), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom) }
            .padding(.top, 14).padding(.trailing, 10)
            .allowsHitTesting(false)
    }

    private func list(_ blocks: [TrainingBlock]) -> some View {
        let locale = TodayFocus.locale()
        return VStack(spacing: 0) {
            ForEach(blocks.prefix(Self.exercises)) { block in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(TrainingLogic.name(block, locale: locale)).font(FATypography.sans(16, relativeTo: .body)).lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(TrainingLogic.dose(block)).font(FATypography.sans(15, relativeTo: .subheadline)).monospacedDigit()
                }
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .overlay(alignment: .top) { Rectangle().fill(Color.white.opacity(0.18)).frame(height: 0.7) }
            }
        }
    }

    private var start: some View {
        Text(String(localized: "training.begin", defaultValue: "Start"))
            .font(FATypography.sans(17, .semibold, relativeTo: .body))
            .foregroundStyle(Color(hex: 0x1C2434))
            .frame(maxWidth: .infinity, minHeight: 54)
            .background { ButtonGlass(white: true, tone: .trends) }
    }
}
