import SwiftUI

/// The rhythm of eating and training: four short questions, then the week the server makes of the answers. A member who
/// answered before lands on the result, and each answer can be opened again from there.
struct LifeRhythmView: View {
    enum Step: Int, CaseIterable { case meals, training, around, safety, result }

    @Environment(AppDependencies.self) private var dependencies
    @State private var model = LifeEditModel(parts: [.meals, .training, .rhythm], previews: true)
    @State private var step: Step?
    /// Opened from the result to change one answer: Next goes straight back there.
    @State private var single = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        page
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: step)
            .task {
                await model.load(dependencies)
                if step == nil, model.phase == .ready { step = Self.first(model.draft, stored: model.isStored) }
            }
    }

    /// Everything answered once = the result; otherwise the questions, from the start.
    static func first(_ life: FoodLife, stored: Bool) -> Step {
        stored && life.trainingFood != nil && life.safety != nil ? .result : .meals
    }

    @ViewBuilder
    private var page: some View {
        switch step {
        case nil:
            FuelScene(title: String(localized: "rhythm.title", defaultValue: "Your rhythm"), look: .green) {
                EmptyView()
            } sheet: {
                LifePhaseView(phase: model.phase) { Task { await model.load(dependencies); if model.phase == .ready { step = Self.first(model.draft, stored: model.isStored) } } }
            }
        case .meals: RhythmMealsStep(model: model, progress: progress, next: next, back: back)
        case .training: RhythmTrainingStep(model: model, progress: progress, next: next, back: back)
        case .around: RhythmAroundStep(model: model, progress: progress, next: next, back: back)
        case .safety: RhythmSafetyStep(model: model, progress: progress, next: next, back: back)
        case .result:
            RhythmResultView(model: model) { asked in
                single = true
                step = asked
            }
        }
    }

    private var progress: String? {
        guard let step, step != .result, !single else { return nil }
        return String(localized: "library.lessons.done", defaultValue: "\(step.rawValue + 1) of \(Step.allCases.count - 1)")
    }

    private func next() {
        guard let now = step else { return }
        if single { single = false; step = .result; return }
        step = Step(rawValue: now.rawValue + 1) ?? .result
    }

    /// Nil on the first question: back leaves the page.
    private var back: (() -> Void)? {
        guard let now = step else { return nil }
        if single { return { single = false; step = .result } }
        guard let before = Step(rawValue: now.rawValue - 1) else { return nil }
        return { step = before }
    }
}

// MARK: The questions

private struct RhythmNextButton: View {
    let title: String
    let action: () -> Void

    var body: some View { FuelButton(title: title, action: action) }

    static var next: String { String(localized: "action.continue", defaultValue: "Continue") }
}

/// When do you usually eat?
private struct RhythmMealsStep: View {
    let model: LifeEditModel
    let progress: String?
    let next: () -> Void
    let back: (() -> Void)?

    private var life: FoodLife { model.draft }

    var body: some View {
        OrbiAskPage(title: String(localized: "rhythm.meals.title", defaultValue: "When do you usually eat?"),
                    subtitle: model.source("meals") ?? String(localized: "rhythm.meals.subtitle", defaultValue: "Your ordinary days. You can change this any day."),
                    progress: progress, onBack: back) {
            FuelFlow {
                ForEach(LifeMeal.Slot.allCases, id: \.self) { slot in
                    FuelChip(title: DayWords.meal(slot), on: MealTimes.slots(in: life).contains(slot)) { model.edit { $0 = MealTimes.toggling(slot, in: $0) } }
                }
            }
            VStack(spacing: 14) {
                ForEach(MealTimes.slots(in: life), id: \.self) { slot in row(slot) }
            }
            Toggle(isOn: Binding(get: { MealTimes.laterAtWeekend(life) }, set: { on in model.edit { $0 = MealTimes.settingWeekend(later: on, in: $0) } })) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(localized: "rhythm.meals.weekend", defaultValue: "Later at the weekend")).font(FATypography.sans(17, relativeTo: .body))
                    Text(MealTimes.laterAtWeekend(life)
                         ? String(localized: "rhythm.meals.weekend.on", defaultValue: "Saturday and Sunday start later")
                         : String(localized: "rhythm.meals.weekend.off", defaultValue: "The same times all week"))
                        .font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
            }
            .tint(HomeTheme.day.button)
            .frame(minHeight: 56)
            RhythmNextButton(title: RhythmNextButton.next, action: next)
        }
    }

    private func row(_ slot: LifeMeal.Slot) -> some View {
        LifeSettingRow(title: DayWords.meal(slot)) {
            FuelStepper(label: DayWords.meal(slot), value: MealTimes.time(slot, in: life) ?? MealTimes.usual(slot),
                        canLess: MealTimes.canMove(slot, by: -15, in: life), canMore: MealTimes.canMove(slot, by: 15, in: life),
                        less: { model.edit { $0 = MealTimes.moving(slot, by: -15, in: $0) } },
                        more: { model.edit { $0 = MealTimes.moving(slot, by: 15, in: $0) } })
        }
    }
}

/// When do you train?
private struct RhythmTrainingStep: View {
    let model: LifeEditModel
    let progress: String?
    let next: () -> Void
    let back: (() -> Void)?

    private var life: FoodLife { model.draft }
    private var training: [Int] { (1...7).filter { !life.day(weekday: $0).training.isEmpty } }

