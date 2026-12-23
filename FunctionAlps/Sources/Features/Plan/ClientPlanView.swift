import SwiftUI

/// "My health plan", the entry: the client's plan as the practice shared it (programmes, objectives, hypotheses,
/// situation) when there is any, else the existing plan page. A failed read falls back to the existing page too — it has
/// its own states — so a member without the new data (or before the RPCs are applied) never meets a dead end.
struct CarePlanEntryView: View {
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let service = dependencies.clientPlan
        Group {
            switch service.state {
            case .loaded(let raw):
                ClientPlanView(raw: raw)
            case .loading:
                VStack(spacing: 0) {
                    CenteredHeader(title: String(localized: "home.healthPlan.title", defaultValue: "My health plan"), hairline: true)
                    FALoadingState(message: String(localized: "careplan.loading", defaultValue: "Loading your plan…"))
                }
                .fuelSheet()
                .toolbar(.hidden, for: .navigationBar)
            case .empty, .failed:
                CarePlanView()
            }
        }
        .task { await service.load() }
    }
}

/// My Plan (mockup `iOSMyPlan`, decisions 2026-11-12), in the mockup's order: the top card with the objectives and their
/// numbers; "Your latest wins"; this week's focus; the actions by moment; the supplements on the plan; the priorities of
/// the week; "Why we're doing this"; "Your situation & evolution"; the next consultation; and the journey for long-term
/// members. The programme leads on a deep colour field, the sections stand on the cream sheet. Every sentence is the
/// practice's (rule 6).
struct ClientPlanView: View {
    @Environment(AppDependencies.self) private var dependencies
    let raw: ClientCarePlanRaw
    @State private var supplements: [CarePlan.Supplement] = []

    var body: some View {
        let habits = dependencies.habits
        let today = ISO8601.dayString(Date())
        let programme = ClientCarePlanLogic.leadProgramme(raw)
        FuelScene(title: sceneTitle(programme), look: .minerals) {
            VStack(alignment: .leading, spacing: 0) {
                if let programme { heroContent(programme, today: today) }
                FineArt(.ridge).frame(height: 190).padding(.horizontal, -20).padding(.bottom, -20)
            }
        } sheet: {
            planSections(programme)
            aboutSections
        }
        .refreshable {
            await dependencies.clientPlan.load(force: true)
            await dependencies.supplements.load()
            if let request = await dayRequest() { await habits.load(patientId: request.patientId, day: request.day) }
        }
        .fuelSheet()
        .toolbar(.hidden, for: .navigationBar)
        .task {
            // The actions and the next call ride the Habit Loop's read (Home loads it; a deep link here loads it too).
            await habits.loadNextCall()
            if case .idle = habits.phase, let request = await dayRequest() { await habits.load(patientId: request.patientId, day: request.day) }
            await loadSupplements()
            await dependencies.supplements.load()
        }
    }

    @ViewBuilder
    private func planSections(_ programme: ClientProgramme?) -> some View {
        let habits = dependencies.habits
        if let programme { objectivesSection(programme) }
        winsCard
        focusCard
        actionsCard(habits.plan)
        // The live supplements (observance, ticks) replace the plan's static list once the member has any;
        // until then (or if the read fails) the plan's own rows show as before.
        if dependencies.supplements.prescribed.isEmpty { supplementsCard } else { SupplementsPlanCard() }
        prioritiesCard(habits.plan?.priorities ?? [])
    }

    @ViewBuilder
    private var aboutSections: some View {
        whyCard
        situationCard
        consultationCard(dependencies.habits.nextCall)
        journeyCard
    }

    private func dayRequest() async -> (patientId: String, day: String)? {
        guard let member = try? await dependencies.members.currentMember() else { return nil }
        return (member.patientId, ISO8601.dayString(Date()))
    }

    /// The plan's supplement rows as the practice set them (no observance on this page).
    private func loadSupplements() async {
        guard let member = try? await dependencies.members.currentMember() else { return }
        let loaded = await dependencies.profile.carePlan(patientId: member.patientId)
        supplements = loaded?.supplements ?? []
    }

    // MARK: The top: programme, week, phase bar

    private func sceneTitle(_ programme: ClientProgramme?) -> String {
        let title = programme?.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return title.isEmpty ? String(localized: "clientplan.title", defaultValue: "Your plan") : title
    }

    private func heroContent(_ programme: ClientProgramme, today: String) -> some View {
        let week = ClientCarePlanLogic.week(of: programme, today: today)
        let steps = ClientCarePlanLogic.phaseSteps(programme, week: week)
        return VStack(alignment: .leading, spacing: 18) {
            if let week { weekLine(programme, week: week) }
            if !steps.isEmpty { PhaseBar(steps: steps, onDeep: true) }
        }
    }

