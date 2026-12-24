import SwiftUI

/// "How did it go?" on a meal's page (owner, 2026-12-23): one thin card with its living drawing; the first answer brings energy, focus and
/// digestion, each in its check-in colours, and Save keeps it all in place. One `nb_meal_reactions` row per save: the row is the
/// "they answered" signal.
struct MealFeltSection: View {
    let mealId: String
    /// Changes when the page was read again.
    var refresh = 0
    /// The reminder after a meal asks for it: all four cards open at once.
    var asked = false

    @Environment(AppDependencies.self) private var dependencies
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var feedback = MealFeedback()
    @State private var saved: MealReaction?
    @State private var changing = false
    @State private var saving = false
    @State private var saves = 0
    @State private var error: String?

    static let anchor = "meal.felt"

    private var open: Bool { asked || changing || feedback.hasAnswer }

    var body: some View {
        VStack(spacing: 12) {
            if let saved, !changing {
                MealFeltSavedCard(reaction: saved) {
                    feedback = MealFeedback(saved)
                    changing = true
                }
                .transition(.opacity)
            } else {
                cards
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: open)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: saved)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: changing)
        .sensoryFeedback(.success, trigger: saves)
        .id(Self.anchor)
        .task(id: refresh) {
            let stored = await dependencies.meals.reaction(mealId: mealId)
            // An answer being given is never taken away by a read, and a failed read keeps what is shown.
            guard let stored, !feedback.hasAnswer, !saving else { return }
            if !changing {
                saved = stored
            } else if saved == nil {
                // Asked again after an answer: the cards open on what was said, and can be left as they were.
                saved = stored
                feedback = MealFeedback(stored)
            }
        }
        .onChange(of: asked, initial: true) {
            guard asked else { return }
            changing = true
            if let saved, !feedback.hasAnswer { feedback = MealFeedback(saved) }
        }
    }

    @ViewBuilder private var cards: some View {
        MealFeltCard(kind: .mood, title: String(localized: "meal.felt.ask", defaultValue: "How did it go?"), words: MealFeedbackCopy.digestionWords(), read: $feedback.overallRead)
        if open {
            MealFeltCard(kind: .energy, title: String(localized: "reaction.energy", defaultValue: "Your energy"), words: MealFeedbackCopy.energyWords(), read: $feedback.energy,
                         pillTitle: String(localized: "reaction.energy.what", defaultValue: "What did it feel like?"), pills: MealFeedbackCopy.energyPills, picked: $feedback.energyPills)
            MealFeltCard(kind: .focus, title: String(localized: "reaction.focus", defaultValue: "Your focus"), words: MealFeedbackCopy.focusWords(), read: $feedback.focus,
                         pillTitle: String(localized: "reaction.focus.what", defaultValue: "What did it feel like?"), pills: MealFeedbackCopy.focusPills, picked: $feedback.focusPills)
            MealFeltCard(kind: .digestion, title: String(localized: "reaction.digestion", defaultValue: "Your digestion"), words: MealFeedbackCopy.digestionWords(), read: $feedback.digestion,
                         pillTitle: String(localized: "reaction.digestion.what", defaultValue: "What felt off?"), pills: MealFeedbackCopy.digestionPills, picked: $feedback.digestionPills)
            if let error {
                Text(error).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(HomeTheme.day.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if feedback.hasAnswer {
                FuelButton(title: String(localized: "reaction.save", defaultValue: "Save"), busy: saving) { Task { await save() } }
            }
            if saved != nil { cancel }
        }
    }

    private var cancel: some View {
        Button {
            feedback = MealFeedback()
            error = nil
            changing = false
        } label: {
            Text(String(localized: "action.cancel", defaultValue: "Cancel")).font(FATypography.sans(16, .medium, relativeTo: .body)).foregroundStyle(HomeTheme.day.green)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(saving)
    }

    private func save() async {
        guard !saving, feedback.hasAnswer else { return }
        saving = true
        error = nil
        defer { saving = false }
        let given = feedback
        do {
            let member = try await dependencies.members.currentMember()
            try await dependencies.meals.saveReaction(
                mealId: mealId, patientId: member.patientId, overall: given.overall,
                bloating: given.bloating, fullness: given.fullness, gas: given.gasBurden,
                burning: given.burning, fatigue: given.fatigue,
                digestion: given.digestion?.rawValue, energy: given.energy?.rawValue,
                flags: given.flags, responses: given.responses
            )
            dependencies.notifications.mealRated(id: mealId)
            saved = given.reaction
            feedback = MealFeedback()
            changing = false
            saves += 1
        } catch let failure as AppError {
            error = failure.userMessage
        } catch {
            self.error = String(describing: error)
        }
    }
}

/// One question: its words on the left, its drawing on the right, five steps under the finger, and "what exactly" when it went badly.
private struct MealFeltCard: View {
    let kind: SignalKind
    let title: String
    let words: [String]
    @Binding var read: MealFeedback.Read?
    var pillTitle = ""
    var pills: [PillOption] = []
    var picked: Binding<[String]> = .constant([])

    private var ink: CheckinCardInk { CheckinCardInk(kind: kind, waiting: read == nil, dark: false) }
    private var word: String { read.map { MealFeedbackCopy.word(words, $0) } ?? String(localized: "checkin.card.slide", defaultValue: "Slide") }

    var body: some View {
        CheckinCardShell(kind: kind, score: read.map { Double($0.step) }, heard: false, dark: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(kind == .mood ? FATypography.display(24, relativeTo: .title2) : FATypography.sans(16, relativeTo: .headline))
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        Text(word).font(FATypography.sans(read == nil || kind == .mood ? 17 : 28, relativeTo: .title2))
                            .lineLimit(1).minimumScaleFactor(0.6)
                            .foregroundStyle(ink.soft)
                            .accessibilityHidden(true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    MealFeltDrawing(kind: kind, read: read)
                }
                MealFeltSlider(label: title, words: words, read: $read, ink: ink)
                if read?.isPoor == true, !pills.isEmpty { what }
            }
            .animation(.easeInOut(duration: 0.25), value: read?.isPoor)
        }
        .accessibilityElement(children: .contain)
    }

    private var what: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(pillTitle).font(FATypography.sans(15, relativeTo: .callout)).foregroundStyle(ink.soft)
            FlowLayout(spacing: 8) {
                ForEach(pills) { pill in
                    CheckinPill(label: pill.label, on: picked.wrappedValue.contains(pill.key), ink: ink) { toggle(pill.key) }
                }
            }
        }
        .padding(.top, 6)
        .transition(.opacity)
    }

    private func toggle(_ key: String) {
        if let index = picked.wrappedValue.firstIndex(of: key) { picked.wrappedValue.remove(at: index) } else { picked.wrappedValue.append(key) }
    }
}

