import SwiftUI

/// The rhythm of eating and training: three short questions, then the week the server makes of the answers. A member who
/// answered before lands on the result, and each answer can be opened again from there.
struct LifeRhythmView: View {
    enum Step: Int, CaseIterable { case meals, training, around, result }

    @Environment(AppDependencies.self) private var dependencies
    @State private var model = LifeEditModel(parts: [.meals, .training, .rhythm, .moments], previews: true, settlesCounts: true)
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
        let after = Step(rawValue: now.rawValue + 1) ?? .result
        if after == .result { model.edit { $0.finishRhythm() } }
        step = after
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

struct RhythmNextButton: View {
    let title: String
    let action: () -> Void

    var body: some View { FuelButton(title: title, action: action) }

    static var next: String { String(localized: "action.continue", defaultValue: "Continue") }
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
            if model.draft.trainingFood != nil {
                RhythmNextButton(title: progress == nil ? RhythmNextButton.next : String(localized: "rhythm.safety.next", defaultValue: "Show me my day"), action: next)
            }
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
