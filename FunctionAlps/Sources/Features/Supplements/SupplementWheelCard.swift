import SwiftUI

/// "Your supplements today": the member's day steps back, and the supplements stand in its light. A finger on a capsule or on a
/// light says in the middle which one it is and how long it acts; the lines under the wheel say the same to everybody.
struct SupplementWheelCard: View {
    @Environment(AppDependencies.self) private var dependencies
    /// `SupplementTaken.id`
    @State private var chosen: String?
    @State private var width: CGFloat = 320
    @GestureState private var finger: Int? = nil

    init(chosen: String? = nil) { _chosen = State(initialValue: chosen) }

    private var service: SupplementService { dependencies.supplements }
    private var life: FoodLifeService { dependencies.foodLife }
    /// In the order of the day; without a time last.
    private var taken: [SupplementTaken] {
        let list = service.today?.taken ?? []
        func place(_ item: SupplementTaken) -> Int { item.minute.map { SupplementDue.along($0, item.moment) } ?? Int.max }
        return list.enumerated().sorted { a, b in
            let one = place(a.element), two = place(b.element)
            return one == two ? a.offset < b.offset : one < two
        }.map(\.element)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        TimelineView(.everyMinute) { timeline in
            let layer = service.today.map { DialSupplements($0, now: HomeClock.minuteOfDay(at: timeline.date)) }
            VStack(alignment: .leading, spacing: 18) {
                Text(String(localized: "supp.wheel.title", defaultValue: "Your supplements today")).font(FATypography.display(26, relativeTo: .title2))
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                wheel(layer)
                under(layer)
            }
            .foregroundStyle(Color.white)
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background { FuelGround(SupplementLook.ground) }
            .clipShape(shape)
        }
        .sensoryFeedback(.selection, trigger: chosen)
        .task(id: service.version) { await service.loadDay() }
        .task(id: life.version) { await YourDay.load(life, date: PlanLogic.dayKey(Date())) }
    }

    // MARK: The wheel

    private var dial: DialDay {
        let date = PlanLogic.dayKey(Date())
        return YourDay.dial(read: life.read, today: life.days[date], weekday: YourDay.weekday(date))
    }

    private func wheel(_ layer: DialSupplements?) -> some View {
        let size: CGFloat = min(330, max(220, width))
        let shown = shown(layer)
        return DayDial(day: dial, size: size, center: .none, supplements: layer, supplement: shown, quiet: true)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .overlay { middle(layer, shown: shown, size: size) }
            .overlay {
                if let layer { touches(layer, size: size) }
            }
            .frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { measured in
                if measured > 0 { width = measured }
            }
    }

    /// While a finger is on the ring it leads; it can mean nothing.
    private func shown(_ layer: DialSupplements?) -> String? {
        guard let layer else { return nil }
        guard let finger else { return layer.item(chosen)?.id }
        let hits = layer.hits(finger)
        return hits.contains { $0 == chosen } ? chosen : hits.first
    }

    /// Only the ring takes touches: the middle still scrolls the page.
    private func touches(_ layer: DialSupplements, size: CGFloat) -> some View {
        let middle = CGPoint(x: size / 2, y: size / 2)
        let drag = DragGesture(minimumDistance: 0)
            .updating($finger) { value, finger, _ in finger = DialMath.minute(at: value.location, center: middle) }
            .onEnded { value in
                let minute = DialMath.minute(at: value.location, center: middle)
                let moved = hypot(value.translation.width, value.translation.height)
                chosen = moved < 10 ? layer.tapped(minute, chosen: chosen) : layer.hits(minute).first
            }
        return Color.clear
            .frame(width: size, height: size)
            .contentShape(DialRing(edge: 20, depth: 0.55), eoFill: true)
            .highPriorityGesture(drag)
            .accessibilityHidden(true)
    }

    // MARK: The middle

    private func middle(_ layer: DialSupplements?, shown: String?, size: CGFloat) -> some View {
        VStack(spacing: 2) {
            if let item = taken.first(where: { $0.id == shown }) {
                Text(item.name).font(.custom(FATypography.displayFace, size: 18)).lineLimit(2).minimumScaleFactor(0.7).padding(.bottom, 2)
                ForEach(lines(item), id: \.self) { line in
                    Text(line).font(.system(size: 12.5)).lineLimit(1).minimumScaleFactor(0.65)
                }
            } else if let layer, !layer.items.isEmpty {
                Text(String(layer.tickedCount)).font(.system(size: size * 0.155, weight: .light)).monospacedDigit().contentTransition(.numericText())
                Text(String(localized: "supp.wheel.of", defaultValue: "of \(layer.items.count) taken")).font(.system(size: 15))
            }
        }
        .multilineTextAlignment(.center)
        .frame(width: (size / 2 - 20) * 0.86)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Short, because it is small in there; the line under the wheel has the whole sentence.
    private func lines(_ item: SupplementTaken) -> [String] {
        var lines: [String] = []
        if let time = SupplementEffectWords.taken(item) { lines.append(time) }
        if let times = SupplementEffectWords.times(item) {
            lines += SupplementEffectWords.short(times)
        } else if item.effect?.kind == .builds, let words = SupplementEffectWords.effect(item) {
            lines.append(words)
        }
        return lines
    }

    // MARK: In words

    @ViewBuilder
    private func under(_ layer: DialSupplements?) -> some View {
        if service.today == nil {
            if service.dayFailed {
                VStack(alignment: .leading, spacing: 12) {
                    PlanWarning(text: String(localized: "supp.wheel.failed", defaultValue: "I couldn't read your supplements of today."), onDeep: true)
                    FuelChip(title: String(localized: "action.retry", defaultValue: "Try again"), onDeep: true) { Task { await service.loadDay() } }
                }
            } else {
                quiet(String(localized: "supp.loading", defaultValue: "Loading your supplements…"))
            }
        } else if taken.isEmpty {
            quiet(String(localized: "supp.food.nothing", defaultValue: "Nothing planned for today."))
        } else {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(taken) { item in row(item) }
            }
            notes(layer)
        }
    }

    private func row(_ item: SupplementTaken) -> some View {
        let on = chosen == item.id
        return Button { chosen = on ? nil : item.id } label: {
            HStack(alignment: .top, spacing: 12) {
                DialSupplementKey(ticked: item.ticked).padding(.top, 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name).font(FATypography.sans(17, on ? .semibold : .regular, relativeTo: .body))
                    if let time = SupplementEffectWords.taken(item) { small(time) }
                    if let effect = SupplementEffectWords.effect(item) { small(effect) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(chosen == nil || on ? 1 : 0.7)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(SupplementEffectWords.spoken(item))
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    @ViewBuilder
    private func notes(_ layer: DialSupplements?) -> some View {
        if taken.allSatisfy({ $0.effect == nil }) {
            quiet(SupplementEffectWords.checking)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if let hidden = layer?.undrawn, !hidden.isEmpty {
                    quiet(String(localized: "supp.wheel.undrawn", defaultValue: "Also acting, not drawn here: \(hidden.map(\.name).formatted(.list(type: .and)))."))
                }
                if taken.contains(where: { $0.effect?.course != nil }) {
                    quiet(String(localized: "supp.wheel.bodies", defaultValue: "These times are approximate: every body is different."))
                }
            }
        }
    }

    private func small(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.92))
    }

    private func quiet(_ text: String) -> some View {
        Text(text).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(Color.white.opacity(0.88))
            .fixedSize(horizontal: false, vertical: true)
    }
}