    var body: some View {
        OrbiAskPage(title: String(localized: "rhythm.training.title", defaultValue: "When do you train?"),
                    subtitle: model.source("training") ?? String(localized: "rhythm.training.subtitle", defaultValue: "Tap the days, then set the time."),
                    progress: progress, onBack: back) {
            WeekdayStrip(on: Set(training), meaning: String(localized: "rhythm.training.day", defaultValue: "Training day")) { flip($0) }
            VStack(spacing: 14) {
                ForEach(training, id: \.self) { weekday in
                    ForEach(Array(life.day(weekday: weekday).training.enumerated()), id: \.offset) { index, session in
                        row(weekday, index, session)
                    }
                }
                if training.isEmpty {
                    Text(String(localized: "rhythm.training.none", defaultValue: "No training for now. That's fine, your meals are spread evenly."))
                        .font(FATypography.sans(16, relativeTo: .body)).lineSpacing(4).foregroundStyle(HomeTheme.day.ink2)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            RhythmNextButton(title: RhythmNextButton.next, action: next)
        }
    }

    private func row(_ weekday: Int, _ index: Int, _ session: LifeTraining) -> some View {
        LifeSettingRow(title: DayWords.weekday(weekday), detail: RhythmWords.session(session)) {
            FuelStepper(label: "\(DayWords.weekday(weekday)), \(RhythmWords.session(session))", value: session.at,
                        less: { move(weekday, index, -30) }, more: { move(weekday, index, 30) })
        }
    }

    private func flip(_ weekday: Int) {
        model.edit { life in
            life.editDays([weekday]) { day in day.training = day.training.isEmpty ? [LifeSession.usual(on: weekday).training] : [] }
        }
    }

    private func move(_ weekday: Int, _ index: Int, _ delta: Int) {
        model.edit { life in
            life.editDays([weekday]) { day in
                guard day.training.indices.contains(index) else { return }
                day.training[index].at = RhythmClock.shift(day.training[index].at, by: delta)
            }
        }
    }
}

/// Do you like to eat before or after?
private struct RhythmAroundStep: View {
    let model: LifeEditModel
    let progress: String?
    let next: () -> Void
    let back: (() -> Void)?

    var body: some View {
        OrbiAskPage(title: String(localized: "rhythm.around.title", defaultValue: "Do you like to eat before or after?"),
                    subtitle: String(localized: "rhythm.around.subtitle", defaultValue: "Pick what feels good in your stomach. You can change it any day."),
                    progress: progress, onBack: back) {
            VStack(spacing: 12) {
                card(.before, .carbs, .grain, String(localized: "rhythm.around.before", defaultValue: "A light snack with more carbs"))
                card(.after, .protein, .beads, String(localized: "rhythm.around.after", defaultValue: "A meal with more of your protein"))
                card(.both, .green, .strands, String(localized: "rhythm.around.both", defaultValue: "Carbs before, protein after"))
            }
            if model.draft.trainingFood != nil { RhythmNextButton(title: RhythmNextButton.next, action: next) }
        }
    }

    private func card(_ choice: TrainingFood, _ look: FuelGround.Look, _ kind: FuelInstrument.Kind, _ line: String) -> some View {
        let on = model.draft.trainingFood == choice
        return Button { model.edit { $0.trainingFood = choice } } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top) {
                    Text(RhythmWords.trainingFood(choice)).font(FATypography.display(24, relativeTo: .title2))
                    Spacer()
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 28)).opacity(on ? 1 : 0).accessibilityHidden(true)
                }
                Text(line).font(FATypography.sans(15, relativeTo: .subheadline)).multilineTextAlignment(.leading)
                FuelInstrument(kind: kind, value: 0.9).frame(height: 34).padding(.top, 8)
            }
            .fuelGroundCard(look)
            .padding(4)
            .overlay { RoundedRectangle(cornerRadius: 38, style: .continuous).strokeBorder(HomeTheme.day.button, lineWidth: 3).opacity(on ? 1 : 0) }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// The practitioner first? Yes keeps the amounts where they are; nobody is asked why.
private struct RhythmSafetyStep: View {
    let model: LifeEditModel
    let progress: String?
    let next: () -> Void
    let back: (() -> Void)?

    var body: some View {
        OrbiAskPage(title: String(localized: "rhythm.safety.title", defaultValue: "Does your practitioner need to look at changes first?"),
                    subtitle: String(localized: "rhythm.safety.subtitle", defaultValue: "You don't have to say why."),
                    progress: progress, onBack: back) {
            VStack(spacing: 0) {
                row(.ok, String(localized: "rhythm.safety.no", defaultValue: "No, my amounts can move"), String(localized: "rhythm.safety.no.sub", defaultValue: "More on training days, less on quiet ones"))
                PaneDivider()
                row(.practitioner, String(localized: "rhythm.safety.yes", defaultValue: "Yes, check with them first"), String(localized: "rhythm.safety.yes.sub", defaultValue: "Only your meal times follow your week"))
            }
            if model.draft.safety != nil {
                RhythmNextButton(title: String(localized: "rhythm.safety.next", defaultValue: "Show me my day"), action: next)
            }
        }
    }

    private func row(_ choice: FoodSafety, _ title: String, _ detail: String) -> some View {
        let on = model.draft.safety == choice
        return Button { choose(choice) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(FATypography.sans(18, on ? .semibold : .regular, relativeTo: .body)).foregroundStyle(HomeTheme.day.ink)
                    Text(detail).font(FATypography.sans(14, relativeTo: .subheadline)).foregroundStyle(HomeTheme.day.muted)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 24)).foregroundStyle(on ? HomeTheme.day.green : HomeTheme.day.muted)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The first "no" is the moment the amounts may start to follow; a "yes" always stops them.
    private func choose(_ choice: FoodSafety) {
        model.edit { life in
            if choice == .practitioner { life.followRhythm = false } else if life.safety == nil { life.followRhythm = true }
            life.safety = choice
        }
    }
}
