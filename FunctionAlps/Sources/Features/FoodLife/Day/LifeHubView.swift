import SwiftUI

/// "Your day": today on the dial, then every part of the member's life with what is known of it.
struct LifeHubView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = LifeEditModel(parts: [], previews: true)
    @State private var selected: DialKind? = nil
    @State private var width: CGFloat = 330

    private var life: FoodLife { model.draft }
    /// The server's today. Nil until it answered.
    private var today: FoodDay? { model.preview?.days.first }
    private var weekday: Int { today?.weekday ?? PlanDates.isoWeekday(Date()) }
    private var fromAnswers: [String] { dependencies.foodLife.read?.fromAnswers ?? [] }

    var body: some View {
        FuelScene(title: String(localized: "food.life.day", defaultValue: "Your day"), look: .minerals) {
            if model.phase == .ready { hero }
        } sheet: {
            if model.phase == .ready {
                if !model.isStored { invite }
                if model.previewFailed { LifePreviewFailed { model.askPreview(after: .zero) } }
                yourDays
                follows
                kitchen
                LifeDifferentAsk(change: today?.change)
                order
            } else {
                LifePhaseView(phase: model.phase) { Task { await model.load(dependencies) } }
            }
        }
        .task(id: dependencies.foodLife.version) { await model.load(dependencies) }
        .task(id: dependencies.supplements.version) { await dependencies.supplements.loadDay() }
    }

    // MARK: Today

    /// Until the member told their week, only what they answered elsewhere is drawn.
    private var dial: DialDay {
        guard model.isStored else {
            let known = dependencies.foodLife.read.map(LifeTopic.known) ?? []
            return DialDay(life.day(weekday: weekday), known: Set(known.compactMap(\.dial)))
        }
        let walks = dependencies.walks.walks
        if let today { return DialDay(today).adding(walks) }
        return DialDay(life.day(weekday: weekday)).adding(walks)
    }

    private var hero: some View {
        let day = dial
        let supplements = dependencies.supplements.dialLayer(at: Date())
        return VStack(spacing: 14) {
            DayDial(day: day, size: min(330, max(220, width)), selected: selected, center: day.asleepMinutes == nil ? .none : .sleep, tours: model.isStored,
                    supplements: supplements)
                .frame(maxWidth: .infinity)
            if model.isStored { DialLegend(day: day, selected: $selected) }
            if let supplements { DialSupplementLine(supplements: supplements) }
        }
        .padding(.top, 6)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { measured in
            if measured > 0 { width = measured }
        }
    }

    private var invite: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                FAOrbMark(size: 92).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(String(localized: "life.hub.tell", defaultValue: "Tell me your day")).font(FATypography.display(27, relativeTo: .title2))
                        .accessibilityAddTraits(.isHeader)
                    Text(String(localized: "life.hub.tellSub", defaultValue: "I ask, you answer, and the circle fills in.")).font(FATypography.sans(16, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink2)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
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

    // MARK: The parts

    private var yourDays: some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(String(localized: "life.hub.days", defaultValue: "Your days"))
            LifeLinkRow(symbol: "clock", title: String(localized: "life.day.title", defaultValue: "Your 24 hours"), detail: todayLine, route: .foodLife(.day))
            LifeLinkRow(symbol: "calendar", title: String(localized: "home.week.title", defaultValue: "Your week"), detail: String(localized: "life.talk.toWeek", defaultValue: "Seven days next to each other"), route: .foodLife(.week))
            if model.isStored {
                LifeLinkRow(symbol: "waveform", title: String(localized: "life.talk.talk", defaultValue: "Talk to Orbi"), detail: String(localized: "life.hub.talkSub", defaultValue: "Say what is new in your week"), route: .foodLife(.talk))
            }
        }
    }

    private var todayLine: String {
        guard model.isStored else { return LifeSummary.notTold }
        return DayWords.weekday(weekday) + ", " + LifeSummary.day(life.day(weekday: weekday))
    }

    private var follows: some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(String(localized: "life.hub.follows", defaultValue: "What your food follows"))
            LifeTopicRows(life: life, weekday: weekday, topics: [.sleep, .work, .training, .rhythm, .household, .prep, .budget], known: model.isStored, fromAnswers: fromAnswers)
        }
    }

    private var kitchen: some View {
        VStack(alignment: .leading, spacing: 4) {
            FuelHeading(String(localized: "life.hub.kitchen", defaultValue: "In your kitchen, and out"))
            LifeLinkRow(symbol: "cabinet", title: String(localized: "life.hub.pantry", defaultValue: "What is at home"), detail: String(localized: "life.hub.pantrySub", defaultValue: "Fridge, freezer and cupboard"), route: .foodLife(.pantry))
            LifeLinkRow(symbol: "book", title: String(localized: "life.hub.recipes", defaultValue: "Recipes"), detail: String(localized: "life.hub.recipesSub", defaultValue: "For your time and your targets"), route: .foodLife(.recipes))
            LifeLinkRow(symbol: "menucard", title: String(localized: "life.hub.menu", defaultValue: "Eating out"), detail: String(localized: "life.hub.menuSub", defaultValue: "Scan the menu, I help you choose"), route: .foodLife(.menu))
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
