import SwiftUI

/// After the run: "how hard" (RPE 1–10), "how good" (1–5) and an optional note, saved with `member_log_training_run`.
/// The editorial page of the approved mockup (2026-12-22): the workout's lit body on dark green, then a cream sheet where
/// each answer is a large word that follows its slider. Saved, the body fills the page.
/// A skipped sheet still records the run. When the whole session was done, the habit that prescribes it is ticked too.
struct SessionFinishView: View {
    let session: TrainingSession
    /// The heading before saving, the line under it, whether the whole session counts as done, and how the run is built.
    let title: String
    let summary: String
    let wholeDone: Bool
    let makeRun: @MainActor (Int?, Int?, String) -> TrainingRunWrite?
    let onClose: () -> Void
    /// The calendar entry the workout was opened from, if any: marked done once the run is saved.
    let entryId: String?

    init(model: SessionPlayerModel, entryId: String? = nil, onClose: @escaping () -> Void) {
        self.entryId = entryId
        session = model.session
        title = model.engine.reachedEnd ? String(localized: "training.finished", defaultValue: "Session complete")
            : String(localized: "training.stopped", defaultValue: "Session ended")
        summary = String(localized: "training.summary", defaultValue: "\(Countdown.clock(model.durationSeconds())) · \(model.engine.blocksDone) of \(model.session.blocks.count) exercises")
        wholeDone = model.engine.reachedEnd && model.engine.blocksDone == model.session.blocks.count
        makeRun = { rpe, enjoyment, comment in model.runWrite(rpe: rpe, enjoyment: enjoyment, comment: comment) }
        self.onClose = onClose
    }

    /// A workout with no blocks (one follow-along video): "I did this workout", logged with 0 blocks, completed now.
    init(videoWorkout session: TrainingSession, openedAt: Date, entryId: String? = nil, onClose: @escaping () -> Void) {
        self.entryId = entryId
        self.session = session
        title = String(localized: "training.video.finishTitle", defaultValue: "Nice work")
        let length = String(localized: "action.minutes", defaultValue: "\(TrainingLogic.minutes(session)) min")
        summary = (session.estMinutes ?? 0) > 0 ? "\(session.title) · \(length)" : session.title
        wholeDone = true
        makeRun = { rpe, enjoyment, comment in
            TrainingLogic.videoRun(sessionId: session.id, openedAt: openedAt, now: Date(), rpe: rpe, enjoyment: enjoyment, comment: comment)
        }
        self.onClose = onClose
    }

    @Environment(AppDependencies.self) private var dependencies
    @Environment(AppRouter.self) private var router
    @State private var rpe: Int?
    @State private var enjoyment: Int?
    @State private var note = ""
    @State private var saving = false
    @State private var saved = false
    @State private var error: String?
    /// The meal still to come after this workout, once its food day was read again.
    @State private var food: WorkoutFood.Around?
    @State private var foodWeekday: Int?

    private var light: WorkoutLight { TrainingLogic.light(of: session) }

    var body: some View {
        Group {
            if saved { savedPage } else { questions }
        }
        #if DEBUG
        .task {
            guard Showcase.screen == .workoutDone || Showcase.screen == .workoutSaved else { return }
            rpe = 6; enjoyment = 4
            saved = Showcase.screen == .workoutSaved
        }
        #endif
    }

    // MARK: The questions

