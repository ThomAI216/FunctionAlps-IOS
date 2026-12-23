import SwiftUI

/// "Your day" as one card, for the top of any page: today on the dial and what comes next by the clock. A tap opens the day.
/// It reads the day itself; when there is nothing yet, or nothing can be read, it stays quiet and invites.
struct YourDayCard: View {
    enum Style { case row, tall }

    /// `tall` gives the dial the whole width, with the next thing under it; `row` stands beside its words.
    var style: Style = .row
    /// What matters on the page it stands on: only these keep their light, and the card says how much of them the day has.
    var lit: Set<DialKind> = []
    /// The member's today, "yyyy-MM-dd".
    var today: String? = nil
    var actions: [DialAction] = []
    /// Shows outside the ring when the supplements are taken.
    var supplements = false
    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.dynamicTypeSize) private var typeSize

    private var life: FoodLifeService { dependencies.foodLife }
    private var date: String { today ?? PlanLogic.dayKey(Date()) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        let day = YourDay.dial(read: life.read, today: life.days[date], weekday: weekday).adding(date == PlanLogic.dayKey(Date()) ? dependencies.walks.walks : [])
        // The next thing changes with the clock.
        return TimelineView(.everyMinute) { timeline in
            let next = told ? day.next(after: YourDay.minute(of: timeline.date)) : nil
            let layer = supplements ? dependencies.supplements.dialLayer(at: timeline.date) : nil
            // Today the triangle stands at the time now; another day points at what comes first.
            let clock: Int? = date == PlanLogic.dayKey(Date()) ? YourDay.minute(of: timeline.date) : nil
            NavigationLink(value: Route.foodLife(.hub)) {
                VStack(alignment: .leading, spacing: 14) {
                    title
                    content(day, next, layer, clock)
                }
                .foregroundStyle(Color.white)
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background { FuelGround(.green) }
                .clipShape(shape)
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(spoken(day, next, layer))
        }
        .task(id: life.version) { await load() }
        .task(id: dependencies.supplements.version) { if supplements { await dependencies.supplements.loadDay() } }
    }

    private var title: some View {
        HStack {
            Text(name).font(FATypography.display(26, relativeTo: .title2)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold))
        }
    }

    private var name: String { String(localized: "food.life.day", defaultValue: "Your day") }

    @ViewBuilder
    private func content(_ day: DialDay, _ next: DialStop?, _ layer: DialSupplements?, _ clock: Int?) -> some View {
        if style == .tall, let next {
            VStack(spacing: 10) {
                ViewThatFits(in: .horizontal) {
                    large(day, next, layer, clock, size: 290)
                    large(day, next, layer, clock, size: 236)
                }
                Text(YourDay.nextLine(next)).font(FATypography.sans(18, .medium, relativeTo: .body)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if let then = YourDay.thenLine(after: next, in: day) {
                    Text(then).font(FATypography.sans(16, relativeTo: .body)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity)
        } else if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 16) {
                small(day, next, layer, clock)
                words(day, next, layer)
            }
        } else {
            HStack(spacing: 14) {
                small(day, next, layer, clock)
                words(day, next, layer)
            }
        }
    }

    private func large(_ day: DialDay, _ next: DialStop, _ layer: DialSupplements?, _ clock: Int?, size: CGFloat) -> some View {
        DayDial(day: day, size: size, lit: lit.intersection(day.kinds), point: clock == nil ? next : nil, actions: actions, supplements: layer, now: clock)
            .allowsHitTesting(false)
    }

    private func small(_ day: DialDay, _ next: DialStop?, _ layer: DialSupplements?, _ clock: Int?) -> some View {
        DayDial(day: day, size: 184, look: .compact, lit: lit.intersection(day.kinds), point: clock == nil ? next : nil, actions: actions, supplements: layer, now: clock)
            .allowsHitTesting(false)
    }

    private func words(_ day: DialDay, _ next: DialStop?, _ layer: DialSupplements?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(line(next)).font(FATypography.sans(16, relativeTo: .body))
            ForEach(shown(day), id: \.self) { kind in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    DialKey(kind: kind)
                    Text(DialWords.legend(kind, day)).font(FATypography.sans(14, .medium, relativeTo: .subheadline))
                }
            }
            if let layer { DialSupplementLine(supplements: layer) }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func shown(_ day: DialDay) -> [DialKind] { day.kinds.filter { lit.contains($0) } }

    private var told: Bool { YourDay.told(life.read) }

    private func line(_ next: DialStop?) -> String {
        if let next { return YourDay.nextLine(next) }
        guard life.read != nil else { return String(localized: "yourDay.line", defaultValue: "Sleep, meals, movement and quiet, on one circle") }
        return YourDay.invitation
    }

    private func spoken(_ day: DialDay, _ next: DialStop?, _ layer: DialSupplements?) -> String {
        var parts = [name, line(next)]
        parts += shown(day).map { DialWords.legend($0, day) }
        parts.append(DialWords.actions(actions, wake: day.wake))
        if let layer { parts.append(DialWords.supplements(layer)) }
        return parts.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    private var weekday: Int { YourDay.weekday(date) }

    private func load() async { await YourDay.load(life, date: date) }
}

/// The card's logic, apart from the view.
enum YourDay {
    /// The server's today, else the member's usual one; until they told us, only what they answered elsewhere.
    static func dial(read: FoodLifeRead?, today: FoodDay?, weekday: Int) -> DialDay {
        guard let read else { return DialDay(.standard(weekday: weekday), known: []) }
        guard read.saved else { return DialDay(read.life.day(weekday: weekday), known: Set(LifeTopic.known(read).compactMap(\.dial))) }
        if let today { return DialDay(today) }
        return DialDay(read.life.day(weekday: weekday))
    }

    /// The member has said something about their day.
    static func told(_ read: FoodLifeRead?) -> Bool { read.map { $0.saved || !$0.fromAnswers.isEmpty } ?? false }

    static var invitation: String { String(localized: "yourDay.show", defaultValue: "Show me what your day looks like") }

    static func weekday(_ date: String) -> Int { PlanDates.isoWeekday(PlanLogic.date(from: date) ?? Date()) }

    /// A read that fails leaves the invitation: the day's own page says what went wrong.
    @MainActor
    static func load(_ life: FoodLifeService, date: String) async {
        guard let read = try? await life.loadLife(), read.saved, life.days[date] == nil else { return }
        _ = try? await life.loadDays(count: 1)
    }

    static func minute(of date: Date) -> Int {
        let clock = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
    }

    /// Small first letter, unless somebody gave it its name.
    static func inSentence(_ stop: DialStop) -> String {
        stop.plain ? stop.name.prefix(1).lowercased() + String(stop.name.dropFirst()) : stop.name
    }

    /// The next thing as the middle of a large dial says it: "Next, dinner".
    static func centred(_ stop: DialStop) -> DialStop {
        var point = stop
        point.name = String(localized: "yourDay.nextName", defaultValue: "Next, \(inSentence(stop))")
        return point
    }

    static func nextLine(_ stop: DialStop) -> String {
        String(localized: "yourDay.next", defaultValue: "Next: \(inSentence(stop)) at \(DialClock.text(stop.minute))")
    }

    /// The thing after the next one.
    static func thenLine(after stop: DialStop, in day: DialDay) -> String? {
        guard let then = day.next(after: stop.minute), then != stop else { return nil }
        return String(localized: "yourDay.then", defaultValue: "Then: \(inSentence(then)) at \(DialClock.text(then.minute))")
    }
}