    private func weekLine(_ programme: ClientProgramme, week: Int) -> some View {
        let phase = ClientCarePlanLogic.currentPhase(programme, week: week)
        let phaseText: String? = phase.map { String(localized: "clientplan.phaseOf", defaultValue: "Phase \($0.number) of \($0.of)") }
        let weekText = ClientPlanFormat.weekText(week, of: ClientCarePlanLogic.totalWeeks(of: programme))
        let parts: [String] = [phaseText, weekText].compactMap { $0 }
        return Text(parts.joined(separator: " · "))
            .font(FATypography.sans(15, relativeTo: .callout))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Objectives, wins, focus, actions, supplements, priorities

    @ViewBuilder
    private func objectivesSection(_ programme: ClientProgramme) -> some View {
        let objectives = ClientCarePlanLogic.objectives(raw, programmeId: programme.id)
        if !objectives.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                FuelHeading(String(localized: "clientplan.goals.heading", defaultValue: "Where we’re going"))
                ForEach(objectives) { objective in
                    NavigationLink(value: Route.clientObjective(objective.id)) { ObjectiveNumbers(objective: objective) }
                        .buttonStyle(.plain)
                    if objective.id != objectives.last?.id { PlanRule() }
                }
            }
        }
    }

    @ViewBuilder
    private var winsCard: some View {
        let wins = Array(ClientCarePlanLogic.wins(raw).prefix(3))
        if !wins.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                FuelHeading(String(localized: "clientplan.latestWins", defaultValue: "Your latest wins"))
                ForEach(wins) { win in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(win.text ?? "").font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(win.achievedAt.map(ClientPlanFormat.shortDate) ?? "")
                            .font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
            .fuelPane(radius: 36)
        }
    }

    @ViewBuilder
    private var focusCard: some View {
        let habits = dependencies.habits
        let actions: [HabitAction] = habits.plan.map {
            ClientCarePlanLogic.focusActions($0, actions: habits.actions(band: dependencies.focus.focus?.readiness?.bandValue))
        } ?? []
        if !actions.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "clientplan.focus", defaultValue: "This week's focus"))
                    .font(FATypography.display(25, relativeTo: .title2))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                ForEach(actions) { action in
                    focusRow(action)
                    if action.id != actions.last?.id { PlanRule(onDeep: true) }
                }
            }
            .planDeep(.green)
        }
    }

    private func focusRow(_ action: HabitAction) -> some View {
        HStack(spacing: 6) {
            PlanCheck(done: action.done, title: action.title, onDeep: true) { Task { await dependencies.habits.toggle(action) } }
            NavigationLink(value: Route.carePlanFocus(action.id)) { focusLabel(action) }
                .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
    }

    private func focusLabel(_ action: HabitAction) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(action.title).font(FATypography.sans(16, .medium, relativeTo: .body))
                    .strikethrough(action.done, color: Color.white.opacity(0.7)).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if action.streak >= 2 {
                    Text(String(localized: "clientplan.streak", defaultValue: "\(action.streak)-day streak"))
                        .font(FATypography.caption).foregroundStyle(Color.white.opacity(0.92))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PlanChevron(onDeep: true)
        }
        .frame(minHeight: PlanCheck.hitSize)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func actionsCard(_ plan: HabitPlan?) -> some View {
        if let plan, !plan.activeHabits.isEmpty {
            VStack(alignment: .leading, spacing: 16) {
                FuelHeading(String(localized: "clientplan.actions", defaultValue: "My actions"))
                ForEach(Array(PlanPageLogic.actionsByMoment(plan).enumerated()), id: \.offset) { _, group in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(group.slot?.label ?? String(localized: "plan.slot.anytime", defaultValue: "Anytime"))
                            .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.green)
                        ForEach(group.habits) { habit in
                            actionRow(habit, plan: plan)
                            if habit.id != group.habits.last?.id { PlanRule() }
                        }
                    }
                }
            }
        }
    }

    private func actionRow(_ habit: HabitRow, plan: HabitPlan) -> some View {
        let streak = HabitEngine.currentStreak(habit, completions: plan.completions, today: plan.day)
        return NavigationLink(value: Route.carePlanAction(habit.id)) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(habit.title).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    if streak >= 2 {
                        Text(String(localized: "clientplan.streak", defaultValue: "\(streak)-day streak"))
                            .font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PlanChevron()
            }
            .padding(.vertical, 8)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var supplementsCard: some View {
        if !supplements.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                FuelHeading(String(localized: "clientplan.supplements", defaultValue: "Supplements"))
                ForEach(supplements) { item in
                    supplementRow(item)
                    if item.id != supplements.last?.id { PlanRule() }
                }
            }
        }
    }

    private func supplementRow(_ item: CarePlan.Supplement) -> some View {
        let detail = [item.dosage, item.timing].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 2) {
            Text(item.name).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !detail.isEmpty {
                Text(detail).font(FATypography.caption).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func prioritiesCard(_ priorities: [String]) -> some View {
        let shown = priorities.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                FuelHeading(String(localized: "clientplan.priorities", defaultValue: "Priorities of the week"))
                ForEach(shown, id: \.self) { text in
                    Text(text).font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .fuelPane(radius: 36)
        }
    }

    // MARK: Why, situation and evolution

    @ViewBuilder
    private var whyCard: some View {
        if !raw.hypotheses.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                deepHeading(String(localized: "clientplan.why", defaultValue: "Why we're doing this"))
                ForEach(raw.hypotheses) { hypothesis in
                    NavigationLink(value: Route.carePlanWhy) { whyRow(hypothesis) }
                        .buttonStyle(.plain)
                    if hypothesis.id != raw.hypotheses.last?.id { PlanRule(onDeep: true) }
                }
            }
            .planDeep(.vitamins)
        }
    }

    private func deepHeading(_ text: String) -> some View {
        Text(text).font(FATypography.display(25, relativeTo: .title2))
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func whyRow(_ hypothesis: ClientHypothesis) -> some View {
        HStack(spacing: 8) {
            Text(hypothesis.title ?? "").font(FATypography.sans(16, relativeTo: .body))
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            PlanChevron(onDeep: true)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var situationCard: some View {
        if !raw.complaints.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                deepHeading(String(localized: "clientplan.situation", defaultValue: "Your situation & evolution"))
                ForEach(raw.complaints) { complaint in
                    NavigationLink(value: Route.carePlanSituation) { situationRow(complaint) }
                        .buttonStyle(.plain)
                    if complaint.id != raw.complaints.last?.id { PlanRule(onDeep: true) }
                }
            }
            .planDeep(.protein)
        }
    }

    private func situationRow(_ complaint: ClientComplaint) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text(ClientCarePlanLogic.name(complaint)).font(FATypography.sans(16, relativeTo: .body))
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                CPStatusPill(status: ClientCarePlanLogic.ComplaintStatus(complaint.status), onDeep: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            PlanChevron(onDeep: true)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }

    // MARK: Next consultation and journey

    @ViewBuilder
    private func consultationCard(_ next: AppointmentRow?) -> some View {
        if let next, let start = next.start {
            VStack(alignment: .leading, spacing: 10) {
                Text(String(localized: "clientplan.nextConsultation", defaultValue: "Next consultation"))
                    .font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityAddTraits(.isHeader)
                Text(start.formatted(date: .abbreviated, time: .shortened))
                    .font(FATypography.display(25, relativeTo: .title2)).foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if let link = next.meetingLink, let url = URL(string: link), next.isVideo {
                    joinLink(url)
                }
            }
            .fuelPane(radius: 36)
        }
    }

    private func joinLink(_ url: URL) -> some View {
        Link(destination: url) {
            Text(String(localized: "clientplan.join", defaultValue: "Join"))
                .font(FATypography.sans(16, .semibold, relativeTo: .headline)).foregroundStyle(Color.white)
                .padding(.horizontal, 20).padding(.vertical, 10)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(HomeTheme.day.button, in: Capsule())
                .contentShape(Capsule())
        }
    }

    @ViewBuilder
    private var journeyCard: some View {
        if ClientCarePlanLogic.showsJourney(raw) {
            NavigationLink(value: Route.carePlanJourney) { journeyLabel }
                .buttonStyle(.plain)
        }
    }

    private var journeyLabel: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(String(localized: "clientplan.journey", defaultValue: "My journey"))
                    .font(FATypography.display(22, relativeTo: .title2))
                    .fixedSize(horizontal: false, vertical: true)
                Text(String(localized: "clientplan.journey.detail", defaultValue: "All your programmes and wins"))
                    .font(FATypography.sans(14, relativeTo: .subheadline))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            PlanChevron(onDeep: true)
        }
        .frame(minHeight: 92, alignment: .top)
        .background(alignment: .bottomTrailing) { journeyRidge }
        .planDeep(.green)
    }

    /// The journey's lines in the card's lower corner, fading out towards the words.
    private var journeyRidge: some View {
        FineArt(.ridge)
            .frame(width: 230, height: 104)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.55)], startPoint: .leading, endPoint: .trailing))
            .padding(.trailing, -20)
            .padding(.bottom, -20)
            .allowsHitTesting(false)
    }
}
