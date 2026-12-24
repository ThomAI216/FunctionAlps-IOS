import SwiftUI

/// "Your day" (owner, 2026-12-23): the circle with Orbi in its middle, then a few large cards on colour: the 24 hours, the week, the
/// rhythm and the kitchen.
struct LifeHubView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = LifeEditModel(parts: [.sleep, .meals, .work, .training, .moments], previews: true)
    @State private var picked: DialStop? = nil

    private var life: FoodLife { model.draft }
    /// The server's today. Nil until it answered.
    private var today: FoodDay? { model.preview?.days.first }
    private var weekday: Int { today?.weekday ?? PlanDates.isoWeekday(Date()) }

    var body: some View {
        // The day moves with the clock.
        TimelineView(.everyMinute) { timeline in scene(HomeClock.minuteOfDay(at: timeline.date)) }
            .task(id: dependencies.foodLife.version) { await model.load(dependencies) }
            .task(id: dependencies.supplements.version) {
                await dependencies.supplements.loadDay()
                await dependencies.drinks.load()
            }
            // What was tapped may not be there any more after a save.
            .onChange(of: model.saves) { picked = nil }
    }

    private func scene(_ minute: Int) -> some View {
        let day = dial(at: minute)
        let rows = actions(day)
        let now = DayNow.pick(day: day, minute: minute, rows: rows)
        return FuelScene(title: String(localized: "food.life.day", defaultValue: "Your day"), look: now.look) {
            if model.phase == .ready {
                HubHero(day: day, now: now, rows: rows, minute: minute, supplements: signs, picked: $picked, onTalk: { router.askOrbi { router.push(.foodLife(.talk)) } }, onMove: { move() }) { row in
                    HomeRows.toggle(row, dependencies)
                }
            }
        } sheet: {
            if model.phase == .ready {
                if !model.isStored { invite }
                if model.previewFailed { LifePreviewFailed { model.askPreview(after: .zero) } }
                if model.isStored {
                    HubDayCard(day: day, weekday: weekday, model: model)
                    HubWeekCard(model: model)
                }
                HubRhythmCard(today: model.isStored ? today : nil)
                HubKitchenCard(life: life)
                LifeDifferentAsk(change: today?.change, showsOrbi: false)
                order
            } else {
                LifePhaseView(phase: model.phase) { Task { await model.load(dependencies) } }
            }
        }
    }

    // MARK: Today

    /// Until the member told their week, only what they answered elsewhere is drawn, and what really happened today.
    private func dial(at minute: Int) -> DialDay {
        let planned: DialDay
        if !model.isStored {
            let known = dependencies.foodLife.read.map(LifeTopic.known) ?? []
            planned = DialDay(life.day(weekday: weekday), known: Set(known.compactMap(\.dial)))
        } else if let today {
            planned = DialDay(today)
        } else {
            planned = DialDay(life.day(weekday: weekday))
        }
        return YourDay.live(dependencies, planned: planned, change: today?.change, minute: minute)
    }

    /// Today's supplements and logged coffees, as signs on the circle.
    private var signs: DialSupplements? {
        let taken = dependencies.supplements.dialLayer(at: Date())
        let coffees = DrinkLogic.caffeineMarks(dependencies.drinks.caffeineTimes)
        if coffees.isEmpty { return taken }
        return DialSupplements(taken ?? .empty, coffees: coffees)
    }

    /// The day's actions, with their own times where they have one.
    private func actions(_ day: DialDay) -> [HomeActionRow] {
        HomeDay.clocked(HomeRows.today(dependencies), day: day)
    }

    private func move() {
        LifeDayPick.ask(weekday)
        router.push(.foodLife(.day))
    }

    private var invite: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 5) {
                Text(String(localized: "life.hub.tell", defaultValue: "Tell me your day")).font(FATypography.display(27, relativeTo: .title2))
                    .accessibilityAddTraits(.isHeader)
                Text(String(localized: "life.hub.tellSub", defaultValue: "I ask, you answer, and the circle fills in.")).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            FuelButton(title: String(localized: "life.talk.talk", defaultValue: "Talk to Orbi")) { router.push(.foodLife(.talk)) }
            Button { router.push(.foodLife(.day)) } label: {
                Text(String(localized: "life.talk.byHand", defaultValue: "Fill it in by hand")).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                    .foregroundStyle(HomeTheme.day.green)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: What comes first

    private var priorities: [String] {
        [String(localized: "life.hub.first.1", defaultValue: "Your safety, and your practitioner's plan"),
         String(localized: "life.hub.first.2", defaultValue: "Your sleep"),
         String(localized: "life.hub.first.3", defaultValue: "Your work and training times"),
         String(localized: "life.hub.first.4", defaultValue: "Your budget and cooking time"),
         String(localized: "life.hub.first.5", defaultValue: "Fine tuning of carbs and protein")]
    }

    private var order: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(String(localized: "life.hub.first", defaultValue: "When two things pull apart, this comes first")).font(FATypography.display(25, relativeTo: .title2))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(priorities.enumerated()), id: \.offset) { index, line in
                HStack(alignment: .center, spacing: 14) {
                    Text("\(index + 1)").font(.system(size: 34, weight: .light)).monospacedDigit().frame(width: 32, alignment: .leading)
                    Text(line).font(FATypography.sans(17, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .foregroundStyle(Color.white)
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            FuelGround(.green).clipShape(RoundedRectangle(cornerRadius: 36, style: .continuous)).allowsHitTesting(false)
        }
    }
}
