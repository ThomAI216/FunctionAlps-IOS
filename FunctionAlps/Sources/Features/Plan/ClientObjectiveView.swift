import SwiftUI

/// One objective (mockup `PlanGoal`): the member's own words, what it means (the practice's statement), and each
/// milestone with its progress and date. Only what the practice returned is shown (rule 6) — a section with nothing
/// behind it is left out, never filled in.
struct ClientObjectiveView: View {
    let objectiveId: String

    var body: some View {
        ClientPlanScaffold(title: String(localized: "clientplan.objective.title", defaultValue: "Goal")) { raw in
            if let objective = raw.objectives.first(where: { $0.id == objectiveId }) {
                scene(objective, in: raw)
            } else {
                gone
            }
        }
    }

    private var gone: some View {
        VStack(spacing: 0) {
            CenteredHeader(title: String(localized: "clientplan.objective.title", defaultValue: "Goal"), hairline: true)
            FAEmptyState(title: String(localized: "clientplan.objective.gone", defaultValue: "This goal is no longer in your plan"),
                         message: String(localized: "clientplan.objective.goneHint", defaultValue: "Go back to your plan to see what is current."))
            Spacer(minLength: 0)
        }
    }

    private func scene(_ objective: ClientObjective, in raw: ClientCarePlanRaw) -> some View {
        let own = ClientCarePlanLogic.usesOwnWords(objective)
        let title = ClientCarePlanLogic.title(objective)
        return FuelScene(title: own ? "“\(title)”" : title, look: .fat) {
            hero(objective, in: raw)
        } sheet: {
            sheetContent(objective)
        }
    }

    // MARK: The colour field

    private func hero(_ objective: ClientObjective, in raw: ClientCarePlanRaw) -> some View {
        let all = ClientCarePlanLogic.objectives(raw)
        let index = all.firstIndex { $0.id == objective.id }
        let own = ClientCarePlanLogic.usesOwnWords(objective)
        return VStack(alignment: .leading, spacing: 8) {
            if let index, all.count > 1 {
                heroText(String(localized: "clientplan.objective.index", defaultValue: "Goal \(index + 1) of \(all.count)"))
            }
            heroText(own ? String(localized: "clientplan.objective.inMyWords", defaultValue: "In my words")
                         : String(localized: "clientplan.objective.goal", defaultValue: "Goal"))
            if objective.status == "achieved" {
                Label(String(localized: "clientplan.achieved", defaultValue: "Achieved"), systemImage: "checkmark.circle.fill")
                    .font(FATypography.sans(15, .semibold, relativeTo: .callout))
            }
            instrument(objective)
            if let target = objective.targetDate, objective.status != "achieved" {
                heroText(String(localized: "clientplan.objective.target", defaultValue: "Target \(ClientPlanFormat.shortDate(target))"))
            }
        }
    }

    private func heroText(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .callout))
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The milestones reached; else the overall progress as a big figure with its bar.
    @ViewBuilder
    private func instrument(_ objective: ClientObjective) -> some View {
        let met = ClientCarePlanLogic.milestones(objective)
        if met.total > 0 {
            Text(String(localized: "clientplan.objective.milestoneCount", defaultValue: "\(met.met) of \(met.total) reached"))
                .font(FATypography.display(27, relativeTo: .title2))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        } else if let progress = ClientCarePlanLogic.progress(objective) {
            VStack(alignment: .leading, spacing: 8) {
                heroText(String(localized: "clientplan.objective.progress", defaultValue: "Progress"))
                FuelNumber(value: "\(Int((progress * 100).rounded()))", unit: "%")
                CPProgressBar(fraction: progress, height: 6, onDeep: true)
            }
            .padding(.top, 8)
        }
    }

    // MARK: The sheet

    @ViewBuilder
    private func sheetContent(_ objective: ClientObjective) -> some View {
        let own = ClientCarePlanLogic.usesOwnWords(objective)
        let statement = objective.statement?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let lines = ClientCarePlanLogic.lines(objective)

        if own, !statement.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                FuelHeading(String(localized: "clientplan.objective.means", defaultValue: "What it means for me"))
                Text(statement).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                FuelHeading(String(localized: "clientplan.objective.milestones", defaultValue: "Milestones"))
                ForEach(lines) { line in
                    milestone(line)
                    if line.id != lines.last?.id { PlanRule() }
                }
            }
        }
    }

    private func milestone(_ line: ClientCarePlanLogic.OutcomeLine) -> some View {
        HStack(alignment: .top, spacing: 14) {
            mark(line.met)
            VStack(alignment: .leading, spacing: 6) {
                Text(line.label).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(ClientCarePlanLogic.progressText(line)).font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
                CPProgressBar(fraction: line.fraction, height: 6)
                if let due = line.dueDate, !line.met {
                    Text(String(localized: "clientplan.objective.due", defaultValue: "Check \(ClientPlanFormat.shortDate(due))"))
                        .font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func mark(_ met: Bool) -> some View {
        ZStack {
            if met {
                Circle().fill(HomeTheme.day.button)
                Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.white)
            } else {
                Circle().strokeBorder(HomeTheme.day.green.opacity(0.4), lineWidth: 1.5)
            }
        }
        .frame(width: 30, height: 30)
        .accessibilityHidden(true)
    }
}
