import SwiftUI

/// "Supplements" on the food page: today's moments with their ticks, prescribed and own together with a word for whose each
/// one is, then the way to photograph another. Without any, it is that button and a sentence.
struct FoodSupplementsSection: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router

    var body: some View {
        let service = dependencies.supplements
        VStack(alignment: .leading, spacing: 16) {
            FuelHeading(String(localized: "supp.plan.title", defaultValue: "Supplements"))
            content(service)
            FuelButton(title: String(localized: "supp.food.photograph", defaultValue: "Photograph a supplement")) { router.push(.supplementScan) }
        }
        .task { if case .idle = service.phase { await service.load() } }
    }

    @ViewBuilder
    private func content(_ service: SupplementService) -> some View {
        switch service.phase {
        case .idle, .loading:
            KitchenNote(String(localized: "supp.loading", defaultValue: "Loading your supplements…"))
        case .failed(let message):
            problem(message, service)
        case .loaded(let list):
            if !list.isEmpty {
                today(service.rows(), service)
                resting(list)
            } else if !service.ownFailed {
                KitchenNote(String(localized: "supp.food.empty", defaultValue: "Take a picture of the ones you already take. You will see what is inside and can tick them each day."))
            }
            if service.ownFailed { problem(String(localized: "supp.own.failed", defaultValue: "I couldn't read the supplements you added."), service) }
        }
    }

    private func problem(_ message: String, _ service: SupplementService) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            PlanWarning(text: message)
            PlanPill(title: String(localized: "action.retry", defaultValue: "Try again"), filled: false) { Task { await service.retry() } }
        }
    }

    // MARK: Today

    @ViewBuilder
    private func today(_ rows: [SupplementLogic.Row], _ service: SupplementService) -> some View {
        if rows.isEmpty {
            KitchenNote(String(localized: "supp.food.nothing", defaultValue: "Nothing planned for today."))
        } else {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(SupplementMoment.order.filter { moment in rows.contains { $0.moment == moment } }, id: \.self) { moment in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(moment.displayName).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(rows.filter { $0.moment == moment }) { row in
                            FoodSupplementRow(row: row) { Task { await service.setTaken(!row.taken, supplementId: row.supplementId, moment: row.moment) } }
                        }
                    }
                }
                if let error = service.tickError { PlanWarning(text: error) }
            }
        }
    }

    /// Paused, or not one of its days: still a way to its page.
    @ViewBuilder
    private func resting(_ list: [Supplement]) -> some View {
        let others = SupplementLogic.planOrder(list.filter { !$0.isActive || !$0.dueToday })
        if !others.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text(String(localized: "supp.food.notToday", defaultValue: "Not today")).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    .accessibilityAddTraits(.isHeader)
                ForEach(others) { s in
                    NavigationLink(value: Route.supplement(s.id)) {
                        FoodSupplementName(name: s.name, detail: s.isActive ? SupplementWords.giver(own: s.isOwn) : String(localized: "supp.paused", defaultValue: "Paused"))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct FoodSupplementRow: View {
    let row: SupplementLogic.Row
    let onTick: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: Route.supplement(row.supplementId)) { FoodSupplementName(name: row.name, detail: detail) }
                .buttonStyle(.plain)
            SupplementTakenButton(taken: row.taken, name: row.name, action: onTick)
        }
        .accessibilityElement(children: .contain)
    }

    /// "300 mg · From your practitioner" · "You told us: 2 capsules · Added by you"
    private var detail: String {
        [row.dose, SupplementWords.giver(own: row.isOwn)].compactMap { $0 }.joined(separator: " · ")
    }
}

private struct FoodSupplementName: View {
    let name: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
            Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// "From supplements today: 100 mg (Magnesium)", on a nutrient's page. Draws nothing when nothing is known: never a zero.
struct SupplementNutrientLine: View {
    /// A key of `NutrientCatalog`: "magnesium".
    let nutrientKey: String
    @Environment(AppDependencies.self) private var dependencies

    var body: some View {
        let service = dependencies.supplements
        VStack(spacing: 0) {
            if let entry = service.nutrientToday(nutrientKey) { KitchenNote(text(entry)).padding(.top, 16) }
        }
        // Again after every tick, and only one read however many lines ask.
        .task(id: service.version) { await service.loadNutrients() }
    }

    private func text(_ entry: SupplementNutrients.Entry) -> String {
        let amount = [SupplementWords.figure(entry.amount), entry.unit].filter { !$0.isEmpty }.joined(separator: " ")
        guard !entry.from.isEmpty else { return String(localized: "supp.nutrient.today", defaultValue: "From supplements today: \(amount)") }
        return String(localized: "supp.nutrient.todayFrom", defaultValue: "From supplements today: \(amount) (\(entry.from.joined(separator: ", ")))")
    }
}
