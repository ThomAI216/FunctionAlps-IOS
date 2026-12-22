import SwiftUI

/// The weekday another page asked for ("tap Thursday"), taken once when the day opens. The route itself has no weekday.
@MainActor
enum LifeDayPick {
    private static var weekday: Int?

    static func ask(_ day: Int) { weekday = day }

    static func take() -> Int? {
        defer { weekday = nil }
        return weekday
    }
}

/// "Your 24 hours": one ordinary day of the week on the dial, then the same day as lines. Everything is a draft until it is saved.
struct LifeDayView: View {
    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var model = LifeEditModel(parts: [.sleep, .meals, .places, .work, .training, .moments], previews: true)
    @State private var chosen: Int? = nil
    @State private var opened = false
    @State private var part: LifeDayPart? = nil
    @State private var pointed: DialPoint? = nil
    @State private var plan: [String: [PlannedMeal]] = [:]

    /// The day asked for, else the server's today.
    private var weekday: Int {
        if let chosen { return chosen }
        if let first = model.preview?.days.first { return first.weekday }
        return PlanDates.isoWeekday(Date())
    }

    private var day: LifeDay { model.draft.day(weekday: weekday) }
    private var worked: FoodDay? { model.day(weekday: weekday) }
    /// A date that was changed for once does not describe the ordinary day.
    private var usual: FoodDay? { worked?.change == nil ? worked : nil }

    private var dayBinding: Binding<LifeDay> {
        let weekday = self.weekday
        return Binding(get: { model.draft.day(weekday: weekday) }, set: { next in
            model.edit { life in
                life = LifeDayEdit.change(weekday, in: life) { day in day = next }
            }
        })
    }

    var body: some View {
        FuelScene(title: String(localized: "life.day.title", defaultValue: "Your 24 hours"), look: .minerals) {
            if model.phase == .ready { hero }
        } sheet: {
            if model.phase == .ready {
                sheet
            } else {
                LifePhaseView(phase: model.phase) { Task { await model.load(dependencies) } }
            }
        }
        .overlay(alignment: .bottom) { saveBar }
        .onAppear {
            guard !opened else { return }
            opened = true
            chosen = LifeDayPick.take()
        }
        .task(id: dependencies.foodLife.version) { await model.load(dependencies) }
        .task { plan = await LifePlan.meals(dependencies) }
    }

    // MARK: The dial