/// The check-in's own drawing of a signal, small. Energy has none here: its light runs along the slider.
private struct MealFeltDrawing: View {
    let kind: SignalKind
    let read: MealFeedback.Read?

    private var instrument: SignalInstrument { SignalInstrument(kind: kind, score: Double(read?.step ?? 7), waiting: read == nil) }

    var body: some View {
        switch kind {
        case .mood: instrument.padding(.top, 4)
        case .focus, .digestion: instrument.scaleEffect(0.68).frame(width: 90, height: 84)
        default: EmptyView()
        }
    }
}

/// Five steps under the finger, on the check-in's line and orb. Any touch is an answer.
struct MealFeltSlider: View {
    let label: String
    let words: [String]
    @Binding var read: MealFeedback.Read?
    let ink: CheckinCardInk

    private static let knob: CGFloat = 36
    private static let reach: CGFloat = 60
    /// How far past the slider's ends and above it the finger is still taken.
    private static let margin: CGFloat = 16
    private static let steps = MealFeedback.Read.allCases
    @State private var held = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var index: Int { read.flatMap { Self.steps.firstIndex(of: $0) } ?? 2 }

    var body: some View {
        GeometryReader { geo in
            let run: CGFloat = geo.size.width - Self.knob
            let middle: CGFloat = CGFloat(index) / 4 * run + Self.knob / 2
            // The line stops at the orb: nothing shows through its dots.
            let gap: CGFloat = held ? AnswerOrb.grown + 4 : AnswerOrb.rest + 4
            ZStack(alignment: .leading) {
                filled(max(0, middle - gap))
                Capsule().fill(ink.track).frame(width: max(0, geo.size.width - middle - gap), height: 6).offset(x: middle + gap)
                AnswerOrb(colour: ink.orb(read?.step), answered: read != nil, held: held).offset(x: middle - AnswerOrb.side / 2)
            }
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.72), value: held)
            .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.8), value: index)
            // The whole bar, not only as wide as its longest piece: the finger's area below takes this size.
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
            .overlay {
                SliderTouch(handles: [middle], margin: Self.margin) { held = $0 != nil } onMove: { _, x in move(x, run) }
                    .padding(.horizontal, -Self.margin).padding(.top, -12)
            }
        }
        .frame(height: Self.reach)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(read.map { MealFeedbackCopy.word(words, $0) } ?? String(localized: "feel.a11y.none", defaultValue: "Not answered"))
        .accessibilityAdjustableAction { direction in
            // The first swipe answers with the middle step, which is where the orb stands.
            guard read != nil else { read = Self.steps[index]; return }
            read = Self.steps[min(4, max(0, direction == .increment ? index + 1 : index - 1))]
        }
    }

    @ViewBuilder private func filled(_ width: CGFloat) -> some View {
        if let read {
            let step = Double(read.step)
            let shines = ink.kind == .energy
            let deep = Color(SignalPalette.shine(ink.kind, score: step, lift: 0.12)).opacity(0.55)
            let bright = Color(ink.orb(read.step))
            Capsule()
                .fill(LinearGradient(colors: shines ? [Color.white.opacity(0.2)] : [deep, bright], startPoint: .leading, endPoint: .trailing))
                .frame(width: width, height: 6)
                .overlay {
                    if shines { SignalInstrument(kind: .energy, score: step, wide: true, colour: bright).frame(height: 20) }
                }
        } else {
            Capsule().fill(ink.track).frame(width: width, height: 6)
        }
    }

    private func move(_ x: CGFloat, _ run: CGFloat) {
        guard run > 0 else { return }
        let place = Double((x - Self.knob / 2) / run) * 4
        let next = Self.steps[min(4, max(0, Int(place.rounded())))]
        guard next != read else { return }
        UISelectionFeedbackGenerator().selectionChanged()
        read = next
    }
}

