import SwiftUI

/// Supplements on the food page: one card in the moving blue of their pages, their pill large and quiet behind the words. It says
/// what comes next, with its ticks, and how many are done; anywhere else on it opens the page where that pill opens.
struct FoodSupplementsSection: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router

    private static let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)

    var body: some View {
        let service = dependencies.supplements
        VStack(alignment: .leading, spacing: 0) {
            title
            content(service)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 22)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity, minHeight: 300, alignment: .topLeading)
        .background { PillBackdrop() }
        .background { FuelGround(SupplementLook.ground) }
        .clipShape(Self.shape)
        .contentShape(Self.shape)
        .onTapGesture { router.push(.supplements) }
        .accessibilityElement(children: .contain)
        .task { if case .idle = service.phase { await service.load() } }
    }

    private var title: some View {
        Button { router.push(.supplements) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(String(localized: "supp.plan.title", defaultValue: "Supplements")).font(FATypography.display(32, relativeTo: .title))
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func content(_ service: SupplementService) -> some View {
        switch service.phase {
        case .idle, .loading:
            line(String(localized: "supp.loading", defaultValue: "Loading your supplements…"))
        case .failed(let message):
            problem(message, service)
        case .loaded(let list):
            SupplementSearchCard(service: service, onDeep: true).padding(.bottom, service.searches.kept == nil ? 0 : 14)
            if !list.isEmpty {
                today(service.rows(), service)
            } else if !service.ownFailed {
                empty
            }
            if service.ownFailed { problem(String(localized: "supp.own.failed", defaultValue: "I couldn't read the supplements you added."), service).padding(.top, 14) }
        }
    }

    private func line(_ text: String) -> some View {
        Text(text).font(FATypography.sans(16, relativeTo: .body)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }

    private func problem(_ message: String, _ service: SupplementService) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            PlanWarning(text: message, onDeep: true)
            PlanPill(title: String(localized: "action.retry", defaultValue: "Try again"), filled: false, onDeep: true) { Task { await service.retry() } }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 0) {
            line(String(localized: "supp.food.empty", defaultValue: "Take a picture of the ones you already take. You will see what is inside and can tick them each day."))
                .frame(maxWidth: 250, alignment: .leading)
            Spacer(minLength: 32)
            FuelButton(title: String(localized: "supp.food.photograph", defaultValue: "Photograph a supplement"), onDeep: true, tone: .supplements) { router.push(.supplementScan) }
        }
    }

    // MARK: Today

    private func today(_ rows: [SupplementLogic.Row], _ service: SupplementService) -> some View {
        let next = SupplementLogic.next(rows, at: SupplementLogic.currentMoment(at: Date()))
        return VStack(alignment: .leading, spacing: 0) {
            line(rows.isEmpty ? String(localized: "supp.food.nothing", defaultValue: "Nothing planned for today.")
                : SupplementWords.takenToday(rows.filter(\.taken).count, of: rows.count))
            Spacer(minLength: 34)
            if let next {
                moment(next.moment, next.rows, service)
            } else if !rows.isEmpty {
                Text(String(localized: "supp.food.allDone", defaultValue: "All taken for today")).font(FATypography.display(25, relativeTo: .title2))
            }
            if let error = service.tickError { PlanWarning(text: error, onDeep: true).padding(.top, 10) }
            HStack {
                Spacer(minLength: 0)
                add
            }
            .padding(.top, 10)
        }
    }

    private func moment(_ moment: SupplementMoment, _ rows: [SupplementLogic.Row], _ service: SupplementService) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(moment.displayName).font(FATypography.sans(15, relativeTo: .subheadline)).accessibilityAddTraits(.isHeader)
            ForEach(rows.prefix(3)) { row in
                SupplementDeepTick(row: row) { Task { await service.setTaken(!row.taken, supplementId: row.supplementId, moment: row.moment) } }
            }
            if rows.count > 3 {
                Text(String(localized: "supp.food.more", defaultValue: "and \(rows.count - 3) more")).font(FATypography.sans(15, relativeTo: .subheadline))
            }
        }
    }

    private var add: some View {
        Button { router.push(.supplementScan) } label: {
            HStack(spacing: 7) {
                Image(systemName: "plus").font(.system(size: 13, weight: .semibold)).accessibilityHidden(true)
                Text(String(localized: "supp.food.add", defaultValue: "Add")).font(FATypography.sans(15, .semibold, relativeTo: .subheadline))
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.55), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "supp.food.addSpoken", defaultValue: "Add a supplement"))
    }
}

/// One supplement of the moment in white on the colour: the whole line ticks. A check in the ring says it, not only the fill.
private struct SupplementDeepTick: View {
    let row: SupplementLogic.Row
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    Circle().strokeBorder(Color.white, lineWidth: 1.4)
                    if row.taken {
                        Circle().fill(Color.white)
                        Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color(hex: 0x0C5784))
                    }
                }
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.name).font(FATypography.sans(18, .medium, relativeTo: .body)).lineLimit(2)
                    if let dose = row.dose { Text(dose).font(FATypography.sans(14, relativeTo: .subheadline)).lineLimit(2) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "supp.a11y.taken", defaultValue: "Taken: \(row.name)"))
        .accessibilityValue(row.taken ? String(localized: "supp.a11y.yes", defaultValue: "Yes") : String(localized: "supp.a11y.no", defaultValue: "Not yet"))
        .accessibilityAddTraits(row.taken ? .isSelected : [])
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
