import SwiftUI

/// The dark-green top of the workout page: the body lit where the workout works, the title and a few plain figures.
struct WorkoutHero: View {
    let session: TrainingSession
    /// "Planned for today, 18:00" when the page was opened from today's calendar entry.
    let planned: String?

    @Environment(\.dynamicTypeSize) private var typeSize

    /// The navigation bar and the hero's top share this colour, so they read as one surface.
    static let ground = Color(hex: 0x132A1B)

    private struct Stat: Identifiable {
        let value: String
        let label: String
        var id: String { label }
    }

    private var showsExercises: Bool { !session.blocks.isEmpty }

    private var focusText: String { session.focus.map(TrainingLogic.focusTitle).joined(separator: ", ") }

    private var stats: [Stat] {
        var out: [Stat] = []
        if showsExercises || (session.estMinutes ?? 0) > 0 {
            out.append(Stat(value: String(localized: "action.minutes", defaultValue: "\(TrainingLogic.minutes(session)) min"),
                            label: String(localized: "training.stat.length", defaultValue: "Length")))
        }
        if let raw = session.level, let level = TrainingLevel(rawValue: raw) {
            out.append(Stat(value: level.title, label: String(localized: "training.stat.level", defaultValue: "Level")))
        }
        if showsExercises {
            out.append(Stat(value: "\(session.blocks.count)", label: String(localized: "training.exercises", defaultValue: "Exercises")))
        } else if !session.focus.isEmpty {
            out.append(Stat(value: focusText, label: String(localized: "training.stat.focus", defaultValue: "Focus")))
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Spacer(minLength: 190)
            if let planned {
                Label(planned, systemImage: "calendar")
                    .font(FATypography.sans(14, .medium, relativeTo: .subheadline)).foregroundStyle(Color(hex: 0xFFC79E))
            }
            // With exercises the third figure is their count, so the focus gets its own line.
            if showsExercises && !session.focus.isEmpty {
                Text(focusText)
                    .font(FATypography.sans(14, .medium, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.82))
            }
            Text(session.title)
                .font(FATypography.display(38, relativeTo: .largeTitle)).foregroundStyle(Color.white)
                .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 280, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if !stats.isEmpty { statRow.padding(.top, 12) }
        }
        .frame(maxWidth: .infinity, minHeight: 420, alignment: .bottomLeading)
        .padding(.horizontal, 20)
        .padding(.bottom, 50)
        .background { backdrop }
        .clipped()
    }

    private var statRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 18) {
                ForEach(Array(stats.enumerated()), id: \.element.id) { offset, stat in
                    cell(stat, divided: offset > 0).fixedSize()
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(stats) { cell($0, divided: false) }
            }
        }
    }

    private func cell(_ stat: Stat, divided: Bool) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(stat.value).font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(Color.white)
            Text(stat.label).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.72))
        }
        .padding(.leading, divided ? 16 : 0)
        .overlay(alignment: .leading) {
            if divided { Rectangle().fill(Color.white.opacity(0.2)).frame(width: 1) }
        }
        .accessibilityElement(children: .combine)
    }

    private var backdrop: some View {
        let muscles = TrainingLogic.muscles(of: session)
        let side = TrainingLogic.bodySide(for: muscles.primary)
        return GeometryReader { proxy in
            let width: CGFloat = proxy.size.width * 0.815
            let height: CGFloat = width / WorkoutBodyFigure.aspect
            let wanted: CGFloat = 170 - WorkoutBodyFigure.focus(muscles.primary) * height
            let y: CGFloat = max(min(wanted, 0), min(proxy.size.height - height, 0))
            ZStack(alignment: .topLeading) {
                RadialGradient(colors: [Color(hex: 0x3F7050), Color(hex: 0x234430), Self.ground],
                               center: UnitPoint(x: 0.72, y: 0.42), startRadius: 0, endRadius: 360)
                WorkoutBodyFigure(side: side, primary: muscles.primary, secondary: muscles.secondary)
                    .frame(width: width, height: height)
                    .offset(x: proxy.size.width * 0.31, y: y)
                LinearGradient(stops: [.init(color: Self.ground.opacity(0.82), location: 0),
                                       .init(color: Self.ground.opacity(0.35), location: 0.42),
                                       .init(color: Self.ground.opacity(0), location: 0.62)],
                               startPoint: .leading, endPoint: .trailing)
                LinearGradient(stops: [.init(color: Self.ground, location: 0),
                                       .init(color: Self.ground.opacity(0), location: 0.22),
                                       .init(color: Self.ground.opacity(0), location: 0.58),
                                       .init(color: Self.ground, location: 0.94)],
                               startPoint: .top, endPoint: .bottom)
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            .clipped()
        }
        .accessibilityHidden(true)
    }
}