    private var questions: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                hero
                sheet
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background {
            VStack(spacing: 0) { WorkoutHero.ground; HomeTheme.day.sheetBottom }.ignoresSafeArea()
        }
        // The status bar stays light: the hero's green runs under it while the sheet scrolls.
        .safeAreaInset(edge: .top, spacing: 0) { WorkoutHero.ground.frame(height: 0).background(WorkoutHero.ground, ignoresSafeAreaEdges: .top) }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer(minLength: 130)
            Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(FATypography.sans(14, .medium, relativeTo: .subheadline)).foregroundStyle(Color(hex: 0xFFC79E))
            Text(title)
                .font(FATypography.display(44, relativeTo: .largeTitle)).foregroundStyle(Color.white)
                .accessibilityAddTraits(.isHeader)
            Text(summary)
                .font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.86))
        }
        .frame(maxWidth: .infinity, minHeight: 290, alignment: .bottomLeading)
        .padding(.horizontal, 20)
        .padding(.bottom, 54)
        .background { WorkoutBackdrop(light: light) }
        .clipped()
    }

    private var sheet: some View {
        VStack(alignment: .leading, spacing: 28) {
            WorkoutAnswer(title: String(localized: "training.rpe.title", defaultValue: "How hard was it?"),
                          range: 1...10, value: $rpe, word: TrainingLogic.rpeWord,
                          from: Color(hex: 0xF8BE98), to: Color(hex: 0xF07A34), number: Color(hex: 0xA85318))
            line
            WorkoutAnswer(title: String(localized: "training.enjoy.title", defaultValue: "How good did it feel?"),
                          range: 1...5, value: $enjoyment, word: TrainingLogic.enjoymentWord,
                          from: FAColor.forestMist, to: FAColor.forestSoft, number: FAColor.forest)
            line
            VStack(alignment: .leading, spacing: 10) {
                label(String(localized: "training.note.title", defaultValue: "A note (optional)"))
                TextField(text: $note, prompt: Text(String(localized: "training.note.placeholder", defaultValue: "Anything your practitioner should know"))
                    .foregroundStyle(FAColor.stone), axis: .vertical) { EmptyView() }
                    .font(FATypography.display(20, relativeTo: .title3)).foregroundStyle(FAColor.ink)
                    .lineLimit(2...6)
                    .accessibilityLabel(String(localized: "training.note.title", defaultValue: "A note (optional)"))
            }
            if let error {
                Text(error).font(FATypography.sans(14, relativeTo: .callout)).foregroundStyle(FAColor.danger)
            }
            VStack(spacing: 6) {
                Button { Task { await save(skipSheet: false) } } label: {
                    Group {
                        if saving { ProgressView().tint(Color.white) } else {
                            Text(String(localized: "training.save", defaultValue: "Save")).font(FATypography.sans(17, .semibold, relativeTo: .headline))
                        }
                    }
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(FAColor.forest, in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(saving ? String(localized: "action.saving", defaultValue: "Saving…") : String(localized: "training.save", defaultValue: "Save"))
                Button { Task { await save(skipSheet: true) } } label: {
                    Text(String(localized: "training.skipSheet", defaultValue: "Skip, just save the session"))
                        .font(FATypography.sans(14, .semibold, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                        .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .disabled(saving)
        }
        .padding(.horizontal, 20).padding(.top, 28).padding(.bottom, FASpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LinearGradient(colors: [HomeTheme.day.sheetTop, HomeTheme.day.sheetBottom], startPoint: .top, endPoint: .bottom),
                    in: UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous))
        .padding(.top, -30)
    }

    private var line: some View { Rectangle().fill(FAColor.forestDark.opacity(0.1)).frame(height: 1) }

    private func label(_ text: String) -> some View {
        Text(text).font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
    }

    // MARK: Saved

    private var savedPage: some View {
        VStack(alignment: .leading, spacing: 20) {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 6) {
                Text(String(localized: "training.saved", defaultValue: "Session saved"))
                    .font(FATypography.display(44, relativeTo: .largeTitle))
                    .accessibilityAddTraits(.isHeader)
                Text(session.title).font(FATypography.sans(15, relativeTo: .body)).foregroundStyle(Color.white.opacity(0.86))
            }
            if rpe != nil || enjoyment != nil {
                HStack(spacing: 28) {
                    if let rpe { answer(TrainingLogic.rpeWord(rpe), String(localized: "training.saved.hard", defaultValue: "How hard")) }
                    if let enjoyment { answer(TrainingLogic.enjoymentWord(enjoyment), String(localized: "training.saved.good", defaultValue: "How it felt")) }
                }
            }
            WorkoutFoodLine(around: food, onDeep: true) {
                if let foodWeekday { LifeDayPick.ask(foodWeekday) }
                onClose()
                router.push(.foodLife(.day))
            }
            Button(action: onClose) {
                Text(String(localized: "training.close", defaultValue: "Close"))
                    .font(FATypography.sans(17, .semibold, relativeTo: .headline)).foregroundStyle(FAColor.forestDark)
                    .frame(maxWidth: .infinity, minHeight: 58)
                    .background(FAColor.warm, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 20).padding(.bottom, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .background { WorkoutBackdrop(light: light, tall: true).ignoresSafeArea() }
        .transition(.opacity)
    }

    private func answer(_ value: String, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(FATypography.sans(17, .semibold, relativeTo: .headline))
            Text(name).font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(Color.white.opacity(0.75))
        }
        .accessibilityElement(children: .combine)
    }

    private func save(skipSheet: Bool) async {
        guard !saving else { return }
        guard let run = makeRun(skipSheet ? nil : rpe, skipSheet ? nil : enjoyment, skipSheet ? "" : note) else {
            onClose(); return   // never started: nothing to record
        }
        saving = true; error = nil
        defer { saving = false }
        let result = await dependencies.training.logRunReturningId(run, totalBlocks: session.blocks.count)
        if let failure = result.error {
            error = failure
            return
        }
        let entry = entryId.flatMap { id in dependencies.schedule.entries.first { $0.id.lowercased() == id.lowercased() } }
        // Opened from the calendar: tick that entry with this run (fail-soft; the run is already saved).
        if let entryId, let runId = result.runId { await dependencies.schedule.complete(entryId: entryId, runId: runId) }
        // The whole session done: tick the habit that prescribes it (the same completion Home writes).
        if wholeDone, let plan = dependencies.habits.plan, let habit = TrainingLogic.habit(for: session.id, in: plan) {
            await dependencies.habits.markDoneToday(habitId: habit.id)
        }
        Task { await refreshFood(entry) }
        if skipSheet { rpe = nil; enjoyment = nil }   // the saved page shows only what was sent
        withAnimation(.easeOut(duration: 0.3)) { saved = true }
    }

    /// The food day of the workout's date is read again, and says when the meal after it is.
    private func refreshFood(_ entry: ScheduledWorkout?) async {
        let now = Date()
        let today = ISO8601.dayString(now, calendar: .current)
        let date = entry?.scheduledOn ?? today
        await dependencies.foodLife.workoutDone(on: date)
        guard let day = await dependencies.foodLife.ownDay(date) else { return }
        let clock = Calendar.current.dateComponents([.hour, .minute], from: now)
        let named = entry.map(\.title) ?? ""
        let next = WorkoutFood.next(title: named.isEmpty ? session.title : named, at: entry?.startTime, in: day, today: today,
                                    now: (clock.hour ?? 0) * 60 + (clock.minute ?? 0))
        foodWeekday = day.weekday
        withAnimation(.easeOut(duration: 0.3)) { food = next }
    }
}

/// One question: a large word that follows the slider under it. Grey until it is moved; nothing is required.
struct WorkoutAnswer: View {
    let title: String
    let range: ClosedRange<Int>
    @Binding var value: Int?
    let word: (Int) -> String
    let from: Color
    let to: Color
    let number: Color

    private var steps: Int { range.upperBound - range.lowerBound }
    private var middle: Int { (range.lowerBound + range.upperBound) / 2 }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(FATypography.sans(15, .semibold, relativeTo: .body)).foregroundStyle(HomeTheme.day.muted)
            HStack(alignment: .firstTextBaseline) {
                Text(value.map(word) ?? String(localized: "feel.slide", defaultValue: "Slide"))
                    .font(FATypography.display(40, relativeTo: .largeTitle))
                    .foregroundStyle(value == nil ? FAColor.stoneLight : FAColor.ink)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .contentTransition(.opacity)
                Spacer(minLength: 8)
                if let value {
                    Text("\(value)").font(FATypography.display(26, relativeTo: .title2)).foregroundStyle(number)
                }
            }
            track.padding(.top, 2)
            HStack {
                Text(word(range.lowerBound))
                Spacer()
                Text(word(range.upperBound))
            }
            .font(FATypography.sans(12.5, relativeTo: .caption)).foregroundStyle(HomeTheme.day.muted)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value.map { "\($0), \(word($0))" } ?? String(localized: "marker.none", defaultValue: "not recorded"))
        .accessibilityAdjustableAction { direction in
            let now = value ?? middle
            switch direction {
            case .increment: value = min(range.upperBound, now + 1)
            case .decrement: value = max(range.lowerBound, now - 1)
            @unknown default: break
            }
        }
    }

    private var track: some View {
        GeometryReader { geo in
            let thumb: CGFloat = 30
            let run: CGFloat = max(1, geo.size.width - thumb)
            let x: CGFloat = CGFloat((value ?? middle) - range.lowerBound) / CGFloat(steps) * run
            ZStack(alignment: .leading) {
                Capsule().fill(FAColor.forest.opacity(0.14)).frame(height: 8)
                if value != nil {
                    Capsule().fill(LinearGradient(colors: [from, to], startPoint: .leading, endPoint: .trailing))
                        .frame(width: x + thumb / 2, height: 8)
                }
                Circle().fill(Color.white)
                    .overlay { Circle().strokeBorder(value == nil ? FAColor.stoneLight : to, lineWidth: 3) }
                    .frame(width: thumb, height: thumb)
                    .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)
                    .offset(x: x)
            }
            .frame(height: 44)
            .contentShape(Rectangle())
            // A small distance first, so a vertical scroll that starts on a slider scrolls the page.
            .gesture(
                DragGesture(minimumDistance: 8).onChanged { g in
                    if value != nil || abs(g.translation.width) > abs(g.translation.height) { move(g.location.x, run: run, thumb: thumb) }
                }
            )
            .simultaneousGesture(SpatialTapGesture().onEnded { move($0.location.x, run: run, thumb: thumb) })
        }
        .frame(height: 44)
    }

    private func move(_ x: CGFloat, run: CGFloat, thumb: CGFloat) {
        let fraction = min(1, max(0, Double((x - thumb / 2) / run)))
        let next = range.lowerBound + Int((fraction * Double(steps)).rounded())
        guard next != value else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        value = next
    }
}

/// One run: the player until the session ends, then the finish sheet. Presented full-screen over the session overview.
struct TrainingRunFlow: View {
    let onClose: () -> Void
    let entryId: String?
    @State private var model: SessionPlayerModel

    init(session: TrainingSession, entryId: String? = nil, onClose: @escaping () -> Void) {
        self.onClose = onClose
        self.entryId = entryId
        _model = State(initialValue: SessionPlayerModel(session: session))
    }

    var body: some View {
        if model.engine.isFinished && model.hasStarted {
            SessionFinishView(model: model, entryId: entryId, onClose: onClose)
        } else {
            SessionPlayerView(model: model, onClose: onClose)
        }
    }
}
