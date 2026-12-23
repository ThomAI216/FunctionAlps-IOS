import SwiftUI

// The check, the phase bar and the objective row of the plan pages (Home's plan card uses the phase bar too).

/// The soft check for the plan lists: 22pt drawn, 44pt touch target.
struct PlanCheck: View {
    let done: Bool
    let title: String
    /// White on a deep colour field.
    var onDeep = false
    let action: () -> Void

    static let visualSize: CGFloat = 22
    static let hitSize: CGFloat = 44

    var body: some View {
        Button(action: action) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: Self.visualSize, weight: .regular))
                .foregroundStyle(tint)
                .frame(width: Self.visualSize, height: Self.visualSize)
                .frame(width: Self.hitSize, height: Self.hitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(done ? String(localized: "plan.check.undo", defaultValue: "Done: \(title). Undo") : String(localized: "plan.check.mark", defaultValue: "Mark done: \(title)"))
    }

    private var tint: Color {
        if onDeep { return Color.white.opacity(done ? 1 : 0.8) }
        return done ? FAColor.accent : FAColor.inkMuted
    }
}

/// The phases as a bar of segments. My Plan puts "You are here" over the current one; Home shows only the bar.
struct PhaseBar: View {
    let steps: [ClientCarePlanLogic.PhaseStep]
    var showsYouAreHere = true
    /// White on a deep colour field.
    var onDeep = false

    var body: some View {
        VStack(spacing: 6) {
            if showsYouAreHere {
                HStack(spacing: 4) {
                    ForEach(steps) { step in
                        Text(step.state == .current ? String(localized: "clientplan.youAreHere", defaultValue: "You are here ▾") : " ")
                            .font(FATypography.sans(11, .semibold, relativeTo: .caption2)).foregroundStyle(onDeep ? Color.white : FAColor.forestDark)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            HStack(spacing: 4) {
                ForEach(steps) { step in
                    Capsule().fill(segment(step.state))
                        .frame(height: 6)
                        .opacity(step.state == .done ? 0.55 : 1)
                }
            }
            HStack(alignment: .top, spacing: 4) {
                ForEach(steps) { step in
                    Text(label(step)).font(FATypography.sans(11, step.state == .current ? .semibold : .regular, relativeTo: .caption))
                        .foregroundStyle(words(step.state))
                        .lineLimit(onDeep ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(steps.map { "\(label($0)), \(stateWord($0.state))" }.joined(separator: ". "))
    }

    private func segment(_ state: ClientCarePlanLogic.PhaseState) -> Color {
        if onDeep { return Color.white.opacity(state == .upcoming ? 0.28 : 1) }
        return state == .upcoming ? FAColor.forestMist.opacity(0.7) : FAColor.accent
    }

    private func words(_ state: ClientCarePlanLogic.PhaseState) -> Color {
        if onDeep { return Color.white.opacity(state == .current ? 1 : 0.9) }
        return state == .upcoming ? FAColor.inkSecondary : FAColor.ink
    }

    private func label(_ step: ClientCarePlanLogic.PhaseStep) -> String {
        let title = step.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? "\(step.number)" : "\(step.number) · \(title)"
    }

    private func stateWord(_ state: ClientCarePlanLogic.PhaseState) -> String {
        switch state {
        case .done: String(localized: "careplan.phase.done", defaultValue: "done")
        case .current: String(localized: "careplan.phase.current", defaultValue: "in progress")
        case .upcoming: String(localized: "careplan.phase.upcoming", defaultValue: "coming up")
        }
    }
}

/// One objective on My Plan: the member's own words, then each measure with its numbers and a thin bar.
/// The whole block opens the objective.
struct ObjectiveNumbers: View {
    let objective: ClientObjective

    var body: some View {
        let lines = ClientCarePlanLogic.lines(objective)
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                heading
                ForEach(lines) { line in measure(line) }
                if lines.isEmpty, let progress = ClientCarePlanLogic.progress(objective) {
                    CPProgressBar(fraction: progress, height: 6)
                }
                if let next = ClientCarePlanLogic.nextCheck(objective), objective.status != "achieved" {
                    Text(String(localized: "clientplan.nextCheck", defaultValue: "Next milestone check \(ClientPlanFormat.shortDate(next))"))
                        .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PlanChevron()
        }
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    private var heading: some View {
        let own = ClientCarePlanLogic.usesOwnWords(objective)
        let title = ClientCarePlanLogic.title(objective)
        return Text(own ? "“\(title)”" : title)
            .font(own ? FATypography.display(20, relativeTo: .title3) : FATypography.sans(16, .semibold, relativeTo: .body))
            .foregroundStyle(HomeTheme.day.ink)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func measure(_ line: ClientCarePlanLogic.OutcomeLine) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                Text(line.label).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.ink)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(ClientCarePlanLogic.progressText(line)).font(FATypography.sans(14, relativeTo: .subheadline))
                    .foregroundStyle(HomeTheme.day.muted)
            }
            CPProgressBar(fraction: line.fraction, height: 6)
        }
        .accessibilityElement(children: .combine)
    }
}
