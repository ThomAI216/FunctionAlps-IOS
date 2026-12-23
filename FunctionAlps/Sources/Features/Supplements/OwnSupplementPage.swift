import SwiftUI

/// The page of a supplement the member added: today's ticks, how regularly, what is inside and where that comes from, how they
/// take it, and pause or stop. It shows what they told us, never how much to take.
struct OwnSupplementPage: View {
    let supplementId: String
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dismiss) private var dismiss
    @State private var model: SupplementPageViewModel?
    @State private var changing = false
    @State private var asksStop = false
    @State private var busy = false
    @State private var problem: String?

    var body: some View {
        FuelScene(title: supplement?.name ?? String(localized: "supp.page.title", defaultValue: "Supplement"), look: SupplementLook.ground) {
            if let s = supplement { hero(s) }
        } sheet: {
            if let model { content(model) } else { FALoadingState() }
        }
        .toolbar(.hidden, for: .navigationBar)
        .task {
            if model == nil { model = SupplementPageViewModel(supplementId: supplementId, service: dependencies.supplements, notifications: dependencies.notifications) }
            await model?.load()
            // The reminder line reads the member's reminder times.
            if let member = try? await dependencies.members.currentMember() { await dependencies.notifications.loadPrefs(patientId: member.patientId) }
        }
        .task { await dependencies.supplements.followSearches() }
        .sheet(isPresented: $changing) {
            if let s = supplement { SupplementIntakeSheet(product: product(s), intake: SupplementIntake(s)) { await change($0, of: s) } }
        }
        .confirmationDialog(String(localized: "supp.own.stop.ask", defaultValue: "Did you stop taking it?"), isPresented: $asksStop, titleVisibility: .visible) {
            Button(String(localized: "supp.own.stop.yes", defaultValue: "Yes, take it off my list"), role: .destructive) { Task { await set(.stopped) } }
            Button(String(localized: "action.cancel", defaultValue: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "supp.own.stop.line", defaultValue: "It leaves your list and its reminders stop."))
        }
    }

    private var supplement: Supplement? { dependencies.supplements.supplement(id: supplementId) }
    private func product(_ s: Supplement) -> SupplementProduct { s.product ?? .typed(name: s.name) }

    private func hero(_ s: Supplement) -> some View {
        let count = product(s).facts.count
        return VStack(alignment: .leading, spacing: 6) {
            SupplementOpening(supplement: s)
            if count > 0 { FuelNumber(value: "\(count)", unit: SupplementWords.things(count), size: 64) }
            if let subtitle = SupplementWords.subtitle(product(s)) {
                Text(subtitle).font(FATypography.sans(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
            }
            Text([SupplementWords.giver(own: true), s.isActive ? nil : String(localized: "supp.paused", defaultValue: "Paused")].compactMap { $0 }.joined(separator: " · "))
                .font(FATypography.sans(16, relativeTo: .body))
        }
    }

    // MARK: States

    @ViewBuilder
    private func content(_ model: SupplementPageViewModel) -> some View {
        switch model.phase {
        case .idle, .loading:
            FALoadingState(message: String(localized: "supp.loading", defaultValue: "Loading your supplements…"))
        case .failed(let message):
            KitchenProblem(title: String(localized: "supp.error.title", defaultValue: "Couldn't load your supplements"), message: message) { Task { await model.retry() } }
        case .loaded:
            if let s = model.supplement {
                blocks(s, model)
            } else if dependencies.supplements.ownFailed {
                KitchenProblem(title: String(localized: "supp.error.title", defaultValue: "Couldn't load your supplements"),
                               message: String(localized: "supp.own.failed", defaultValue: "I couldn't read the supplements you added.")) { Task { await model.retry() } }
            } else {
                KitchenNote(String(localized: "supp.own.missing", defaultValue: "This supplement is no longer in your list."))
            }
        }
    }

    @ViewBuilder
    private func blocks(_ s: Supplement, _ model: SupplementPageViewModel) -> some View {
        if let problem { PlanNotice(message: problem) { self.problem = nil } }
        today(s, model)
        SupplementTipsCard(supplements: [s], named: false)
        if s.observance != nil { regularity(s) }
        if s.isBeingSearched {
            KitchenNote(String(localized: "supp.hunt.stillLine", defaultValue: "I'm still looking for its composition. It will be here when I've found it."))
        }
        SupplementComposition(product: product(s), lines: SupplementEdit(product(s)).lines)
        if let others = SupplementPageBlocks.trimmed(product(s).otherIngredients) { SupplementOther(text: others) }
        if let effect = SupplementPageBlocks.bodyEffect(s) { approved(effect) }
        intake(s, model)
        endings(s)
    }

    // MARK: Blocks

    @ViewBuilder
    private func today(_ s: Supplement, _ model: SupplementPageViewModel) -> some View {
        if s.isActive {
            VStack(alignment: .leading, spacing: 4) {
                FuelHeading(String(localized: "supp.own.today", defaultValue: "Today"))
                let ticks = model.toggles(s)
                if ticks.isEmpty { KitchenNote(String(localized: "supp.own.notToday", defaultValue: "Not one of its days.")) }
                ForEach(ticks) { tick in
                    HStack(spacing: 12) {
                        Text(tick.moment.displayName).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        SupplementTakenButton(taken: tick.taken, name: s.name) { Task { await model.setTaken(!tick.taken, moment: tick.moment) } }
                    }
                    .frame(minHeight: 52)
                }
                if let error = model.tickError { PlanWarning(text: error) }
            }
        }
    }

    private func regularity(_ s: Supplement) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "supp.own.regular", defaultValue: "How regularly"))
            SupplementAdherenceLine(supplement: s, large: true)
            if let strip = s.observance?.strip, !strip.isEmpty { SupplementStrip(days: strip) }
        }
    }

    /// Only the practice's own approved text, for a product of its catalogue.
    private func approved(_ effect: SupplementPageBlocks.BodyEffect) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            FuelHeading(String(localized: "supp.body.label", defaultValue: "What it does in your body"))
            if let text = effect.text { KitchenNote(text) }
            if !effect.areas.isEmpty { KitchenNote(effect.areas.joined(separator: ", ")) }
        }
    }

    private func intake(_ s: Supplement, _ model: SupplementPageViewModel) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            FuelHeading(String(localized: "supp.own.how", defaultValue: "How you take it"))
            if let use = SupplementWords.use(product(s).use) { line(use) }
            line(s.slots.map(\.displayName).joined(separator: ", "))
            line(SupplementWords.days(s.rule, s.daysOfWeek))
            line(SupplementLogic.doseText(s) ?? String(localized: "supp.own.noAmount", defaultValue: "You did not say how many. That is fine."))
            if let purpose = s.purpose { line(String(localized: "supp.own.purpose", defaultValue: "For: \(SupplementWords.purpose(purpose))")) }
            line(model.reminderLine(s) ?? String(localized: "supp.own.noReminder", defaultValue: "No reminder"))
            PlanPill(title: String(localized: "supp.own.change", defaultValue: "Change"), filled: false, disabled: busy) { changing = true }
        }
    }

    private func line(_ text: String) -> some View {
        Text(text).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func endings(_ s: Supplement) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PlanPill(title: s.isActive ? String(localized: "supp.own.pause", defaultValue: "Pause it") : String(localized: "supp.own.resume", defaultValue: "Start it again"),
                     filled: false, busy: busy, disabled: busy) { Task { await set(s.isActive ? .paused : .active) } }
            PlanPill(title: String(localized: "supp.own.stop", defaultValue: "I stopped taking it"), filled: false, disabled: busy) { asksStop = true }
        }
    }

    // MARK: Changes

    private func change(_ intake: SupplementIntake, of s: Supplement) async -> String? {
        guard let draft = intake.draft(product(s), lookupId: s.lookupId) else { return AppError.unknown(detail: "supplement draft").userMessage }
        do {
            try await dependencies.supplements.save(draft, id: s.id)
            if draft.remind, s.remind != true { await dependencies.supplements.enableReminders() }
            return nil
        } catch {
            return SupplementWords.problem(error)
        }
    }

    private func set(_ status: OwnSupplementStatus) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await dependencies.supplements.setStatus(status, id: supplementId)
            problem = nil
            if status == .stopped { dismiss() }
        } catch {
            problem = SupplementWords.problem(error)
        }
    }
}