/// What was answered, quiet and still editable.
private struct MealFeltSavedCard: View {
    let reaction: MealReaction
    let change: () -> Void

    private var feedback: MealFeedback { MealFeedback(reaction) }
    private var step: Double { Double((feedback.overallRead ?? feedback.digestion ?? .good).step) }

    /// "Sat well · Energy: Steady · Focus: Clear", then what was ticked.
    private var lines: [String] {
        let given = feedback
        var reads: [String] = []
        if let all = given.overallRead { reads.append(MealFeedbackCopy.word(MealFeedbackCopy.digestionWords(), all)) }
        if let energy = given.energy { reads.append(named(.energy, MealFeedbackCopy.word(MealFeedbackCopy.energyWords(), energy))) }
        if let focus = given.focus { reads.append(named(.focus, MealFeedbackCopy.word(MealFeedbackCopy.focusWords(), focus))) }
        if let digestion = given.digestion, digestion != given.overallRead {
            reads.append(named(.digestion, MealFeedbackCopy.word(MealFeedbackCopy.digestionWords(), digestion)))
        }
        return [reads.joined(separator: " · "), given.tickedLabels.joined(separator: ", ")].filter { !$0.isEmpty }
    }

    private func named(_ kind: SignalKind, _ word: String) -> String { "\(SignalText.title(kind)): \(word)" }

    var body: some View {
        CheckinCardShell(kind: .mood, score: step, heard: false, dark: false) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 8) {
                    Text(String(localized: "meal.felt", defaultValue: "How it felt")).font(FATypography.display(24, relativeTo: .title2))
                        .accessibilityAddTraits(.isHeader)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    SignalInstrument(kind: .mood, score: step)
                }
                ForEach(lines, id: \.self) { line in
                    Text(line).font(FATypography.sans(16, relativeTo: .body)).fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Label(String(localized: "checkin.save.saved", defaultValue: "Saved"), systemImage: "checkmark").font(FATypography.sans(15, relativeTo: .callout))
                    Spacer(minLength: 8)
                    Button(action: change) {
                        Text(String(localized: "supp.own.change", defaultValue: "Change")).font(FATypography.sans(16, .semibold, relativeTo: .body))
                            .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
