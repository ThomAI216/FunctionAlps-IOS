import SwiftUI

/// All the member's supplements. The pill of the food page comes in, opens, and what they really contain floats out of it; below,
/// today with its ticks, the day's wheel, what the practice says about them, and each one's own page.
struct SupplementsPage: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router

    private var service: SupplementService { dependencies.supplements }

    private var list: [Supplement] {
        if case .loaded(let list) = service.phase { return SupplementLogic.planOrder(list) }
        return []
    }

    var body: some View {
        FuelScene(title: String(localized: "supp.plan.title", defaultValue: "Supplements"), look: SupplementLook.ground) {
            hero
        } sheet: {
            content
        }
        .task {
            if case .idle = service.phase { await service.load() }
            await service.followSearches()
        }
    }

    // MARK: Hero

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            if isReading {
                // The pill waits for what is in it: its opening is not spent on a guess.
                Color.clear.frame(height: 300)
            } else {
                PillOpeningView(cast: .supplements(SupplementContents.keys(list.filter(\.isActive))))
            }
            figure
        }
        .frame(maxWidth: .infinity, minHeight: 384, alignment: .topLeading)
    }

    private var isReading: Bool {
        switch service.phase {
        case .idle, .loading: true
        case .failed, .loaded: false
        }
    }

    @ViewBuilder
    private var figure: some View {
        let rows = service.rows()
        if !rows.isEmpty {
            FuelNumber(value: "\(rows.filter(\.taken).count)", unit: String(localized: "supp.today.of", defaultValue: "of \(rows.count) taken today"), size: 76)
                .animation(.easeInOut(duration: 0.3), value: rows.filter(\.taken).count)
        } else if case .loaded(let list) = service.phase, !list.isEmpty {
            Text(String(localized: "supp.food.nothing", defaultValue: "Nothing planned for today.")).font(FATypography.sans(17, relativeTo: .body))
        }
    }

    // MARK: Sheet

    @ViewBuilder
    private var content: some View {
        switch service.phase {
        case .idle, .loading:
            FALoadingState(message: String(localized: "supp.loading", defaultValue: "Loading your supplements…"))
        case .failed(let message):
            KitchenProblem(title: String(localized: "supp.error.title", defaultValue: "Couldn't load your supplements"), message: message) { Task { await service.retry() } }
        case .loaded(let list):
            SupplementSearchCard(service: service)
            if service.ownFailed { ownFailed }
            if list.isEmpty {
                if !service.ownFailed { KitchenNote(String(localized: "supp.food.empty", defaultValue: "Take a picture of the ones you already take. You will see what is inside and can tick them each day.")) }
            } else {
                today
                SupplementWheelCard()
                SupplementTipsCard(supplements: self.list.filter(\.isActive))
                all
            }
            FuelButton(title: String(localized: "supp.food.photograph", defaultValue: "Photograph a supplement")) { router.push(.supplementScan) }
        }
    }

    private var ownFailed: some View {
        VStack(alignment: .leading, spacing: 10) {
            PlanWarning(text: String(localized: "supp.own.failed", defaultValue: "I couldn't read the supplements you added."))
            PlanPill(title: String(localized: "action.retry", defaultValue: "Try again"), filled: false) { Task { await service.retry() } }
        }
    }

    @ViewBuilder
    private var today: some View {
        let rows = service.rows()
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                FuelHeading(String(localized: "supp.own.today", defaultValue: "Today"))
                ForEach(SupplementMoment.order.filter { moment in rows.contains { $0.moment == moment } }, id: \.self) { moment in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(moment.displayName).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(rows.filter { $0.moment == moment }) { row in
                            SupplementTodayRow(row: row) { Task { await service.setTaken(!row.taken, supplementId: row.supplementId, moment: row.moment) } }
                        }
                    }
                }
                if let error = service.tickError { PlanWarning(text: error) }
            }
        }
    }

    /// Everything on the list, what rests today included.
    private var all: some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(String(localized: "supp.all.title", defaultValue: "What you take"))
            ForEach(list) { s in
                NavigationLink(value: Route.supplement(s.id)) { SupplementListRow(supplement: s) }
                    .buttonStyle(.plain)
                if s.id != list.last?.id { PlanHairline() }
            }
        }
    }
}

private struct SupplementTodayRow: View {
    let row: SupplementLogic.Row
    let onTick: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: Route.supplement(row.supplementId)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.name).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    if let dose = row.dose { Text(dose).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            SupplementTakenButton(taken: row.taken, name: row.name, action: onTick)
        }
        .accessibilityElement(children: .contain)
    }
}

private struct SupplementListRow: View {
    let supplement: Supplement

    var body: some View {
        HStack(spacing: 14) {
            ProductPhoto(path: supplement.product?.image, size: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(supplement.name).font(FATypography.sans(17, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(HomeTheme.day.muted).accessibilityHidden(true)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// "From your practitioner · Every day", "Added by you · Paused", or that its composition is still being looked for.
    private var detail: String {
        var parts = [SupplementWords.giver(own: supplement.isOwn)]
        if !supplement.isActive {
            parts.append(String(localized: "supp.paused", defaultValue: "Paused"))
        } else if supplement.isBeingSearched {
            parts.append(SupplementWords.stillLooking)
        } else {
            parts.append(SupplementWords.days(supplement.rule, supplement.daysOfWeek))
        }
        return parts.joined(separator: " · ")
    }
}