    private var hero: some View {
        VStack(spacing: 18) {
            LifeSourceLine(text: model.source("sleep") ?? model.source("meals"), onDeep: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            LifeDayDial(day: dayBinding, part: $part, pointed: $pointed)
            WeekdayStrip(on: [weekday], onDeep: true) { tapped in
                part = nil
                chosen = tapped
            }
        }
        .padding(.top, 4)
    }

    // MARK: The lines

    @ViewBuilder
    private var sheet: some View {
        kindOfDay
        if let change = worked?.change { changedToday(change) }
        LifeDaySmallMoments(day: dayBinding) { part = nil }
        LifeDayRows(day: dayBinding, part: $part, pointed: $pointed, worked: usual, practice: worked?.training.filter(\.isPractice) ?? [], plan: planned)
            .opacity(model.previewing && usual != nil ? 0.75 : 1)
        if model.previewFailed { LifePreviewFailed { model.askPreview(after: .zero) } }
        if LifeDayEdit.isWorkDay(day) { sameForWorkDays }
        notes
        if !model.dirty {
            FuelButton(title: String(localized: "life.day.seeWeek", defaultValue: "See the whole week")) { router.push(.foodLife(.week)) }
        }
        // The save bar floats over the end of the page: the last line stays above it.
        if showsSave { Color.clear.frame(height: 72) }
    }

    private var kindOfDay: some View {
        VStack(alignment: .leading, spacing: 14) {
            FuelHeading(String(localized: "life.day.kind", defaultValue: "What kind of day is it?"))
            FuelFlow {
                ForEach(LifeWork.Kind.allCases, id: \.self) { kind in
                    FuelChip(title: DayWords.work(kind), on: day.work?.kind == kind) { setWork(kind) }
                }
            }
        }
    }

    private func setWork(_ kind: LifeWork.Kind) {
        let weekday = self.weekday
        part = nil
        model.edit { life in life = LifeDayEdit.setWork(kind, weekday: weekday, in: life) }
    }

    private var planned: [PlannedMeal] {
        guard let date = worked?.date else { return [] }
        return plan[date] ?? []
    }

    private func changedToday(_ change: DayChange) -> some View {
        LifeLinkRow(symbol: "arrow.triangle.2.circlepath", title: String(localized: "life.day.changedOnce", defaultValue: "\(DayWords.weekday(weekday)): different this time"),
                    detail: DayWords.change(change.kind), route: .foodLife(.different))
    }

    @ViewBuilder
    private var sameForWorkDays: some View {
        let same = LifeDayEdit.sameForWorkDays(weekday, in: model.draft)
        if same == model.draft {
            LifeNoticeLine(text: String(localized: "life.day.sameAlready", defaultValue: "All your work days have these times."))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                FuelChip(title: String(localized: "life.day.same", defaultValue: "Use these times on all work days")) {
                    model.edit { life in life = same }
                }
                Text(String(localized: "life.day.sameDetail", defaultValue: "Where you work, where you eat and what you train stay as they are."))
                    .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var notes: some View {
        let lines = LifeNotes.lines(usual?.notes ?? [])
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                FuelHeading(String(localized: "life.day.follows", defaultValue: "What your food does"))
                ForEach(lines, id: \.self) { LifeNoticeLine(text: $0) }
            }
        }
    }

    // MARK: Saving

    private var showsSave: Bool { model.phase == .ready && (model.dirty || model.saving || !model.isStored) }

    @ViewBuilder
    private var saveBar: some View {
        if showsSave {
            VStack(alignment: .leading, spacing: 10) {
                if let error = model.saveError { LifeNoticeLine(text: error, caution: true) }
                HStack(spacing: 10) {
                    if model.dirty, !model.saving {
                        FuelChip(title: String(localized: "food.relog.undo", defaultValue: "Undo"), action: undo)
                    }
                    FuelButton(title: saveTitle, busy: model.saving) { save() }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 28)
            .padding(.bottom, FASpacing.tabBarInset)
            .background {
                LinearGradient(stops: [.init(color: HomeTheme.day.sheetTop.opacity(0), location: 0), .init(color: HomeTheme.day.sheetTop, location: 0.3)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
            .sensoryFeedback(.success, trigger: model.saves)
        }
    }

    private var saveTitle: String {
        model.dirty
            ? String(localized: "life.day.save", defaultValue: "Save my day")
            : String(localized: "life.day.keep", defaultValue: "Yes, this is my week")
    }

    private func undo() {
        part = nil
        let stored = dependencies.foodLife.life
        model.edit { life in life = stored }
    }

    private func save() {
        part = nil
        Task { await model.save() }
    }
}

/// The server's remarks as sentences, each once.
enum LifeNotes {
    static func lines(_ notes: [FoodDayNote]) -> [String] {
        var seen: [String] = []
        for note in notes {
            guard let text = FoodDayCopy.text(note), !seen.contains(text) else { continue }
            seen.append(text)
        }
        return seen
    }
}

/// The plan's meals by date: a bonus on the life pages, so a failed read shows none.
enum LifePlan {
    @MainActor
    static func meals(_ dependencies: AppDependencies) async -> [String: [PlannedMeal]] {
        guard let range = try? await dependencies.mealPlan.plan() else { return [:] }
        var byDate: [String: [PlannedMeal]] = [:]
        for day in range.days { byDate[day.date] = day.meals }
        return byDate
    }
}
