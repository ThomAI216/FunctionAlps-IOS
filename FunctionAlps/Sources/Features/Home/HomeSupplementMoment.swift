import SwiftUI

/// The supplements' card on Home: there when a moment is near (an hour before) or has come and is not ticked, gone a little after
/// the last tick. Which rows and when is decided in `SupplementDue`; `HomeSupplementsCard` keeps the whole day. It stands over
/// Home's other cards and holds them, so that they move together and no empty space is left without it.
struct HomeSupplementMoment<Cards: View>: View {
    let minuteOfDay: Int
    @ViewBuilder let cards: Cards
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Ticked here: they stay until the card leaves, so the tick is seen.
    @State private var kept: Set<String> = []
    /// On their way to the server: already full here, all at once.
    @State private var pending: Set<String> = []
    @State private var ticks = 0

    private var service: SupplementService { dependencies.supplements }

    private var rows: [SupplementLogic.Row] {
        service.rows().map { row in
            guard !row.taken, pending.contains(row.id) else { return row }
            return SupplementLogic.Row(supplementId: row.supplementId, name: row.name, dose: row.dose, moment: row.moment, taken: true, isCurrent: row.isCurrent, isOwn: row.isOwn)
        }
    }

    var body: some View {
        let card = SupplementDue.card(rows, day: service.today, times: dependencies.notifications.prefs.supplementTimes, now: minuteOfDay, kept: kept)
        VStack(spacing: 16) {
            if let card {
                HomeSupplementMomentCard(card: card, error: service.tickError, onTick: { tick([$0], taken: !$0.taken) }, onAll: { tick(card.open, taken: true) })
                    .id("showcase.homeSupplements")
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96)))
            }
            cards
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: card == nil)
        // Done: the full checks stay for a breath, then the card leaves.
        .task(id: card?.isDone == true) {
            guard card?.isDone == true else { return }
            try? await Task.sleep(for: .seconds(3.5))
            if !Task.isCancelled { kept = [] }
        }
        .sensoryFeedback(.success, trigger: ticks)
        .task(id: service.version) { await service.loadDay() }
    }

    private func tick(_ rows: [SupplementLogic.Row], taken: Bool) {
        if taken {
            kept.formUnion(rows.map(\.id))
            pending.formUnion(rows.map(\.id))
            ticks += 1
        }
        let service = self.service
        Task {
            for row in rows {
                await service.setTaken(taken, supplementId: row.supplementId, moment: row.moment)
                pending.remove(row.id)
            }
        }
    }
}

private struct HomeSupplementMomentCard: View {
    let card: SupplementDue.Card
    let error: String?
    let onTick: (SupplementLogic.Row) -> Void
    let onAll: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink(value: page) { heading }.buttonStyle(.plain)
            VStack(spacing: 0) {
                ForEach(card.rows) { row in line(row) }
            }
            if card.open.count > 1 {
                FuelChip(title: String(localized: "supp.due.takeAll", defaultValue: "I took them all"), onDeep: true, action: onAll)
            }
            if let error { PlanWarning(text: error, onDeep: true) }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 22).padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { ground }
        .clipShape(shape)
        .contentShape(shape)
    }

    /// One supplement opens its own page, several the day's list.
    private var page: Route {
        card.rows.count == 1 ? .supplement(card.rows[0].supplementId) : .todayActions(supplementsFirst: true)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(card.isDone ? done : String(localized: "supp.plan.title", defaultValue: "Supplements"))
                .font(FATypography.display(26, relativeTo: .title2))
                .contentTransition(.opacity)
                .accessibilityAddTraits(.isHeader)
            Text(when).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.92))
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: card.isDone)
    }

    private var done: String {
        card.rows.count == 1 ? String(localized: "supp.taken", defaultValue: "Taken") : String(localized: "supp.due.all", defaultValue: "All taken")
    }

    private var when: String {
        guard card.moment != .day, !card.isDone else { return card.moment.displayName }
        return String(localized: "supp.due.when", defaultValue: "\(card.moment.displayName), around \(DialClock.text(card.minute))")
    }

    private func line(_ row: SupplementLogic.Row) -> some View {
        HStack(spacing: 12) {
            NavigationLink(value: Route.supplement(row.supplementId)) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(row.name).font(FATypography.sans(17, relativeTo: .body))
                    if row.moment != card.moment {
                        Text(row.moment.displayName).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.9))
                    }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            HomeSupplementTick(taken: row.taken, name: row.name) { onTick(row) }
        }
        .accessibilityElement(children: .contain)
    }

    /// One large pill lies in the middle behind the words, very faint, and turns a little when everything is taken.
    private var ground: some View {
        FuelGround(SupplementLook.ground).overlay {
            GeometryReader { proxy in
                let width: CGFloat = proxy.size.width * 0.96
                CapsuleInstrument(ingredients: max(2, card.rows.count))
                    .frame(width: width, height: width / 2.7 + 6)
                    .rotationEffect(.degrees(card.isDone ? -16 : -10))
                    .opacity(card.isDone ? 0.26 : 0.17)
                    .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.9, bounce: 0.3), value: card.isDone)
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

/// The tick: the circle fills from its middle, the check draws itself, and a ring runs out like a drop on water.
private struct HomeSupplementTick: View {
    let taken: Bool
    let name: String
    let action: () -> Void
    @State private var drop = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            ZStack {
                if !reduceMotion, drop > 0 { DropRing().id(drop) }
                Circle().strokeBorder(Color.white, lineWidth: 1.5)
                Circle().fill(Color.white).scaleEffect(taken ? 1 : 0.2).opacity(taken ? 1 : 0)
                CheckShape().trim(from: 0, to: taken ? 1 : 0)
                    .stroke(Color(hex: 0x15627A), style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 15, height: 11)
            }
            .frame(width: 34, height: 34)
            .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.4), value: taken)
            .frame(width: 52, height: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onChange(of: taken) { _, now in if now { drop += 1 } }
        .accessibilityLabel(String(localized: "supp.a11y.taken", defaultValue: "Taken: \(name)"))
        .accessibilityValue(taken ? String(localized: "supp.a11y.yes", defaultValue: "Yes") : String(localized: "supp.a11y.no", defaultValue: "Not yet"))
        .accessibilityAddTraits(taken ? .isSelected : [])
    }
}

private struct DropRing: View {
    @State private var out = false

    var body: some View {
        Circle().stroke(Color.white, lineWidth: 1.5)
            .scaleEffect(out ? 1.9 : 1)
            .opacity(out ? 0 : 0.8)
            .onAppear { withAnimation(.easeOut(duration: 0.7)) { out = true } }
            .allowsHitTesting(false)
    }
}

private struct CheckShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.width * 0.36, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return path
    }
}
